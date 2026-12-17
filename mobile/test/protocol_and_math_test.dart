import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:racepad/models/controller_settings.dart';
import 'package:racepad/models/input_state.dart';
import 'package:racepad/models/layout_config.dart';
import 'package:racepad/utils/tuning_math.dart';
import 'package:racepad/widgets/spring_pedal.dart';
import 'package:racepad/widgets/acc_wheel.dart';
import 'package:racepad/widgets/editable_control.dart';

void main() {
  test('vJoy buttons 20 and 32 use the existing 24-byte frame', () {
    final input = InputState()
      ..setButton(BtnBit.a, true)
      ..setButton(BtnBit.firstExtra, true)
      ..setButton(BtnBit.count - 1, true);
    final frame = PacketEncoder.encodeFrame(input);
    expect(frame.length, 24);
    expect(
      ByteData.sublistView(frame).getUint32(20, Endian.little),
      0x80080040,
    );
    input.setButton(BtnBit.count - 1, false);
    expect(input.buttonsMask, 0x00080040);
  });

  test('shortcut states are separate and survive both 32-bit boundaries', () {
    final input = InputState()
      ..setShortcut(0, true)
      ..setShortcut(31, true)
      ..setShortcut(32, true)
      ..setShortcut(63, true);
    expect(PacketEncoder.encodeShortcuts(input, 0x12345678), [
      0x54,
      0x52,
      1,
      0,
      0x78,
      0x56,
      0x34,
      0x12,
      1,
      0,
      0,
      0x80,
      1,
      0,
      0,
      0x80,
    ]);
    expect(input.buttonsMask, 0);
    input.resetInputs();
    expect(input.shortcutMaskLow, 0);
    expect(input.shortcutMaskHigh, 0);
  });

  test('ACC layout saves independent button and keyboard bindings', () {
    final layout = LayoutConfig();
    expect(layout.availableAccButtons().first, BtnBit.firstExtra);
    for (final (kind, target) in [
      (CustomControlKind.button, BtnBit.firstExtra),
      (CustomControlKind.shortcut, 19),
    ]) {
      layout.addCustomControl(
        ControllerMode.racepad,
        CustomControlSpec(
          id: 'test_${kind.name}',
          label: kind.name,
          kind: kind,
          targetCode: target,
        ),
      );
    }
    final decoded = LayoutConfig.decode(layout.encode());
    expect(decoded.availableAccButtons().first, BtnBit.firstExtra + 1);
    expect(decoded.customRacepad.last.kind, CustomControlKind.shortcut);
    expect(decoded.customRacepad.last.targetCode, 19);
  });

  testWidgets('round dash displays gear, RPM and signed steering angle', (
    tester,
  ) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Center(
          child: TelemetryDash(
            diameter: 150,
            gear: 4,
            rpm: 7400,
            shiftRpm: 7600,
            shiftLight: false,
            angle: -24,
            maxAngle: 450,
          ),
        ),
      ),
    );

    expect(find.text('4'), findsOneWidget);
    expect(find.text('7400'), findsOneWidget);
    expect(find.text('-24\u00b0'), findsOneWidget);
    expect(tester.getSize(find.byType(TelemetryDash)), const Size.square(150));
    final container = tester.widget<Container>(
      find
          .descendant(
            of: find.byType(TelemetryDash),
            matching: find.byType(Container),
          )
          .first,
    );
    expect((container.decoration! as BoxDecoration).shape, BoxShape.circle);
  });

  group('PacketEncoder', () {
    test('encodes 24-byte RP01 frame matching Python struct spec', () {
      final state = InputState()
        ..mode = ControllerMode.racepad
        ..seq = 42
        ..axis0 = -16384
        ..axis3 = 32767
        ..hBrake = 10
        ..clutch = 55
        ..brake = 25
        ..speed = 99;
      state.setButton(BtnBit.gearUp, true);
      state.setButton(BtnBit.a, true);

      final bytes = PacketEncoder.encodeFrame(state);
      expect(bytes.length, 24);

      final bd = ByteData.sublistView(bytes);
      expect(bd.getUint16(0, Endian.little), 0x5250);
      expect(bd.getUint8(2), 1);
      expect(bd.getUint8(3), 0);
      expect(bd.getUint32(4, Endian.little), 42);
      expect(bd.getInt16(8, Endian.little), -16384);
      expect(bd.getInt16(14, Endian.little), 32767);
      expect(bd.getUint8(16), 10);
      expect(bd.getUint8(17), 55);
      expect(bd.getUint8(18), 25);
      expect(bd.getUint8(19), 99);
      expect(
        bd.getUint32(20, Endian.little),
        (1 << BtnBit.gearUp) | (1 << BtnBit.a),
      );
    });

    test('encodes and decodes 8-byte ping reply', () {
      final ping = PacketEncoder.encodePing(123456);
      expect(ping.length, 8);
      expect(PacketEncoder.decodePingReplyMillis(ping), 123456);

      final disc = PacketEncoder.encodeDiscover();
      expect(disc.length, 4);

      final layoutBytes = PacketEncoder.encodeLayout(
        ControllerMode.racepad,
        '{"builtIn":{}}',
      );
      expect(layoutBytes.length, greaterThan(4));
      expect(
        ByteData.sublistView(layoutBytes).getUint16(0, Endian.little),
        0x5253,
      );
    });
  });

  group('TuningMath', () {
    test('applies deadzone continuity, saturation, gamma, and smoothing', () {
      final settings = ControllerSettings(
        steeringLockDeg: 900,
        physicalMaxTiltDeg: 90,
        steeringDeadzonePct: 10,
        steeringSaturationPct: 90,
        steeringGamma: 2.0,
        steeringSmoothingPct: 0,
      );

      // Inside 10% deadzone (9 deg of 90) -> 0
      final dzRes = TuningMath.processSteering(
        rawDeg: 5.0,
        prevNorm: 0.0,
        settings: settings,
      );
      expect(dzRes.norm, 0.0);
      expect(dzRes.displayDeg, 0.0);

      // At >=90% saturation (81 deg of 90) -> full lock (450 deg)
      final fullRes = TuningMath.processSteering(
        rawDeg: 81.0,
        prevNorm: 0.0,
        settings: settings,
      );
      expect(fullRes.norm, closeTo(1.0, 1e-5));
      expect(fullRes.displayDeg, closeTo(450.0, 1e-3));
    });

    test('pedal deadzone and progressive curve behave cleanly', () {
      final settings = ControllerSettings(
        pedalDeadzonePct: 5,
        pedalSaturationPct: 95,
        pedalCurve: PedalCurveType.linear,
      );
      expect(TuningMath.processPedalRatio(0.03, settings), 0);
      expect(TuningMath.processPedalRatio(0.96, settings), 100);
    });
  });

  test('brake tuning overrides the shared pedal response independently', () {
    final settings = ControllerSettings.decode(
      ControllerSettings(
        pedalDeadzonePct: 0,
        brakeDeadzonePct: 10,
        brakeSaturationPct: 80,
        brakeCurve: PedalCurveType.progressive,
        relativeThrottle: true,
        relativeBrake: true,
      ).encode(),
    );

    expect(TuningMath.processPedalRatio(.08, settings, brake: true), 0);
    expect(TuningMath.processPedalRatio(.08, settings), 8);
    expect(TuningMath.processPedalRatio(.45, settings, brake: true), 37);
    expect(TuningMath.processPedalRatio(.8, settings, brake: true), 100);
    expect(settings.relativeThrottle, isTrue);
    expect(settings.relativeBrake, isTrue);
    expect(
      ControllerSettings.decode('{"relativeThrottle":true}').relativeBrake,
      isFalse,
    );
  });

  test(
    'maximum brake output scales pedal travel independently of throttle',
    () {
      final settings = ControllerSettings.decode(
        ControllerSettings(
          pedalDeadzonePct: 0,
          brakeSaturationPct: 100,
          brakeCurve: PedalCurveType.linear,
          maxBrakePct: 70,
        ).encode(),
      );
      expect(TuningMath.processPedalRatio(0, settings, brake: true), 0);
      expect(TuningMath.processPedalRatio(.5, settings, brake: true), 35);
      expect(TuningMath.processPedalRatio(1, settings, brake: true), 70);
      expect(TuningMath.processPedalRatio(1, settings), 100);
      expect(ControllerSettings.decode('{}').maxBrakePct, 100);
    },
  );

  test('ACC controls are distinct and preset updates survive restart', () {
    const mode = ControllerMode.racepad;
    final layout = LayoutConfig();
    layout.installAccPreset();
    layout.installAccPreset();
    expect(layout.savedPresets, hasLength(1));
    expect(layout.loadPreset(LayoutConfig.accPresetId), isTrue);
    expect(layout.racepad['dpad']!.visible, isFalse);
    expect(layout.racepad['steering_arc']!.visible, isTrue);
    expect(layout.racepad['pedal_brake']!.xPct, lessThan(.5));
    expect(layout.racepad['pedal_speed']!.xPct, greaterThan(.5));
    expect(
      layout.customRacepad.map((button) => button.targetCode).toSet(),
      hasLength(19),
    );
    expect(
      layout.customRacepad.map((button) => button.targetCode),
      everyElement(inInclusiveRange(0, 18)),
    );

    final restored = LayoutConfig.decode(layout.encode());
    expect(restored.activePreset(mode)?.id, LayoutConfig.accPresetId);
    restored.customRacepad.first.label = 'DOWNSHIFT';
    final updated = restored.savePreset(
      mode,
      '',
      update: true,
      tuning: {'relativeThrottle': true},
    );
    expect(updated.id, LayoutConfig.accPresetId);
    expect(restored.savedPresets, hasLength(1));
    restored.resetMode(mode);
    expect(restored.loadPreset(updated.id), isTrue);
    expect(restored.customRacepad.first.label, 'DOWNSHIFT');
    expect(restored.activePreset(mode)?.tuning['relativeThrottle'], isTrue);

    restored.savePreset(mode, 'Copy');
    expect(restored.savedPresets, hasLength(2));
    expect(restored.activePreset(mode)?.name, 'Copy');
  });

  group('LayoutConfig', () {
    test(
      'clamps bounds, serializes, removes/adds controls, and resets defaults',
      () {
        final cfg = LayoutConfig();
        cfg.racepad['pedal_speed'] = WidgetPlacement(
          xPct: 2.0,
          yPct: -1.0,
          scale: 3.0,
        );
        expect(cfg.racepad['pedal_speed']!.xPct, 0.95);
        expect(cfg.racepad['pedal_speed']!.yPct, 0.06);
        expect(cfg.racepad['pedal_speed']!.scale, 1.60);

        // Remove built-in control (Setup remains protected)
        expect(
          cfg.removeControl(ControllerMode.racepad, 'util_setup'),
          isFalse,
        );
        expect(cfg.removeControl(ControllerMode.racepad, 'util_horn'), isTrue);
        expect(
          cfg.hiddenBuiltIns(ControllerMode.racepad),
          contains('util_horn'),
        );

        // Add custom slider
        cfg.addCustomControl(
          ControllerMode.racepad,
          CustomControlSpec(
            id: 'custom_1',
            label: 'BOOST',
            kind: CustomControlKind.slider,
            targetCode: CustomSliderTarget.speed.index,
          ),
        );

        final decoded = LayoutConfig.decode(cfg.encode());
        expect(decoded.racepad['pedal_speed']!.xPct, 0.95);
        expect(decoded.racepad['util_horn']!.visible, isFalse);
        expect(decoded.customRacepad.length, 1);
        expect(decoded.customRacepad.first.label, 'BOOST');

        decoded.resetMode(ControllerMode.racepad);
        expect(decoded.racepad['pedal_speed']!.xPct, closeTo(0.895, 1e-5));
        expect(decoded.racepad['util_horn']!.visible, isTrue);
        expect(decoded.customRacepad, isEmpty);

        // Save, serialize, load, and delete named layout preset
        decoded.racepad['pedal_speed'] = WidgetPlacement(
          xPct: 0.72,
          yPct: 0.50,
          scale: 1.2,
        );
        final preset = decoded.savePreset(ControllerMode.racepad, 'ACC GT3');
        final withPreset = LayoutConfig.decode(decoded.encode());
        expect(withPreset.savedPresets.length, 1);
        expect(withPreset.savedPresets.first.name, 'ACC GT3');

        withPreset.resetMode(ControllerMode.racepad);
        expect(withPreset.loadPreset(preset.id), isTrue);
        expect(withPreset.racepad['pedal_speed']!.xPct, closeTo(0.72, 1e-5));
        withPreset.deletePreset(preset.id);
        expect(withPreset.savedPresets, isEmpty);
      },
    );

    test(
      'edits built-in XYAB labels, syncs them, and resets back to defaults',
      () {
        final cfg = LayoutConfig();
        cfg.setLabel(ControllerMode.racepad, 'face_y', 'DRS');
        cfg.setLabel(ControllerMode.racepad, 'face_x', 'PIT');
        cfg.setLabel(ControllerMode.racepad, 'face_a', 'MAP');
        cfg.setLabel(ControllerMode.racepad, 'face_b', 'FLASH');
        cfg.setLabel(ControllerMode.racepad, 'pedal_speed', 'GAS');

        expect(cfg.labelFor(ControllerMode.racepad, 'face_y'), 'DRS');
        expect(cfg.labelFor(ControllerMode.racepad, 'pedal_speed'), 'GAS');
        expect(cfg.encodeModeForSync(ControllerMode.racepad), contains('DRS'));

        final decoded = LayoutConfig.decode(cfg.encode());
        expect(decoded.labelFor(ControllerMode.racepad, 'face_y'), 'DRS');
        expect(decoded.labelFor(ControllerMode.racepad, 'face_b'), 'FLASH');
        expect(decoded.labelFor(ControllerMode.racepad, 'pedal_speed'), 'GAS');

        // Reset only XYAB cluster labels keeps pedal_speed custom label
        decoded.resetLabelsForControl(ControllerMode.racepad, 'face_buttons');
        expect(decoded.labelFor(ControllerMode.racepad, 'face_y'), 'Y');
        expect(decoded.labelFor(ControllerMode.racepad, 'face_x'), 'X');
        expect(decoded.labelFor(ControllerMode.racepad, 'face_a'), 'A');
        expect(decoded.labelFor(ControllerMode.racepad, 'face_b'), 'B');
        expect(decoded.labelFor(ControllerMode.racepad, 'pedal_speed'), 'GAS');

        // Full reset restores everything to defaults
        decoded.resetMode(ControllerMode.racepad);
        expect(
          decoded.labelFor(ControllerMode.racepad, 'pedal_speed'),
          'SPEED',
        );
      },
    );
  });

  testWidgets(
    'SpringPedal defaults to reverse pull-down and supports standard slide-up',
    (tester) async {
      int lastVal = -1;
      final reverseSettings = ControllerSettings(
        pedalDeadzonePct: 0,
        pedalSaturationPct: 100,
        hapticsEnabled: false,
      );
      expect(reverseSettings.reversePedals, isTrue);

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Center(
              child: SpringPedal(
                label: 'SPEED',
                accentColor: Colors.green,
                settings: reverseSettings,
                width: 100,
                height: 200,
                onChanged: (v) => lastVal = v,
              ),
            ),
          ),
        ),
      );

      final center = tester.getCenter(find.byType(SpringPedal));
      final g1 = await tester.startGesture(center);
      await tester.pump();
      expect(lastVal, inInclusiveRange(45, 55));

      // Pulling down increases value toward 100 in reverse mode
      await g1.moveBy(const Offset(0, 80));
      await tester.pump();
      expect(lastVal, greaterThan(80));
      await g1.up();
      await tester.pump();
      expect(lastVal, 0);

      // Standard mode: sliding up increases value
      final normalSettings = ControllerSettings(
        reversePedals: false,
        pedalDeadzonePct: 0,
        pedalSaturationPct: 100,
        hapticsEnabled: false,
      );
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Center(
              child: SpringPedal(
                label: 'SPEED',
                accentColor: Colors.green,
                settings: normalSettings,
                width: 100,
                height: 200,
                onChanged: (v) => lastVal = v,
              ),
            ),
          ),
        ),
      );
      final g2 = await tester.startGesture(center);
      await tester.pump();
      await g2.moveBy(const Offset(0, -80));
      await tester.pump();
      expect(lastVal, greaterThan(80));
      await g2.up();
      await tester.pump();
      expect(lastVal, 0);
    },
  );
  testWidgets('positioned brake and relative throttle track separate touches', (
    tester,
  ) async {
    final settings = ControllerSettings(
      pedalDeadzonePct: 0,
      hapticsEnabled: false,
    );
    var brake = 0;
    var throttle = 0;
    Widget pedal({required bool isBrake, required double x}) => EditableControl(
      id: isBrake ? 'brake' : 'throttle',
      canvasSize: const Size(400, 300),
      placement: WidgetPlacement(xPct: x, yPct: .50),
      editMode: false,
      selected: false,
      snapToGrid: false,
      onSelect: () {},
      onChanged: (_) {},
      child: SpringPedal(
        label: isBrake ? 'BRAKE' : 'THROTTLE',
        accentColor: Colors.green,
        settings: settings,
        brake: isBrake,
        relative: !isBrake,
        height: 200,
        onChanged: (value) {
          if (isBrake) {
            brake = value;
          } else {
            throttle = value;
          }
        },
      ),
    );

    await tester.pumpWidget(
      MaterialApp(
        home: Center(
          child: SizedBox(
            width: 400,
            height: 300,
            child: Stack(
              children: [
                pedal(isBrake: true, x: .25),
                pedal(isBrake: false, x: .75),
              ],
            ),
          ),
        ),
      ),
    );

    final pedals = find.byType(SpringPedal);
    final brakeFinger = await tester.startGesture(
      tester.getCenter(pedals.first) - const Offset(10, 50),
    );
    final throttleFinger = await tester.startGesture(
      tester.getCenter(pedals.last) - const Offset(10, 50),
    );
    expect(brake, 25);
    expect(throttle, 0);
    await brakeFinger.moveBy(const Offset(0, -20));
    await throttleFinger.moveBy(const Offset(0, 20));
    expect(brake, 15);
    expect(throttle, 10);
    await throttleFinger.up();
    expect(throttle, 0);
    expect(brake, 15);
    await brakeFinger.up();
    expect(brake, 0);
  });
}
