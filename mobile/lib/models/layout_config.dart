import 'dart:convert';

import 'input_state.dart';

enum CustomControlKind { button, slider, shortcut }

enum CustomSliderTarget {
  hBrake,
  clutch,
  brake,
  speed,
  axis0,
  axis1,
  axis2,
  axis3,
}

/// Normalized center position, uniform scale, and visibility for one control.
class WidgetPlacement {
  double xPct; // Center X in [0.05..0.95]
  double yPct; // Center Y in [0.06..0.94]
  double scale; // Uniform scale in [0.60..1.60]
  bool visible;
  final bool joined;

  WidgetPlacement({
    required double xPct,
    required double yPct,
    double scale = 1.0,
    this.visible = true,
    this.joined = false,
  }) : xPct = xPct.clamp(0.05, 0.95),
       yPct = yPct.clamp(0.06, 0.94),
       scale = scale.clamp(0.60, 1.60);

  WidgetPlacement copyWith({
    double? xPct,
    double? yPct,
    double? scale,
    bool? visible,
    bool? joined,
  }) {
    return WidgetPlacement(
      xPct: xPct ?? this.xPct,
      yPct: yPct ?? this.yPct,
      scale: scale ?? this.scale,
      visible: visible ?? this.visible,
      joined: joined ?? this.joined,
    );
  }

  Map<String, dynamic> toJson() => {
    'x': xPct,
    'y': yPct,
    's': scale,
    'v': visible,
    if (joined) 'joined': true,
  };

  factory WidgetPlacement.fromJson(Map<String, dynamic> json) {
    return WidgetPlacement(
      xPct: (json['x'] as num?)?.toDouble() ?? 0.5,
      yPct: (json['y'] as num?)?.toDouble() ?? 0.5,
      scale: (json['s'] as num?)?.toDouble() ?? 1.0,
      visible: (json['v'] as bool?) ?? true,
      joined: json['joined'] == true,
    );
  }
}

/// User-added custom button or analog slider in the layout editor.
class CustomControlSpec {
  final String id;
  String label;
  final CustomControlKind kind;
  final int targetCode; // Button bit, slider index, or ACC shortcut slot.
  final int colorValue;
  WidgetPlacement placement;

  CustomControlSpec({
    required this.id,
    required this.label,
    required this.kind,
    required this.targetCode,
    this.colorValue = 0xFFA78BFA,
    WidgetPlacement? placement,
  }) : placement = placement ?? WidgetPlacement(xPct: 0.5, yPct: 0.5);

  CustomControlSpec copy() => CustomControlSpec(
    id: id,
    label: label,
    kind: kind,
    targetCode: targetCode,
    colorValue: colorValue,
    placement: placement.copyWith(),
  );

  Map<String, dynamic> toJson() => {
    'id': id,
    'label': label,
    'kind': kind.name,
    'target': targetCode,
    'color': colorValue,
    'p': placement.toJson(),
  };

  factory CustomControlSpec.fromJson(Map<String, dynamic> json) {
    return CustomControlSpec(
      id: (json['id'] as String?) ?? 'custom_0',
      label: (json['label'] as String?) ?? 'BTN',
      kind: switch (json['kind']) {
        'slider' => CustomControlKind.slider,
        'shortcut' => CustomControlKind.shortcut,
        _ => CustomControlKind.button,
      },
      targetCode: (json['target'] as num?)?.toInt() ?? 0,
      colorValue: (json['color'] as num?)?.toInt() ?? 0xFFA78BFA,
      placement: json['p'] is Map<String, dynamic>
          ? WidgetPlacement.fromJson(json['p'] as Map<String, dynamic>)
          : WidgetPlacement(xPct: 0.5, yPct: 0.5),
    );
  }
}

/// Named saved layout preset storing built-in placements, labels, and custom controls.
class SavedLayoutPreset {
  final String id;
  final String name;
  final ControllerMode mode;
  final Map<String, WidgetPlacement> placements;
  final List<CustomControlSpec> customs;
  final Map<String, String> labels;

  final Map<String, dynamic> tuning;

  SavedLayoutPreset({
    this.tuning = const {},
    required this.id,
    required this.name,
    required this.mode,
    required this.placements,
    required this.customs,
    Map<String, String>? labels,
  }) : labels = labels ?? {};

