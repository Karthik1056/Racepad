import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:racepad/models/controller_settings.dart';
import 'package:racepad/utils/racepad_motion.dart';
import 'package:racepad/widgets/acc_wheel.dart';
import 'package:racepad/widgets/gamepad_controls.dart';
import 'package:racepad/widgets/racepad_controls.dart';
import 'package:racepad/widgets/spring_pedal.dart';
import 'package:racepad/widgets/virtual_thumbstick.dart';

void main() {
  testWidgets(
    'SpringPedal emits 0 immediately on release while visual fill springs back and is interruptible',
    (tester) async {
      final settings = ControllerSettings(
        reversePedals: false,
        pedalDeadzonePct: 0,
        pedalSaturationPct: 100,
        hapticsEnabled: false,
      );
      int lastVal = -1;

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Center(
              child: SpringPedal(
                label: 'SPEED',
                accentColor: const Color(0xFF10B981),
                settings: settings,
                width: 100,
                height: 200,
                onChanged: (v) => lastVal = v,
              ),
            ),
          ),
        ),
      );

      final center = tester.getCenter(find.byType(SpringPedal));
      final finger = await tester.startGesture(center);
      await tester.pump();
      await finger.moveBy(const Offset(0, -80));
      await tester.pump();
      expect(lastVal, greaterThan(80));

      double fillHeightFactor() => tester
          .widget<FractionallySizedBox>(find.byType(FractionallySizedBox))
          .heightFactor!;

      expect(fillHeightFactor(), greaterThan(0.8));

      // Release: UDP value must immediately hit 0 while fill settles smoothly.
      await finger.up();
      await tester.pump();
      expect(lastVal, 0);
      expect(fillHeightFactor(), greaterThan(0.5));

      // Mid-return at ~70ms: still returning smoothly.
      await tester.pump(const Duration(milliseconds: 70));
      final midFactor = fillHeightFactor();
      expect(midFactor, greaterThan(0.0));
      expect(midFactor, lessThan(0.85));

      // Interrupt mid-return with a new press: immediately tracks 1:1 again.
      final interrupt = await tester.startGesture(center);
      await tester.pump();
      expect(lastVal, inInclusiveRange(45, 55));
      expect(fillHeightFactor(), closeTo(lastVal / 100.0, 0.02));
      await interrupt.up();

      // Finish return animation completely.
      await tester.pumpAndSettle();
      expect(lastVal, 0);
      expect(fillHeightFactor(), 0.0);
    },
  );

  testWidgets('SpringPedal collapses return motion under disableAnimations', (
    tester,
  ) async {
    final settings = ControllerSettings(
      reversePedals: false,
      pedalDeadzonePct: 0,
      pedalSaturationPct: 100,
      hapticsEnabled: false,
    );
    int lastVal = -1;

    await tester.pumpWidget(
      MediaQuery(
        data: const MediaQueryData(disableAnimations: true),
        child: MaterialApp(
          home: Scaffold(
            body: Center(
              child: SpringPedal(
                label: 'BRAKE',
                accentColor: const Color(0xFFEF4444),
                settings: settings,
                brake: true,
                width: 100,
                height: 200,
                onChanged: (v) => lastVal = v,
              ),
            ),
          ),
        ),
      ),
    );

    final finger = await tester.startGesture(
      tester.getCenter(find.byType(SpringPedal)),
    );
    await tester.pump();
    await finger.moveBy(const Offset(0, -60));
    await tester.pump();
    await finger.up();
    await tester.pump();

    expect(lastVal, 0);
    final box = tester.widget<FractionallySizedBox>(
      find.byType(FractionallySizedBox),
    );
    expect(box.heightFactor, 0.0);
  });

  testWidgets('Gear paddles compress and kick directionally without lag', (
    tester,
  ) async {
    var pressed = false;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Center(
            child: MultiTouchHoldButton(
              width: 94,
              height: 36,
              borderRadius: BorderRadius.circular(18),
              haptics: false,
              shiftDirection: 1,
              onStateChanged: (v) => pressed = v,
              child: const Text('GEAR ^'),
            ),
          ),
        ),
      ),
    );

    final finger = await tester.startGesture(
      tester.getCenter(find.byType(MultiTouchHoldButton)),
    );
    await tester.pump();
    expect(pressed, isTrue);
    expect(
      tester.widget<AnimatedScale>(find.byType(AnimatedScale)).scale,
      0.95,
    );
    expect(
      tester.widget<AnimatedSlide>(find.byType(AnimatedSlide)).offset,
      const Offset(0, -0.10),
    );

    await finger.up();
    await tester.pumpAndSettle();
    expect(pressed, isFalse);
    expect(tester.widget<AnimatedScale>(find.byType(AnimatedScale)).scale, 1.0);
  });

  testWidgets('TelemetryDash animates gear changes cleanly', (tester) async {
    Widget buildDash(int gear, {bool shiftLight = false}) => MaterialApp(
      home: Center(
        child: TelemetryDash(
          diameter: 140,
          gear: gear,
          rpm: 6800,
          shiftRpm: 7500,
          shiftLight: shiftLight,
          angle: 12,
          maxAngle: 450,
        ),
      ),
    );

    await tester.pumpWidget(buildDash(2));
    expect(find.text('2'), findsOneWidget);

    await tester.pumpWidget(buildDash(3, shiftLight: true));
    await tester.pump(const Duration(milliseconds: 50));
    expect(find.text('3'), findsOneWidget);
    await tester.pumpAndSettle();
    expect(find.text('2'), findsNothing);
    expect(find.text('3'), findsOneWidget);
  });

  testWidgets(
    'Connection status pills transition idle -> connecting -> connected',
    (tester) async {
      Widget buildRef({required bool streaming, required bool connected}) =>
          MaterialApp(
            home: Scaffold(
              body: Center(
                child: ReferenceStatusPill(
                  streaming: streaming,
                  connected: connected,
                  ip: '192.168.1.50',
                  pcName: 'RIG-PC',
                  pingMs: 4,
                  onTap: () {},
                ),
              ),
            ),
          );

      await tester.pumpWidget(buildRef(streaming: false, connected: false));
      expect(find.text('CONNECT'), findsOneWidget);

      await tester.pumpWidget(buildRef(streaming: true, connected: false));
      await tester.pump(const Duration(milliseconds: 100));
      expect(find.text('CONNECTING • 192.168.1.50'), findsOneWidget);

      await tester.pumpWidget(buildRef(streaming: true, connected: true));
      await tester.pumpAndSettle();
      expect(find.text('CONNECTED • RIG-PC • 4ms'), findsOneWidget);
    },
  );

  testWidgets('VirtualThumbstick snaps output to 0 immediately on release', (
    tester,
  ) async {
    int lastX = -1;
    int lastY = -1;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Center(
            child: VirtualThumbstick(
              label: 'LS',
              deadzonePct: 0,
              onChanged: (x, y) {
                lastX = x;
                lastY = y;
              },
            ),
          ),
        ),
      ),
    );

    final center = tester.getCenter(find.byType(VirtualThumbstick));
    final finger = await tester.startGesture(center);
    await tester.pump();
    await finger.moveBy(const Offset(40, 0));
    await tester.pump();
    expect(lastX, greaterThan(10000));

    await finger.up();
    await tester.pump();
    expect(lastX, 0);
    expect(lastY, 0);
    await tester.pumpAndSettle();
  });

  test('RacepadMotion sheetRoute exits faster than it enters', () {
    final route = RacepadMotion.sheetRoute<void>((_) => const SizedBox());
    expect(
      route.reverseTransitionDuration.inMilliseconds,
      lessThan(route.transitionDuration.inMilliseconds),
    );
  });
}
