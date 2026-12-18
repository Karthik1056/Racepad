"""UDP listener and 500 ms fail-safe watchdog engine for Racepad PC."""

from dataclasses import dataclass
import socket
import threading
import time
from typing import Callable

from acc_shortcuts import AccShortcuts
from sim_telemetry import SimTelemetry
from drivers import ControllerBackend, ProcessingConfig
from protocol import (
    InputFrame,
    MODE_RACEPAD,
    SequenceTracker,
    is_discover_packet,
    is_ping_packet,
    pack_discover_reply,
    pack_ping_reply,
    unpack_input_frame,
    unpack_layout_packet,
    unpack_shortcuts,
)


@dataclass
class TelemetrySnapshot:
    """Thread-safe snapshot consumed by the PC Companion GUI."""

    listening: bool = False
    client_addr: str = "Waiting for phone..."
    active_backend: str = "None"
    watchdog_tripped: bool = False
    packet_hz: int = 0
    mode: int = 0
    axis0: int = 0
    axis1: int = 0
    axis2: int = 0
    axis3: int = 0
    p0: int = 0
    p1: int = 0
    p2: int = 0
    p3: int = 0
    buttons: int = 0
    shortcuts: int = 0
    phone_layout: dict | None = None


def get_local_ipv4_addresses() -> list[str]:
    """Return non-loopback IPv4 addresses available on this Windows machine (Wi-Fi, LAN, USB tether)."""
    ips: list[str] = []
    try:
        hostname = socket.gethostname()
        for info in socket.getaddrinfo(hostname, None, socket.AF_INET):
            ip = info[4][0]
            if not ip.startswith("127.") and ip not in ips:
                ips.append(ip)
    except OSError:
        pass
    # Fallback probe for primary outbound interface
    if not ips:
        try:
            with socket.socket(socket.AF_INET, socket.SOCK_DGRAM) as probe:
                probe.connect(("8.8.8.8", 80))
                ip = probe.getsockname()[0]
                if not ip.startswith("127."):
                    ips.append(ip)
        except OSError:
            pass
    return ips or ["127.0.0.1"]