  Map<String, dynamic> toJson() => {
    'id': id,
    'name': name,
    'mode': mode.name,
    if (tuning.isNotEmpty) 'tuning': tuning,
    'placements': placements.map((k, v) => MapEntry(k, v.toJson())),
    'customs': customs.map((c) => c.toJson()).toList(),
    if (labels.isNotEmpty) 'labels': labels,
  };

  factory SavedLayoutPreset.fromJson(Map<String, dynamic> json) {
    final mode = json['mode'] == 'gamepad'
        ? ControllerMode.gamepad
        : ControllerMode.racepad;
    final pMap = <String, WidgetPlacement>{};
    if (json['placements'] is Map<String, dynamic>) {
      (json['placements'] as Map<String, dynamic>).forEach((k, v) {
        if (v is Map<String, dynamic>) pMap[k] = WidgetPlacement.fromJson(v);
      });
    }
    final cList = <CustomControlSpec>[];
    if (json['customs'] is List) {
      for (final item in json['customs'] as List) {
        if (item is Map<String, dynamic>) {
          cList.add(CustomControlSpec.fromJson(item));
        }
      }
    }
    final lMap = <String, String>{};
    if (json['labels'] is Map<String, dynamic>) {
      (json['labels'] as Map<String, dynamic>).forEach((k, v) {
        if (v is String && v.trim().isNotEmpty) lMap[k] = v;
      });
    }
    return SavedLayoutPreset(
      id: (json['id'] as String?) ?? 'preset_0',
      name: (json['name'] as String?) ?? 'Preset',
      mode: mode,
      tuning: json['tuning'] is Map<String, dynamic>
          ? json['tuning']
          : const {},
      placements: pMap,
      customs: cList,
      labels: lMap,
    );
  }
}

/// Manages customizable positions, sizes, visibility, labels, added controls, and presets.
class LayoutConfig {
  final Map<String, WidgetPlacement> racepad;
  final Map<String, WidgetPlacement> gamepad;
  final List<CustomControlSpec> customRacepad;
  final List<CustomControlSpec> customGamepad;
  final Map<String, String> racepadLabels;
  final Map<String, String> gamepadLabels;
  final List<SavedLayoutPreset> savedPresets;
  final Map<ControllerMode, String> _activePresets = {};

  SavedLayoutPreset? activePreset(ControllerMode mode) {
    for (final preset in savedPresets) {
      if (preset.mode == mode && preset.id == _activePresets[mode]) {
        return preset;
      }
    }
    return null;
  }

  static const accPresetId = 'builtin_acc_wheel_round';
  static const _previousAccPresetIds = {'builtin_acc', 'builtin_acc_wheel'};

  bool get shiftersJoined => racepad['gear_shifters']?.joined ?? false;

  void setShiftersJoined(bool joined) {
    final pair = racepad['gear_shifters'];
    if (pair != null) racepad['gear_shifters'] = pair.copyWith(joined: joined);
  }

  bool get usesAccWheel =>
      customRacepad.any((control) => control.id.startsWith('acc_wheel_'));

