"""Binary UDP wire protocol codec and sequence tracking for Racepad."""

from dataclasses import dataclass
import json
import socket
import struct

PACKET_MAGIC = 0x5250  # "RP" little-endian
PING_MAGIC = 0x5251    # "RQ" little-endian
DISCOVER_MAGIC = 0x5252  # "RR" little-endian LAN discovery
LAYOUT_MAGIC = 0x5253  # "RS" little-endian live layout sync
SHORTCUT_MAGIC = 0x5254  # Optional ACC keyboard shortcut state
PROTOCOL_VERSION = 1

MODE_RACEPAD = 0
MODE_GAMEPAD = 1

# <HBB I hhhh BBBB I -> 24 bytes little-endian
PACKET_STRUCT = struct.Struct("<HBB I hhhh BBBB I")
PING_STRUCT = struct.Struct("<HIH")
DISCOVER_REQ_STRUCT = struct.Struct("<HH")
DISCOVER_REP_STRUCT = struct.Struct("<HHH")
SHORTCUT_STRUCT = struct.Struct("<HBBIII")

# Bitmask indices matching Android InputState
BTN_GEAR_DOWN = 0
BTN_GEAR_UP = 1
BTN_DPAD_UP = 2
BTN_DPAD_DOWN = 3
BTN_DPAD_LEFT = 4
BTN_DPAD_RIGHT = 5
BTN_A = 6
BTN_B = 7
BTN_X = 8
BTN_Y = 9
BTN_LIGHTS = 10
BTN_HORN = 11
BTN_CAM = 12
BTN_LB = 13
BTN_RB = 14
BTN_START = 15
BTN_BACK = 16
BTN_L3 = 17
BTN_R3 = 18
BUTTON_COUNT = 32


@dataclass(frozen=True)
class InputFrame:
    """Decoded 24-byte Racepad/Gamepad input packet."""

    version: int
    mode: int
    seq: int
    axis0: int  # Steering in Racepad, Left Stick X in Gamepad (-32767..32767)
    axis1: int  # Reserved in Racepad, Left Stick Y in Gamepad (-32767..32767)
    axis2: int  # Reserved in Racepad, Right Stick X in Gamepad (-32767..32767)
    axis3: int  # Reserved in Racepad, Right Stick Y in Gamepad (-32767..32767)
    p0: int     # H-BRAKE (0..100) in Racepad, LT (0..100) in Gamepad
    p1: int     # CLUTCH (0..100) in Racepad
    p2: int     # BRAKE (0..100) in Racepad, RT (0..100) in Gamepad
    p3: int     # SPEED (0..100) in Racepad
    buttons: int

    def is_pressed(self, bit: int) -> bool:
        """Return True when the given button bit index is active."""
        return bool((self.buttons >> bit) & 1)


def _clamp(val: int, lo: int, hi: int) -> int:
    return lo if val < lo else (hi if val > hi else val)


def pack_input_frame(frame: InputFrame) -> bytes:
    """Serialize an InputFrame into a 24-byte RP01 UDP payload."""
    return PACKET_STRUCT.pack(
        PACKET_MAGIC,
        frame.version & 0xFF,
        frame.mode & 0xFF,
        frame.seq & 0xFFFFFFFF,
        _clamp(frame.axis0, -32767, 32767),
        _clamp(frame.axis1, -32767, 32767),
        _clamp(frame.axis2, -32767, 32767),
        _clamp(frame.axis3, -32767, 32767),
        _clamp(frame.p0, 0, 100),
        _clamp(frame.p1, 0, 100),
        _clamp(frame.p2, 0, 100),
        _clamp(frame.p3, 0, 100),
        frame.buttons & 0xFFFFFFFF,
    )


