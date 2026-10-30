import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:virtual_bank_app/core/theme/theme_preferences.dart';

/// Holds the current [ThemeMode]. The saved value is loaded when the cubit is created at start-up.
class ThemeCubit extends Cubit<ThemeMode> {
  ThemeCubit(this._preferences) : super(_preferences.load());

  final ThemePreferences _preferences;

  Future<void> setMode(ThemeMode mode) async {
    emit(mode);
    await _preferences.save(mode);
  }
}
