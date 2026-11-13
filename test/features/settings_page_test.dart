import 'package:bloc_test/bloc_test.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:virtual_bank_app/core/theme/app_theme.dart';
import 'package:virtual_bank_app/core/theme/theme_cubit.dart';
import 'package:virtual_bank_app/core/theme/theme_preferences.dart';
import 'package:virtual_bank_app/features/auth/bloc/auth_bloc.dart';
import 'package:virtual_bank_app/features/auth/data/models.dart';
import 'package:virtual_bank_app/features/payments/recent_recipients.dart';
import 'package:virtual_bank_app/features/settings/settings_page.dart';

class MockAuthBloc extends MockBloc<AuthEvent, AuthState> implements AuthBloc {}

const _user = UserProfile(
  id: 1,
  fullName: 'Rudo Moyo',
  email: 'rudo@example.com',
  mobile: '+263771234567',
  status: 'ACTIVE',
  tier: 'BASIC',
  emailVerified: true,
  mobileVerified: false,
);

void main() {
  late MockAuthBloc authBloc;
  late ThemeCubit cubit;
  late SharedPreferences prefs;

  setUpAll(() => registerFallbackValue(const AuthLogoutRequested()));

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    prefs = await SharedPreferences.getInstance();
    cubit = ThemeCubit(ThemePreferences(prefs));
    authBloc = MockAuthBloc();
    when(() => authBloc.state).thenReturn(const AuthState.authenticated(_user));
  });

  Widget wrap() => RepositoryProvider.value(
    value: RecentRecipients(prefs),
    child: MultiBlocProvider(
      providers: [
        BlocProvider<ThemeCubit>.value(value: cubit),
        BlocProvider<AuthBloc>.value(value: authBloc),
      ],
      child: MaterialApp(theme: AppTheme.light(), home: const SettingsPage()),
    ),
  );

  testWidgets('only operators see the PayPal account row', (tester) async {
    await tester.pumpWidget(wrap());
    await tester.pumpAndSettle();
    expect(find.text('PayPal account'), findsNothing);

    when(() => authBloc.state).thenReturn(
      const AuthState.authenticated(
        UserProfile(
          id: 1,
          fullName: 'Rudo Moyo',
          email: 'rudo@example.com',
          mobile: '+263771234567',
          status: 'ACTIVE',
          tier: 'BASIC',
          emailVerified: true,
          mobileVerified: true,
          operator: true,
        ),
      ),
    );
    await tester.pumpWidget(Container());
    await tester.pumpWidget(wrap());
    await tester.pumpAndSettle();
    expect(find.text('PayPal account'), findsOneWidget);
  });

  testWidgets('shows the signed-in profile', (tester) async {
    await tester.pumpWidget(wrap());

    expect(find.text('Rudo Moyo'), findsOneWidget);
    expect(find.text('rudo@example.com'), findsOneWidget);
  });

  testWidgets('dark mode toggle is locked while matching the device, then saves the choice', (tester) async {
    await tester.pumpWidget(wrap());
    final matchDevice = find.widgetWithText(SwitchListTile, 'Match device theme');
    final darkMode = find.widgetWithText(SwitchListTile, 'Dark mode');
    await tester.scrollUntilVisible(darkMode, 200);
    await tester.ensureVisible(darkMode);
    await tester.pumpAndSettle();

    // Default is "follow the device", so the dark mode switch is disabled.
    expect(tester.widget<SwitchListTile>(matchDevice).value, isTrue);
    expect(tester.widget<SwitchListTile>(darkMode).onChanged, isNull);

    // Stop matching the device: keeps the current (light) look.
    await tester.ensureVisible(matchDevice);
    await tester.pumpAndSettle();
    await tester.tap(matchDevice);
    await tester.pumpAndSettle();
    expect(cubit.state, ThemeMode.light);

    await tester.ensureVisible(darkMode);
    await tester.pumpAndSettle();
    await tester.tap(darkMode);
    await tester.pumpAndSettle();
    expect(cubit.state, ThemeMode.dark);
    expect(prefs.getString('theme_mode'), 'dark');
  });

  testWidgets('sign out asks for confirmation, then logs out and forgets recent recipients', (tester) async {
    await prefs.setString('recent_recipients', '[]');
    await tester.pumpWidget(wrap());

    final signOut = find.widgetWithText(OutlinedButton, 'Sign out');
    await tester.scrollUntilVisible(signOut, 200);
    await tester.ensureVisible(signOut);
    await tester.pumpAndSettle();
    await tester.tap(signOut);
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'Sign out'));
    await tester.pumpAndSettle();

    verify(() => authBloc.add(const AuthLogoutRequested())).called(1);
    expect(prefs.getString('recent_recipients'), isNull);
  });
}
