"""Virtual Windows controller backends (vJoy DirectInput & ViGEmBus Xbox 360)."""

from dataclasses import dataclass
import ctypes
import os
from typing import Any, Callable, Protocol

from curves import apply_curve, apply_deadzone_norm, int16_to_norm, smooth_ema
from protocol import (
    BTN_A,
    BTN_B,
    BTN_BACK,
    BTN_CAM,
    BTN_DPAD_DOWN,
    BTN_DPAD_LEFT,
    BTN_DPAD_RIGHT,
    BTN_DPAD_UP,
    BTN_GEAR_DOWN,
    BTN_GEAR_UP,
    BTN_HORN,
    BTN_L3,
    BTN_LB,
    BTN_LIGHTS,
    BTN_R3,
    BTN_RB,
    BTN_START,
    BTN_X,
    BTN_Y,
    BUTTON_COUNT,
    InputFrame,
    MODE_GAMEPAD,
)

VJOY_DLL_DIR = r"C:\Program Files\vJoy\x64"
VJOY_MAX = 0x8000  # 32768


@dataclass
class ProcessingConfig:
    """PC-side output processing & mapping options."""

    xinput_preset: str = "arcade"  # "arcade" | "analog_stick"
    gamma: float = 1.0
    deadzone_pct: float = 0.0
    smoothing_pct: float = 0.0


class ControllerBackend(Protocol):
    """Common interface for virtual controller output drivers."""

    name: str
    available: bool
    status_detail: str

    def set_active(self, active: bool) -> None:
        if not active:
            self.reset_all()

    def apply_frame(self, frame: InputFrame, config: ProcessingConfig) -> None: ...
    def reset_all(self) -> None: ...
    def close(self) -> None: ...


class _AxisState:
    """Maintains smoothed primary axis value across frames."""

    def __init__(self) -> None:
        self.axis0: float = 0.0

    def process_axis0(self, raw_int16: int, cfg: ProcessingConfig) -> float:
        norm = int16_to_norm(raw_int16)
        dz = apply_deadzone_norm(norm, cfg.deadzone_pct)
        curved = apply_curve(dz, cfg.gamma)
        self.axis0 = smooth_ema(self.axis0, curved, cfg.smoothing_pct)
        return self.axis0

    def reset(self) -> None:
        self.axis0 = 0.0


def _vjoy_norm_to_raw(norm: float, axis_max: int = VJOY_MAX) -> int:
    """Convert [-1.0, 1.0] into vJoy [0, axis_max]."""
    clamped = max(-1.0, min(1.0, norm))
    return int(round((clamped + 1.0) * 0.5 * axis_max))


def _vjoy_pct_to_raw(pct: int, axis_max: int = VJOY_MAX) -> int:
    """Convert [0, 100] pedal percentage into vJoy [0, axis_max]."""
    clamped = max(0, min(100, pct))
    return int(round((clamped / 100.0) * axis_max))