  void installAccPreset() {
    if (savedPresets.any((preset) => preset.id == accPresetId)) return;
    final placements = defaultRacepad();
    for (final placement in placements.values) {
      placement.visible = false;
    }
    void show(String id, double x, double y, [double scale = 1]) {
      placements[id] = WidgetPlacement(xPct: x, yPct: y, scale: scale);
    }

    show('power_recenter', .235, .07, .60);
    show('steering_arc', .50, .23);
    show('pedal_brake', .075, .62);
    show('pedal_speed', .925, .62);
    show('pedal_clutch', .665, .90);
    show('util_setup', .765, .91, .72);

    const pearl = 0xFFE3EAFF;
    const cyan = 0xFF7BDAFA;
    const amber = 0xFFFFD178;
    const green = 0xFF8AE4AA;
    const violet = 0xFFC8A2F4;
    const red = 0xFFFF8C9B;
    const orange = 0xFFFFB080;
    const controls = [
      ('DOWN', BtnBit.gearDown, .095, .205, violet),
      ('UP', BtnBit.gearUp, .905, .205, violet),
      ('TC -', BtnBit.a, .35, .49, cyan),
      ('TC +', BtnBit.b, .45, .49, cyan),
      ('BIAS -', BtnBit.x, .55, .49, amber),
      ('BIAS +', BtnBit.y, .65, .49, amber),
      ('ABS -', BtnBit.lb, .35, .69, green),
      ('ABS +', BtnBit.rb, .45, .69, green),
      ('MAP -', BtnBit.l3, .55, .69, violet),
      ('MAP +', BtnBit.r3, .65, .69, violet),
      ('PIT LIM', BtnBit.start, .755, .23, amber),
      ('IGNITION', BtnBit.back, .245, .23, green),
      ('STARTER', BtnBit.horn, .245, .41, red),
      ('WIPERS', BtnBit.cam, .245, .59, violet),
      ('LIGHTS', BtnBit.lights, .755, .41, pearl),
      ('FLASH', BtnBit.dpadUp, .755, .59, cyan),
      ('RAIN', BtnBit.dpadDown, .755, .77, orange),
      ('LOOK BACK', BtnBit.dpadLeft, .245, .77, pearl),
      ('MFD', BtnBit.dpadRight, .50, .895, violet),
    ];
    savedPresets.add(
      SavedLayoutPreset(
        id: accPresetId,
        name: 'Assetto Corsa Competizione Wheel',
        mode: ControllerMode.racepad,
        placements: placements,
        labels: const {'pedal_speed': 'THROTTLE'},
        tuning:
            _previousAccPresetIds.contains(
              activePreset(ControllerMode.racepad)?.id,
            )
            ? activePreset(ControllerMode.racepad)!.tuning
            : const {},
        customs: [
          for (final (label, bit, x, y, color) in controls)
            CustomControlSpec(
              id: 'acc_wheel_$bit',
              label: label,
              kind: CustomControlKind.button,
              targetCode: bit,
              colorValue: color,
              placement: WidgetPlacement(xPct: x, yPct: y),
            ),
        ],
      ),
    );
  }

  LayoutConfig({
    Map<String, WidgetPlacement>? racepad,
    Map<String, WidgetPlacement>? gamepad,
    List<CustomControlSpec>? customRacepad,
    List<CustomControlSpec>? customGamepad,
    Map<String, String>? racepadLabels,
    Map<String, String>? gamepadLabels,
    List<SavedLayoutPreset>? savedPresets,
  }) : racepad = racepad ?? defaultRacepad(),
       gamepad = gamepad ?? defaultGamepad(),
       customRacepad = customRacepad ?? [],
       customGamepad = customGamepad ?? [],
       racepadLabels = racepadLabels ?? {},
       gamepadLabels = gamepadLabels ?? {},
       savedPresets = savedPresets ?? [];

  static const Map<String, String> defaultLabels = {
    'dpad_up': '↑',
    'dpad_left': '←',
    'dpad_down': '↓',
    'dpad_right': '→',
    'face_y': 'Y',
    'face_x': 'X',
    'face_a': 'A',
    'face_b': 'B',
    'gear_down': 'GEAR  v',
    'gear_up': 'GEAR  ^',
    'menu_back': 'BACK',
    'menu_start': 'START',
    'trig_lt': 'LT',
    'trig_lb': 'LB',
    'trig_rb': 'RB',
    'trig_rt': 'RT',
    'pedal_hbrake': 'H-BRAKE',
    'pedal_clutch': 'CLUTCH',
    'pedal_brake': 'BRAKE',
    'pedal_speed': 'SPEED',
    'util_lights': 'LIGHTS',
    'util_horn': 'HORN',
    'util_cam': 'CAM',
    'util_setup': 'SETUP',
    'lock_badge': 'GAMEPAD',
    'left_stick': 'LS',
    'right_stick': 'RS',
  };

  static const Map<String, String> controlDisplayNames = {
    'power_recenter': 'Power / Recenter',
    'status_pill': 'Status Pill',
    'gear_shifters': 'Gear Shifters',
    'gear_down': 'Downshift',
    'gear_up': 'Upshift',
    'menu_buttons': 'Back / Start',
    'triggers_left': 'LT / LB',
    'triggers_right': 'RB / RT',
    'pedal_hbrake': 'H-Brake Pedal',
    'pedal_clutch': 'Clutch Pedal',
    'pedal_brake': 'Brake Pedal',
    'pedal_speed': 'Speed Pedal',
    'steering_arc': 'Telemetry Dash',
    'left_stick': 'Left Stick',
    'right_stick': 'Right Stick',
    'dpad': 'D-Pad',
    'face_buttons': 'Y / X / A / B',
    'lock_badge': 'Telemetry Dash',
    'util_lights': 'Lights',
    'util_horn': 'Horn',
    'util_cam': 'Camera',
    'util_setup': 'Setup',
  };

