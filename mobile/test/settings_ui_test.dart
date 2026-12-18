import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:racepad/models/controller_settings.dart';
import 'package:racepad/models/input_state.dart';
import 'package:racepad/models/layout_config.dart';
import 'package:racepad/screens/setup_modal.dart';
import 'package:racepad/utils/racepad_motion.dart';
import 'package:racepad/widgets/spring_pedal.dart';

Widget _buildHarness({
  required Size size,
  bool disableAnimations = false,
  ControllerSettings? settings,
  LayoutConfig? layout,
  double rawDeg = 12.0,
  VoidCallback? onRecenter,
  VoidCallback? onEnterEditLayout,
  ValueChanged<ControllerMode>? onResetLayout,
  ValueChanged<bool>? onSetShiftersJoined,
  void Function(String, ControllerSettings, bool)? onSaveLayoutPreset,
  VoidCallback? onInstallAccPreset,
  ValueChanged<String>? onLoadLayoutPreset,
  ValueChanged<String>? onDeleteLayoutPreset,
  ValueChanged<ControllerSettings>? onApply,
}) {
  return MediaQuery(
    data: MediaQueryData(size: size, disableAnimations: disableAnimations),
    child: MaterialApp(
      home: Navigator(
        onGenerateRoute: (_) => RacepadMotion.sheetRoute(
          (_) => SetupModal(
            settings: settings ?? ControllerSettings(hapticsEnabled: false),
            layout: layout ?? LayoutConfig(),
            rawDeg: rawDeg,
            onRecenter: onRecenter ?? () {},
            onEnterEditLayout: onEnterEditLayout ?? () {},
            onResetLayout: onResetLayout ?? (_) {},
            onSetShiftersJoined: onSetShiftersJoined ?? (_) {},
            onSaveLayoutPreset: onSaveLayoutPreset ?? (_, _, _) {},
            onInstallAccPreset: onInstallAccPreset ?? () {},
            onLoadLayoutPreset: onLoadLayoutPreset ?? (_) {},
            onDeleteLayoutPreset: onDeleteLayoutPreset ?? (_) {},
            onApply: onApply ?? (_) {},
          ),
        ),
      ),
    ),
  );
}

