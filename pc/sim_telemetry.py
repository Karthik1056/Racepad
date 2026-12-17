"""Read current gear and shift point from the local simulator."""
import ctypes
import mmap
import struct
import sys

try:
    import irsdk
except ImportError:
    irsdk = None


def read_page(name, size):
    # Opening an existing handle first avoids creating a page before the game does.
    kernel = ctypes.windll.kernel32
    kernel.OpenFileMappingW.restype = ctypes.c_void_p
    handle = kernel.OpenFileMappingW(4, False, name)
    if not handle:
        return None
    try:
        with mmap.mmap(-1, size, tagname=name, access=mmap.ACCESS_READ) as page:
            return page[:size]
    finally:
        kernel.CloseHandle(ctypes.c_void_p(handle))


class SimTelemetry:
    def __init__(self):
        self.ir = irsdk.IRSDK() if irsdk else None

    def sample(self):
        if sys.platform != "win32":
            return None
        graphics = read_page("Local\\acpmf_graphics", 8)
        if graphics and struct.unpack_from("<i", graphics, 4)[0] == 2:
            physics = read_page("Local\\acpmf_physics", 24)
            static = read_page("Local\\acpmf_static", 416)
            if physics and static:
                gear, rpm = struct.unpack_from("<ii", physics, 16)
                limit = struct.unpack_from("<i", static, 412)[0]
                return gear - 1, rpm, round(limit * 0.95)
        if self.ir:
            if not self.ir.is_connected:
                self.ir.shutdown()
                if not self.ir.startup():
                    return None
            if self.ir["IsOnTrack"]:
                return self.ir["Gear"], self.ir["RPM"], self.ir["PlayerCarSLShiftRPM"]
        return None

    def reply(self, extended=False):
        try:
            sample = self.sample()
            if sample:
                gear, rpm, threshold = sample
                if -1 <= gear <= 15 and rpm >= 0:
                    shift_rpm = threshold if threshold and threshold > 0 else 0
                    packet = b"RT" + bytes((gear + 1, int(bool(shift_rpm and rpm >= shift_rpm))))
                    if extended:
                        packet += struct.pack("<HH", min(65535, round(rpm)), min(65535, round(shift_rpm)))
                    return packet
        except (OSError, ValueError, TypeError, KeyError, struct.error, AttributeError):
            pass
        return b"RT\xff\x00" + (bytes(4) if extended else b"")
