"""Unit tests for Racepad PC protocol, curves, watchdog, and controller drivers."""

from pathlib import Path
import sys

sys.path.insert(0, str(Path(__file__).resolve().parents[1]))

from curves import apply_curve, apply_deadzone_norm, int16_to_norm, smooth_ema
from acc_shortcuts import AccShortcuts, parse_chord
from drivers import ProcessingConfig, VJoyBackend, ViGEmXInputBackend
from protocol import (
    BTN_A,
    BTN_DPAD_UP,
    BTN_GEAR_UP,
    DISCOVER_MAGIC,
    DISCOVER_REP_STRUCT,
    DISCOVER_REQ_STRUCT,
    InputFrame,
    LAYOUT_MAGIC,
    MODE_GAMEPAD,
    MODE_RACEPAD,
    PING_MAGIC,
    PING_STRUCT,
    PROTOCOL_VERSION,
    SHORTCUT_MAGIC,
    SHORTCUT_STRUCT,
    SequenceTracker,
    is_discover_packet,
    is_ping_packet,
    pack_discover_reply,
    pack_input_frame,
    unpack_input_frame,
    unpack_layout_packet,
    unpack_shortcuts,
)
from server import RacepadServer


class FakeVJoyDevice:
    def __init__(self, device_id: int) -> None:
        self.device_id = device_id
        self.axes: dict[int, int] = {}
        self.buttons: dict[int, int] = {}

    def set_axis(self, axis_id: int, value: int) -> None:
        self.axes[axis_id] = value

    def set_button(self, btn_id: int, state: int) -> None:
        self.buttons[btn_id] = state


class FakeViGEmPad:
    def __init__(self) -> None:
        self.lx = 0.0
        self.ly = 0.0
        self.rx = 0.0
        self.ry = 0.0
        self.lt = 0.0
        self.rt = 0.0
        self.pressed: set[int] = set()
        self.updates = 0
        self.resets = 0

    def left_joystick_float(self, x_value_float: float, y_value_float: float) -> None:
        self.lx = x_value_float
        self.ly = y_value_float

    def right_joystick_float(self, x_value_float: float, y_value_float: float) -> None:
        self.rx = x_value_float
        self.ry = y_value_float

    def left_trigger_float(self, value_float: float) -> None:
        self.lt = value_float

    def right_trigger_float(self, value_float: float) -> None:
        self.rt = value_float

    def press_button(self, button: int) -> None:
        self.pressed.add(button)

    def release_button(self, button: int) -> None:
        self.pressed.discard(button)

    def reset(self) -> None:
        self.lx = self.ly = self.rx = self.ry = self.lt = self.rt = 0.0
        self.pressed.clear()
        self.resets += 1

    def update(self) -> None:
        self.updates += 1


def test_packet_roundtrip_and_validation() -> None:
    frame = InputFrame(
        version=PROTOCOL_VERSION,
        mode=MODE_RACEPAD,
        seq=42,
        axis0=-16384,
        axis1=0,
        axis2=12000,
        axis3=-32767,
        p0=10,
        p1=55,
        p2=25,
        p3=99,
        buttons=(1 << BTN_GEAR_UP) | (1 << BTN_A),
    )
    raw = pack_input_frame(frame)
    assert len(raw) == 24
    parsed = unpack_input_frame(raw)
    assert parsed == frame

    assert unpack_input_frame(b"bad") is None
    assert unpack_input_frame(b"\x00" * 24) is None

    ping = PING_STRUCT.pack(PING_MAGIC, 123456, 0)
    assert is_ping_packet(ping) is True
    assert is_ping_packet(raw) is False

    disc_req = DISCOVER_REQ_STRUCT.pack(DISCOVER_MAGIC, PROTOCOL_VERSION)
    assert is_discover_packet(disc_req) is True
    disc_rep = pack_discover_reply(5555)
    assert DISCOVER_REP_STRUCT.unpack(disc_rep[:6]) == (DISCOVER_MAGIC, PROTOCOL_VERSION, 5555)

    import json
    import struct
    layout_pkt = struct.pack("<HBB", LAYOUT_MAGIC, PROTOCOL_VERSION, MODE_RACEPAD) + json.dumps(
        {"builtIn": {"pedal_speed": {"x": 0.88, "y": 0.45, "s": 1.2, "v": True}}, "custom": []}
    ).encode("utf-8")
    parsed_layout = unpack_layout_packet(layout_pkt)
    assert parsed_layout is not None
    assert parsed_layout["mode"] == MODE_RACEPAD
    assert parsed_layout["builtIn"]["pedal_speed"]["s"] == 1.2