  static List<String> labelKeysForControl(String controlId) {
    switch (controlId) {
      case 'dpad':
        return const ['dpad_up', 'dpad_left', 'dpad_down', 'dpad_right'];
      case 'face_buttons':
        return const ['face_y', 'face_x', 'face_a', 'face_b'];
      case 'gear_shifters':
        return const ['gear_down', 'gear_up'];
      case 'menu_buttons':
        return const ['menu_back', 'menu_start'];
      case 'triggers_left':
        return const ['trig_lt', 'trig_lb'];
      case 'triggers_right':
        return const ['trig_rb', 'trig_rt'];
      default:
        return defaultLabels.containsKey(controlId) ? [controlId] : const [];
    }
  }

  static Map<String, WidgetPlacement> _legacyRacepad() => {
    'power_recenter': WidgetPlacement(xPct: 0.175, yPct: 0.085),
    'status_pill': WidgetPlacement(xPct: 0.50, yPct: 0.085),
    'gear_shifters': WidgetPlacement(xPct: 0.825, yPct: 0.085),
    'pedal_hbrake': WidgetPlacement(xPct: 0.105, yPct: 0.445),
    'pedal_clutch': WidgetPlacement(xPct: 0.245, yPct: 0.445),
    'steering_arc': WidgetPlacement(xPct: 0.50, yPct: 0.41),
    'pedal_brake': WidgetPlacement(xPct: 0.755, yPct: 0.445),
    'pedal_speed': WidgetPlacement(xPct: 0.895, yPct: 0.445),
    'util_lights': WidgetPlacement(xPct: 0.085, yPct: 0.865),
    'util_horn': WidgetPlacement(xPct: 0.175, yPct: 0.865),
    'dpad': WidgetPlacement(xPct: 0.345, yPct: 0.815),
    'face_buttons': WidgetPlacement(xPct: 0.655, yPct: 0.815),
    'util_cam': WidgetPlacement(xPct: 0.825, yPct: 0.865),
    'util_setup': WidgetPlacement(xPct: 0.915, yPct: 0.865),
  };

  static Map<String, WidgetPlacement> defaultRacepad() => {
    'power_recenter': WidgetPlacement(xPct: 368.5 / 2340, yPct: 99 / 1080),
    'status_pill': WidgetPlacement(xPct: .5, yPct: 99 / 1080),
    'gear_shifters': WidgetPlacement(
      xPct: 1971.5 / 2340,
      yPct: 99 / 1080,
      joined: true,
    ),
    'pedal_brake': WidgetPlacement(xPct: 223 / 2340, yPct: 526 / 1080),
    'pedal_clutch': WidgetPlacement(xPct: 514 / 2340, yPct: 526 / 1080),
    'steering_arc': WidgetPlacement(xPct: .5, yPct: 504 / 1080),
    'pedal_speed': WidgetPlacement(xPct: 1826 / 2340, yPct: 526 / 1080),
    'pedal_hbrake': WidgetPlacement(xPct: 2117 / 2340, yPct: 526 / 1080),
    'util_lights': WidgetPlacement(xPct: 179 / 2340, yPct: 961.5 / 1080),
    'util_horn': WidgetPlacement(xPct: 368 / 2340, yPct: 961.5 / 1080),
    'dpad': WidgetPlacement(xPct: 755 / 2340, yPct: 877.5 / 1080),
    'face_buttons': WidgetPlacement(xPct: 1585 / 2340, yPct: 877.5 / 1080),
    'util_cam': WidgetPlacement(xPct: 1972 / 2340, yPct: 961.5 / 1080),
    'util_setup': WidgetPlacement(xPct: 2161 / 2340, yPct: 961.5 / 1080),
  };

