import 'package:shared_preferences/shared_preferences.dart';
import '../models/controller_settings.dart';
import '../models/layout_config.dart';

/// Persists controller tuning settings and custom control placements locally.
class StorageService {
  static const _settingsKey = 'racepad_settings_v1';
  static const _layoutKey = 'racepad_layout_v1';

  static Future<ControllerSettings> loadSettings() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_settingsKey);
    if (raw == null) return ControllerSettings();
    return ControllerSettings.decode(raw);
  }

  static Future<void> saveSettings(ControllerSettings settings) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_settingsKey, settings.encode());
  }

  static Future<LayoutConfig> loadLayout() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_layoutKey);
    if (raw == null) return LayoutConfig();
    return LayoutConfig.decode(raw);
  }

  static Future<void> saveLayout(LayoutConfig layout) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_layoutKey, layout.encode());
  }
}