def test_extended_vjoy_buttons_keep_the_original_wire_layout() -> None:
    device = FakeVJoyDevice(1)
    driver = VJoyBackend(device_factory=lambda _: device)
    frame = InputFrame(1, MODE_RACEPAD, 42, 0, 0, 0, 0, 0, 0, 0, 0, 0x80080040)
    raw = pack_input_frame(frame)
    assert len(raw) == 24
    assert unpack_input_frame(raw) == frame
    driver.apply_frame(frame, ProcessingConfig())
    assert {number for number, value in device.buttons.items() if value} == {7, 20, 32}
    driver.reset_all()
    assert not any(device.buttons.values())


def test_acc_shortcut_wire_format_matches_android() -> None:
    raw = bytes.fromhex("54 52 01 00 78 56 34 12 01 00 00 80 01 00 00 80")
    assert unpack_shortcuts(raw) == (0x12345678, 0x8000000180000001)
    assert unpack_shortcuts(raw[:-1]) is None
    assert unpack_shortcuts(raw[:3] + b"\x01" + raw[4:]) is None


def test_acc_shortcuts_only_fire_on_pressed_edges_from_enabled_phone(tmp_path) -> None:
    sent = []
    mapping = AccShortcuts(tmp_path / "keys.json", send=sent.append)
    mapping.available = True
    mapping.set_chord(0, "shift+t")
    assert AccShortcuts(tmp_path / "keys.json").actions()[0]["key"] == "Shift+T"
    server = RacepadServer({}, shortcuts=mapping)
    phone = ("192.0.2.1", 5001)
    other_phone = ("192.0.2.2", 5001)
    frame = InputFrame(1, MODE_RACEPAD, 42, 0, 0, 0, 0, 0, 0, 0, 0, 0)
    server.process_datagram(pack_input_frame(frame), phone)

    def state(seq: int, mask: int, peer: tuple[str, int] = phone) -> None:
        payload = SHORTCUT_STRUCT.pack(SHORTCUT_MAGIC, PROTOCOL_VERSION, 0, seq, mask, 0)
        server.process_datagram(payload, peer)

    state(1, 1)
    assert not sent
    server.set_shortcuts_enabled(True)
    state(2, 0)
    state(3, 1, other_phone)
    state(4, 1)
    state(4, 1)
    state(3, 0)
    state(5, 1)
    state(6, 0)
    state(7, 1)
    assert sent == [parse_chord("Shift+T")[1]] * 2
    assert server.get_snapshot().buttons == 0


def test_sequence_tracker_drops_stale_and_allows_restart() -> None:
    tracker = SequenceTracker(restart_gap=100)
    assert tracker.accept(10) is True
    assert tracker.accept(10) is False
    assert tracker.accept(9) is False
    assert tracker.accept(250) is True
    # Restart from seq=1 after client reconnect
    assert tracker.accept(1) is True


def test_curve_and_deadzone_math() -> None:
    assert apply_deadzone_norm(0.05, 10.0) == 0.0
    assert apply_deadzone_norm(-0.05, 10.0) == 0.0
    assert abs(apply_deadzone_norm(1.0, 10.0) - 1.0) < 1e-6
    assert abs(apply_curve(0.5, 2.0) - 0.25) < 1e-6
    assert abs(apply_curve(-0.5, 2.0) + 0.25) < 1e-6
    assert abs(int16_to_norm(32767) - 1.0) < 1e-6
    assert smooth_ema(0.0, 1.0, 0.0) == 1.0


