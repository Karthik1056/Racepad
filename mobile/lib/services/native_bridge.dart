import 'package:flutter/services.dart';

/// Result of toggling Android driving lock (screen pinning + Do Not Disturb).
class DrivingLockStatus {
  final bool locked;
  final bool pinActive;
  final bool dndGranted;

  const DrivingLockStatus({
    required this.locked,
    required this.pinActive,
    required this.dndGranted,
  });

  factory DrivingLockStatus.fromMap(Map<dynamic, dynamic> map) => DrivingLockStatus(
        locked: map['locked'] == true,
        pinActive: map['pinActive'] == true,
        dndGranted: map['dndGranted'] == true,
      );
}

/// Thin platform wrapper for Kotlin Game Rotation Vector, haptics, WakeLock, and driving lock.
class NativeBridge {
  static const MethodChannel _method = MethodChannel('racepad/native');
  static const EventChannel _sensors = EventChannel('racepad/sensors');

  static Stream<double> rotationDegreesStream() {
    return _sensors
        .receiveBroadcastStream()
        .map((event) => (event as num).toDouble());
  }

  static Future<void> recenter() async {
    try {
      await _method.invokeMethod('recenter');
    } catch (_) {}
  }

  static Future<void> setKeepScreenOn(bool enabled) async {
    try {
      await _method.invokeMethod('keepScreenOn', {'enabled': enabled});
    } catch (_) {}
  }

  static Future<void> vibrate(String kind) async {
    try {
      await _method.invokeMethod('vibrate', {'kind': kind});
    } catch (_) {}
  }

  static Future<DrivingLockStatus?> setDrivingLock(bool enabled) async {
    try {
      final res = await _method.invokeMethod<Map<dynamic, dynamic>>(
        'setDrivingLock',
        {'enabled': enabled},
      );
      return res == null ? null : DrivingLockStatus.fromMap(res);
    } catch (_) {
      return null;
    }
  }

  static Future<void> openDndSettings() async {
    try {
      await _method.invokeMethod('openDndSettings');
    } catch (_) {}
  }

  static Future<DrivingLockStatus?> getLockStatus() async {
    try {
      final res =
          await _method.invokeMethod<Map<dynamic, dynamic>>('getLockStatus');
      return res == null ? null : DrivingLockStatus.fromMap(res);
    } catch (_) {
      return null;
    }
  }
}
