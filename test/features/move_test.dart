import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:virtual_bank_app/core/theme/app_theme.dart';
import 'package:virtual_bank_app/features/banking/data/bank_models.dart';
import 'package:virtual_bank_app/features/banking/data/bank_repository.dart';
import 'package:virtual_bank_app/features/move/move_page.dart';

class MockBankRepository extends Mock implements BankRepository {}

const _usd = Account(
  accountNumber: '1000234567',
  currency: 'USD',
  status: 'ACTIVE',
  balance: 0,
);
const _limits = TransferLimits(
  perTransferMax: 1000,
  dailyMax: 5000,
  usedToday: 0,
  remainingToday: 5000,
);
const _paypal = PaymentRail(
  code: 'PAYPAL',
  name: 'PayPal',
  canPayIn: true,
  canPayOut: true,
  currencies: ['USD'],
  simulated: false,
  payoutDestination: 'EMAIL',
  payInMethod: 'REDIRECT',
);
const _ecocash = PaymentRail(
  code: 'ECOCASH',
  name: 'EcoCash',
  canPayIn: true,
  canPayOut: true,
  currencies: ['USD', 'ZWG'],
  simulated: false,
  payoutDestination: 'PHONE',
  payInMethod: 'PHONE',
);

Move _m(MoveStatus s, {bool fromPayPal = true, String? note}) => Move(
  id: 'mv-1',
  status: s,
  amount: 5,
  currency: 'USD',
  fromRail: fromPayPal ? 'PAYPAL' : 'ECOCASH',
  fromName: fromPayPal ? 'PayPal' : 'EcoCash',
  toRail: fromPayPal ? 'ECOCASH' : 'PAYPAL',
  toName: fromPayPal ? 'EcoCash' : 'PayPal',
  destination: fromPayPal ? '263782000002' : 'me@example.com',
  payer: fromPayPal ? null : '263782000002',
  approvalUrl: fromPayPal && s == MoveStatus.payingIn
      ? 'https://paypal.example/approve'
      : null,
  note: note,
);