def unpack_input_frame(data: bytes) -> InputFrame | None:
    """Parse a 24-byte RP01 packet. Returns None for invalid magic, version, or size."""
    if len(data) != PACKET_STRUCT.size:
        return None
    magic, version, mode, seq, a0, a1, a2, a3, p0, p1, p2, p3, buttons = PACKET_STRUCT.unpack(data)
    if magic != PACKET_MAGIC or version != PROTOCOL_VERSION or mode not in (MODE_RACEPAD, MODE_GAMEPAD):
        return None
    return InputFrame(
        version=version,
        mode=mode,
        seq=seq,
        axis0=_clamp(a0, -32767, 32767),
        axis1=_clamp(a1, -32767, 32767),
        axis2=_clamp(a2, -32767, 32767),
        axis3=_clamp(a3, -32767, 32767),
        p0=_clamp(p0, 0, 100),
        p1=_clamp(p1, 0, 100),
        p2=_clamp(p2, 0, 100),
        p3=_clamp(p3, 0, 100),
        buttons=buttons,
    )


def is_ping_packet(data: bytes) -> bool:
    """Return True if payload is an 8-byte Racepad ping echo request."""
    if len(data) != PING_STRUCT.size:
        return False
    magic, _, _ = PING_STRUCT.unpack(data)
    return magic == PING_MAGIC


def is_discover_packet(data: bytes) -> bool:
    """Return True if payload is a 4-byte LAN discovery broadcast."""
    if len(data) != DISCOVER_REQ_STRUCT.size:
        return False
    magic, version = DISCOVER_REQ_STRUCT.unpack(data)
    return magic == DISCOVER_MAGIC and version == PROTOCOL_VERSION


def pack_ping_reply(ping_data: bytes) -> bytes:
    """Echo 8-byte ping plus UTF-8 PC hostname for phone Status Pill display."""
    host = socket.gethostname().encode("utf-8", errors="ignore")[:32]
    return ping_data + host


def pack_discover_reply(port: int) -> bytes:
    """Build discovery response containing UDP port and UTF-8 PC hostname."""
    host = socket.gethostname().encode("utf-8", errors="ignore")[:32]
    return DISCOVER_REP_STRUCT.pack(DISCOVER_MAGIC, PROTOCOL_VERSION, port & 0xFFFF) + host


def unpack_layout_packet(data: bytes) -> dict | None:
    """Parse a 0x5253 layout sync UDP packet (<HBB + UTF-8 JSON)."""
    if len(data) < 5:
        return None
    magic, version, mode = struct.unpack_from("<HBB", data, 0)
    if magic != LAYOUT_MAGIC or version != PROTOCOL_VERSION or mode not in (MODE_RACEPAD, MODE_GAMEPAD):
        return None
    try:
        payload = json.loads(data[4:].decode("utf-8"))
    except Exception:
        return None
    if not isinstance(payload, dict):
        return None
    payload["mode"] = mode
    return payload


def unpack_shortcuts(data: bytes) -> tuple[int, int] | None:
    """Read an optional shortcut sequence and 64-bit state beside driving frames."""
    if len(data) != SHORTCUT_STRUCT.size:
        return None
    magic, version, reserved, seq, low, high = SHORTCUT_STRUCT.unpack(data)
    if magic != SHORTCUT_MAGIC or version != PROTOCOL_VERSION or reserved:
        return None
    return seq, low | (high << 32)


class SequenceTracker:
    """Rejects stale out-of-order UDP packets while allowing stream restarts."""

    def __init__(self, restart_gap: int = 120) -> None:
        self._last_seq: int | None = None
        self._restart_gap = restart_gap

    def accept(self, seq: int) -> bool:
        """Return True if seq is newer than last accepted packet or indicates a client restart."""
        if self._last_seq is None:
            self._last_seq = seq
            return True
        if seq == self._last_seq:
            return False
        # Handle normal forward progression and uint32 wrap-around
        diff = (seq - self._last_seq) & 0xFFFFFFFF
        if 0 < diff < 0x80000000:
            self._last_seq = seq
            return True
        # Client restarted stream (seq jumped backwards beyond small UDP jitter window)
        back_jump = (self._last_seq - seq) & 0xFFFFFFFF
        if 16 < back_jump < 0x80000000:
            self._last_seq = seq
            return True
        return False

    def reset(self) -> None:
        """Clear tracked sequence state."""
        self._last_seq = None