  static Map<String, WidgetPlacement> defaultGamepad() => {
    'power_recenter': WidgetPlacement(xPct: 0.16, yPct: 0.085),
    'status_pill': WidgetPlacement(xPct: 0.50, yPct: 0.085),
    'menu_buttons': WidgetPlacement(xPct: 0.84, yPct: 0.085),
    'triggers_left': WidgetPlacement(xPct: 0.15, yPct: 0.25),
    'triggers_right': WidgetPlacement(xPct: 0.85, yPct: 0.25),
    'left_stick': WidgetPlacement(xPct: 0.15, yPct: 0.57),
    'dpad': WidgetPlacement(xPct: 0.36, yPct: 0.77),
    'lock_badge': WidgetPlacement(xPct: 0.50, yPct: 0.42),
    'face_buttons': WidgetPlacement(xPct: 0.64, yPct: 0.77),
    'right_stick': WidgetPlacement(xPct: 0.85, yPct: 0.57),
    'util_setup': WidgetPlacement(xPct: 0.50, yPct: 0.84),
  };

  Map<String, WidgetPlacement> mapFor(ControllerMode mode) =>
      mode == ControllerMode.gamepad ? gamepad : racepad;

  List<CustomControlSpec> customListFor(ControllerMode mode) =>
      mode == ControllerMode.gamepad ? customGamepad : customRacepad;

  /// Reserve the original inputs for built-ins, including ones restored later.
  List<int> availableAccButtons() {
    final used = customRacepad
        .where((control) => control.kind == CustomControlKind.button)
        .map((control) => control.targetCode)
        .toSet();
    return [
      for (var bit = BtnBit.firstExtra; bit < BtnBit.count; bit++)
        if (!used.contains(bit)) bit,
      for (final bit in [BtnBit.lb, BtnBit.rb, BtnBit.l3, BtnBit.r3])
        if (!used.contains(bit)) bit,
    ];
  }

  Map<String, String> labelsFor(ControllerMode mode) =>
      mode == ControllerMode.gamepad ? gamepadLabels : racepadLabels;

  String labelFor(ControllerMode mode, String key) {
    final custom = labelsFor(mode)[key];
    if (custom != null && custom.trim().isNotEmpty) return custom;
    return defaultLabels[key] ?? key;
  }

  void setLabel(ControllerMode mode, String key, String value) {
    final clean = value.trim();
    final def = defaultLabels[key];
    final map = labelsFor(mode);
    if (clean.isEmpty || (def != null && clean == def)) {
      map.remove(key);
    } else {
      map[key] = clean;
    }
  }

  void resetLabelsForControl(ControllerMode mode, String controlId) {
    final map = labelsFor(mode);
    for (final key in labelKeysForControl(controlId)) {
      map.remove(key);
    }
  }

  void resetAllLabels(ControllerMode mode) {
    labelsFor(mode).clear();
  }

  String friendlyNameFor(ControllerMode mode, String id) {
    for (final c in customListFor(mode)) {
      if (c.id == id) return c.label;
    }
    return controlDisplayNames[id] ?? id;
  }

  WidgetPlacement? placementForId(ControllerMode mode, String id) {
    final builtIn = mapFor(mode)[id];
    if (builtIn != null) return builtIn;
    if (_isPaddle(mode, id)) {
      final pair = racepad['gear_shifters'];
      final pedalId = id == 'gear_down' ? 'pedal_brake' : 'pedal_speed';
      final pedal = racepad[pedalId] ?? defaultRacepad()[pedalId]!;
      return WidgetPlacement(
        visible: pair?.visible ?? true,
        xPct: pedal.xPct,
        yPct: (pedal.yPct - .36).clamp(.06, .94).toDouble(),
      );
    }
    for (final c in customListFor(mode)) {
      if (c.id == id) return c.placement;
    }
    return null;
  }

  bool _isPaddle(ControllerMode mode, String id) =>
      mode == ControllerMode.racepad && (id == 'gear_down' || id == 'gear_up');

  void updatePlacementForId(
    ControllerMode mode,
    String id,
    WidgetPlacement next,
  ) {
    final builtIns = mapFor(mode);
    if (builtIns.containsKey(id) || _isPaddle(mode, id)) {
      builtIns[id] = next;
      return;
    }
    for (final c in customListFor(mode)) {
      if (c.id == id) {
        c.placement = next;
        return;
      }
    }
  }

  /// Hides a built-in control (except Setup) or deletes a custom added control.
  bool removeControl(ControllerMode mode, String id) {
    if (id == 'util_setup') return false;
    final builtIns = mapFor(mode);
    if (builtIns.containsKey(id) || _isPaddle(mode, id)) {
      builtIns[id] = placementForId(mode, id)!.copyWith(visible: false);
      return true;
    }
    final customs = customListFor(mode);
    final before = customs.length;
    customs.removeWhere((c) => c.id == id);
    return customs.length < before;
  }