void main() {
  late MockBankRepository bank;
  late List<Uri> opened;

  setUp(() {
    bank = MockBankRepository();
    opened = [];
    when(() => bank.accounts()).thenAnswer((_) async => [_usd]);
    when(() => bank.rails()).thenAnswer((_) async => [_paypal, _ecocash]);
    when(() => bank.account(any())).thenAnswer(
      (_) async => AccountDetails(
        account: _usd,
        createdAt: DateTime.utc(2026),
        limits: _limits,
      ),
    );
  });

  void stubStart(Move m) => when(
    () => bank.startMove(
      accountNumber: any(named: 'accountNumber'),
      amount: any(named: 'amount'),
      fromRail: any(named: 'fromRail'),
      toRail: any(named: 'toRail'),
      destination: any(named: 'destination'),
      pin: any(named: 'pin'),
      idempotencyKey: any(named: 'idempotencyKey'),
      payer: any(named: 'payer'),
    ),
  ).thenAnswer((_) async => m);

  Future<void> open(WidgetTester tester) async {
    tester.view.physicalSize = const Size(375, 760);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      RepositoryProvider<BankRepository>.value(
        value: bank,
        child: MaterialApp(
          theme: AppTheme.light(),
          home: MovePage(
            pollEvery: const Duration(milliseconds: 100),
            openUrl: (u) async {
              opened.add(u);
              return true;
            },
          ),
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

  /// The PIN; the screen after it may show a spinner that never settles, so this only pumps.
  Future<void> enterPin(WidgetTester tester) async {
    for (final k in '482915'.split('')) {
      await tester.tap(find.bySemanticsLabel(k));
      await tester.pump();
    }
    for (var i = 0; i < 10; i++) {
      await tester.pump(const Duration(milliseconds: 50));
    }
  }

  Future<void> amountReviewPin(WidgetTester tester) async {
    await tester.tap(find.text('Continue'));
    await tester.pumpAndSettle();
    await tapKeys(tester, '5');
    await tester.tap(find.text('Review'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Move USD 5.00'));
    await tester.pumpAndSettle();
    await enterPin(tester);
  }

  testWidgets('the destination cannot be the same service as the source', (
    tester,
  ) async {
    await open(tester);

    // PayPal is the first source, so EcoCash is the only destination offered.
    expect(find.text('EcoCash number'), findsOneWidget);
    expect(find.text('PayPal email'), findsNothing);
    await tester.enterText(
      find.widgetWithText(TextField, 'EcoCash number'),
      '12345',
    );
    await tester.pump();
    expect(find.text('Enter a Zimbabwe mobile number'), findsOneWidget);
    expect(
      tester
          .widget<FilledButton>(find.widgetWithText(FilledButton, 'Continue'))
          .onPressed,
      isNull,
    );
  });

  testWidgets('PayPal to EcoCash: approve on PayPal, then it is sent on', (
    tester,
  ) async {
    stubStart(_m(MoveStatus.payingIn));
    var calls = 0;
    when(() => bank.refreshMove('mv-1')).thenAnswer(
      (_) async =>
          ++calls < 2 ? _m(MoveStatus.sending) : _m(MoveStatus.completed),
    );

    await open(tester);
    await tester.enterText(
      find.widgetWithText(TextField, 'EcoCash number'),
      '0782000002',
    );
    await tester.pump();
    await amountReviewPin(tester);

    expect(opened.single.toString(), 'https://paypal.example/approve');
    expect(find.text('Approve on PayPal'), findsOneWidget);
    expect(
      calls,
      0,
      reason: 'a web approval is not polled while the user is on PayPal',
    );

    await tester.tap(find.text("I've approved"));
    await tester.pump(const Duration(milliseconds: 300));
    await tester.pumpAndSettle();

    expect(find.text('Moved'), findsOneWidget);
    expect(find.text('USD 5.00 to 078 200 0002'), findsOneWidget);
    verify(
      () => bank.startMove(
        accountNumber: '1000234567',
        amount: '5',
        fromRail: 'PAYPAL',
        toRail: 'ECOCASH',
        destination: '0782000002',
        pin: '482915',
        idempotencyKey: any(named: 'idempotencyKey'),
        payer: null,
      ),
    ).called(1);
  });

  testWidgets('EcoCash to PayPal: approve on the phone, checked until done', (
    tester,
  ) async {
    stubStart(_m(MoveStatus.payingIn, fromPayPal: false));
    var calls = 0;
    when(() => bank.refreshMove('mv-1')).thenAnswer(
      (_) async => ++calls < 2
          ? _m(MoveStatus.payingIn, fromPayPal: false)
          : _m(MoveStatus.completed, fromPayPal: false),
    );

    await open(tester);
    await tester.tap(find.text('EcoCash').first); // the From list comes first
    await tester.pumpAndSettle();
    await tester.enterText(
      find.widgetWithText(TextField, 'EcoCash number to pay from'),
      '0782000002',
    );
    await tester.enterText(
      find.widgetWithText(TextField, 'PayPal email'),
      'me@example.com',
    );
    await tester.pump();
    await tester.tap(find.text('Continue'));
    await tester.pumpAndSettle();
    await tapKeys(tester, '5');
    await tester.tap(find.text('Review'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Move USD 5.00'));
    await tester.pumpAndSettle();
    await enterPin(tester);

    expect(
      opened,
      isEmpty,
      reason: 'nothing to open: EcoCash asks on the phone',
    );
    await tester.pump(const Duration(milliseconds: 500));
    await tester.pumpAndSettle();

    expect(find.text('Moved'), findsOneWidget);
    expect(calls, 2);
    verify(
      () => bank.startMove(
        accountNumber: '1000234567',
        amount: '5',
        fromRail: 'ECOCASH',
        toRail: 'PAYPAL',
        destination: 'me@example.com',
        pin: '482915',
        idempotencyKey: any(named: 'idempotencyKey'),
        payer: '0782000002',
      ),
    ).called(1);
  });

  testWidgets(
    'money that could not be sent on is shown as kept in the account',
    (tester) async {
      stubStart(_m(MoveStatus.kept, note: 'EcoCash: number not whitelisted'));

      await open(tester);
      await tester.enterText(
        find.widgetWithText(TextField, 'EcoCash number'),
        '0782000002',
      );
      await tester.pump();
      await amountReviewPin(tester);

      expect(find.text('Kept in your account'), findsOneWidget);
      expect(find.text('EcoCash: number not whitelisted'), findsOneWidget);
    },
  );
}