def test_vjoy_and_xinput_backends() -> None:
    fake_vjoy = FakeVJoyDevice(1)
    vjoy = VJoyBackend(device_id=1, device_factory=lambda dev_id: fake_vjoy)
    frame = InputFrame(
        version=1,
        mode=MODE_RACEPAD,
        seq=1,
        axis0=32767,
        axis1=0,
        axis2=0,
        axis3=0,
        p0=100,  # H-BRAKE
        p1=60,   # CLUTCH
        p2=40,   # BRAKE
        p3=80,   # SPEED
        buttons=(1 << BTN_DPAD_UP) | (1 << BTN_GEAR_UP),
    )
    cfg = ProcessingConfig(xinput_preset="arcade")
    vjoy.apply_frame(frame, cfg)
    assert fake_vjoy.axes[0x30] == 32768  # X max
    assert fake_vjoy.axes[0x31] == round(0.8 * 32768)  # SPEED
    assert fake_vjoy.buttons[BTN_GEAR_UP + 1] == 1

    fake_pad = FakeViGEmPad()
    xinput = ViGEmXInputBackend(gamepad_factory=lambda: fake_pad)
    xinput.apply_frame(frame, cfg)
    assert abs(fake_pad.lx - 1.0) < 1e-5
    assert abs(fake_pad.rt - 0.8) < 1e-5
    assert abs(fake_pad.lt - 0.4) < 1e-5
    # Arcade preset: clutch > 50 -> LB (0x0100), h-brake > 50 -> RB (0x0200), gear_up -> B (0x2000)
    assert {0x0001, 0x0100, 0x0200, 0x2000}.issubset(fake_pad.pressed)

    # Gamepad mode 1:1 thumbstick mapping
    gp_frame = InputFrame(1, MODE_GAMEPAD, 2, -32767, 16384, 32767, -16384, 50, 0, 100, 0, 1 << BTN_A)
    xinput.apply_frame(gp_frame, cfg)
    assert abs(fake_pad.lx + 1.0) < 1e-4
    assert abs(fake_pad.rx - 1.0) < 1e-4
    assert abs(fake_pad.lt - 0.5) < 1e-4
    assert abs(fake_pad.rt - 1.0) < 1e-4


def test_watchdog_resets_outputs_after_500ms() -> None:
    now = [10.0]
    fake_pad = FakeViGEmPad()
    xinput = ViGEmXInputBackend(gamepad_factory=lambda: fake_pad)
    srv = RacepadServer({"xinput": xinput}, watchdog_timeout_sec=0.5, clock=lambda: now[0])

    pkt = pack_input_frame(InputFrame(1, MODE_RACEPAD, 1, 16000, 0, 0, 0, 0, 0, 0, 90, 0))
    srv.process_datagram(pkt, ("192.168.1.50", 5555))
    assert fake_pad.rt > 0.8
    assert srv.check_watchdog() is False

    now[0] = 10.6  # +600 ms silence
    assert srv.check_watchdog() is True
    assert fake_pad.rt == 0.0
    assert srv.get_snapshot().watchdog_tripped is True


