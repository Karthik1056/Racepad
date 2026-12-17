"""Configurable one-shot keyboard actions for Assetto Corsa Competizione."""

import ctypes
from ctypes import wintypes
import json
import os
from pathlib import Path
import sys
from typing import Callable


_BASE_DIR = Path(getattr(sys, "_MEIPASS", Path(__file__).resolve().parents[1]))
_CATALOG = _BASE_DIR / "mobile" / "assets" / "acc_actions.json"
_MODIFIERS = {"Ctrl": 0x11, "Shift": 0x10, "Alt": 0x12}
_KEYS = {
    **{chr(vk): vk for vk in range(0x30, 0x3A)},
    **{chr(vk): vk for vk in range(0x41, 0x5B)},
    **{f"F{i}": 0x6F + i for i in range(1, 13)},
    "Space": 0x20, "Enter": 0x0D, "Esc": 0x1B, "Tab": 0x09,
    "Backspace": 0x08, "PageUp": 0x21, "PageDown": 0x22,
    "End": 0x23, "Home": 0x24, "Left": 0x25, "Up": 0x26,
    "Right": 0x27, "Down": 0x28, "Insert": 0x2D, "Delete": 0x2E,
    "Comma": 0xBC, "Period": 0xBE, "Minus": 0xBD, "Equals": 0xBB,
}
_KEY_NAMES = {name.lower(): name for name in (*_MODIFIERS, *_KEYS)}


def parse_chord(text: str) -> tuple[str, tuple[int, ...]]:
    """Validate a shortcut like Shift+T and normalize its spelling."""
    if not text.strip():
        return "", ()
    parts = [_KEY_NAMES.get(part.strip().lower()) for part in text.split("+")]
    if (
        parts[-1] not in _KEYS
        or any(part not in _MODIFIERS for part in parts[:-1])
        or len(set(parts)) != len(parts)
    ):
        raise ValueError("Use one key and optional Ctrl, Shift or Alt, for example Shift+T.")
    return "+".join(parts), tuple((_MODIFIERS | _KEYS)[part] for part in parts)


class _KeyboardInput(ctypes.Structure):
    _fields_ = [
        ("vk", wintypes.WORD), ("scan", wintypes.WORD),
        ("flags", wintypes.DWORD), ("time", wintypes.DWORD),
        ("extra", ctypes.c_size_t),
    ]


class _MouseInput(ctypes.Structure):
    _fields_ = [
        ("x", wintypes.LONG), ("y", wintypes.LONG),
        ("data", wintypes.DWORD), ("flags", wintypes.DWORD),
        ("time", wintypes.DWORD), ("extra", ctypes.c_size_t),
    ]


class _InputData(ctypes.Union):
    _fields_ = [("key", _KeyboardInput), ("mouse", _MouseInput)]


class _Input(ctypes.Structure):
    _anonymous_ = ("data",)
    _fields_ = [("kind", wintypes.DWORD), ("data", _InputData)]


def _send_acc_chord(chord: tuple[int, ...]) -> None:
    """Send a complete press and release only while ACC has focus."""
    if sys.platform != "win32":
        return
    user = ctypes.WinDLL("user32", use_last_error=True)
    kernel = ctypes.WinDLL("kernel32", use_last_error=True)
    user.GetForegroundWindow.restype = wintypes.HWND
    user.GetWindowThreadProcessId.argtypes = [wintypes.HWND, ctypes.POINTER(wintypes.DWORD)]
    kernel.OpenProcess.argtypes = [wintypes.DWORD, wintypes.BOOL, wintypes.DWORD]
    kernel.OpenProcess.restype = wintypes.HANDLE
    kernel.QueryFullProcessImageNameW.argtypes = [
        wintypes.HANDLE, wintypes.DWORD, wintypes.LPWSTR, ctypes.POINTER(wintypes.DWORD),
    ]
    kernel.CloseHandle.argtypes = [wintypes.HANDLE]
    user.SendInput.argtypes = [wintypes.UINT, ctypes.POINTER(_Input), ctypes.c_int]
    user.SendInput.restype = wintypes.UINT
    window = user.GetForegroundWindow()
    if not window:
        return
    pid = wintypes.DWORD()
    user.GetWindowThreadProcessId(window, ctypes.byref(pid))
    process = kernel.OpenProcess(0x1000, False, pid.value)
    if not process:
        return
    try:
        path = ctypes.create_unicode_buffer(32768)
        length = wintypes.DWORD(len(path))
        if not kernel.QueryFullProcessImageNameW(process, 0, path, ctypes.byref(length)):
            return
        if Path(path.value).name.lower() not in {"ac2-win64-shipping.exe", "acc.exe"}:
            return
    finally:
        kernel.CloseHandle(process)

    def event(key: int, released: bool) -> _Input:
        flags = 1 if 0x21 <= key <= 0x2E else 0
        return _Input(1, _InputData(key=_KeyboardInput(key, 0, flags | (2 if released else 0), 0, 0)))

    if user.GetForegroundWindow() == window:
        events = (_Input * (2 * len(chord)))(
            *(event(key, False) for key in chord),
            *(event(key, True) for key in reversed(chord)),
        )
        sent = user.SendInput(len(events), events, ctypes.sizeof(_Input))
        if 0 < sent < len(events):
            # Release any modifiers or key that could be down after a partial send.
            releases = (_Input * len(chord))(*(event(key, True) for key in reversed(chord)))
            user.SendInput(len(releases), releases, ctypes.sizeof(_Input))


class AccShortcuts:
    """Resolve rising shortcut bits against locally configured key chords."""

    def __init__(
        self,
        config_path: Path | None = None,
        send: Callable[[tuple[int, ...]], None] = _send_acc_chord,
    ) -> None:
        self.available = sys.platform == "win32"
        self._path = config_path or (
            Path(os.environ.get("LOCALAPPDATA") or Path.home()) / "Racepad" / "acc-shortcuts.json"
        )
        self._send = send
        try:
            catalog = json.loads(_CATALOG.read_text(encoding="utf-8"))
        except (OSError, ValueError):
            catalog = []
        self._actions = {row["slot"]: row for row in catalog if not row.get("hold")}
        self.available = self.available and bool(self._actions)
        self._keys = {slot: row.get("key", "") for slot, row in self._actions.items()}
        try:
            saved = json.loads(self._path.read_text(encoding="utf-8"))
            for slot in self._actions:
                value = saved.get(str(slot)) if isinstance(saved, dict) else None
                if not isinstance(value, str):
                    continue
                try:
                    self._keys[slot] = parse_chord(value)[0]
                except ValueError:
                    continue
        except (OSError, TypeError, ValueError):
            pass
        self._chords = {slot: parse_chord(name)[1] for slot, name in self._keys.items()}

    def actions(self) -> list[dict]:
        return [{**row, "key": self._keys[slot]} for slot, row in self._actions.items()]

    def set_chord(self, slot: int, value: str) -> str:
        if slot not in self._actions:
            raise ValueError("Unknown shortcut action.")
        name, chord = parse_chord(value)
        updated = {**self._keys, slot: name}
        self._path.parent.mkdir(parents=True, exist_ok=True)
        pending = self._path.with_suffix(".tmp")
        pending.write_text(json.dumps(updated, indent=2), encoding="utf-8")
        pending.replace(self._path)
        self._keys = updated
        self._chords[slot] = chord
        return name

    def trigger(self, pressed: int) -> None:
        for slot, chord in self._chords.items():
            if chord and pressed & (1 << slot):
                self._send(chord)
