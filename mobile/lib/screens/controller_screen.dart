import 'package:flutter/material.dart';

import '../models/controller_settings.dart';
import '../models/input_state.dart';
import '../models/layout_config.dart';
import '../services/native_bridge.dart';
import '../services/sensor_service.dart';
import '../services/storage_service.dart';
import '../services/udp_service.dart';
import '../widgets/editable_control.dart';
import '../widgets/gamepad_controls.dart';
import '../widgets/racepad_controls.dart';
import '../widgets/spring_pedal.dart';
import '../widgets/acc_wheel.dart';
import '../widgets/virtual_thumbstick.dart';
import 'acc_action_picker.dart';
import 'setup_modal.dart';

/// Main OLED landscape controller surface with Racepad + Gamepad + Edit Layout modes.
class ControllerScreen extends StatefulWidget {
  final ControllerSettings initialSettings;
  final LayoutConfig initialLayout;

  const ControllerScreen({
    super.key,
    required this.initialSettings,
    required this.initialLayout,
  });

  @override
  State<ControllerScreen> createState() => _ControllerScreenState();
}

class _ControllerScreenState extends State<ControllerScreen>
    with WidgetsBindingObserver {
  late ControllerSettings _settings;
  late LayoutConfig _layout;
  final InputState _inputState = InputState();
  final SensorService _sensorService = SensorService();
  final UdpService _udpService = UdpService();

  bool _pit = false;
  bool _showRacepadTelemetry = false;
  final _gamepadSteering = ValueNotifier<int>(0);
  bool _locked = false;
  bool _pinWasActive = false;
  bool _editMode = false;
  bool _snapToGrid = true;
  String? _selectedId;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _settings = widget.initialSettings;
    _layout = widget.initialLayout;
    _inputState.mode = _settings.activeLayout;
    _sensorService.start(_settings, _inputState);
    NativeBridge.setKeepScreenOn(_settings.keepScreenOn);
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && _locked) {
      NativeBridge.getLockStatus().then((status) {
        if (!mounted || status == null) return;
        if (_pinWasActive && !status.pinActive && _locked) {
          _pinWasActive = false;
          _setLocked(false);
        } else if (status.pinActive) {
          _pinWasActive = true;
        }
      });
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    if (_locked) {
      NativeBridge.setDrivingLock(false);
    }
    _gamepadSteering.dispose();
    _sensorService.dispose();
    _udpService.dispose();
    super.dispose();
  }

  Future<void> _setLocked(bool enable) async {
    if (_editMode && enable) return;
    setState(() => _locked = enable);
    if (_settings.hapticsEnabled && _settings.hapticButton) {
      NativeBridge.vibrate(enable ? 'gear' : 'tap');
    }
    final status = await NativeBridge.setDrivingLock(enable);
    if (!mounted) return;

    if (enable) {
      Future.delayed(const Duration(milliseconds: 450), () async {
        final after = await NativeBridge.getLockStatus();
        if (mounted && after != null && _locked) {
          _pinWasActive = after.pinActive;
        }
      });
      if (status != null && !status.dndGranted) {
        ScaffoldMessenger.of(context)
          ..hideCurrentSnackBar()
          ..showSnackBar(
            SnackBar(
              backgroundColor: const Color(0xFF14151E),
              duration: const Duration(seconds: 6),
              content: const Text(
                'Screen locked. Grant Do Not Disturb access to silence all notifications.',
                style: TextStyle(color: Colors.white, fontSize: 12),
              ),
              action: SnackBarAction(
                label: 'ALLOW DND',
                textColor: const Color(0xFFA78BFA),
                onPressed: () async {
                  await _setLocked(false);
                  await NativeBridge.openDndSettings();
                },
              ),
            ),
          );
      }
    } else {
      _pinWasActive = false;
    }
  }

  Future<void> _togglePower() async {
    if (_locked) return;
    if (_udpService.streaming) {
      await _udpService.stop();
      _resetInputs();
      return;
    }
    try {
      // Auto-discover PC on LAN if user hasn't configured a custom IP yet
      if (_settings.pcIp == '192.168.1.100') {
        final found = await UdpService.discoverPc(port: _settings.port);
        if (found != null && mounted) {
          setState(() => _settings.pcIp = found);
          await StorageService.saveSettings(_settings);
        }
      }
      await _udpService.start(
        ip: _settings.pcIp,
        port: _settings.port,
        pollingRateHz: _settings.pollingRateHz,
        inputState: _inputState,
        layoutJsonProvider: () =>
            _layout.encodeModeForSync(_settings.activeLayout),
        modeProvider: () => _settings.activeLayout,
      );
      if (_settings.autoRecenterOnConnect) {
        await _sensorService.recenter();
      }
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('$e')));
    }
  }

  Future<void> _openSetup() async {
    if (_locked || _editMode) return;
    await Navigator.of(context).push<void>(
      MaterialPageRoute<void>(
        fullscreenDialog: true,
        builder: (_) => AnimatedBuilder(
          animation: _sensorService,
          builder: (context, _) => SetupModal(
            settings: _settings,
            layout: _layout,
            onRecenter: _sensorService.recenter,
            rawDeg: _sensorService.rawDeg,
            onEnterEditLayout: () => setState(() {
              _resetInputs();
              _editMode = true;
              _selectedId = null;
            }),
            onSetShiftersJoined: (joined) {
              setState(() {
                _inputState.setButton(BtnBit.gearDown, false);
                _inputState.setButton(BtnBit.gearUp, false);
                _layout.setShiftersJoined(joined);
              });
              StorageService.saveLayout(_layout);
              _syncLayoutNow();
            },
            onResetLayout: (mode) {
              setState(() => _layout.resetMode(mode));
              StorageService.saveLayout(_layout);
              _syncLayoutNow();
            },
            onSaveLayoutPreset: (name, draft, update) {
              setState(
                () => _layout.savePreset(
                  draft.activeLayout,
                  name,
                  tuning: draft.tuningSnapshot(),
                  update: update,
                ),
              );
              StorageService.saveLayout(_layout);
            },
            onInstallAccPreset: () {
              setState(() {
                _layout.installAccPreset();
                _layout.loadPreset(LayoutConfig.accPresetId);
                _resetInputs();
              });
              StorageService.saveLayout(_layout);
              _syncLayoutNow();
            },
            onLoadLayoutPreset: (presetId) {
              setState(() => _layout.loadPreset(presetId));
              StorageService.saveLayout(_layout);
              _syncLayoutNow();
            },
            onDeleteLayoutPreset: (presetId) {
              setState(() => _layout.deletePreset(presetId));
              StorageService.saveLayout(_layout);
            },
            onApply: (next) async {
              final restartUdp =
                  _udpService.streaming &&
                  (next.pcIp != _settings.pcIp ||
                      next.port != _settings.port ||
                      next.pollingRateHz != _settings.pollingRateHz);
              setState(() {
                _settings = next;
                _inputState.mode = next.activeLayout;
                _resetInputs();
              });
              await StorageService.saveSettings(next);
              await NativeBridge.setKeepScreenOn(next.keepScreenOn);
              _sensorService.updateSettings(_settings);
              if (restartUdp) {
                await _togglePower();
                await _togglePower();
              } else if (!_udpService.streaming &&
                  next.pcIp.trim().isNotEmpty &&
                  next.pcIp.trim() != '192.168.1.100') {
                await _togglePower();
              } else {
                _syncLayoutNow();
              }
            },
          ),
        ),
      ),
    );
  }

  void _syncLayoutNow() {
    if (_udpService.streaming) {
      _udpService.sendLayoutJson(
        _settings.activeLayout,
        _layout.encodeModeForSync(_settings.activeLayout),
      );
    }
  }

  void _onButton(int bit, bool pressed) {
    _inputState.setButton(bit, pressed);
  }

  void _resetInputs() {
    final hadShortcuts =
        _inputState.shortcutMaskLow != 0 || _inputState.shortcutMaskHigh != 0;
    _inputState.resetInputs();
    if (hadShortcuts) _udpService.sendShortcuts(_inputState);
    _gamepadSteering.value = 0;
  }

  void _setSteeringAxis(int value) {
    _inputState.axis0 = value;
    if (_settings.activeLayout == ControllerMode.gamepad) {
      _gamepadSteering.value = value;
    }
  }

  Widget _buildTelemetryDash(Size size, {bool wheel = false}) {
    final gamepad = _settings.activeLayout == ControllerMode.gamepad;
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        AnimatedBuilder(
          animation: Listenable.merge([
            gamepad ? _gamepadSteering : _sensorService,
            _udpService,
          ]),
          builder: (_, _) {
            final halfLock = _settings.steeringLockDeg / 2;
            return TelemetryDash(
              diameter: (size.height * (wheel ? .37 : .40))
                  .clamp(0.0, size.width * .28)
                  .toDouble(),
              gear: _udpService.gear,
              rpm: _udpService.rpm,
              shiftRpm: _udpService.shiftRpm,
              shiftLight: _udpService.shiftLight,
              angle: gamepad
                  ? _gamepadSteering.value / 32767 * halfLock
                  : _sensorService.displayDeg,
              maxAngle: halfLock,
            );
          },
        ),
        if (!wheel && !_editMode)
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              IconButton(
                tooltip: _locked ? 'Unlock controls' : 'Lock controls',
                onPressed: () => _setLocked(!_locked),
                icon: Icon(_locked ? Icons.lock : Icons.lock_open, size: 16),
              ),
              _drivePitSwitch(),
            ],
          ),
      ],
    );
  }

  Widget _drivePitSwitch() => TextButton.icon(
    icon: Icon(_pit ? Icons.sports_motorsports : Icons.build),
    label: Text(_pit ? 'Drive controls' : 'Pit controls'),
    onPressed: () => setState(() {
      _inputState.buttonsMask = 0;
      _pit = !_pit;
    }),
  );

  bool get _usesReferenceRacepad =>
      _settings.activeLayout == ControllerMode.racepad &&
      !_settings.v2Appearance &&
      !_layout.customRacepad.any((spec) => spec.id.startsWith('acc_'));

  Widget _wrapEditable({
    required String id,
    required Size canvasSize,
    required Map<String, WidgetPlacement> placements,
    required Widget child,
  }) {
    final placement =
        placements[id] ??
        _layout.placementForId(_settings.activeLayout, id) ??
        WidgetPlacement(xPct: 0.5, yPct: 0.5);
    if (!placement.visible) {
      return const SizedBox.shrink();
    }
    return EditableControl(
      id: id,
      canvasSize: canvasSize,
      placement: placement,
      editMode: _editMode,
      selected: _selectedId == id,
      snapToGrid: _snapToGrid,
      onSelect: () => setState(() => _selectedId = id),
      onDoubleTap: () => _editSelectedLabels(id),
      onChanged: (updated) {
        setState(() => placements[id] = updated);
      },
      child: child,
    );
  }

  void _applySliderTarget(CustomSliderTarget target, int pct) {
    final signed = ((pct / 100.0) * 32767.0).round().clamp(-32767, 32767);
    switch (target) {
      case CustomSliderTarget.hBrake:
        _inputState.hBrake = pct;
        break;
      case CustomSliderTarget.clutch:
        _inputState.clutch = pct;
        break;
      case CustomSliderTarget.brake:
        _inputState.brake = pct;
        break;
      case CustomSliderTarget.speed:
        _inputState.speed = pct;
        break;
      case CustomSliderTarget.axis0:
        _setSteeringAxis(signed);
        break;
      case CustomSliderTarget.axis1:
        _inputState.axis1 = signed;
        break;
      case CustomSliderTarget.axis2:
        _inputState.axis2 = signed;
        break;
      case CustomSliderTarget.axis3:
        _inputState.axis3 = signed;
        break;
    }
  }

  List<Widget> _buildCustomControls(Size size) {
    final customs = _layout.customListFor(_settings.activeLayout);
    final haptics = _settings.hapticsEnabled && _settings.hapticButton;
    return [
      for (final spec in customs.where((spec) => spec.placement.visible))
        EditableControl(
          key: ValueKey(spec.id),
          id: spec.id,
          canvasSize: size,
          placement: spec.placement,
          editMode: _editMode,
          selected: _selectedId == spec.id,
          snapToGrid: _snapToGrid,
          onSelect: () => setState(() => _selectedId = spec.id),
          onDoubleTap: () => _renameCustomControl(spec),
          onChanged: (updated) {
            setState(() => spec.placement = updated);
          },
          child: spec.kind == CustomControlKind.slider
              ? SpringPedal(
                  brake: spec.targetCode == CustomSliderTarget.brake.index,
                  relative: spec.targetCode == CustomSliderTarget.brake.index
                      ? _settings.relativeBrake
                      : spec.targetCode == CustomSliderTarget.speed.index &&
                            _settings.relativeThrottle,
                  travelPct: spec.targetCode == CustomSliderTarget.brake.index
                      ? _settings.brakeTravelPct
                      : 100,
                  label: spec.label,
                  accentColor: Color(spec.colorValue),
                  settings: _settings,
                  onChanged: (pct) {
                    final target =
                        CustomSliderTarget.values[spec.targetCode.clamp(
                          0,
                          CustomSliderTarget.values.length - 1,
                        )];
                    _applySliderTarget(target, pct);
                  },
                )
              : _buildCustomButton(spec, size, haptics),
        ),
    ];
  }

  Widget _buildCustomButton(CustomControlSpec spec, Size size, bool haptics) {
    final wheel = spec.id.startsWith('acc_wheel_');
    final color = Color(spec.colorValue);
    if (!wheel) {
      final diameter = _usesReferenceRacepad
          ? racepadButtonDiameter
          : (size.height * .14).clamp(36.0, 62.0).toDouble();
      return MultiTouchHoldButton(
        width: diameter,
        height: diameter,
        borderRadius: BorderRadius.circular(diameter / 2),
        flat: true,
        accentColor: color,
        haptics: haptics,
        onStateChanged: (pressed) {
          if (spec.kind == CustomControlKind.shortcut) {
            _inputState.setShortcut(spec.targetCode, pressed);
            _udpService.sendShortcuts(_inputState);
          } else {
            _onButton(spec.targetCode, pressed);
          }
        },
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 5),
          child: FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(
              spec.label.replaceFirst(' ', '\n'),
              textAlign: TextAlign.center,
              style: TextStyle(
                color: racepadText,
                fontSize: spec.label.length == 1 ? 24.5 : 12,
                height: 1.08,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
        ),
      );
    }
    final paddle =
        (spec.targetCode == BtnBit.gearDown ||
        spec.targetCode == BtnBit.gearUp);
    final round = !paddle;
    final diameter = (size.height * .14)
        .clamp(0.0, size.width * .085)
        .toDouble();
    return MultiTouchHoldButton(
      width: round ? diameter : size.width * .155,
      height: round ? diameter : size.height * .16,
      coloredCap: round,
      borderRadius: BorderRadius.circular(round ? diameter / 2 : 12),
      accentColor: color,
      haptics: paddle
          ? _settings.hapticsEnabled && _settings.hapticGear
          : haptics,
      hapticKind: paddle ? 'gear' : 'tap',
      onStateChanged: (pressed) => _onButton(spec.targetCode, pressed),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 5),
        child: FittedBox(
          fit: BoxFit.scaleDown,
          child: Text(
            paddle
                ? '${spec.targetCode == BtnBit.gearDown ? '-' : '+'}  ${spec.label}'
                : round
                ? spec.label.replaceAll(' ', '\n')
                : spec.label,
            textAlign: TextAlign.center,
            style: TextStyle(
              color: round ? const Color(0xFF1A1028) : color,
              height: 1.04,
              fontSize: paddle ? 17 : 12,
              fontWeight: FontWeight.w700,
            ),
          ),
        ),
      ),
    );
  }

  List<Widget> _buildGearShifters(
    Size size,
    Map<String, WidgetPlacement> placements,
  ) {
    if (placements['gear_shifters']?.visible == false) return const [];
    final joined = _layout.shiftersJoined;
    const shifters = [
      ('gear_down', BtnBit.gearDown),
      ('gear_up', BtnBit.gearUp),
    ];

    Widget button(String id, int bit) {
      return MultiTouchHoldButton(
        width: (size.width * .12).clamp(42.0, 94.0).toDouble(),
        height: (size.height * .10).clamp(24.0, 38.0).toDouble(),
        borderRadius: joined
            ? BorderRadius.horizontal(
                left: bit == BtnBit.gearDown
                    ? const Radius.circular(16)
                    : Radius.zero,
                right: bit == BtnBit.gearUp
                    ? const Radius.circular(16)
                    : Radius.zero,
              )
            : BorderRadius.circular(16),
        haptics: _settings.hapticsEnabled && _settings.hapticGear,
        hapticKind: 'gear',
        onStateChanged: (pressed) => _onButton(bit, pressed),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 4),
          child: FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(
              _layout.labelFor(ControllerMode.racepad, id),
              style: const TextStyle(
                color: Color(0xFFD8C8FF),
                fontSize: 12,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
        ),
      );
    }

    if (joined) {
      return [
        _wrapEditable(
          id: 'gear_shifters',
          canvasSize: size,
          placements: placements,
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [for (final (id, bit) in shifters) button(id, bit)],
          ),
        ),
      ];
    }
    return [
      for (final (id, bit) in shifters)
        _wrapEditable(
          id: id,
          canvasSize: size,
          placements: placements,
          child: button(id, bit),
        ),
    ];
  }

  List<Widget> _buildReferenceRacepad(Map<String, WidgetPlacement> placements) {
    const mode = ControllerMode.racepad;
    final haptics = _settings.hapticsEnabled && _settings.hapticButton;
    String label(String id) => _layout.labelFor(mode, id);

    Widget place(String id, Widget child) => _wrapEditable(
      id: id,
      canvasSize: racepadCanvasSize,
      placements: placements,
      child: child,
    );

    VoidCallback? tap(VoidCallback? action) => action == null
        ? null
        : () {
            if (haptics) NativeBridge.vibrate('tap');
            action();
          };

    Widget pedal(
      String id,
      Color color,
      ValueChanged<int> onChanged, {
      bool brake = false,
      bool relative = false,
    }) => place(
      id,
      SpringPedal(
        label: label(id),
        accentColor: color,
        settings: _settings,
        width: 93.5,
        height: 221.5,
        flat: true,
        brake: brake,
        travelPct: brake ? _settings.brakeTravelPct : 100,
        relative: relative,
        onChanged: onChanged,
      ),
    );

    Widget hold(
      String name,
      int bit,
      Widget child, {
      double width = racepadButtonDiameter,
      double height = racepadButtonDiameter,
      BorderRadius radius = racepadPillRadius,
      bool gear = false,
      bool face = false,
    }) => Semantics(
      label: name,
      button: true,
      child: MultiTouchHoldButton(
        width: width,
        height: height,
        borderRadius: radius,
        flat: true,
        haptics: gear
            ? _settings.hapticsEnabled && _settings.hapticGear
            : haptics,
        hapticKind: gear ? 'gear' : 'tap',
        onStateChanged: (pressed) =>
            _onButton(face ? _racepadFaceBit(bit) : bit, pressed),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 4),
          child: FittedBox(fit: BoxFit.scaleDown, child: child),
        ),
      ),
    );

    Widget gearButton(bool up) {
      final id = up ? 'gear_up' : 'gear_down';
      final name = label(id);
      const style = TextStyle(
        color: racepadText,
        fontSize: 13.3,
        fontWeight: FontWeight.w500,
      );
      return hold(
        up ? 'Upshift' : 'Downshift',
        up ? BtnBit.gearUp : BtnBit.gearDown,
        name == LayoutConfig.defaultLabels[id]
            ? Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Text('GEAR', style: style),
                  const SizedBox(width: 7),
                  RacepadGlyph(
                    up ? RacepadIcon.up : RacepadIcon.down,
                    size: 11,
                  ),
                ],
              )
            : Text(name, style: style),
        width: 93.5,
        height: 34.5,
        radius: _layout.shiftersJoined
            ? (up ? racepadRightCap : racepadLeftCap)
            : racepadPillRadius,
        gear: true,
      );
    }

    Widget cluster(List<(String, int, RacepadIcon?, String)> buttons) {
      Widget button((String, int, RacepadIcon?, String) item) {
        final (id, bit, icon, direction) = item;
        final name = icon == null ? _racepadFaceLabel(id) : label(id);
        return hold(
          icon != null && name == LayoutConfig.defaultLabels[id]
              ? direction
              : name,
          bit,
          icon != null && name == LayoutConfig.defaultLabels[id]
              ? RacepadGlyph(icon, size: 19)
              : Text(
                  name,
                  style: TextStyle(
                    color: racepadText,
                    fontSize: name.length == 1 ? 24.5 : 12,
                    fontWeight: FontWeight.w700,
                  ),
                ),
          face: icon == null,
        );
      }

      return Column(
        mainAxisSize: MainAxisSize.min,
        spacing: 4.3,
        children: [
          button(buttons.first),
          Row(
            mainAxisSize: MainAxisSize.min,
            spacing: 4.3,
            children: buttons.skip(1).map(button).toList(),
          ),
        ],
      );
    }

    Widget utility(String id, int bit, RacepadIcon icon) => place(
      id,
      RacepadUtility(
        label: label(id),
        button: hold(label(id), bit, RacepadGlyph(icon, size: 27)),
      ),
    );

    return [
      place(
        'power_recenter',
        AnimatedBuilder(
          animation: _udpService,
          builder: (_, _) => Row(
            mainAxisSize: MainAxisSize.min,
            spacing: 3.5,
            children: [
              RacepadTapControl(
                width: 93.5,
                height: 34.5,
                radius: racepadLeftCap,
                tooltip: _udpService.streaming ? 'Disconnect' : 'Power',
                onTap: tap(_locked ? null : _togglePower),
                child: RacepadGlyph(
                  RacepadIcon.power,
                  size: 17,
                  color: _udpService.streaming ? racepadPurple : racepadText,
                ),
              ),
              RacepadTapControl(
                width: 93.5,
                height: 34.5,
                radius: racepadRightCap,
                tooltip: 'Recenter steering',
                onTap: tap(_sensorService.recenter),
                child: const RacepadGlyph(RacepadIcon.pin, size: 17),
              ),
            ],
          ),
        ),
      ),
      place(
        'status_pill',
        AnimatedBuilder(
          animation: _udpService,
          builder: (_, _) {
            final streaming = _udpService.streaming;
            final host = _udpService.pcName.isEmpty
                ? _settings.pcIp
                : _udpService.pcName;
            final status = !streaming
                ? 'CONNECT'
                : _udpService.connected
                ? 'CONNECTED • $host • ${_udpService.pingMs}ms'
                : 'CONNECTING • ${_settings.pcIp}';
            return RacepadTapControl(
              width: 227.5,
              height: 33,
              highlighted: !streaming,
              onTap: tap(_locked ? null : _togglePower),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 10),
                child: Text(
                  status,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: streaming ? racepadText : racepadPurple,
                    fontWeight: FontWeight.w500,
                    letterSpacing: .35,
                    fontSize: 10,
                  ),
                ),
              ),
            );
          },
        ),
      ),
      if (placements['gear_shifters']?.visible != false)
        if (_layout.shiftersJoined)
          place(
            'gear_shifters',
            Row(
              mainAxisSize: MainAxisSize.min,
              spacing: 3.5,
              children: [gearButton(false), gearButton(true)],
            ),
          )
        else ...[
          place('gear_down', gearButton(false)),
          place('gear_up', gearButton(true)),
        ],
      pedal(
        'pedal_brake',
        const Color(0xFFEF4444),
        (v) => _inputState.brake = v,
        brake: true,
        relative: _settings.relativeBrake,
      ),
      pedal(
        'pedal_clutch',
        const Color(0xFF22D3EE),
        (v) => _inputState.clutch = v,
      ),
      pedal(
        'pedal_speed',
        const Color(0xFF10B981),
        (v) => _inputState.speed = v,
        relative: _settings.relativeThrottle,
      ),
      pedal(
        'pedal_hbrake',
        const Color(0xFFF59E0B),
        (v) => _inputState.hBrake = v,
      ),
      place(
        'steering_arc',
        AnimatedBuilder(
          animation: Listenable.merge([_sensorService, _udpService]),
          builder: (_, _) => RacepadSteeringDisplay(
            angle: _sensorService.displayDeg,
            maxAngle: _settings.steeringLockDeg / 2,
            locked: _locked,
            onToggleLock: () => _setLocked(!_locked),
            onTelemetry: _locked
                ? null
                : () => setState(
                    () => _showRacepadTelemetry = !_showRacepadTelemetry,
                  ),
            telemetry: _showRacepadTelemetry
                ? Column(
                    children: [
                      TelemetryDash(
                        diameter: 84,
                        gear: _udpService.gear,
                        rpm: _udpService.rpm,
                        shiftRpm: _udpService.shiftRpm,
                        shiftLight: _udpService.shiftLight,
                        angle: _sensorService.displayDeg,
                        maxAngle: _settings.steeringLockDeg / 2,
                      ),
                      SizedBox(height: 34, child: _drivePitSwitch()),
                    ],
                  )
                : null,
          ),
        ),
      ),
      utility('util_lights', BtnBit.lights, RacepadIcon.lights),
      utility('util_horn', BtnBit.horn, RacepadIcon.horn),
      utility('util_cam', BtnBit.cam, RacepadIcon.camera),
      place(
        'dpad',
        cluster(const [
          ('dpad_up', BtnBit.dpadUp, RacepadIcon.up, 'Up'),
          ('dpad_left', BtnBit.dpadLeft, RacepadIcon.left, 'Left'),
          ('dpad_down', BtnBit.dpadDown, RacepadIcon.down, 'Down'),
          ('dpad_right', BtnBit.dpadRight, RacepadIcon.right, 'Right'),
        ]),
      ),
      place(
        'face_buttons',
        cluster(const [
          ('face_y', BtnBit.y, null, ''),
          ('face_x', BtnBit.x, null, ''),
          ('face_a', BtnBit.a, null, ''),
          ('face_b', BtnBit.b, null, ''),
        ]),
      ),
      place(
        'util_setup',
        RacepadUtility(
          label: label('util_setup'),
          button: RacepadTapControl(
            width: 50.5,
            height: 50.5,
            tooltip: 'Setup',
            onTap: tap(_locked ? null : _openSetup),
            child: const RacepadGlyph(RacepadIcon.settings, size: 26),
          ),
        ),
      ),
      if (!_editMode)
        Positioned(
          left: (racepadCanvasSize.width - 61) / 2,
          top: 294.5,
          child: RacepadUtility(
            label: 'ARRANGE',
            compact: true,
            button: RacepadTapControl(
              width: 36.5,
              height: 36.5,
              tooltip: 'Arrange controls',
              onTap: tap(
                _locked
                    ? null
                    : () => setState(() {
                        _resetInputs();
                        _editMode = true;
                        _selectedId = null;
                      }),
              ),
              child: const RacepadGlyph(RacepadIcon.arrange, size: 20),
            ),
          ),
        ),
    ];
  }

  int _racepadFaceBit(int bit) => _pit && !_editMode
      ? const {
              BtnBit.y: BtnBit.back,
              BtnBit.x: BtnBit.dpadUp,
              BtnBit.a: BtnBit.start,
              BtnBit.b: BtnBit.dpadDown,
            }[bit] ??
            bit
      : bit;

  String _racepadFaceLabel(String id) => _pit && !_editMode
      ? const {
              'face_y': 'Pit menu',
              'face_x': 'Previous',
              'face_a': 'Select',
              'face_b': 'Next',
            }[id] ??
            _layout.labelFor(ControllerMode.racepad, id)
      : _layout.labelFor(ControllerMode.racepad, id);

  List<Widget> _buildRacepadControls(
    Size size,
    Map<String, WidgetPlacement> p,
  ) {
    final mode = _settings.activeLayout;
    final wheel = _layout.usesAccWheel;
    final acc = _layout.customRacepad.any((spec) => spec.id.startsWith('acc_'));
    return [
      _wrapEditable(
        id: 'power_recenter',
        canvasSize: size,
        placements: p,
        child: AnimatedBuilder(
          animation: _udpService,
          builder: (_, _) => PowerRecenterCapsule(
            streaming: _udpService.streaming,
            locked: _locked,
            haptics: _settings.hapticsEnabled && _settings.hapticButton,
            onTogglePower: _togglePower,
            onRecenter: _sensorService.recenter,
          ),
        ),
      ),
      _wrapEditable(
        id: 'status_pill',
        canvasSize: size,
        placements: p,
        child: AnimatedBuilder(
          animation: _udpService,
          builder: (_, _) => StatusPill(
            streaming: _udpService.streaming,
            connected: _udpService.connected,
            ip: _settings.pcIp,
            pcName: _udpService.pcName,
            pingMs: _udpService.pingMs,
          ),
        ),
      ),
      ..._buildGearShifters(size, p),
      _wrapEditable(
        id: 'pedal_hbrake',
        canvasSize: size,
        placements: p,
        child: SpringPedal(
          label: _layout.labelFor(mode, 'pedal_hbrake'),
          accentColor: const Color(0xFFF59E0B),
          settings: _settings,
          onChanged: (v) => _inputState.hBrake = v,
        ),
      ),
      _wrapEditable(
        id: 'pedal_clutch',
        canvasSize: size,
        placements: p,
        child: SpringPedal(
          width: acc ? size.width * .105 : 96,
          height: wheel
              ? size.height * .16
              : acc
              ? size.height * .60
              : 208,
          label: _layout.labelFor(mode, 'pedal_clutch'),
          accentColor: const Color(0xFF22D3EE),
          settings: _settings,
          onChanged: (v) => _inputState.clutch = v,
        ),
      ),
      _wrapEditable(
        id: 'steering_arc',
        canvasSize: size,
        placements: p,
        child: _buildTelemetryDash(size, wheel: wheel),
      ),
      _wrapEditable(
        id: 'pedal_brake',
        canvasSize: size,
        placements: p,
        child: SpringPedal(
          brake: true,
          relative: _settings.relativeBrake,
          travelPct: _settings.brakeTravelPct,
          width: acc ? size.width * .105 : 96,
          height: (size.height * .60).clamp(0.0, 208.0).toDouble(),
          label: _layout.labelFor(mode, 'pedal_brake'),
          accentColor: const Color(0xFFEF4444),
          settings: _settings,
          onChanged: (v) => _inputState.brake = v,
        ),
      ),
      _wrapEditable(
        id: 'pedal_speed',
        canvasSize: size,
        placements: p,
        child: SpringPedal(
          relative: _settings.relativeThrottle,
          width: acc ? size.width * .105 : 96,
          height: (size.height * .60).clamp(0.0, 208.0).toDouble(),
          label: _layout.labelFor(mode, 'pedal_speed'),
          accentColor: const Color(0xFF10B981),
          settings: _settings,
          onChanged: (v) => _inputState.speed = v,
        ),
      ),
      _wrapEditable(
        id: 'util_lights',
        canvasSize: size,
        placements: p,
        child: UtilityIconButton(
          icon: Icons.highlight,
          label: _layout.labelFor(mode, 'util_lights'),
          haptics: _settings.hapticsEnabled && _settings.hapticButton,
          onHoldChanged: (v) => _onButton(BtnBit.lights, v),
        ),
      ),
      _wrapEditable(
        id: 'util_horn',
        canvasSize: size,
        placements: p,
        child: UtilityIconButton(
          icon: Icons.volume_up_outlined,
          label: _layout.labelFor(mode, 'util_horn'),
          haptics: _settings.hapticsEnabled && _settings.hapticButton,
          onHoldChanged: (v) => _onButton(BtnBit.horn, v),
        ),
      ),
      _wrapEditable(
        id: 'dpad',
        canvasSize: size,
        placements: p,
        child: InvertedTDpad(
          labelFor: (key) => _layout.labelFor(mode, key),
          haptics: _settings.hapticsEnabled && _settings.hapticButton,
          onButton: _onButton,
        ),
      ),
      _wrapEditable(
        id: 'face_buttons',
        canvasSize: size,
        placements: p,
        child: InvertedTFaceCluster(
          haptics: _settings.hapticsEnabled && _settings.hapticButton,
          onButton: (bit, pressed) => _onButton(_racepadFaceBit(bit), pressed),
          labelY: _racepadFaceLabel('face_y'),
          labelX: _racepadFaceLabel('face_x'),
          labelA: _racepadFaceLabel('face_a'),
          labelB: _racepadFaceLabel('face_b'),
        ),
      ),
      _wrapEditable(
        id: 'util_cam',
        canvasSize: size,
        placements: p,
        child: UtilityIconButton(
          icon: Icons.adjust,
          label: _layout.labelFor(mode, 'util_cam'),
          haptics: _settings.hapticsEnabled && _settings.hapticButton,
          onHoldChanged: (v) => _onButton(BtnBit.cam, v),
        ),
      ),
      _wrapEditable(
        id: 'util_setup',
        canvasSize: size,
        placements: p,
        child: UtilityIconButton(
          icon: Icons.settings_outlined,
          label: _layout.labelFor(mode, 'util_setup'),
          disabled: _locked,
          haptics: _settings.hapticsEnabled && _settings.hapticButton,
          onTap: _openSetup,
        ),
      ),
    ];
  }

  List<Widget> _buildGamepadControls(
    Size size,
    Map<String, WidgetPlacement> p,
  ) {
    final haptics = _settings.hapticsEnabled && _settings.hapticButton;
    final mode = _settings.activeLayout;
    return [
      _wrapEditable(
        id: 'power_recenter',
        canvasSize: size,
        placements: p,
        child: AnimatedBuilder(
          animation: _udpService,
          builder: (_, _) => PowerRecenterCapsule(
            streaming: _udpService.streaming,
            locked: _locked,
            haptics: _settings.hapticsEnabled && _settings.hapticButton,
            onTogglePower: _togglePower,
            onRecenter: _sensorService.recenter,
          ),
        ),
      ),
      _wrapEditable(
        id: 'status_pill',
        canvasSize: size,
        placements: p,
        child: AnimatedBuilder(
          animation: _udpService,
          builder: (_, _) => StatusPill(
            streaming: _udpService.streaming,
            connected: _udpService.connected,
            ip: _settings.pcIp,
            pcName: _udpService.pcName,
            pingMs: _udpService.pingMs,
          ),
        ),
      ),
      _wrapEditable(
        id: 'menu_buttons',
        canvasSize: size,
        placements: p,
        child: BackStartCapsule(
          haptics: haptics,
          onButton: _onButton,
          backLabel: _layout.labelFor(mode, 'menu_back'),
          startLabel: _layout.labelFor(mode, 'menu_start'),
        ),
      ),
      _wrapEditable(
        id: 'triggers_left',
        canvasSize: size,
        placements: p,
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            MultiTouchHoldButton(
              width: 74,
              height: 36,
              borderRadius: const BorderRadius.horizontal(
                left: Radius.circular(18),
                right: Radius.circular(8),
              ),
              haptics: haptics,
              accentColor: const Color(0xFFF59E0B),
              onStateChanged: (v) => _inputState.hBrake = v ? 100 : 0,
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 6),
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(
                    _layout.labelFor(mode, 'trig_lt'),
                    style: const TextStyle(
                      color: Color(0xFFF59E0B),
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ),
            ),
            const SizedBox(width: 8),
            MultiTouchHoldButton(
              width: 74,
              height: 36,
              borderRadius: const BorderRadius.horizontal(
                left: Radius.circular(8),
                right: Radius.circular(18),
              ),
              haptics: haptics,
              onStateChanged: (v) => _onButton(BtnBit.lb, v),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 6),
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(
                    _layout.labelFor(mode, 'trig_lb'),
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
      _wrapEditable(
        id: 'triggers_right',
        canvasSize: size,
        placements: p,
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            MultiTouchHoldButton(
              width: 74,
              height: 36,
              borderRadius: const BorderRadius.horizontal(
                left: Radius.circular(18),
                right: Radius.circular(8),
              ),
              haptics: haptics,
              onStateChanged: (v) => _onButton(BtnBit.rb, v),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 6),
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(
                    _layout.labelFor(mode, 'trig_rb'),
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ),
            ),
            const SizedBox(width: 8),
            MultiTouchHoldButton(
              width: 74,
              height: 36,
              borderRadius: const BorderRadius.horizontal(
                left: Radius.circular(8),
                right: Radius.circular(18),
              ),
              haptics: haptics,
              accentColor: const Color(0xFF10B981),
              onStateChanged: (v) =>
                  _inputState.brake = v ? _settings.maxBrakePct : 0,
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 6),
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(
                    _layout.labelFor(mode, 'trig_rt'),
                    style: const TextStyle(
                      color: Color(0xFF10B981),
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
      _wrapEditable(
        id: 'left_stick',
        canvasSize: size,
        placements: p,
        child: VirtualThumbstick(
          label: _layout.labelFor(mode, 'left_stick'),
          deadzonePct: _settings.stickDeadzonePct,
          onChanged: (x, y) {
            _setSteeringAxis(x);
            _inputState.axis1 = y;
          },
        ),
      ),
      _wrapEditable(
        id: 'right_stick',
        canvasSize: size,
        placements: p,
        child: VirtualThumbstick(
          label: _layout.labelFor(mode, 'right_stick'),
          deadzonePct: _settings.stickDeadzonePct,
          onChanged: (x, y) {
            _inputState.axis2 = x;
            _inputState.axis3 = y;
          },
        ),
      ),
      _wrapEditable(
        id: 'dpad',
        canvasSize: size,
        placements: p,
        child: InvertedTDpad(
          labelFor: (key) => _layout.labelFor(mode, key),
          haptics: haptics,
          onButton: _onButton,
        ),
      ),
      _wrapEditable(
        id: 'face_buttons',
        canvasSize: size,
        placements: p,
        child: InvertedTFaceCluster(
          haptics: haptics,
          onButton: (bit, pressed) => _onButton(
            _pit && !_editMode
                ? (const {
                        BtnBit.y: BtnBit.back,
                        BtnBit.x: BtnBit.dpadUp,
                        BtnBit.a: BtnBit.start,
                        BtnBit.b: BtnBit.dpadDown,
                      }[bit] ??
                      bit)
                : bit,
            pressed,
          ),
          labelY: _pit && !_editMode
              ? 'Pit menu'
              : _layout.labelFor(mode, 'face_y'),
          labelX: _pit && !_editMode
              ? 'Previous'
              : _layout.labelFor(mode, 'face_x'),
          labelA: _pit && !_editMode
              ? 'Select'
              : _layout.labelFor(mode, 'face_a'),
          labelB: _pit && !_editMode
              ? 'Next'
              : _layout.labelFor(mode, 'face_b'),
        ),
      ),
      _wrapEditable(
        id: 'lock_badge',
        canvasSize: size,
        placements: p,
        child: _buildTelemetryDash(size),
      ),
      _wrapEditable(
        id: 'util_setup',
        canvasSize: size,
        placements: p,
        child: UtilityIconButton(
          icon: Icons.settings_outlined,
          label: _layout.labelFor(mode, 'util_setup'),
          disabled: _locked,
          haptics: _settings.hapticsEnabled && _settings.hapticButton,
          onTap: _openSetup,
        ),
      ),
    ];
  }

  Future<void> _openAddControlDialog() async {
    final mode = _settings.activeLayout;
    final hidden = _layout.hiddenBuiltIns(mode);
    await showDialog<void>(
      context: context,
      builder: (_) => _AddControlDialog(
        hiddenBuiltIns: hidden,
        nextAccButton: mode == ControllerMode.racepad
            ? _layout.availableAccButtons().firstOrNull
            : null,
        showAccActions: mode == ControllerMode.racepad,
        usedShortcuts: {
          for (final control in _layout.customListFor(mode))
            if (control.kind == CustomControlKind.shortcut) control.targetCode,
        },
        onRestoreBuiltIn: (id) {
          setState(() {
            _layout.restoreBuiltIn(mode, id);
            _selectedId = id;
          });
        },
        onAddCustom: (spec) {
          setState(() {
            spec.placement = _newControlPlacement(mode);
            _layout.addCustomControl(mode, spec);
            _selectedId = spec.id;
          });
        },
      ),
    );
  }

  WidgetPlacement _newControlPlacement(ControllerMode mode) {
    final existing = _layout
        .customListFor(mode)
        .map((control) => control.placement);
    for (final (x, y) in const [
      (.33, .39),
      (.67, .39),
      (.33, .54),
      (.67, .54),
      (.33, .24),
      (.67, .24),
      (.42, .72),
      (.58, .72),
    ]) {
      if (!existing.any(
        (p) =>
            p.visible && (p.xPct - x).abs() < .07 && (p.yPct - y).abs() < .14,
      )) {
        return WidgetPlacement(xPct: x, yPct: y);
      }
    }
    return WidgetPlacement(xPct: .5, yPct: .5);
  }

  Future<void> _renameCustomControl(CustomControlSpec spec) async {
    await showDialog<void>(
      context: context,
      builder: (_) => _RenameControlDialog(
        initialLabel: spec.label,
        onSave: (next) => setState(() => spec.label = next),
      ),
    );
  }

  Future<void> _editSelectedLabels(String id) async {
    final mode = _settings.activeLayout;
    for (final c in _layout.customListFor(mode)) {
      if (c.id == id) {
        await _renameCustomControl(c);
        return;
      }
    }
    final keys = LayoutConfig.labelKeysForControl(id);
    if (keys.isEmpty) return;
    await showDialog<void>(
      context: context,
      builder: (_) => _EditBuiltInLabelsDialog(
        title: _layout.friendlyNameFor(mode, id),
        keys: keys,
        initialValues: {for (final k in keys) k: _layout.labelFor(mode, k)},
        defaults: LayoutConfig.defaultLabels,
        onSave: (updated) {
          setState(() {
            updated.forEach((k, v) => _layout.setLabel(mode, k, v));
          });
        },
        onResetDefaults: () {
          setState(() => _layout.resetLabelsForControl(mode, id));
        },
      ),
    );
  }

  Future<void> _openPresetsDialog() async {
    await showDialog<void>(
      context: context,
      builder: (ctx) => _LayoutPresetsDialog(
        mode: _settings.activeLayout,
        layout: _layout,
        onSavePreset: (name) {
          setState(
            () => _layout.savePreset(
              _settings.activeLayout,
              name,
              tuning: _settings.tuningSnapshot(),
            ),
          );
          StorageService.saveLayout(_layout);
        },
        onLoadPreset: (id) {
          setState(() {
            _layout.loadPreset(id);
            final preset = _layout.activePreset(_settings.activeLayout);
            if (preset != null) {
              _settings = _settings.withTuning(preset.tuning);
              _sensorService.updateSettings(_settings);
              StorageService.saveSettings(_settings);
            }
            _resetInputs();
            _selectedId = null;
          });
          StorageService.saveLayout(_layout);
          _syncLayoutNow();
        },
        onDeletePreset: (id) {
          setState(() => _layout.deletePreset(id));
          StorageService.saveLayout(_layout);
        },
      ),
    );
  }

  void _nudgeSelected(double dx, double dy) {
    final id = _selectedId;
    if (id == null) return;
    final mode = _settings.activeLayout;
    final cur = _layout.placementForId(mode, id);
    if (cur == null) return;
    setState(() {
      _layout.updatePlacementForId(
        mode,
        id,
        cur.copyWith(
          xPct: (cur.xPct + dx).clamp(0.05, 0.95),
          yPct: (cur.yPct + dy).clamp(0.06, 0.94),
        ),
      );
    });
  }

  void _scaleSelected(double delta) {
    final id = _selectedId;
    if (id == null) return;
    final mode = _settings.activeLayout;
    final cur = _layout.placementForId(mode, id);
    if (cur == null) return;
    setState(() {
      _layout.updatePlacementForId(
        mode,
        id,
        cur.copyWith(scale: (cur.scale + delta).clamp(0.60, 1.60)),
      );
    });
  }

  Future<void> _handleResetAction(String action) async {
    final mode = _settings.activeLayout;
    switch (action) {
      case 'selected':
        if (_selectedId != null) {
          setState(() => _layout.resetControlToDefault(mode, _selectedId!));
        }
        break;
      case 'names':
        setState(() => _layout.resetAllLabels(mode));
        break;
      case 'all':
        setState(() {
          _layout.resetMode(mode);
          _selectedId = null;
        });
        break;
    }
  }

  Widget _buildEditToolbar(Map<String, WidgetPlacement> placements) {
    final mode = _settings.activeLayout;
    final modeTitle = mode == ControllerMode.gamepad ? 'GAMEPAD' : 'RACEPAD';

    return Positioned(
      top: 8,
      left: 12,
      right: 12,
      child: Center(
        child: Container(
          constraints: const BoxConstraints(maxWidth: 740),
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
          decoration: BoxDecoration(
            color: const Color(0xF011121A),
            borderRadius: BorderRadius.circular(22),
            border: Border.all(color: const Color(0xFFA78BFA), width: 1.2),
            boxShadow: const [
              BoxShadow(color: Color(0x66000000), blurRadius: 14),
            ],
          ),
          child: SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 4,
                  ),
                  decoration: BoxDecoration(
                    color: const Color(0x26A78BFA),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Text(
                    'EDIT • $modeTitle',
                    style: const TextStyle(
                      color: Color(0xFFC4B5FD),
                      fontSize: 10.5,
                      fontWeight: FontWeight.w700,
                      letterSpacing: 0.7,
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                if (_selectedId == null)
                  const Padding(
                    padding: EdgeInsets.symmetric(horizontal: 4),
                    child: Text(
                      'Tap or double-tap any control',
                      style: TextStyle(color: Color(0xFF9CA3AF), fontSize: 11),
                    ),
                  ),
                TextButton.icon(
                  style: TextButton.styleFrom(
                    foregroundColor: const Color(0xFF10B981),
                    padding: const EdgeInsets.symmetric(horizontal: 8),
                    minimumSize: Size.zero,
                    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  ),
                  onPressed: _openAddControlDialog,
                  icon: const Icon(Icons.add_circle_outline, size: 15),
                  label: const Text('Add', style: TextStyle(fontSize: 11)),
                ),
                TextButton.icon(
                  style: TextButton.styleFrom(
                    foregroundColor: const Color(0xFF22D3EE),
                    padding: const EdgeInsets.symmetric(horizontal: 8),
                    minimumSize: Size.zero,
                    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  ),
                  onPressed: _openPresetsDialog,
                  icon: const Icon(Icons.bookmarks_outlined, size: 14),
                  label: const Text('Presets', style: TextStyle(fontSize: 11)),
                ),
                const SizedBox(width: 4),
                InkWell(
                  borderRadius: BorderRadius.circular(14),
                  onTap: () => setState(() => _snapToGrid = !_snapToGrid),
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 9,
                      vertical: 4,
                    ),
                    decoration: BoxDecoration(
                      color: _snapToGrid
                          ? const Color(0x2EA78BFA)
                          : const Color(0xFF1A1B24),
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(
                        color: _snapToGrid
                            ? const Color(0xFFA78BFA)
                            : const Color(0xFF2E303D),
                      ),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          Icons.grid_on,
                          size: 13,
                          color: _snapToGrid
                              ? const Color(0xFFC4B5FD)
                              : const Color(0xFF9CA3AF),
                        ),
                        const SizedBox(width: 4),
                        Text(
                          'Grid',
                          style: TextStyle(
                            color: _snapToGrid
                                ? Colors.white
                                : const Color(0xFF9CA3AF),
                            fontSize: 10.5,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(width: 4),
                PopupMenuButton<String>(
                  color: const Color(0xFF14151F),
                  onSelected: _handleResetAction,
                  itemBuilder: (_) => [
                    if (_selectedId != null)
                      PopupMenuItem(
                        value: 'selected',
                        child: Text(
                          'Reset ${_layout.friendlyNameFor(mode, _selectedId!)}',
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 12.5,
                          ),
                        ),
                      ),
                    const PopupMenuItem(
                      value: 'names',
                      child: Text(
                        'Reset All Custom Names (XYAB, etc.)',
                        style: TextStyle(
                          color: Color(0xFF22D3EE),
                          fontSize: 12.5,
                        ),
                      ),
                    ),
                    const PopupMenuItem(
                      value: 'all',
                      child: Text(
                        'Reset Entire Layout to Default',
                        style: TextStyle(
                          color: Color(0xFFEF4444),
                          fontSize: 12.5,
                        ),
                      ),
                    ),
                  ],
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 9,
                      vertical: 4,
                    ),
                    decoration: BoxDecoration(
                      color: const Color(0x1AEF4444),
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(color: const Color(0x66EF4444)),
                    ),
                    child: const Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          Icons.restart_alt,
                          size: 13,
                          color: Color(0xFFF87171),
                        ),
                        SizedBox(width: 4),
                        Text(
                          'Reset',
                          style: TextStyle(
                            color: Color(0xFFF87171),
                            fontSize: 10.5,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(width: 6),
                ElevatedButton(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: const Color(0xFFA78BFA),
                    foregroundColor: Colors.black,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 6,
                    ),
                    minimumSize: Size.zero,
                    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14),
                    ),
                  ),
                  onPressed: () async {
                    final mode = _settings.activeLayout;
                    if (_layout.activePreset(mode) != null) {
                      _layout.savePreset(
                        mode,
                        '',
                        tuning: _settings.tuningSnapshot(),
                        update: true,
                      );
                    }
                    await StorageService.saveLayout(_layout);
                    _syncLayoutNow();
                    if (mounted) {
                      setState(() {
                        _editMode = false;
                        _selectedId = null;
                      });
                    }
                  },
                  child: Text(
                    _layout.activePreset(_settings.activeLayout) == null
                        ? 'Done'
                        : 'Save preset',
                    style: const TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildSelectedInspector() {
    final id = _selectedId;
    if (id == null) return const SizedBox.shrink();
    final mode = _settings.activeLayout;
    final sel = _layout.placementForId(mode, id);
    if (sel == null) return const SizedBox.shrink();

    final custom = _layout
        .customListFor(mode)
        .where((item) => item.id == id)
        .firstOrNull;
    final isCustom = custom != null;
    final output = switch (custom?.kind) {
      CustomControlKind.button when mode == ControllerMode.racepad =>
        'vJoy Button ${custom!.targetCode + 1}',
      CustomControlKind.shortcut => 'ACC Keyboard',
      _ => null,
    };
    final hasEditableLabels =
        isCustom || LayoutConfig.labelKeysForControl(id).isNotEmpty;
    final canDelete = id != 'util_setup';
    final name = _layout.friendlyNameFor(mode, id);
    final renameText = id == 'face_buttons' ? 'Edit XYAB' : 'Rename';

    return Positioned(
      bottom: 8,
      left: 12,
      right: 12,
      child: Center(
        child: Container(
          constraints: const BoxConstraints(maxWidth: 740),
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
          decoration: BoxDecoration(
            color: const Color(0xF011121A),
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: const Color(0xFF2E303D), width: 1.2),
            boxShadow: const [
              BoxShadow(color: Color(0x66000000), blurRadius: 14),
            ],
          ),
          child: SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  name,
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                if (output != null)
                  Padding(
                    padding: const EdgeInsets.only(left: 6),
                    child: Text(
                      output,
                      style: const TextStyle(
                        color: Color(0xFFC4B5FD),
                        fontSize: 10,
                      ),
                    ),
                  ),
                const SizedBox(width: 6),
                Text(
                  '${(sel.xPct * 100).round()}%,${(sel.yPct * 100).round()}%',
                  style: const TextStyle(
                    color: Color(0xFF9CA3AF),
                    fontSize: 10,
                  ),
                ),
                const SizedBox(width: 6),
                _inspectorIconBtn(
                  Icons.keyboard_arrow_left,
                  () => _nudgeSelected(-0.01, 0),
                ),
                _inspectorIconBtn(
                  Icons.keyboard_arrow_up,
                  () => _nudgeSelected(0, -0.01),
                ),
                _inspectorIconBtn(
                  Icons.keyboard_arrow_down,
                  () => _nudgeSelected(0, 0.01),
                ),
                _inspectorIconBtn(
                  Icons.keyboard_arrow_right,
                  () => _nudgeSelected(0.01, 0),
                ),
                Container(
                  width: 1,
                  height: 16,
                  margin: const EdgeInsets.symmetric(horizontal: 6),
                  color: const Color(0xFF2E303D),
                ),
                _inspectorIconBtn(Icons.remove, () => _scaleSelected(-0.08)),
                InkWell(
                  borderRadius: BorderRadius.circular(8),
                  onTap: () => setState(() {
                    _layout.updatePlacementForId(
                      mode,
                      id,
                      sel.copyWith(scale: 1.0),
                    );
                  }),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 4),
                    child: Text(
                      '${(sel.scale * 100).round()}%',
                      style: const TextStyle(
                        color: Color(0xFFC4B5FD),
                        fontSize: 11,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ),
                _inspectorIconBtn(Icons.add, () => _scaleSelected(0.08)),
                if (hasEditableLabels) ...[
                  const SizedBox(width: 6),
                  InkWell(
                    borderRadius: BorderRadius.circular(12),
                    onTap: () => _editSelectedLabels(id),
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 9,
                        vertical: 4,
                      ),
                      decoration: BoxDecoration(
                        color: const Color(0x1F22D3EE),
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: const Color(0x6622D3EE)),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Icon(
                            Icons.edit_outlined,
                            size: 13,
                            color: Color(0xFF22D3EE),
                          ),
                          const SizedBox(width: 4),
                          Text(
                            renameText,
                            style: const TextStyle(
                              color: Color(0xFF22D3EE),
                              fontSize: 10.5,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
                const SizedBox(width: 4),
                _inspectorIconBtn(
                  Icons.restart_alt,
                  () => setState(() => _layout.resetControlToDefault(mode, id)),
                  color: const Color(0xFFFBBF24),
                ),
                if (canDelete)
                  _inspectorIconBtn(
                    isCustom
                        ? Icons.delete_outline
                        : Icons.visibility_off_outlined,
                    () => setState(() {
                      _layout.removeControl(mode, id);
                      _selectedId = null;
                    }),
                    color: const Color(0xFFEF4444),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _inspectorIconBtn(
    IconData icon,
    VoidCallback onTap, {
    Color color = Colors.white,
  }) {
    return InkWell(
      borderRadius: BorderRadius.circular(10),
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.all(4),
        child: Icon(icon, size: 16, color: color),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final placements = _layout.mapFor(_settings.activeLayout);
    final reference = _usesReferenceRacepad;
    return PopScope(
      canPop: !_locked,
      child: Scaffold(
        backgroundColor: reference
            ? Colors.black
            : _settings.v2Appearance
            ? const Color(0xFF161022)
            : const Color(0xFF0B0712),
        body: SafeArea(
          left: !reference,
          right: !reference,
          child: Column(
            children: [
              Expanded(
                child: LayoutBuilder(
                  builder: (context, constraints) {
                    if (reference) {
                      return Stack(
                        fit: StackFit.expand,
                        children: [
                          FittedBox(
                            fit: BoxFit.contain,
                            child: SizedBox.fromSize(
                              size: racepadCanvasSize,
                              child: Stack(
                                children: [
                                  if (_editMode)
                                    Positioned.fill(
                                      child: GestureDetector(
                                        behavior: HitTestBehavior.opaque,
                                        onTap: () =>
                                            setState(() => _selectedId = null),
                                        child: _snapToGrid
                                            ? CustomPaint(
                                                painter: _EditGridPainter(),
                                              )
                                            : null,
                                      ),
                                    ),
                                  ..._buildReferenceRacepad(placements),
                                  ..._buildCustomControls(racepadCanvasSize),
                                ],
                              ),
                            ),
                          ),
                          if (_editMode) _buildEditToolbar(placements),
                          if (_editMode) _buildSelectedInspector(),
                        ],
                      );
                    }
                    final size = Size(
                      constraints.maxWidth,
                      constraints.maxHeight,
                    );
                    final controls =
                        _settings.activeLayout == ControllerMode.gamepad
                        ? _buildGamepadControls(size, placements)
                        : _buildRacepadControls(size, placements);

                    return Stack(
                      fit: StackFit.expand,
                      children: [
                        if (_editMode)
                          Positioned.fill(
                            child: GestureDetector(
                              behavior: HitTestBehavior.translucent,
                              onTap: () => setState(() => _selectedId = null),
                              child: _snapToGrid
                                  ? IgnorePointer(
                                      child: CustomPaint(
                                        painter: _EditGridPainter(),
                                      ),
                                    )
                                  : const SizedBox.expand(),
                            ),
                          ),
                        if (_settings.v2Appearance)
                          Positioned.fill(
                            child: IgnorePointer(
                              child: DecoratedBox(
                                decoration: BoxDecoration(
                                  gradient: const LinearGradient(
                                    colors: [
                                      Color(0xFF251936),
                                      Color(0xFF100A19),
                                    ],
                                  ),
                                  border: Border.symmetric(
                                    horizontal: BorderSide(
                                      color: Color(0xFF9D75E3),
                                      width: 3,
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          ),
                        if (_settings.activeLayout == ControllerMode.racepad &&
                            _layout.usesAccWheel)
                          const IgnorePointer(
                            child: CustomPaint(painter: AccWheelFace()),
                          ),
                        ...controls,
                        ..._buildCustomControls(size),
                        if (_editMode) _buildEditToolbar(placements),
                        if (_editMode) _buildSelectedInspector(),
                      ],
                    );
                  },
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _AddControlDialog extends StatefulWidget {
  final List<String> hiddenBuiltIns;
  final bool showAccActions;
  final int? nextAccButton;
  final Set<int> usedShortcuts;
  final ValueChanged<String> onRestoreBuiltIn;
  final ValueChanged<CustomControlSpec> onAddCustom;

  const _AddControlDialog({
    required this.hiddenBuiltIns,
    required this.showAccActions,
    required this.nextAccButton,
    required this.usedShortcuts,
    required this.onRestoreBuiltIn,
    required this.onAddCustom,
  });

  @override
  State<_AddControlDialog> createState() => _AddControlDialogState();
}

class _AddControlDialogState extends State<_AddControlDialog> {
  final TextEditingController _labelCtrl = TextEditingController();
  CustomControlKind _kind = CustomControlKind.button;
  int _btnBit = BtnBit.lb;
  CustomSliderTarget _sliderTarget = CustomSliderTarget.speed;
  int _colorVal = 0xFFA78BFA;

  static final _btnOptions = <int, String>{
    BtnBit.gearUp: 'GEAR ^',
    BtnBit.gearDown: 'GEAR v',
    BtnBit.a: 'Button A',
    BtnBit.b: 'Button B',
    BtnBit.x: 'Button X',
    BtnBit.y: 'Button Y',
    BtnBit.lb: 'LB',
    BtnBit.rb: 'RB',
    BtnBit.l3: 'L3',
    BtnBit.r3: 'R3',
    BtnBit.start: 'START',
    BtnBit.back: 'BACK',
    BtnBit.lights: 'LIGHTS',
    BtnBit.horn: 'HORN',
    BtnBit.cam: 'CAM',
    BtnBit.dpadUp: 'D-pad Up',
    BtnBit.dpadDown: 'D-pad Down',
    BtnBit.dpadLeft: 'D-pad Left',
    BtnBit.dpadRight: 'D-pad Right',
    for (var bit = BtnBit.firstExtra; bit < BtnBit.count; bit++)
      bit: 'vJoy Button ${bit + 1}',
  };

  static const _sliderOptions = <CustomSliderTarget, String>{
    CustomSliderTarget.speed: 'SPEED (Throttle)',
    CustomSliderTarget.brake: 'BRAKE',
    CustomSliderTarget.clutch: 'CLUTCH',
    CustomSliderTarget.hBrake: 'H-BRAKE',
    CustomSliderTarget.axis0: 'Steering / LX',
    CustomSliderTarget.axis1: 'Left Stick Y',
    CustomSliderTarget.axis2: 'Right Stick X',
    CustomSliderTarget.axis3: 'Right Stick Y',
  };

  @override
  void dispose() {
    _labelCtrl.dispose();
    super.dispose();
  }

  Future<void> _addAccAction() async {
    final result = await showDialog<AccActionSelection>(
      context: context,
      builder: (_) => AccActionPicker(
        nextButton: widget.nextAccButton,
        usedShortcuts: widget.usedShortcuts,
      ),
    );
    if (!mounted || result == null) return;
    widget.onAddCustom(
      CustomControlSpec(
        id: 'custom_${DateTime.now().microsecondsSinceEpoch}',
        label: result.action.label,
        kind: result.shortcut
            ? CustomControlKind.shortcut
            : CustomControlKind.button,
        targetCode: result.shortcut
            ? result.action.slot
            : widget.nextAccButton!,
      ),
    );
    Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    return Dialog(
      backgroundColor: const Color(0xFF0E0E14),
      insetPadding: const EdgeInsets.symmetric(horizontal: 24, vertical: 10),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: const BorderSide(color: Color(0xFF2A2A34)),
      ),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 480),
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(18),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'Add or Restore Control',
                style: TextStyle(
                  color: Colors.white,
                  fontSize: 15,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: 12),
              if (widget.showAccActions) ...[
                OutlinedButton.icon(
                  onPressed: _addAccAction,
                  icon: const Icon(Icons.sports_motorsports_outlined),
                  label: const Text('ACC Actions'),
                ),
                const SizedBox(height: 8),
              ],
              if (widget.hiddenBuiltIns.isNotEmpty) ...[
                const Text(
                  'Restore Removed Controls:',
                  style: TextStyle(color: Color(0xFF9CA3AF), fontSize: 11),
                ),
                const SizedBox(height: 6),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: [
                    for (final id in widget.hiddenBuiltIns)
                      ActionChip(
                        label: Text(
                          id.replaceAll('_', ' '),
                          style: const TextStyle(fontSize: 11),
                        ),
                        onPressed: () {
                          widget.onRestoreBuiltIn(id);
                          Navigator.of(context).pop();
                        },
                      ),
                  ],
                ),
                const Divider(color: Color(0xFF282832)),
              ],
              TextField(
                controller: _labelCtrl,
                textCapitalization: TextCapitalization.characters,
                style: const TextStyle(color: Colors.white),
                decoration: const InputDecoration(
                  labelText: 'Button / Slider Name',
                  hintText: 'e.g. PIT, TC+, WIPERS, NITRO',
                  hintStyle: TextStyle(color: Color(0xFF6B7280)),
                  labelStyle: TextStyle(color: Color(0xFFA78BFA)),
                  filled: true,
                  fillColor: Color(0xFF07080C),
                  enabledBorder: OutlineInputBorder(
                    borderSide: BorderSide(color: Color(0xFF2A2A34)),
                  ),
                  focusedBorder: OutlineInputBorder(
                    borderSide: BorderSide(color: Color(0xFFA78BFA)),
                  ),
                ),
              ),
              const SizedBox(height: 10),
              Row(
                children: [
                  ChoiceChip(
                    label: const Text('Button'),
                    selected: _kind == CustomControlKind.button,
                    onSelected: (_) =>
                        setState(() => _kind = CustomControlKind.button),
                  ),
                  const SizedBox(width: 8),
                  ChoiceChip(
                    label: const Text('Analog Slider'),
                    selected: _kind == CustomControlKind.slider,
                    onSelected: (_) =>
                        setState(() => _kind = CustomControlKind.slider),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              InputDecorator(
                decoration: InputDecoration(
                  labelText: _kind == CustomControlKind.button
                      ? 'Mapped Action'
                      : 'Mapped Axis / Pedal',
                  labelStyle: const TextStyle(color: Color(0xFF9CA3AF)),
                  enabledBorder: const OutlineInputBorder(
                    borderSide: BorderSide(color: Color(0xFF2A2A34)),
                  ),
                  contentPadding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 4,
                  ),
                ),
                child: DropdownButtonHideUnderline(
                  child: DropdownButton<int>(
                    isExpanded: true,
                    value: _kind == CustomControlKind.button
                        ? _btnBit
                        : _sliderTarget.index,
                    dropdownColor: const Color(0xFF15151E),
                    style: const TextStyle(color: Colors.white),
                    items: _kind == CustomControlKind.button
                        ? _btnOptions.entries
                              .map(
                                (e) => DropdownMenuItem(
                                  value: e.key,
                                  child: Text(e.value),
                                ),
                              )
                              .toList()
                        : _sliderOptions.entries
                              .map(
                                (e) => DropdownMenuItem(
                                  value: e.key.index,
                                  child: Text(e.value),
                                ),
                              )
                              .toList(),
                    onChanged: (v) {
                      if (v == null) return;
                      setState(() {
                        if (_kind == CustomControlKind.button) {
                          _btnBit = v;
                        } else {
                          _sliderTarget = CustomSliderTarget.values[v];
                        }
                      });
                    },
                  ),
                ),
              ),
              const SizedBox(height: 10),
              Wrap(
                spacing: 8,
                children: [
                  for (final c in const [
                    0xFFA78BFA,
                    0xFF10B981,
                    0xFFEF4444,
                    0xFF22D3EE,
                    0xFFF59E0B,
                  ])
                    GestureDetector(
                      onTap: () => setState(() => _colorVal = c),
                      child: Container(
                        width: 24,
                        height: 24,
                        decoration: BoxDecoration(
                          color: Color(c),
                          shape: BoxShape.circle,
                          border: Border.all(
                            color: _colorVal == c
                                ? Colors.white
                                : Colors.transparent,
                            width: 2,
                          ),
                        ),
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 14),
              Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  TextButton(
                    onPressed: () => Navigator.of(context).pop(),
                    child: const Text('Cancel'),
                  ),
                  const SizedBox(width: 8),
                  ElevatedButton(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: const Color(0xFFA78BFA),
                      foregroundColor: Colors.black,
                    ),
                    onPressed: () {
                      final text = _labelCtrl.text.trim();
                      final fallbackName = _kind == CustomControlKind.button
                          ? (_btnOptions[_btnBit] ?? 'BTN')
                          : (_sliderOptions[_sliderTarget]?.split(' ').first ??
                                'SLD');
                      final id =
                          'custom_${DateTime.now().microsecondsSinceEpoch}';
                      final spec = CustomControlSpec(
                        id: id,
                        label: (text.isEmpty ? fallbackName : text)
                            .toUpperCase(),
                        kind: _kind,
                        targetCode: _kind == CustomControlKind.button
                            ? _btnBit
                            : _sliderTarget.index,
                        colorValue: _colorVal,
                        placement: WidgetPlacement(xPct: 0.5, yPct: 0.5),
                      );
                      widget.onAddCustom(spec);
                      Navigator.of(context).pop();
                    },
                    child: const Text('Add'),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _LayoutPresetsDialog extends StatefulWidget {
  final ControllerMode mode;
  final LayoutConfig layout;
  final ValueChanged<String> onSavePreset;
  final ValueChanged<String> onLoadPreset;
  final ValueChanged<String> onDeletePreset;

  const _LayoutPresetsDialog({
    required this.mode,
    required this.layout,
    required this.onSavePreset,
    required this.onLoadPreset,
    required this.onDeletePreset,
  });

  @override
  State<_LayoutPresetsDialog> createState() => _LayoutPresetsDialogState();
}

class _LayoutPresetsDialogState extends State<_LayoutPresetsDialog> {
  final TextEditingController _nameCtrl = TextEditingController();

  @override
  void dispose() {
    _nameCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final presets = widget.layout.savedPresets
        .where((p) => p.mode == widget.mode)
        .toList();
    return Dialog(
      backgroundColor: const Color(0xFF0E0E14),
      insetPadding: const EdgeInsets.symmetric(horizontal: 24, vertical: 10),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: const BorderSide(color: Color(0xFF2A2A34)),
      ),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 460),
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(18),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'Layout Presets',
                style: TextStyle(
                  color: Colors.white,
                  fontSize: 15,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _nameCtrl,
                      style: const TextStyle(color: Colors.white),
                      decoration: const InputDecoration(
                        labelText: 'New Preset Name',
                        hintText: 'e.g. ACC GT3, F1, ETS2',
                        hintStyle: TextStyle(color: Color(0xFF6B7280)),
                        labelStyle: TextStyle(color: Color(0xFFA78BFA)),
                        enabledBorder: OutlineInputBorder(
                          borderSide: BorderSide(color: Color(0xFF2A2A34)),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  ElevatedButton(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: const Color(0xFF10B981),
                      foregroundColor: Colors.black,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 16,
                      ),
                    ),
                    onPressed: () {
                      widget.onSavePreset(_nameCtrl.text.trim());
                      _nameCtrl.clear();
                      setState(() {});
                    },
                    child: const Text('Save'),
                  ),
                ],
              ),
              const SizedBox(height: 14),
              if (presets.isEmpty)
                const Text(
                  'No saved presets for this mode yet.',
                  style: TextStyle(color: Color(0xFF8E929E), fontSize: 12),
                )
              else
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    for (final p in presets)
                      InputChip(
                        label: Text(p.name),
                        onPressed: () {
                          widget.onLoadPreset(p.id);
                          Navigator.of(context).pop();
                        },
                        onDeleted: () {
                          widget.onDeletePreset(p.id);
                          setState(() {});
                        },
                      ),
                  ],
                ),
              const SizedBox(height: 12),
              Align(
                alignment: Alignment.centerRight,
                child: TextButton(
                  onPressed: () => Navigator.of(context).pop(),
                  child: const Text('Close'),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _RenameControlDialog extends StatefulWidget {
  final String initialLabel;
  final ValueChanged<String> onSave;

  const _RenameControlDialog({
    required this.initialLabel,
    required this.onSave,
  });

  @override
  State<_RenameControlDialog> createState() => _RenameControlDialogState();
}

class _RenameControlDialogState extends State<_RenameControlDialog> {
  late final TextEditingController _ctrl = TextEditingController(
    text: widget.initialLabel,
  );

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Dialog(
      backgroundColor: const Color(0xFF0E0E14),
      insetPadding: const EdgeInsets.symmetric(horizontal: 24, vertical: 10),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: const BorderSide(color: Color(0xFF2A2A34)),
      ),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 380),
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(18),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'Rename Control',
                style: TextStyle(
                  color: Colors.white,
                  fontSize: 15,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _ctrl,
                autofocus: true,
                textCapitalization: TextCapitalization.characters,
                style: const TextStyle(color: Colors.white),
                decoration: const InputDecoration(
                  labelText: 'Button / Slider Name',
                  labelStyle: TextStyle(color: Color(0xFFA78BFA)),
                  enabledBorder: OutlineInputBorder(
                    borderSide: BorderSide(color: Color(0xFF2A2A34)),
                  ),
                ),
              ),
              const SizedBox(height: 14),
              Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  TextButton(
                    onPressed: () => Navigator.of(context).pop(),
                    child: const Text('Cancel'),
                  ),
                  const SizedBox(width: 8),
                  ElevatedButton(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: const Color(0xFFA78BFA),
                      foregroundColor: Colors.black,
                    ),
                    onPressed: () {
                      final next = _ctrl.text.trim();
                      if (next.isNotEmpty) {
                        widget.onSave(next.toUpperCase());
                      }
                      Navigator.of(context).pop();
                    },
                    child: const Text('Save'),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _EditGridPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final minorPaint = Paint()
      ..color = const Color(0x14FFFFFF)
      ..strokeWidth = 1.0;
    final centerPaint = Paint()
      ..color = const Color(0x38A78BFA)
      ..strokeWidth = 1.2;

    for (var i = 1; i < 10; i++) {
      final frac = i / 10.0;
      final p = i == 5 ? centerPaint : minorPaint;
      canvas.drawLine(
        Offset(size.width * frac, 0),
        Offset(size.width * frac, size.height),
        p,
      );
      canvas.drawLine(
        Offset(0, size.height * frac),
        Offset(size.width, size.height * frac),
        p,
      );
    }
  }

  @override
  bool shouldRepaint(covariant _EditGridPainter oldDelegate) => false;
}

class _EditBuiltInLabelsDialog extends StatefulWidget {
  final String title;
  final List<String> keys;
  final Map<String, String> initialValues;
  final Map<String, String> defaults;
  final ValueChanged<Map<String, String>> onSave;
  final VoidCallback onResetDefaults;

  const _EditBuiltInLabelsDialog({
    required this.title,
    required this.keys,
    required this.initialValues,
    required this.defaults,
    required this.onSave,
    required this.onResetDefaults,
  });

  @override
  State<_EditBuiltInLabelsDialog> createState() =>
      _EditBuiltInLabelsDialogState();
}

class _EditBuiltInLabelsDialogState extends State<_EditBuiltInLabelsDialog> {
  late final Map<String, TextEditingController> _ctrls = {
    for (final k in widget.keys)
      k: TextEditingController(text: widget.initialValues[k] ?? ''),
  };

  static const _fieldTitles = <String, String>{
    'dpad_up': 'Up',
    'dpad_left': 'Left',
    'dpad_down': 'Down',
    'dpad_right': 'Right',
    'face_y': 'Top (Y)',
    'face_x': 'Left (X)',
    'face_a': 'Middle (A)',
    'face_b': 'Right (B)',
    'gear_down': 'Left (GEAR v)',
    'gear_up': 'Right (GEAR ^)',
    'menu_back': 'Left (BACK)',
    'menu_start': 'Right (START)',
    'trig_lt': 'Outer Left (LT)',
    'trig_lb': 'Inner Left (LB)',
    'trig_rb': 'Inner Right (RB)',
    'trig_rt': 'Outer Right (RT)',
  };

  @override
  void dispose() {
    for (final c in _ctrls.values) {
      c.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Dialog(
      backgroundColor: const Color(0xFF0E0E14),
      insetPadding: const EdgeInsets.symmetric(horizontal: 24, vertical: 10),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: const BorderSide(color: Color(0xFF2A2A34)),
      ),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 440),
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(18),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Edit Labels • ${widget.title}',
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 15,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: 12),
              for (final k in widget.keys) ...[
                TextField(
                  controller: _ctrls[k],
                  textCapitalization: TextCapitalization.characters,
                  style: const TextStyle(color: Colors.white, fontSize: 13),
                  decoration: InputDecoration(
                    labelText:
                        '${_fieldTitles[k] ?? 'Label'} (default: ${widget.defaults[k] ?? k})',
                    labelStyle: const TextStyle(
                      color: Color(0xFFA78BFA),
                      fontSize: 12,
                    ),
                    isDense: true,
                    enabledBorder: const OutlineInputBorder(
                      borderSide: BorderSide(color: Color(0xFF2A2A34)),
                    ),
                    focusedBorder: const OutlineInputBorder(
                      borderSide: BorderSide(color: Color(0xFFA78BFA)),
                    ),
                  ),
                ),
                const SizedBox(height: 10),
              ],
              const SizedBox(height: 6),
              Row(
                children: [
                  TextButton.icon(
                    onPressed: () {
                      widget.onResetDefaults();
                      Navigator.of(context).pop();
                    },
                    icon: const Icon(
                      Icons.restart_alt,
                      size: 16,
                      color: Color(0xFFF87171),
                    ),
                    label: const Text(
                      'Reset Default',
                      style: TextStyle(color: Color(0xFFF87171)),
                    ),
                  ),
                  const Spacer(),
                  TextButton(
                    onPressed: () => Navigator.of(context).pop(),
                    child: const Text('Cancel'),
                  ),
                  const SizedBox(width: 8),
                  ElevatedButton(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: const Color(0xFFA78BFA),
                      foregroundColor: Colors.black,
                    ),
                    onPressed: () {
                      final out = <String, String>{};
                      for (final k in widget.keys) {
                        out[k] = _ctrls[k]!.text.trim().toUpperCase();
                      }
                      widget.onSave(out);
                      Navigator.of(context).pop();
                    },
                    child: const Text('Save'),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
