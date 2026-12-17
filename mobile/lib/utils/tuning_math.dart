import 'dart:math' as math;

import '../models/controller_settings.dart';

/// Deterministic calibration and response-curve helpers for steering & pedals.
class TuningMath {
  /// Rescales signed normalized input [-1..1] using center deadzone and outer saturation.
  static double applyDeadzoneAndSaturation(
    double rawNorm,
    double deadzonePct,
    double saturationPct,
  ) {
    final dz = (deadzonePct / 100.0).clamp(0.0, 0.45);
    final sat = (saturationPct / 100.0).clamp(dz + 0.05, 1.0);
    final mag = rawNorm.abs().clamp(0.0, 1.0);
    if (mag <= dz) return 0.0;
    final rescaled = ((mag - dz) / (sat - dz)).clamp(0.0, 1.0);
    return rawNorm < 0 ? -rescaled : rescaled;
  }

  /// Symmetric gamma/linearity curve: gamma = 1.0 is linear; >1 softens center.
  static double applyGamma(double norm, double gamma) {
    final clamped = norm.clamp(-1.0, 1.0);
    if (clamped == 0.0 || (gamma - 1.0).abs() < 1e-5) return clamped;
    final g = gamma.clamp(0.5, 2.5);
    final out = math.pow(clamped.abs(), g).toDouble();
    return clamped < 0 ? -out : out;
  }

  /// Lightweight low-pass EMA smoothing (0% = zero lag pass-through).
  static double applySmoothing(
    double prev,
    double target,
    double smoothingPct,
  ) {
    final alpha = 1.0 - (smoothingPct / 100.0).clamp(0.0, 0.90);
    return prev + alpha * (target - prev);
  }

  /// Full steering pipeline: physical degrees -> normalized [-1..1] + display angle.
  static ({double norm, double displayDeg}) processSteering({
    required double rawDeg,
    required double prevNorm,
    required ControllerSettings settings,
    bool smooth = true,
  }) {
    final signedRaw = settings.invertSteering ? -rawDeg : rawDeg;
    final maxTilt = settings.physicalMaxTiltDeg.clamp(20.0, 540.0);
    final rawNorm = (signedRaw / maxTilt).clamp(-1.0, 1.0);

    final dz = applyDeadzoneAndSaturation(
      rawNorm,
      settings.steeringDeadzonePct,
      settings.steeringSaturationPct,
    );
    final curved = applyGamma(dz, settings.steeringGamma);
    final smoothed = !smooth
        ? curved
        : applySmoothing(prevNorm, curved, settings.steeringSmoothingPct);
    final halfLock = settings.steeringLockDeg / 2.0;
    return (norm: smoothed, displayDeg: smoothed * halfLock);
  }

  /// Maps raw pedal touch ratio [0..1] with deadzone, saturation, and curve.
  static int processPedalRatio(
    double rawRatio,
    ControllerSettings settings, {
    bool brake = false,
  }) {
    final deadzone =
        (brake ? settings.brakeDeadzonePct : null) ?? settings.pedalDeadzonePct;
    final saturation =
        (brake ? settings.brakeSaturationPct : null) ??
        settings.pedalSaturationPct;
    final curve = (brake ? settings.brakeCurve : null) ?? settings.pedalCurve;
    final dz = (deadzone / 100.0).clamp(0.0, 0.35);
    final sat = (saturation / 100.0).clamp(dz + 0.1, 1.0);
    final clamped = rawRatio.clamp(0.0, 1.0);
    if (clamped <= dz) return 0;
    var norm = ((clamped - dz) / (sat - dz)).clamp(0.0, 1.0);
    if (curve == PedalCurveType.progressive) {
      norm = math.pow(norm, 1.45).toDouble();
    }
    return (norm * (brake ? settings.maxBrakePct : 100)).round();
  }
}
