import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:virtual_bank_app/core/api/api_exception.dart';
import 'package:virtual_bank_app/core/theme/app_theme.dart';
import 'package:virtual_bank_app/features/banking/data/bank_models.dart';
import 'package:virtual_bank_app/features/banking/data/bank_repository.dart';
import 'package:virtual_bank_app/features/withdraw/withdraw_page.dart';

class MockBankRepository extends Mock implements BankRepository {}

const _usd = Account(accountNumber: '1000234567', currency: 'USD', status: 'ACTIVE', balance: 50);
const _limits = TransferLimits(perTransferMax: 1000, dailyMax: 5000, usedToday: 0, remainingToday: 5000);
const _paypal = PaymentRail(
  code: 'PAYPAL',
  name: 'PayPal',
  canPayIn: true,
  canPayOut: true,
  currencies: ['USD'],
  simulated: false,
  payoutDestination: 'EMAIL',
);
const _simulated = PaymentRail(
  code: 'SIMULATED',
  name: 'Simulated payout',
  canPayIn: false,
  canPayOut: true,
  currencies: ['USD', 'ZWG'],
  simulated: true,
  payoutDestination: 'TEXT',
);

Withdrawal _w(TopUpStatus s, {String? providerStatus, String? reason, bool simulated = false}) => Withdrawal(
  id: 'wd-1',
  railName: simulated ? 'Simulated payout' : 'PayPal',
  simulated: simulated,
  status: s,
  amount: 20,
  currency: 'USD',
  destination: 'me@example.com',
  providerStatus: providerStatus,
  reference: 'VB261113XYZ',
  failureReason: reason,
);

