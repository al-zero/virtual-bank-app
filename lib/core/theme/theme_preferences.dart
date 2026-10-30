import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Reads and writes the chosen appearance (light, dark or follow the system).
class ThemePreferences {
  ThemePreferences(this._prefs);

  static const _key = 'theme_mode';
  final SharedPreferences _prefs;

  ThemeMode load() {
    switch (_prefs.getString(_key)) {
      case 'light':
        return ThemeMode.light;
      case 'dark':
        return ThemeMode.dark;
      default:
        return ThemeMode.system;
    }
  }

  Future<void> save(ThemeMode mode) => _prefs.setString(_key, mode.name);
}