  void restoreBuiltIn(ControllerMode mode, String id) {
    final builtIns = mapFor(mode);
    final cur = builtIns[id];
    if (cur != null) {
      builtIns[id] = cur.copyWith(visible: true);
    }
  }

  List<String> hiddenBuiltIns(ControllerMode mode) {
    return mapFor(mode).entries
        .where((e) => !e.value.visible)
        .map((e) => e.key)
        .toList();
  }

  void addCustomControl(ControllerMode mode, CustomControlSpec spec) {
    customListFor(mode).add(spec);
  }

  SavedLayoutPreset savePreset(
    ControllerMode mode,
    String name, {
    Map<String, dynamic> tuning = const {},
    bool update = false,
  }) {
    final previous = update ? activePreset(mode) : null;
    final clonedPlacements = mapFor(mode)
        .map((k, v) => MapEntry(k, v.copyWith()));
    final clonedCustoms = customListFor(mode).map((c) => c.copy()).toList();
    final preset = SavedLayoutPreset(
      id: previous?.id ?? 'preset_${DateTime.now().microsecondsSinceEpoch}',
      name:
          previous?.name ??
          (name.trim().isEmpty
              ? 'Layout ${savedPresets.length + 1}'
              : name.trim()),
      mode: mode,
      tuning: Map.of(tuning),
      placements: clonedPlacements,
      customs: clonedCustoms,
      labels: Map<String, String>.from(labelsFor(mode)),
    );
    if (previous == null) {
      savedPresets.add(preset);
    } else {
      savedPresets[savedPresets.indexOf(previous)] = preset;
    }
    _activePresets[mode] = preset.id;
    return preset;
  }

  bool loadPreset(String presetId) {
    SavedLayoutPreset? found;
    for (final p in savedPresets) {
      if (p.id == presetId) {
        found = p;
        break;
      }
    }
    if (found == null) return false;
    _activePresets[found.mode] = found.id;
    final targetMap = mapFor(found.mode);
    final defaults = found.mode == ControllerMode.gamepad
        ? defaultGamepad()
        : defaultRacepad();
    targetMap
      ..clear()
      ..addAll(defaults);
    found.placements.forEach((k, v) {
      targetMap[k] = v.copyWith();
    });
    customListFor(found.mode)
      ..clear()
      ..addAll(found.customs.map((c) => c.copy()));
    labelsFor(found.mode)
      ..clear()
      ..addAll(found.labels);
    return true;
  }

  void deletePreset(String presetId) {
    _activePresets.removeWhere((_, id) => id == presetId);
    savedPresets.removeWhere((p) => p.id == presetId);
  }

  void resetControlToDefault(ControllerMode mode, String id) {
    final defaults = mode == ControllerMode.gamepad
        ? defaultGamepad()
        : defaultRacepad();
    final defP = defaults[id];
    if (_isPaddle(mode, id)) {
      racepad.remove(id);
    } else if (defP != null) {
      mapFor(mode)[id] = defP.copyWith(
        joined: id == 'gear_shifters' && shiftersJoined,
      );
    }
    resetLabelsForControl(mode, id);
  }

  void resetMode(ControllerMode mode) {
    _activePresets.remove(mode);
    if (mode == ControllerMode.gamepad) {
      gamepad
        ..clear()
        ..addAll(defaultGamepad());
      customGamepad.clear();
      gamepadLabels.clear();
    } else {
      racepad
        ..clear()
        ..addAll(defaultRacepad());
      customRacepad.clear();
      racepadLabels.clear();
    }
  }

  String encodeModeForSync(ControllerMode mode) => jsonEncode({
    'builtIn': mapFor(mode).map((k, v) => MapEntry(k, v.toJson())),
    if (labelsFor(mode).isNotEmpty) 'labels': labelsFor(mode),
    'custom': customListFor(mode)
        .map(
          (c) => {
            'id': c.id,
            'label': c.label,
            'kind': c.kind.name,
            'target': c.targetCode,
            'color': c.colorValue,
            'x': c.placement.xPct,
            'y': c.placement.yPct,
            's': c.placement.scale,
            'v': c.placement.visible,
          },
        )
        .toList(),
  });