void main() {
  late MockBankRepository bank;

  setUp(() {
    bank = MockBankRepository();
    when(() => bank.accounts()).thenAnswer((_) async => [_usd]);
    when(() => bank.rails()).thenAnswer((_) async => [_simulated, _paypal]);
    when(
      () => bank.account(any()),
    ).thenAnswer((_) async => AccountDetails(account: _usd, createdAt: DateTime.utc(2026), limits: _limits));
  });

  void stubWithdraw(Future<Withdrawal> Function(Invocation) answer) => when(
    () => bank.withdraw(
      accountNumber: any(named: 'accountNumber'),
      amount: any(named: 'amount'),
      rail: any(named: 'rail'),
      destination: any(named: 'destination'),
      pin: any(named: 'pin'),
      idempotencyKey: any(named: 'idempotencyKey'),
    ),
  ).thenAnswer(answer);

  Future<void> open(WidgetTester tester) async {
    tester.view.physicalSize = const Size(375, 667);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      RepositoryProvider<BankRepository>.value(
        value: bank,
        child: MaterialApp(
          theme: AppTheme.light(),
          home: const WithdrawPage(pollEvery: Duration(milliseconds: 100)),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  Future<void> tapKeys(WidgetTester tester, String keys) async {
    for (final k in keys.split('')) {
      await tester.tap(find.bySemanticsLabel(k));
      await tester.pump();
    }
    await tester.pumpAndSettle();
  }

  /// Details (PayPal email) and amount 20, up to the PIN sheet.
  Future<void> toPin(WidgetTester tester) async {
    await open(tester);
    await tester.enterText(find.byType(TextField), 'me@example.com');
    await tester.pump();
    await tester.tap(find.text('Continue'));
    await tester.pumpAndSettle();
    await tapKeys(tester, '20');
    await tester.tap(find.text('Review'));
    await tester.pumpAndSettle();
    expect(find.text('to me@example.com'), findsOneWidget);
    await tester.tap(find.text('Withdraw USD 20.00'));
    await tester.pumpAndSettle();
  }

  testWidgets('PayPal is offered first and needs a valid email', (tester) async {
    await open(tester);
    expect(find.text('PayPal email'), findsOneWidget, reason: 'real rail first and selected');

    await tester.enterText(find.byType(TextField), 'not-an-email');
    await tester.pump();
    expect(find.text('Enter a valid email address'), findsOneWidget);
    expect(tester.widget<FilledButton>(find.widgetWithText(FilledButton, 'Continue')).onPressed, isNull);
  });

  testWidgets('a pending PayPal payout is checked until it is sent', (tester) async {
    stubWithdraw((_) async => _w(TopUpStatus.created, providerStatus: 'PENDING'));
    var calls = 0;
    when(() => bank.refreshWithdrawal('wd-1')).thenAnswer(
      (_) async => ++calls < 2 ? _w(TopUpStatus.created, providerStatus: 'PENDING') : _w(TopUpStatus.completed),
    );

    await toPin(tester);
    await tapKeys(tester, '482915');
    await tester.pump(const Duration(milliseconds: 300));
    await tester.pumpAndSettle();

    expect(find.text('Sent'), findsOneWidget);
    expect(calls, 2, reason: 'asked the rail until it said sent, then stopped');
    expect(find.text('USD 20.00 to me@example.com'), findsOneWidget);
    verify(
      () => bank.withdraw(
        accountNumber: '1000234567',
        amount: '20',
        rail: 'PAYPAL',
        destination: 'me@example.com',
        pin: '482915',
        idempotencyKey: any(named: 'idempotencyKey'),
      ),
    ).called(1);
  });

  testWidgets('a refused payout says the money is back', (tester) async {
    stubWithdraw((_) async => _w(TopUpStatus.failed, reason: 'PayPal payouts are paused'));

    await toPin(tester);
    await tapKeys(tester, '482915');

    expect(find.text('Returned'), findsOneWidget);
    expect(find.text('USD 20.00 is back in your account'), findsOneWidget);
    expect(find.text('PayPal payouts are paused'), findsOneWidget);
  });

  testWidgets('a wrong PIN keeps the same idempotency key for the retry', (tester) async {
    final keys = <String>[];
    stubWithdraw((inv) async {
      keys.add(inv.namedArguments[#idempotencyKey] as String);
      if (keys.length == 1) {
        throw const ApiException(code: 'INVALID_PIN', message: 'x', details: {'attemptsLeft': 2});
      }
      return _w(TopUpStatus.completed);
    });

    await toPin(tester);
    await tapKeys(tester, '111112');
    expect(find.text('Wrong PIN. 2 tries left.'), findsOneWidget);
    await tapKeys(tester, '482915');

    expect(find.text('Sent'), findsOneWidget);
    expect(keys[0], keys[1]);
  });

  testWidgets('EcoCash withdrawals need a Zimbabwe mobile number', (tester) async {
    when(() => bank.rails()).thenAnswer(
      (_) async => [
        const PaymentRail(
          code: 'ECOCASH',
          name: 'EcoCash',
          canPayIn: true,
          canPayOut: true,
          currencies: ['USD', 'ZWG'],
          simulated: false,
          payoutDestination: 'PHONE',
          payInMethod: 'PHONE',
        ),
      ],
    );
    await open(tester);
    expect(find.text('EcoCash number'), findsOneWidget);

    await tester.enterText(find.byType(TextField), 'me@example.com');
    await tester.pump();
    expect(find.text('Enter a Zimbabwe mobile number'), findsOneWidget);

    await tester.enterText(find.byType(TextField), '0771234567');
    await tester.pump();
    expect(find.text('Enter a Zimbabwe mobile number'), findsNothing);
    expect(tester.widget<FilledButton>(find.widgetWithText(FilledButton, 'Continue')).onPressed, isNotNull);
  });

  testWidgets('the simulated payout is labelled as simulated', (tester) async {
    stubWithdraw((_) async => _w(TopUpStatus.completed, simulated: true));

    await open(tester);
    await tester.tap(find.text('Simulated payout'));
    await tester.pumpAndSettle();
    expect(find.text('Where to'), findsOneWidget);
    await tester.enterText(find.byType(TextField), 'EcoCash +263771234567');
    await tester.pump();
    await tester.tap(find.text('Continue'));
    await tester.pumpAndSettle();
    await tapKeys(tester, '20');
    await tester.tap(find.text('Review'));
    await tester.pumpAndSettle();

    expect(find.textContaining('Simulated: the money leaves your account'), findsOneWidget);
  });
}