void main() {
  testWidgets(
    'SetupModal renders landscape NavigationRail and switches all 4 panes without overflow',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(800, 360));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      await tester.pumpWidget(_buildHarness(size: const Size(800, 360)));
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
      expect(find.text('PC Companion link'), findsOneWidget);
      expect(find.text('Connection'), findsOneWidget);
      expect(find.text('Layout'), findsOneWidget);
      expect(find.text('Steering'), findsOneWidget);
      expect(find.text('Pedals & Feel'), findsOneWidget);

      await tester.tap(find.text('Layout'));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(find.text('On-screen controls'), findsOneWidget);
      expect(find.text('Open Layout Editor'), findsOneWidget);

      final steeringTab = find.text('Steering');
      await tester.ensureVisible(steeringTab);
      await tester.pumpAndSettle();
      await tester.tap(steeringTab);
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(find.text('Live steering calibration'), findsOneWidget);
      expect(find.text('12°'), findsOneWidget);

      await tester.tap(find.text('Pedals & Feel'));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(find.text('Live pedal test deck'), findsOneWidget);
      expect(find.byType(SpringPedal), findsNWidgets(2));
    },
  );

  testWidgets(
    'SetupModal switches to top tabs on compact width and honors disableAnimations',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(400, 700));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      await tester.pumpWidget(
        _buildHarness(size: const Size(400, 700), disableAnimations: true),
      );
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
      expect(find.text('PC Companion link'), findsOneWidget);

      final steeringTab = find.text('Steering');
      await tester.ensureVisible(steeringTab);
      await tester.pumpAndSettle();
      await tester.tap(steeringTab);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 90));
      expect(find.text('Live steering calibration'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'Connection edits persist through Save and update ControllerSettings',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(800, 360));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      ControllerSettings? applied;
      await tester.pumpWidget(
        MaterialApp(
          home: Builder(
            builder: (context) => Scaffold(
              body: TextButton(
                onPressed: () {
                  Navigator.of(context).push(
                    RacepadMotion.sheetRoute(
                      (_) => SetupModal(
                        settings: ControllerSettings(
                          pcIp: '192.168.1.50',
                          port: 5555,
                          pollingRateHz: 60,
                        ),
                        layout: LayoutConfig(),
                        rawDeg: 0,
                        onRecenter: () {},
                        onEnterEditLayout: () {},
                        onResetLayout: (_) {},
                        onSetShiftersJoined: (_) {},
                        onSaveLayoutPreset: (_, _, _) {},
                        onInstallAccPreset: () {},
                        onLoadLayoutPreset: (_) {},
                        onDeleteLayoutPreset: (_) {},
                        onApply: (next) => applied = next,
                      ),
                    ),
                  );
                },
                child: const Text('Open'),
              ),
            ),
          ),
        ),
      );

      await tester.tap(find.text('Open'));
      await tester.pumpAndSettle();

      await tester.enterText(
        find.widgetWithText(TextField, 'PC IP address'),
        '10.0.0.42',
      );
      await tester.enterText(
        find.widgetWithText(TextField, 'UDP port'),
        '7777',
      );

      final hz120 = find.text('120 Hz');
      final paneScrollable = find.byType(ListView).last;
      await tester.drag(paneScrollable, const Offset(0, -220));
      await tester.pumpAndSettle();
      await tester.drag(paneScrollable, const Offset(0, -220));
      await tester.pumpAndSettle();
      await tester.tap(hz120);
      await tester.pumpAndSettle();

      await tester.tap(find.text('Save'));
      await tester.pumpAndSettle();

      expect(applied, isNotNull);
      expect(applied!.pcIp, '10.0.0.42');
      expect(applied!.port, 7777);
      expect(applied!.pollingRateHz, 120);
      expect(find.text('Open'), findsOneWidget);
    },
  );

  testWidgets(
    'Pedals pane animates haptic chips and live BRAKE test pedal responds and resets on release',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(800, 480));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      await tester.pumpWidget(
        _buildHarness(
          size: const Size(800, 480),
          settings: ControllerSettings(
            hapticsEnabled: false,
            reversePedals: false,
            pedalDeadzonePct: 0,
            pedalSaturationPct: 100,
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.text('Pedals & Feel'));
      await tester.pumpAndSettle();

      // Drag BRAKE test deck pedal upward and confirm live readout + release reset.
      final brakePedal = find.widgetWithText(SpringPedal, 'BRAKE');
      expect(brakePedal, findsOneWidget);
      final center = tester.getCenter(brakePedal);
      final gesture = await tester.startGesture(center);
      await tester.pump();
      await gesture.moveBy(const Offset(0, -60));
      await tester.pump();
      expect(find.text('Brake 0%'), findsNothing);
      await gesture.up();
      await tester.pumpAndSettle();
      expect(find.text('Brake 0%'), findsOneWidget);

      // Scroll down to Haptics & screen and toggle Haptic feedback.
      final hapticsTitle = find.text('Haptic feedback');
      await tester.scrollUntilVisible(
        hapticsTitle,
        240,
        scrollable: find.byType(Scrollable).last,
      );
      await tester.pumpAndSettle();

      expect(find.text('0° Center Tick'), findsNothing);
      await tester.tap(hapticsTitle);
      await tester.pumpAndSettle();
      expect(find.text('0° Center Tick'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'Layout pane opens editor and submits Save as New preset dialog cleanly',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(800, 360));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      String? savedName;
      bool editOpened = false;

      await tester.pumpWidget(
        _buildHarness(
          size: const Size(800, 360),
          onSaveLayoutPreset: (name, _, _) => savedName = name,
          onEnterEditLayout: () => editOpened = true,
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.text('Layout'));
      await tester.pumpAndSettle();

      await tester.tap(find.text('Save as New'));
      await tester.pumpAndSettle();

      expect(find.text('Save layout preset'), findsOneWidget);
      await tester.enterText(
        find.widgetWithText(TextField, 'Preset name'),
        'Spa GT3',
      );
      await tester.tap(
        find.descendant(
          of: find.byType(Dialog),
          matching: find.widgetWithText(FilledButton, 'Save'),
        ),
      );
      await tester.pumpAndSettle();
      expect(savedName, 'Spa GT3');
      expect(tester.takeException(), isNull);

      await tester.tap(find.text('Open Layout Editor'));
      await tester.pumpAndSettle();
      expect(editOpened, isTrue);
    },
  );
}
