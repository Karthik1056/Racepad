import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'screens/controller_screen.dart';
import 'services/storage_service.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await SystemChrome.setPreferredOrientations([
    DeviceOrientation.landscapeLeft,
    DeviceOrientation.landscapeRight,
  ]);
  await SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky);

  final settings = await StorageService.loadSettings();
  final layout = await StorageService.loadLayout();

  runApp(
    MaterialApp(
      debugShowCheckedModeBanner: false,
      title: 'Racepad',
      theme: ThemeData.dark(useMaterial3: true).copyWith(
        scaffoldBackgroundColor: const Color(0xFF040406),
        colorScheme: const ColorScheme.dark(
          primary: Color(0xFFA78BFA),
          surface: Color(0xFF0A0A0E),
        ),
      ),
      home: ControllerScreen(
        initialSettings: settings,
        initialLayout: layout,
      ),
    ),
  );
}