  String encode() => jsonEncode({
    'racepadLayoutVersion': 2,
    'racepad': racepad.map((k, v) => MapEntry(k, v.toJson())),
    'gamepad': gamepad.map((k, v) => MapEntry(k, v.toJson())),
    'customRacepad': customRacepad.map((c) => c.toJson()).toList(),
    'customGamepad': customGamepad.map((c) => c.toJson()).toList(),
    if (racepadLabels.isNotEmpty) 'racepadLabels': racepadLabels,
    if (gamepadLabels.isNotEmpty) 'gamepadLabels': gamepadLabels,
    'activePresets': _activePresets.map((mode, id) => MapEntry(mode.name, id)),
    'presets': savedPresets.map((p) => p.toJson()).toList(),
  });

  static LayoutConfig decode(String raw) {
    try {
      final map = jsonDecode(raw) as Map<String, dynamic>;
      final rp = defaultRacepad();
      final gp = defaultGamepad();
      final crp = <CustomControlSpec>[];
      final cgp = <CustomControlSpec>[];
      final rpLabels = <String, String>{};
      final gpLabels = <String, String>{};
      final presets = <SavedLayoutPreset>[];

      final savedRacepad = map['racepad'];
      if (savedRacepad is Map<String, dynamic>) {
        final oldDefaults = _legacyRacepad();
        final migrate =
            map['racepadLayoutVersion'] == null &&
            (map['activePresets'] is! Map ||
                map['activePresets']['racepad'] == null);
        savedRacepad.forEach((k, v) {
          if (v is! Map<String, dynamic>) return;
          final saved = WidgetPlacement.fromJson(v);
          final old = oldDefaults[k];
          if (migrate &&
              old != null &&
              saved.xPct == old.xPct &&
              saved.yPct == old.yPct &&
              saved.scale == 1 &&
              saved.visible &&
              (!saved.joined || k == 'gear_shifters') &&
              (k != 'gear_shifters' ||
                  saved.joined ||
                  (!savedRacepad.containsKey('gear_down') &&
                      !savedRacepad.containsKey('gear_up')))) {
            return;
          }
          rp[k] = saved;
        });
      }
      if (map['gamepad'] is Map<String, dynamic>) {
        (map['gamepad'] as Map<String, dynamic>).forEach((k, v) {
          if (v is Map<String, dynamic>) gp[k] = WidgetPlacement.fromJson(v);
        });
      }
      if (map['customRacepad'] is List) {
        for (final item in map['customRacepad'] as List) {
          if (item is Map<String, dynamic>) {
            crp.add(CustomControlSpec.fromJson(item));
          }
        }
      }
      if (map['customGamepad'] is List) {
        for (final item in map['customGamepad'] as List) {
          if (item is Map<String, dynamic>) {
            cgp.add(CustomControlSpec.fromJson(item));
          }
        }
      }
      if (map['racepadLabels'] is Map<String, dynamic>) {
        (map['racepadLabels'] as Map<String, dynamic>).forEach((k, v) {
          if (v is String && v.trim().isNotEmpty) rpLabels[k] = v;
        });
      }
      if (map['gamepadLabels'] is Map<String, dynamic>) {
        (map['gamepadLabels'] as Map<String, dynamic>).forEach((k, v) {
          if (v is String && v.trim().isNotEmpty) gpLabels[k] = v;
        });
      }
      if (map['presets'] is List) {
        for (final item in map['presets'] as List) {
          if (item is Map<String, dynamic>) {
            presets.add(SavedLayoutPreset.fromJson(item));
          }
        }
      }
      final layout = LayoutConfig(
        racepad: rp,
        gamepad: gp,
        customRacepad: crp,
        customGamepad: cgp,
        racepadLabels: rpLabels,
        gamepadLabels: gpLabels,
        savedPresets: presets,
      );
      final active = map['activePresets'];
      if (active is Map<String, dynamic>) {
        for (final preset in presets) {
          if (active[preset.mode.name] == preset.id) {
            layout._activePresets[preset.mode] = preset.id;
          }
        }
      }
      if (_previousAccPresetIds.contains(
            layout.activePreset(ControllerMode.racepad)?.id,
          ) &&
          !layout.savedPresets.any((preset) => preset.id == accPresetId)) {
        layout.installAccPreset();
        layout.loadPreset(accPresetId);
      }
      return layout;
    } catch (_) {
      return LayoutConfig();
    }
  }
}
