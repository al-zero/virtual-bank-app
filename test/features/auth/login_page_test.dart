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
import 'package:virtual_bank_app/features/auth/bloc/login_bloc.dart';
import 'package:virtual_bank_app/features/auth/presentation/login_page.dart';

class MockLoginBloc extends MockBloc<LoginEvent, LoginState> implements LoginBloc {}

class MockAuthBloc extends MockBloc<AuthEvent, AuthState> implements AuthBloc {}

void main() {
  late MockLoginBloc loginBloc;
  late MockAuthBloc authBloc;
  late ThemeCubit themeCubit;

  setUpAll(() => registerFallbackValue(const LoginSubmitted(email: '', password: '')));

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    themeCubit = ThemeCubit(ThemePreferences(await SharedPreferences.getInstance()));
    loginBloc = MockLoginBloc();
    authBloc = MockAuthBloc();
  });

  Widget wrap() => MultiBlocProvider(
        providers: [
          BlocProvider<LoginBloc>.value(value: loginBloc),
          BlocProvider<AuthBloc>.value(value: authBloc),
          BlocProvider<ThemeCubit>.value(value: themeCubit),
        ],
        child: MaterialApp(theme: AppTheme.light(), home: const LoginPage()),
      );

  testWidgets('shows validation errors and does not submit empty form', (tester) async {
    when(() => loginBloc.state).thenReturn(const LoginState.initial());
    await tester.pumpWidget(wrap());

    await tester.tap(find.text('Sign in'));
    await tester.pump();

    expect(find.text('Email is required'), findsOneWidget);
    expect(find.text('Password is required'), findsOneWidget);
    verifyNever(() => loginBloc.add(any()));
  });

  testWidgets('submits trimmed credentials when the form is valid', (tester) async {
    when(() => loginBloc.state).thenReturn(const LoginState.initial());
    await tester.pumpWidget(wrap());

    await tester.enterText(find.byType(TextFormField).first, 'a@b.co');
    await tester.enterText(find.byType(TextFormField).last, 'Passw0rd1');
    await tester.tap(find.text('Sign in'));
    await tester.pump();

    verify(() => loginBloc.add(const LoginSubmitted(email: 'a@b.co', password: 'Passw0rd1'))).called(1);
  });

  testWidgets('shows the activation shortcut when the account is not activated', (tester) async {
    when(() => loginBloc.state).thenReturn(
      const LoginState.failure(code: 'ACCOUNT_NOT_ACTIVATED', message: 'Activate your account first'),
    );
    await tester.pumpWidget(wrap());

    expect(find.text('Activate your account first'), findsOneWidget);
    expect(find.text('Activate my account'), findsOneWidget);
  });
}