class RacepadServer:
    """Threaded UDP server with packet deduplication and 500 ms fail-safe watchdog."""

    def __init__(
        self,
        backends: dict[str, ControllerBackend],
        port: int = 5555,
        watchdog_timeout_sec: float = 0.500,
        clock: Callable[[], float] = time.monotonic,
        shortcuts: AccShortcuts | None = None,
    ) -> None:
        self._backends = backends
        self.port = port
        self.watchdog_timeout_sec = watchdog_timeout_sec
        self._clock = clock
        self._sim = SimTelemetry()
        self._config = ProcessingConfig()
        self._selected_backend_key = self._pick_default_backend()
        self._sync_backend_activation()
        self._seq_tracker = SequenceTracker()
        self._shortcuts = shortcuts or AccShortcuts()
        self._shortcut_phone: str | None = None
        self._shortcut_seq: int | None = None
        self._frame_addr: tuple[str, int] | None = None

        self._lock = threading.Lock()
        self._snapshot = TelemetrySnapshot(active_backend=self._active_backend_label())
        self._last_packet_ts: float | None = None
        self._packets_in_window = 0
        self._window_start_ts = self._clock()
        self._stop_event = threading.Event()
        self._sock: socket.socket | None = None
        self._rx_thread: threading.Thread | None = None
        self._wd_thread: threading.Thread | None = None

    def _pick_default_backend(self) -> str:
        for key in ("xinput", "vjoy"):
            backend = self._backends.get(key)
            if backend and backend.available:
                return key
        return next(iter(self._backends), "xinput")

    def _active_keys(self) -> tuple[str, ...]:
        if self._selected_backend_key == "both":
            return ("xinput", "vjoy")
        return (self._selected_backend_key,)

    def _sync_backend_activation(self) -> None:
        wanted = set(self._active_keys())
        for k, backend in self._backends.items():
            if hasattr(backend, "set_active"):
                backend.set_active(k in wanted)

    def _active_backend_label(self) -> str:
        names = [
            self._backends[k].name
            for k in self._active_keys()
            if k in self._backends and self._backends[k].available
        ]
        return " + ".join(names) if names else "None (Mock/No Driver)"

    @property
    def selected_backend_key(self) -> str:
        with self._lock:
            return self._selected_backend_key

    def get_config(self) -> ProcessingConfig:
        """Return a copy of the active processing configuration."""
        with self._lock:
            return ProcessingConfig(**self._config.__dict__)

    def set_backend(self, key: str) -> None:
        """Switch active controller backend safely, unplugging inactive virtual pads."""
        with self._lock:
            if key == "both" or key in self._backends:
                self._selected_backend_key = key
            self._sync_backend_activation()
            self._snapshot.active_backend = self._active_backend_label()

    def update_config(self, config: ProcessingConfig) -> None:
        """Update output processing curve, preset, or smoothing configuration."""
        with self._lock:
            self._config = config

    def shortcut_settings(self) -> dict:
        with self._lock:
            return {
                "available": self._shortcuts.available,
                "enabled": self._shortcut_phone is not None,
                "phone": self._shortcut_phone,
                "actions": self._shortcuts.actions(),
            }

    def set_shortcuts_enabled(self, enabled: bool) -> None:
        with self._lock:
            if enabled:
                if not self._shortcuts.available:
                    raise ValueError("ACC keyboard shortcuts are unavailable.")
                if (
                    self._frame_addr is None
                    or self._snapshot.mode != MODE_RACEPAD
                    or self._input_expired(self._clock())
                ):
                    raise ValueError("Connect your phone in Racepad mode first.")
                self._shortcut_phone = self._frame_addr[0]
            else:
                self._shortcut_phone = None

    def set_shortcut_chord(self, slot: int, chord: str) -> str:
        with self._lock:
            return self._shortcuts.set_chord(slot, chord)

    def _input_expired(self, now: float) -> bool:
        return self._last_packet_ts is None or now - self._last_packet_ts >= self.watchdog_timeout_sec

    def _read_shortcuts(self, seq: int, mask: int, addr: tuple[str, int]) -> None:
        with self._lock:
            if (
                addr != self._frame_addr
                or self._snapshot.mode != MODE_RACEPAD
                or self._input_expired(self._clock())
            ):
                return
            if self._shortcut_seq is not None:
                diff = (seq - self._shortcut_seq) & 0xFFFFFFFF
                if not 0 < diff < 0x80000000:
                    return
            self._shortcut_seq = seq
            pressed = mask & ~self._snapshot.shortcuts
            self._snapshot.shortcuts = mask
            if pressed and addr[0] == self._shortcut_phone:
                self._shortcuts.trigger(pressed)

    def get_snapshot(self) -> TelemetrySnapshot:
        """Return a copy of the latest telemetry state for UI rendering."""
        with self._lock:
            return TelemetrySnapshot(**self._snapshot.__dict__)

    def get_sim_telemetry(self) -> dict[str, int | bool] | None:
        """Return optional live simulator gear/RPM telemetry if a sim is active."""
        try:
            sample = self._sim.sample()
        except Exception:
            return None
        if not sample:
            return None
        gear, rpm, shift_rpm = sample
        if not (-1 <= gear <= 15 and rpm >= 0):
            return None
        threshold = round(shift_rpm) if shift_rpm and shift_rpm > 0 else 0
        return {
            "gear": int(gear),
            "rpm": int(round(rpm)),
            "shift_rpm": int(threshold),
            "shift_light": bool(threshold and rpm >= threshold),
        }

    def process_datagram(self, data: bytes, addr: tuple[str, int]) -> bytes | None:
        """Process one incoming UDP datagram. Returns echo payload for pings/discovery, else None."""
        if data in (b"RT?", b"RT+"):
            return self._sim.reply(extended=data == b"RT+")
        if is_discover_packet(data):
            return pack_discover_reply(self.port)

        if is_ping_packet(data):
            with self._lock:
                self._snapshot.client_addr = f"{addr[0]}:{addr[1]}"
            return pack_ping_reply(data)

        layout = unpack_layout_packet(data)
        if layout is not None:
            with self._lock:
                self._snapshot.client_addr = f"{addr[0]}:{addr[1]}"
                self._snapshot.phone_layout = layout
            return None

        shortcuts = unpack_shortcuts(data)
        if shortcuts is not None:
            self._read_shortcuts(*shortcuts, addr)
            return None

        frame = unpack_input_frame(data)
        if frame is None:
            return None

        now = self._clock()
        with self._lock:
            if not self._seq_tracker.accept(frame.seq):
                return None

            if addr != self._frame_addr or frame.mode != self._snapshot.mode:
                self._frame_addr = addr
                self._shortcut_seq = None
                self._snapshot.shortcuts = 0
            self._last_packet_ts = now
            self._snapshot.watchdog_tripped = False
            self._snapshot.client_addr = f"{addr[0]}:{addr[1]}"
            self._snapshot.mode = frame.mode
            self._snapshot.axis0 = frame.axis0
            self._snapshot.axis1 = frame.axis1
            self._snapshot.axis2 = frame.axis2
            self._snapshot.axis3 = frame.axis3
            self._snapshot.p0 = frame.p0
            self._snapshot.p1 = frame.p1
            self._snapshot.p2 = frame.p2
            self._snapshot.p3 = frame.p3
            self._snapshot.buttons = frame.buttons

            self._packets_in_window += 1
            elapsed = now - self._window_start_ts
            if elapsed >= 1.0:
                self._snapshot.packet_hz = int(round(self._packets_in_window / elapsed))
                self._packets_in_window = 0
                self._window_start_ts = now

            for key in self._active_keys():
                backend = self._backends.get(key)
                if backend and backend.available:
                    backend.apply_frame(frame, self._config)
        return None

    def check_watchdog(self) -> bool:
        """Reset virtual controller outputs if no packet arrived within watchdog_timeout_sec."""
        now = self._clock()
        with self._lock:
            if self._last_packet_ts is None or not self._input_expired(now):
                return False
            if self._snapshot.watchdog_tripped:
                return False

            for key in self._active_keys():
                backend = self._backends.get(key)
                if backend and backend.available:
                    backend.reset_all()

            self._snapshot.watchdog_tripped = True
            self._seq_tracker.reset()
            self._snapshot.packet_hz = 0
            self._snapshot.axis0 = 0
            self._snapshot.axis1 = 0
            self._snapshot.axis2 = 0
            self._snapshot.axis3 = 0
            self._snapshot.p0 = 0
            self._snapshot.p1 = 0
            self._snapshot.p2 = 0
            self._snapshot.p3 = 0
            self._snapshot.buttons = 0
            self._snapshot.shortcuts = 0
            self._shortcut_seq = None
            self._frame_addr = None
            return True

    def start(self) -> None:
        """Bind UDP socket and launch receiver + watchdog background threads."""
        if self._sock is not None:
            return
        self._stop_event.clear()
        sock = socket.socket(socket.AF_INET, socket.SOCK_DGRAM)
        sock.bind(("0.0.0.0", self.port))
        sock.settimeout(0.1)
        self._sock = sock
        with self._lock:
            self._snapshot.listening = True

        self._rx_thread = threading.Thread(target=self._rx_loop, name="RacepadUDP", daemon=True)
        self._wd_thread = threading.Thread(target=self._wd_loop, name="RacepadWatchdog", daemon=True)
        self._rx_thread.start()
        self._wd_thread.start()

    def _rx_loop(self) -> None:
        assert self._sock is not None
        while not self._stop_event.is_set():
            try:
                data, addr = self._sock.recvfrom(65535)
            except TimeoutError:
                continue
            except OSError:
                # Ignore Windows Winsock WSAEMSGSIZE / WSAECONNRESET on UDP sockets
                # while server is running; exit only once stop() closes the socket.
                if self._stop_event.is_set():
                    break
                continue
            try:
                reply = self.process_datagram(data, addr)
                if reply is not None:
                    self._sock.sendto(reply, addr)
            except OSError:
                if self._stop_event.is_set():
                    break
            except Exception:
                pass

    def _wd_loop(self) -> None:
        while not self._stop_event.is_set():
            self.check_watchdog()
            self._stop_event.wait(0.05)

    def stop(self) -> None:
        """Stop threads, close socket, and zero all virtual controller outputs."""
        self._stop_event.set()
        if self._sock is not None:
            try:
                self._sock.close()
            except OSError:
                pass
            self._sock = None
        for backend in self._backends.values():
            backend.close()
        with self._lock:
            self._snapshot.listening = False
