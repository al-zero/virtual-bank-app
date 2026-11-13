import 'package:bloc_test/bloc_test.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:virtual_bank_app/core/theme/app_theme.dart';
import 'package:virtual_bank_app/features/auth/bloc/auth_bloc.dart';
import 'package:virtual_bank_app/features/auth/bloc/login_bloc.dart';
import 'package:virtual_bank_app/features/auth/data/models.dart';
import 'package:virtual_bank_app/features/auth/presentation/login_page.dart';
import 'package:virtual_bank_app/features/banking/data/bank_models.dart';
import 'package:virtual_bank_app/features/cards/cards_page.dart';
import 'package:virtual_bank_app/features/home/home_cubit.dart';
import 'package:virtual_bank_app/features/home/home_page.dart';
import 'package:virtual_bank_app/features/payments/payments_page.dart';
import 'package:virtual_bank_app/shared/widgets/app_logo.dart';

class MockHomeCubit extends MockCubit<HomeState> implements HomeCubit {}

class MockLoginBloc extends MockBloc<LoginEvent, LoginState> implements LoginBloc {}

class MockAuthBloc extends MockBloc<AuthEvent, AuthState> implements AuthBloc {}

const _profile = UserProfile(
  id: 1,
  fullName: 'Rudo Moyo',
  email: 'rudo@example.com',
  mobile: '+263771234567',
  status: 'ACTIVE',
  tier: 'BASIC',
  emailVerified: true,
  mobileVerified: true,
);

const _accounts = [
  Account(accountNumber: '1000234567', currency: 'USD', status: 'ACTIVE', balance: 1234567.89),
  Account(accountNumber: '1000876543', currency: 'ZWG', status: 'ACTIVE', balance: 50),
];

final _recent = [
  BankTransaction(
    reference: 'TRF-1',
    type: 'TRANSFER',
    isCredit: false,
    amount: 120,
    balanceAfter: 1234567.89,
    counterpartyName: 'Tariro C.',
    counterpartyAccount: '******4567',
    description: 'A rather long note about what this payment was for',
    createdAt: DateTime.now().toUtc(),
  ),
  BankTransaction(
    reference: 'FND-1',
    type: 'FUNDING',
    isCredit: true,
    amount: 1234687.89,
    balanceAfter: 1234687.89,
    counterpartyName: 'Virtual Bank',
    counterpartyAccount: null,
    description: null,
    createdAt: DateTime.now().toUtc(),
  ),
];

/// A small phone (iPhone SE size) in both themes: if it fits here it fits on bigger screens.
Future<void> _smallPhone(WidgetTester tester) async {
  tester.view.physicalSize = const Size(375, 667);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
}

void main() {
  for (final dark in [false, true]) {
    testWidgets('dashboard lays out without overflow on a small phone (dark: $dark)', (tester) async {
      await _smallPhone(tester);
      final cubit = MockHomeCubit();
      when(() => cubit.state).thenReturn(
        HomeState(
          status: HomeStatus.loaded,
          profile: _profile,
          accounts: _accounts,
          selected: _accounts.first.accountNumber,
          recent: _recent,
        ),
      );

      await tester.pumpWidget(
        BlocProvider<HomeCubit>.value(
          value: cubit,
          child: MaterialApp(theme: dark ? AppTheme.dark() : AppTheme.light(), home: const HomePage()),
        ),
      );

      expect(tester.takeException(), isNull);
      expect(find.text('Finish setting up'), findsNothing);
      expect(find.text('Send again'), findsNothing);
      await tester.scrollUntilVisible(find.text('Overview'), 200, scrollable: find.byType(Scrollable).first);
      await tester.scrollUntilVisible(find.text('Recent activity'), 200, scrollable: find.byType(Scrollable).first);
      await tester.pumpAndSettle();
      expect(find.text('Recent activity'), findsOneWidget);
      expect(find.text('To Tariro C.'), findsOneWidget);
      expect(find.text('Top up'), findsWidgets);
      expect(tester.takeException(), isNull);
    });

    testWidgets('payments page and each of its tabs lay out on a small phone (dark: $dark)', (tester) async {
      await _smallPhone(tester);
      final auth = MockAuthBloc();
      when(() => auth.state).thenReturn(const AuthState.authenticated(_profile));
      await tester.pumpWidget(
        BlocProvider<AuthBloc>.value(
          value: auth,
          child: MaterialApp(theme: dark ? AppTheme.dark() : AppTheme.light(), home: const PaymentsPage()),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Send money'), findsNothing);

      final list = find.byType(Scrollable).first;
      await tester.scrollUntilVisible(find.text('Pay again'), 200, scrollable: list);
      await tester.pumpAndSettle();

      await tester.scrollUntilVisible(find.text('Bills'), -200, scrollable: list);
      await tester.tap(find.text('Bills'));
      await tester.pumpAndSettle();
      expect(find.text('Pay a biller'), findsOneWidget);

      await tester.tap(find.text('Airtime'));
      await tester.pumpAndSettle();
      expect(find.textContaining('My number · +263771234567'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('cards page lays out on a small phone and freezes a card (dark: $dark)', (tester) async {
      await _smallPhone(tester);
      final auth = MockAuthBloc();
      when(() => auth.state).thenReturn(const AuthState.authenticated(_profile));
      await tester.pumpWidget(
        BlocProvider<AuthBloc>.value(
          value: auth,
          child: MaterialApp(theme: dark ? AppTheme.dark() : AppTheme.light(), home: const CardsPage()),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.text('Freeze'));
      await tester.pumpAndSettle();
      expect(find.text('Unfreeze'), findsOneWidget);

      await tester.scrollUntilVisible(find.text('ATM withdrawals'), 200, scrollable: find.byType(Scrollable).first);
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('login shows the logo centred above the email field and fits without scrolling', (tester) async {
    await _smallPhone(tester);
    final login = MockLoginBloc();
    when(() => login.state).thenReturn(const LoginState.initial());

    await tester.pumpWidget(
      MultiBlocProvider(
        providers: [
          BlocProvider<LoginBloc>.value(value: login),
          BlocProvider<AuthBloc>.value(value: MockAuthBloc()),
        ],
        child: MaterialApp(theme: AppTheme.light(), home: const LoginPage()),
      ),
    );

    expect(tester.takeException(), isNull);
    final logo = tester.getRect(find.byType(AppLogo));
    final email = tester.getRect(find.widgetWithText(TextFormField, 'Email'));
    expect(logo.center.dx, closeTo(375 / 2, 1));
    expect(logo.bottom, lessThan(email.top));
    expect(tester.getRect(find.text('Create one')).bottom, lessThanOrEqualTo(667));
  });
}