class _NativeVJoyDevice:
    """Direct ctypes binding to system vJoyInterface.dll matching the installed driver."""

    def __init__(self, device_id: int, dll_path: str) -> None:
        self.device_id = device_id
        self._dll = ctypes.CDLL(dll_path)
        self._dll.vJoyEnabled.restype = ctypes.c_bool
        self._dll.AcquireVJD.argtypes = [ctypes.c_uint]
        self._dll.AcquireVJD.restype = ctypes.c_bool
        self._dll.RelinquishVJD.argtypes = [ctypes.c_uint]
        self._dll.ResetVJD.argtypes = [ctypes.c_uint]
        self._dll.SetAxis.argtypes = [ctypes.c_long, ctypes.c_uint, ctypes.c_uint]
        self._dll.SetAxis.restype = ctypes.c_bool
        self._dll.SetBtn.argtypes = [ctypes.c_bool, ctypes.c_uint, ctypes.c_ubyte]
        self._dll.SetBtn.restype = ctypes.c_bool
        self._dll.GetVJDButtonNumber.argtypes = [ctypes.c_uint]
        self._dll.GetVJDButtonNumber.restype = ctypes.c_int
        self._dll.GetVJDAxisMax.argtypes = [ctypes.c_uint, ctypes.c_uint, ctypes.POINTER(ctypes.c_long)]
        self._dll.GetVJDAxisMax.restype = ctypes.c_bool
        self._dll.DriverMatch.argtypes = [ctypes.POINTER(ctypes.c_ushort), ctypes.POINTER(ctypes.c_ushort)]
        self._dll.DriverMatch.restype = ctypes.c_bool

        if not self._dll.vJoyEnabled():
            raise RuntimeError("vJoy driver is not enabled")
        dll_ver = ctypes.c_ushort()
        drv_ver = ctypes.c_ushort()
        if not self._dll.DriverMatch(ctypes.byref(dll_ver), ctypes.byref(drv_ver)):
            raise RuntimeError(f"vJoy DLL/driver mismatch: dll=0x{dll_ver.value:04x} drv=0x{drv_ver.value:04x}")
        if not self._dll.AcquireVJD(device_id):
            raise RuntimeError(f"Failed to acquire vJoy device #{device_id}")

        mx = ctypes.c_long(VJOY_MAX)
        if self._dll.GetVJDAxisMax(device_id, 0x30, ctypes.byref(mx)) and mx.value > 0:
            self.axis_max = int(mx.value)
        else:
            self.axis_max = VJOY_MAX

        btns = int(self._dll.GetVJDButtonNumber(device_id))
        self.button_count = btns if btns > 0 else 16

    def set_axis(self, axis_id: int, value: int) -> None:
        self._dll.SetAxis(int(value), self.device_id, int(axis_id))

    def set_button(self, btn_id: int, state: int) -> None:
        if 1 <= btn_id <= self.button_count:
            self._dll.SetBtn(bool(state), self.device_id, btn_id)

    def reset(self) -> None:
        self._dll.ResetVJD(self.device_id)

    def close(self) -> None:
        try:
            self._dll.RelinquishVJD(self.device_id)
        except Exception:
            pass


class VJoyBackend:
    """DirectInput multi-axis wheel & gamepad backend via system vJoyInterface.dll (or pyvjoy fallback)."""

    name = "vJoy"

    def __init__(self, device_id: int = 1, device_factory: Callable[[int], Any] | None = None) -> None:
        self.available = False
        self.status_detail = "Not initialized"
        self._dev: Any = None
        self._pyvjoy: Any = None
        self._axis_state = _AxisState()
        self._axis_max = VJOY_MAX
        self.button_count = 0

        try:
            if device_factory is not None:
                self._dev = device_factory(device_id)
                self.button_count = min(BUTTON_COUNT, getattr(self._dev, "button_count", BUTTON_COUNT))
                self.available = True
                self.status_detail = f"Device #{device_id} ready (mock)"
                return

            system_dll = os.path.join(VJOY_DLL_DIR, "vJoyInterface.dll")
            if os.path.isfile(system_dll):
                native = _NativeVJoyDevice(device_id, system_dll)
                self._dev = native
                self._axis_max = native.axis_max
                self.button_count = min(BUTTON_COUNT, native.button_count)
                self.available = True
                self.status_detail = f"Device #{device_id} ready"
                self.reset_all()
                return

            if os.path.isdir(VJOY_DLL_DIR) and hasattr(os, "add_dll_directory"):
                os.add_dll_directory(VJOY_DLL_DIR)
            import pyvjoy  # type: ignore

            self._pyvjoy = pyvjoy
            self._dev = pyvjoy.VJoyDevice(device_id)
            get_count = self._dev._vj.GetVJDButtonNumber
            get_count.argtypes = [ctypes.c_uint]
            get_count.restype = ctypes.c_int
            self.button_count = min(BUTTON_COUNT, max(0, get_count(device_id)))
            self.available = True
            self.status_detail = f"Device #{device_id} ready"
            self.reset_all()
        except Exception as exc:
            self.available = False
            self.status_detail = f"Unavailable: {exc}"

    def _usage(self, attr: str, fallback: int) -> int:
        if self._pyvjoy is not None and hasattr(self._pyvjoy, attr):
            return int(getattr(self._pyvjoy, attr))
        return fallback

    def set_active(self, active: bool) -> None:
        if not active:
            self.reset_all()

    def apply_frame(self, frame: InputFrame, config: ProcessingConfig) -> None:
        if not self.available or self._dev is None:
            return

        mx = self._axis_max
        ax0 = self._axis_state.process_axis0(frame.axis0, config)
        self._dev.set_axis(self._usage("HID_USAGE_X", 0x30), _vjoy_norm_to_raw(ax0, mx))

        if frame.mode == MODE_GAMEPAD:
            self._dev.set_axis(self._usage("HID_USAGE_Y", 0x31), _vjoy_norm_to_raw(int16_to_norm(frame.axis1), mx))
            self._dev.set_axis(self._usage("HID_USAGE_Z", 0x32), _vjoy_norm_to_raw(int16_to_norm(frame.axis2), mx))
            self._dev.set_axis(self._usage("HID_USAGE_RX", 0x33), _vjoy_norm_to_raw(int16_to_norm(frame.axis3), mx))
            self._dev.set_axis(self._usage("HID_USAGE_RY", 0x34), _vjoy_pct_to_raw(frame.p0, mx))
            self._dev.set_axis(self._usage("HID_USAGE_SL0", 0x36), _vjoy_pct_to_raw(frame.p2, mx))
        else:
            # Racepad: 4 independent analog pedals + steering
            self._dev.set_axis(self._usage("HID_USAGE_Y", 0x31), _vjoy_pct_to_raw(frame.p3, mx))   # SPEED
            self._dev.set_axis(self._usage("HID_USAGE_Z", 0x32), _vjoy_pct_to_raw(frame.p2, mx))   # BRAKE
            self._dev.set_axis(self._usage("HID_USAGE_RX", 0x33), _vjoy_pct_to_raw(frame.p1, mx))  # CLUTCH
            self._dev.set_axis(self._usage("HID_USAGE_RY", 0x34), _vjoy_pct_to_raw(frame.p0, mx))  # H-BRAKE
            self._dev.set_axis(self._usage("HID_USAGE_SL0", 0x36), 0)

        for bit in range(self.button_count):
            self._dev.set_button(bit + 1, 1 if frame.is_pressed(bit) else 0)

    def reset_all(self) -> None:
        self._axis_state.reset()
        if not self.available or self._dev is None:
            return
        self._dev.set_axis(self._usage("HID_USAGE_X", 0x30), _vjoy_norm_to_raw(0.0, self._axis_max))
        for attr, code in (("HID_USAGE_Y", 0x31), ("HID_USAGE_Z", 0x32), ("HID_USAGE_RX", 0x33), ("HID_USAGE_RY", 0x34), ("HID_USAGE_SL0", 0x36)):
            self._dev.set_axis(self._usage(attr, code), 0)
        for bit in range(self.button_count):
            self._dev.set_button(bit + 1, 0)

    def close(self) -> None:
        self.reset_all()
        if self._dev is not None and hasattr(self._dev, "close"):
            self._dev.close()


