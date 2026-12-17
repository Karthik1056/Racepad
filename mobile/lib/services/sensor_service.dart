import 'dart:async';
import 'package:flutter/foundation.dart';
import '../models/controller_settings.dart';
import '../models/input_state.dart';
import '../utils/tuning_math.dart';
import 'native_bridge.dart';

/// Reads Game Rotation Vector degrees, runs tuning math, and triggers center haptics.
class SensorService extends ChangeNotifier {
  StreamSubscription<double>? _sub;
  late ControllerSettings _settings;
  late InputState _inputState;
  double _rawDeg = 0.0;
  double _normSteering = 0.0;
  double _displayDeg = 0.0;
  double _prevSign = 0.0;
  DateTime _lastCenterTick = DateTime.fromMillisecondsSinceEpoch(0);

  double get rawDeg => _rawDeg;
  double get normSteering => _normSteering;
  double get displayDeg => _displayDeg;

  void start(ControllerSettings settings, InputState inputState) {
    _settings = settings;
    _inputState = inputState;
    _sub?.cancel();
    _sub = NativeBridge.rotationDegreesStream().listen((deg) {
      _rawDeg = deg;
      applyReading(_settings, _inputState);
    }, onError: (_) {});
  }

  void updateSettings(ControllerSettings settings) {
    _settings = settings;
    applyReading(_settings, _inputState);
  }

  void applyReading(ControllerSettings settings, InputState inputState) {
    _settings = settings;
    _inputState = inputState;
    final res = TuningMath.processSteering(
      rawDeg: _rawDeg,
      prevNorm: _normSteering,
      settings: settings,
    );
    _normSteering = res.norm;
    _displayDeg = res.displayDeg;

    if (inputState.mode == ControllerMode.racepad) {
      inputState.axis0 = (_normSteering * 32767.0).round().clamp(-32767, 32767);
    }

    // Center-crossing haptic micro-tick
    final sign = _displayDeg.abs() < 0.8 ? 0.0 : (_displayDeg > 0 ? 1.0 : -1.0);
    if (settings.hapticsEnabled &&
        settings.hapticCenterTick &&
        _prevSign != 0.0 &&
        sign != _prevSign &&
        DateTime.now().difference(_lastCenterTick).inMilliseconds > 220) {
      _lastCenterTick = DateTime.now();
      NativeBridge.vibrate('center');
    }
    if (sign != 0.0) _prevSign = sign;
    notifyListeners();
  }

  Future<void> recenter() async {
    _rawDeg = 0.0;
    _normSteering = 0.0;
    _displayDeg = 0.0;
    _prevSign = 0.0;
    await NativeBridge.recenter();
    notifyListeners();
  }

  @override
  void dispose() {
    _sub?.cancel();
    super.dispose();
  }
}
