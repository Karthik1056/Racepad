import 'dart:convert';

import 'input_state.dart';

enum PedalCurveType { linear, progressive }

enum TuningPreset { simRacing, f1Gt3, arcade, truckSim }

/// Complete tuning, network, and feedback settings persisted locally.
class ControllerSettings {
  static const _defaultBrakeTravelPct = 100.0;
  static const _defaultMaxBrakePct = 100;
  static const _defaultBrakeDeadzonePct = 0.0;
  static const _defaultBrakeSaturationPct = 90.0;
  static const _defaultBrakeCurve = PedalCurveType.progressive;
  static const _defaultRelativeBrake = true;

  String pcIp;
  int port;
  int pollingRateHz;
  ControllerMode activeLayout;
  bool v2Appearance;
  double brakeTravelPct;
  int maxBrakePct;
  double? brakeDeadzonePct;
  double? brakeSaturationPct;
  PedalCurveType? brakeCurve;
  bool relativeThrottle;
  bool relativeBrake;
  bool autoRecenterOnConnect;

  // Steering tuning
  int steeringLockDeg; // Display & wheel lock: 180, 270, 360, 540, 900, 1080
  double physicalMaxTiltDeg; // Physical wrist rotation for 100% lock (30..450)
  double steeringDeadzonePct; // Center deadzone 0..20%
  double steeringSaturationPct; // Outer limit 50..100%
  double steeringGamma; // Linearity curve 0.5..2.5 (1.0 = linear)
  double steeringSmoothingPct; // Low-pass EMA damping 0..80%
  bool invertSteering;

  // Pedals & thumbsticks tuning
  bool reversePedals; // True: pull down (top->bottom) = 0..100; False: slide up
  double pedalDeadzonePct; // Bottom deadzone 0..15%
  double pedalSaturationPct; // Top limit 70..100%
  PedalCurveType pedalCurve;
  double stickDeadzonePct; // Thumbstick center deadzone 0..25%

  // Feedback & display
  bool hapticsEnabled;
  bool hapticGear;
  bool hapticCenterTick;
  bool hapticPedalMax;
  bool hapticButton;
  bool keepScreenOn;
  bool immersiveMode;

  ControllerSettings({
    this.pcIp = '192.168.1.100',
    this.port = 5555,
    this.pollingRateHz = 90,
    this.activeLayout = ControllerMode.racepad,
    this.v2Appearance = false,
    this.brakeTravelPct = _defaultBrakeTravelPct,
    this.maxBrakePct = _defaultMaxBrakePct,
    this.brakeDeadzonePct = _defaultBrakeDeadzonePct,
    this.brakeSaturationPct = _defaultBrakeSaturationPct,
    this.brakeCurve = _defaultBrakeCurve,
    this.relativeThrottle = false,
    this.relativeBrake = _defaultRelativeBrake,
    this.autoRecenterOnConnect = true,
    this.steeringLockDeg = 900,
    this.physicalMaxTiltDeg = 90.0,
    this.steeringDeadzonePct = 2.0,
    this.steeringSaturationPct = 100.0,
    this.steeringGamma = 1.0,
    this.steeringSmoothingPct = 10.0,
    this.invertSteering = false,
    this.reversePedals = true,
    this.pedalDeadzonePct = 2.0,
    this.pedalSaturationPct = 100.0,
    this.pedalCurve = PedalCurveType.linear,
    this.stickDeadzonePct = 6.0,
    this.hapticsEnabled = true,
    this.hapticGear = true,
    this.hapticCenterTick = true,
    this.hapticPedalMax = true,
    this.hapticButton = true,
    this.keepScreenOn = true,
    this.immersiveMode = true,
  });

