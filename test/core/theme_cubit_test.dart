import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:virtual_bank_app/core/theme/theme_cubit.dart';
import 'package:virtual_bank_app/core/theme/theme_preferences.dart';

void main() {
  test('defaults to system when nothing is saved', () async {
    SharedPreferences.setMockInitialValues({});
    final cubit = ThemeCubit(ThemePreferences(await SharedPreferences.getInstance()));
    expect(cubit.state, ThemeMode.system);
    await cubit.close();
  });

  test('loads the saved mode at creation', () async {
    SharedPreferences.setMockInitialValues({'theme_mode': 'dark'});
    final cubit = ThemeCubit(ThemePreferences(await SharedPreferences.getInstance()));
    expect(cubit.state, ThemeMode.dark);
    await cubit.close();
  });

  test('setMode emits and persists', () async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    final cubit = ThemeCubit(ThemePreferences(prefs));
    await cubit.setMode(ThemeMode.light);
    expect(cubit.state, ThemeMode.light);
    expect(prefs.getString('theme_mode'), 'light');
    await cubit.close();
  });
}
