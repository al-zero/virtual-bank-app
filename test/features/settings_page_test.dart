import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:virtual_bank_app/core/theme/app_theme.dart';
import 'package:virtual_bank_app/core/theme/theme_cubit.dart';
import 'package:virtual_bank_app/core/theme/theme_preferences.dart';
import 'package:virtual_bank_app/features/settings/settings_page.dart';

void main() {
  testWidgets('choosing Dark updates the cubit and saves the preference', (tester) async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    final cubit = ThemeCubit(ThemePreferences(prefs));

    await tester.pumpWidget(BlocProvider.value(
      value: cubit,
      child: MaterialApp(theme: AppTheme.light(), home: const SettingsPage()),
    ));

    await tester.tap(find.text('Dark'));
    await tester.pumpAndSettle();

    expect(cubit.state, ThemeMode.dark);
    expect(prefs.getString('theme_mode'), 'dark');
  });
}