  void applyPreset(TuningPreset preset) {
    switch (preset) {
      case TuningPreset.simRacing:
        steeringLockDeg = 900;
        physicalMaxTiltDeg = 135;
        steeringDeadzonePct = 1.0;
        steeringSaturationPct = 100.0;
        steeringGamma = 1.0;
        steeringSmoothingPct = 8.0;
        pedalCurve = PedalCurveType.linear;
        break;
      case TuningPreset.f1Gt3:
        steeringLockDeg = 360;
        physicalMaxTiltDeg = 90;
        steeringDeadzonePct = 1.5;
        steeringSaturationPct = 100.0;
        steeringGamma = 1.15;
        steeringSmoothingPct = 5.0;
        pedalCurve = PedalCurveType.linear;
        break;
      case TuningPreset.arcade:
        steeringLockDeg = 270;
        physicalMaxTiltDeg = 65;
        steeringDeadzonePct = 4.0;
        steeringSaturationPct = 95.0;
        steeringGamma = 1.35;
        steeringSmoothingPct = 15.0;
        pedalCurve = PedalCurveType.progressive;
        break;
      case TuningPreset.truckSim:
        steeringLockDeg = 900;
        physicalMaxTiltDeg = 270;
        steeringDeadzonePct = 3.5;
        steeringSaturationPct = 100.0;
        steeringGamma = 1.6;
        steeringSmoothingPct = 20.0;
        pedalCurve = PedalCurveType.progressive;
        break;
    }
  }

  Map<String, dynamic> toJson() => {
    'pcIp': pcIp,
    'port': port,
    'pollingRateHz': pollingRateHz,
    'v2Appearance': v2Appearance,
    'brakeTravelPct': brakeTravelPct,
    'maxBrakePct': maxBrakePct,
    'brakeDeadzonePct': brakeDeadzonePct,
    'brakeSaturationPct': brakeSaturationPct,
    'brakeCurve': brakeCurve?.name,
    'relativeThrottle': relativeThrottle,
    'relativeBrake': relativeBrake,
    'activeLayout': activeLayout.name,
    'autoRecenterOnConnect': autoRecenterOnConnect,
    'steeringLockDeg': steeringLockDeg,
    'physicalMaxTiltDeg': physicalMaxTiltDeg,
    'steeringDeadzonePct': steeringDeadzonePct,
    'steeringSaturationPct': steeringSaturationPct,
    'steeringGamma': steeringGamma,
    'steeringSmoothingPct': steeringSmoothingPct,
    'invertSteering': invertSteering,
    'reversePedals': reversePedals,
    'pedalDeadzonePct': pedalDeadzonePct,
    'pedalSaturationPct': pedalSaturationPct,
    'pedalCurve': pedalCurve.name,
    'stickDeadzonePct': stickDeadzonePct,
    'hapticsEnabled': hapticsEnabled,
    'hapticGear': hapticGear,
    'hapticCenterTick': hapticCenterTick,
    'hapticPedalMax': hapticPedalMax,
    'hapticButton': hapticButton,
    'keepScreenOn': keepScreenOn,
    'immersiveMode': immersiveMode,
  };