class _XUSB:
    """Numeric constants matching ViGEm XUSB_BUTTON flags."""

    DPAD_UP = 0x0001
    DPAD_DOWN = 0x0002
    DPAD_LEFT = 0x0004
    DPAD_RIGHT = 0x0008
    START = 0x0010
    BACK = 0x0020
    LEFT_THUMB = 0x0040
    RIGHT_THUMB = 0x0080
    LEFT_SHOULDER = 0x0100
    RIGHT_SHOULDER = 0x0200
    A = 0x1000
    B = 0x2000
    X = 0x4000
    Y = 0x8000


class ViGEmXInputBackend:
    """Xbox 360 XInput virtual controller via ViGEmBus (vgamepad)."""

    name = "Xbox 360 (ViGEmBus)"

    def __init__(self, gamepad_factory: Callable[[], Any] | None = None) -> None:
        self.available = False
        self.status_detail = "Not initialized"
        self._pad: Any = None
        self._btn_enum: Any = _XUSB
        self._axis_state = _AxisState()
        self._gamepad_factory = gamepad_factory
        self._vg: Any = None

        try:
            if gamepad_factory is not None:
                self._pad = gamepad_factory()
                self.available = True
                self.status_detail = "Xbox 360 virtual pad ready (mock)"
                return

            import vgamepad as vg  # type: ignore

            self._vg = vg
            self.available = True
            self.status_detail = "Xbox 360 virtual pad ready"
            self.set_active(True)
        except Exception as exc:
            self.available = False
            self.status_detail = f"Unavailable: {exc}"

    def set_active(self, active: bool) -> None:
        """Plug or unplug the virtual Xbox 360 controller on Windows."""
        if not self.available or self._gamepad_factory is not None:
            if not active:
                self.reset_all()
            return
        if active and self._pad is None and self._vg is not None:
            self._pad = self._vg.VX360Gamepad()
            self.reset_all()
        elif not active and self._pad is not None:
            self.reset_all()
            self._pad = None

    def _set_btn(self, code: int, active: bool) -> None:
        if active:
            self._pad.press_button(code)
        else:
            self._pad.release_button(code)

    def apply_frame(self, frame: InputFrame, config: ProcessingConfig) -> None:
        if not self.available or self._pad is None:
            return

        b = self._btn_enum
        ax0 = self._axis_state.process_axis0(frame.axis0, config)

        if frame.mode == MODE_GAMEPAD:
            self._pad.left_joystick_float(x_value_float=ax0, y_value_float=int16_to_norm(frame.axis1))
            self._pad.right_joystick_float(
                x_value_float=int16_to_norm(frame.axis2),
                y_value_float=int16_to_norm(frame.axis3),
            )
            self._pad.left_trigger_float(frame.p0 / 100.0)
            self._pad.right_trigger_float(frame.p2 / 100.0)
            lb_active = frame.is_pressed(BTN_LB)
            rb_active = frame.is_pressed(BTN_RB)
            x_active = frame.is_pressed(BTN_X)
            btn_b_active = frame.is_pressed(BTN_B)
            y_active = frame.is_pressed(BTN_Y)
            a_active = frame.is_pressed(BTN_A)
            start_active = frame.is_pressed(BTN_START)
            back_active = frame.is_pressed(BTN_BACK)
            l3_active = frame.is_pressed(BTN_L3)
            r3_active = frame.is_pressed(BTN_R3)
        else:
            # Racepad mode
            self._pad.left_joystick_float(x_value_float=ax0, y_value_float=0.0)
            self._pad.left_trigger_float(frame.p2 / 100.0)   # BRAKE -> LT
            self._pad.right_trigger_float(frame.p3 / 100.0)  # SPEED -> RT

            if config.xinput_preset == "analog_stick":
                # Clutch (+RY) and Handbrake (-RY) keep analog fidelity
                ry = (frame.p1 - frame.p0) / 100.0
                self._pad.right_joystick_float(x_value_float=0.0, y_value_float=max(-1.0, min(1.0, ry)))
                lb_active = frame.is_pressed(BTN_LB) or frame.is_pressed(BTN_GEAR_DOWN)
                rb_active = frame.is_pressed(BTN_RB) or frame.is_pressed(BTN_GEAR_UP)
                x_active = frame.is_pressed(BTN_X)
                btn_b_active = frame.is_pressed(BTN_B)
            else:
                # Arcade/Forza preset: Clutch -> LB, H-Brake -> RB, Shifters -> X / B
                self._pad.right_joystick_float(x_value_float=0.0, y_value_float=0.0)
                lb_active = frame.is_pressed(BTN_LB) or (frame.p1 > 50)
                rb_active = frame.is_pressed(BTN_RB) or (frame.p0 > 50)
                x_active = frame.is_pressed(BTN_X) or frame.is_pressed(BTN_GEAR_DOWN)
                btn_b_active = frame.is_pressed(BTN_B) or frame.is_pressed(BTN_GEAR_UP)

            y_active = frame.is_pressed(BTN_Y) or frame.is_pressed(BTN_CAM)
            a_active = frame.is_pressed(BTN_A)
            start_active = frame.is_pressed(BTN_START) or frame.is_pressed(BTN_LIGHTS)
            back_active = frame.is_pressed(BTN_BACK) or frame.is_pressed(BTN_HORN)
            l3_active = frame.is_pressed(BTN_L3)
            r3_active = frame.is_pressed(BTN_R3)

        self._set_btn(b.DPAD_UP, frame.is_pressed(BTN_DPAD_UP))
        self._set_btn(b.DPAD_DOWN, frame.is_pressed(BTN_DPAD_DOWN))
        self._set_btn(b.DPAD_LEFT, frame.is_pressed(BTN_DPAD_LEFT))
        self._set_btn(b.DPAD_RIGHT, frame.is_pressed(BTN_DPAD_RIGHT))
        self._set_btn(b.A, a_active)
        self._set_btn(b.B, btn_b_active)
        self._set_btn(b.X, x_active)
        self._set_btn(b.Y, y_active)
        self._set_btn(b.LEFT_SHOULDER, lb_active)
        self._set_btn(b.RIGHT_SHOULDER, rb_active)
        self._set_btn(b.START, start_active)
        self._set_btn(b.BACK, back_active)
        self._set_btn(b.LEFT_THUMB, l3_active)
        self._set_btn(b.RIGHT_THUMB, r3_active)
        self._pad.update()

    def reset_all(self) -> None:
        self._axis_state.reset()
        if not self.available or self._pad is None:
            return
        self._pad.reset()
        self._pad.update()

    def close(self) -> None:
        self.reset_all()