def test_web_ui_endpoints() -> None:
    import json
    import urllib.request
    from web_ui import RacepadWebServer

    fake_pad = FakeViGEmPad()
    xinput = ViGEmXInputBackend(gamepad_factory=lambda: fake_pad)
    srv = RacepadServer({"xinput": xinput}, port=5555)
    web = RacepadWebServer(srv, {"xinput": xinput}, web_port=0)
    bound_port = web.start()
    try:
        with urllib.request.urlopen(f"http://127.0.0.1:{bound_port}/") as resp:
            html = resp.read().decode("utf-8")
            assert resp.status == 200
            assert "phoneStage" in html
            assert "gsap@3.14.2" in html
            assert "gsap.quickTo" in html
            assert "openModal" in html
            assert "/fonts/archivo-latin.woff2" in html
            assert "fonts.googleapis.com" not in html
            assert "threeCanvas" not in html
            assert "three@0.186.0" not in html
            assert "themeBtn" not in html
            assert 'id="gamma"' not in html
            assert 'id="deadzone"' not in html
            assert 'id="smoothing"' not in html
            assert "transition: all" not in html

        with urllib.request.urlopen(f"http://127.0.0.1:{bound_port}/fonts/archivo-latin.woff2") as resp:
            assert resp.status == 200
            assert resp.headers.get("Content-Type") == "font/woff2"
            assert len(resp.read()) > 1000

        with urllib.request.urlopen(f"http://127.0.0.1:{bound_port}/api/state") as resp:
            state = json.loads(resp.read().decode("utf-8"))
            assert state["udp_port"] == 5555
            assert "xinput" in state["drivers"]
            assert "sim" in state

        srv._sim.sample = lambda: (4, 7250.2, 7500)  # type: ignore[method-assign]
        with urllib.request.urlopen(f"http://127.0.0.1:{bound_port}/api/state") as resp:
            state = json.loads(resp.read().decode("utf-8"))
            assert state["sim"] == {
                "gear": 4,
                "rpm": 7250,
                "shift_rpm": 7500,
                "shift_light": False,
            }

        with urllib.request.urlopen(f"http://127.0.0.1:{bound_port}/api/qr?ip=192.168.1.10") as resp:
            qr_data = json.loads(resp.read().decode("utf-8"))
            assert qr_data["uri"] == "racepad://192.168.1.10:5555"
            assert qr_data["data_uri"].startswith("data:image/png;base64,")

        req = urllib.request.Request(
            f"http://127.0.0.1:{bound_port}/api/config",
            data=json.dumps({"gamma": 1.5, "deadzone_pct": 5.0}).encode("utf-8"),
            headers={"Content-Type": "application/json"},
            method="POST",
        )
        with urllib.request.urlopen(req) as resp:
            assert json.loads(resp.read().decode("utf-8"))["ok"] is True
        assert srv.get_config().gamma == 1.5
    finally:
        web.stop()


def test_udp_server_handles_large_layout_packet_without_killing_rx_loop() -> None:
    import json
    import socket
    import struct

    fake_pad = FakeViGEmPad()
    xinput = ViGEmXInputBackend(gamepad_factory=lambda: fake_pad)
    srv = RacepadServer({"xinput": xinput}, port=0)
    srv.start()
    assert srv._sock is not None
    bound_port = srv._sock.getsockname()[1]
    sock = socket.socket(socket.AF_INET, socket.SOCK_DGRAM)
    sock.settimeout(1.5)
    try:
        # Payload > 1024 bytes (previously raised WSAEMSGSIZE and broke _rx_loop on Windows)
        large_layout = {
            "builtIn": {"steering_arc": {"x": 0.5, "y": 0.5, "s": 1.0, "v": True}},
            "custom": [
                {
                    "id": f"custom_{i}",
                    "label": f"BTN_{i}",
                    "kind": "button",
                    "target": i,
                    "color": 0xFF38BDF8,
                    "p": {"x": 0.1 + i * 0.02, "y": 0.3, "s": 1.0, "v": True},
                }
                for i in range(25)
            ],
        }
        pkt = struct.pack("<HBB", LAYOUT_MAGIC, PROTOCOL_VERSION, MODE_RACEPAD) + json.dumps(
            large_layout
        ).encode("utf-8")
        assert len(pkt) > 2000
        sock.sendto(pkt, ("127.0.0.1", bound_port))

        sock.sendto(PING_STRUCT.pack(PING_MAGIC, 987654, 0), ("127.0.0.1", bound_port))
        reply, _ = sock.recvfrom(1024)
        magic, millis, _ = PING_STRUCT.unpack(reply[:PING_STRUCT.size])
        assert magic == PING_MAGIC
        assert millis == 987654
        snap = srv.get_snapshot()
        assert snap.phone_layout is not None
        assert len(snap.phone_layout["custom"]) == 25
    finally:
        sock.close()
        srv.stop()