  factory ControllerSettings.fromJson(Map<String, dynamic> json) {
    return ControllerSettings(
      pcIp: (json['pcIp'] as String?) ?? '192.168.1.100',
      port: (json['port'] as num?)?.toInt() ?? 5555,
      pollingRateHz: (json['pollingRateHz'] as num?)?.toInt() ?? 90,
      v2Appearance: json['v2Appearance'] == true,
      brakeTravelPct:
          (json['brakeTravelPct'] as num?)?.clamp(30, 100).toDouble() ??
          _defaultBrakeTravelPct,
      maxBrakePct:
          (json['maxBrakePct'] as num?)?.round().clamp(1, 100) ??
          _defaultMaxBrakePct,
      // A saved null means this profile follows the shared pedal settings.
      brakeDeadzonePct: json.containsKey('brakeDeadzonePct')
          ? (json['brakeDeadzonePct'] as num?)?.clamp(0, 15).toDouble()
          : _defaultBrakeDeadzonePct,
      brakeSaturationPct: json.containsKey('brakeSaturationPct')
          ? (json['brakeSaturationPct'] as num?)?.clamp(70, 100).toDouble()
          : _defaultBrakeSaturationPct,
      brakeCurve: json.containsKey('brakeCurve')
          ? switch (json['brakeCurve']) {
              'linear' => PedalCurveType.linear,
              'progressive' => PedalCurveType.progressive,
              _ => null,
            }
          : _defaultBrakeCurve,
      relativeThrottle: json['relativeThrottle'] == true,
      relativeBrake:
          (json['relativeBrake'] as bool?) ??
          (json.containsKey('relativeThrottle')
              ? false
              : _defaultRelativeBrake),
      activeLayout: json['activeLayout'] == 'gamepad'
          ? ControllerMode.gamepad
          : ControllerMode.racepad,
      autoRecenterOnConnect: (json['autoRecenterOnConnect'] as bool?) ?? true,
      steeringLockDeg: (json['steeringLockDeg'] as num?)?.toInt() ?? 900,
      physicalMaxTiltDeg:
          (json['physicalMaxTiltDeg'] as num?)?.toDouble() ?? 90.0,
      steeringDeadzonePct:
          (json['steeringDeadzonePct'] as num?)?.toDouble() ?? 2.0,
      steeringSaturationPct:
          (json['steeringSaturationPct'] as num?)?.toDouble() ?? 100.0,
      steeringGamma: (json['steeringGamma'] as num?)?.toDouble() ?? 1.0,
      steeringSmoothingPct:
          (json['steeringSmoothingPct'] as num?)?.toDouble() ?? 10.0,
      invertSteering: (json['invertSteering'] as bool?) ?? false,
      reversePedals: (json['reversePedals'] as bool?) ?? true,
      pedalDeadzonePct: (json['pedalDeadzonePct'] as num?)?.toDouble() ?? 2.0,
      pedalSaturationPct:
          (json['pedalSaturationPct'] as num?)?.toDouble() ?? 100.0,
      pedalCurve: json['pedalCurve'] == 'progressive'
          ? PedalCurveType.progressive
          : PedalCurveType.linear,
      stickDeadzonePct: (json['stickDeadzonePct'] as num?)?.toDouble() ?? 6.0,
      hapticsEnabled: (json['hapticsEnabled'] as bool?) ?? true,
      hapticGear: (json['hapticGear'] as bool?) ?? true,
      hapticCenterTick: (json['hapticCenterTick'] as bool?) ?? true,
      hapticPedalMax: (json['hapticPedalMax'] as bool?) ?? true,
      hapticButton: (json['hapticButton'] as bool?) ?? true,
      keepScreenOn: (json['keepScreenOn'] as bool?) ?? true,
      immersiveMode: (json['immersiveMode'] as bool?) ?? true,
    );
  }

  Map<String, dynamic> tuningSnapshot() {
    final values = toJson();
    return {
      for (final key in const [
        'steeringLockDeg',
        'physicalMaxTiltDeg',
        'steeringDeadzonePct',
        'steeringSaturationPct',
        'steeringGamma',
        'steeringSmoothingPct',
        'invertSteering',
        'reversePedals',
        'brakeTravelPct',
        'maxBrakePct',
        'pedalDeadzonePct',
        'pedalSaturationPct',
        'pedalCurve',
        'stickDeadzonePct',
        'brakeDeadzonePct',
        'brakeSaturationPct',
        'brakeCurve',
        'relativeThrottle',
        'relativeBrake',
      ])
        key: values[key],
    };
  }

  ControllerSettings withTuning(Map<String, dynamic> tuning) =>
      ControllerSettings.fromJson({
        ...toJson(),
        for (final key in tuningSnapshot().keys)
          if (tuning.containsKey(key)) key: tuning[key],
      });

  String encode() => jsonEncode(toJson());

  static ControllerSettings decode(String raw) {
    try {
      return ControllerSettings.fromJson(
        jsonDecode(raw) as Map<String, dynamic>,
      );
    } catch (_) {
      return ControllerSettings();
    }
  }
}
