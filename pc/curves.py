"""Steering and pedal response curve helpers for the PC companion."""


def int16_to_norm(value: int) -> float:
    """Convert signed 16-bit axis (-32767..32767) into clamped float (-1.0..1.0)."""
    clamped = max(-32767, min(32767, value))
    return clamped / 32767.0


def apply_curve(norm: float, gamma: float = 1.0) -> float:
    """Apply symmetric exponential/gamma curve to a normalized [-1, 1] axis."""
    clamped = max(-1.0, min(1.0, norm))
    if abs(gamma - 1.0) < 1e-6 or clamped == 0.0:
        return clamped
    gamma = max(0.5, min(3.0, gamma))
    sign = -1.0 if clamped < 0.0 else 1.0
    return sign * (abs(clamped) ** gamma)


def apply_deadzone_norm(norm: float, deadzone_pct: float) -> float:
    """Apply symmetric center deadzone with continuous edge rescaling."""
    dz = max(0.0, min(0.5, deadzone_pct / 100.0))
    mag = abs(norm)
    if mag <= dz:
        return 0.0
    if dz >= 0.999:
        return 0.0
    scaled = min(1.0, (mag - dz) / (1.0 - dz))
    return -scaled if norm < 0.0 else scaled


def smooth_ema(prev: float, target: float, smoothing_pct: float) -> float:
    """Apply lightweight exponential moving average smoothing (0% = raw pass-through)."""
    alpha = 1.0 - max(0.0, min(0.9, smoothing_pct / 100.0))
    return prev + alpha * (target - prev)
