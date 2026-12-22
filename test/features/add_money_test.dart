import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:virtual_bank_app/core/api/api_exception.dart';
import 'package:virtual_bank_app/core/theme/app_theme.dart';
import 'package:virtual_bank_app/features/banking/data/bank_models.dart';
import 'package:virtual_bank_app/features/banking/data/bank_repository.dart';
import 'package:virtual_bank_app/features/topup/add_money_page.dart';

class MockBankRepository extends Mock implements BankRepository {}

const _usd = Account(accountNumber: '1000234567', currency: 'USD', status: 'ACTIVE', balance: 5);
const _zwg = Account(accountNumber: '1000876543', currency: 'ZWG', status: 'ACTIVE', balance: 0);
const _paypal = PaymentRail(
  code: 'PAYPAL',
  name: 'PayPal',
  canPayIn: true,
  canPayOut: false,
  currencies: ['USD'],
  simulated: false,
);
const _mock = PaymentRail(
  code: 'MOCK',
  name: 'Test money (simulated)',
  canPayIn: true,
  canPayOut: false,
  currencies: ['USD', 'ZWG'],
  simulated: true,
);

const _ecocash = PaymentRail(
  code: 'ECOCASH',
  name: 'EcoCash',
  canPayIn: true,
  canPayOut: true,
  currencies: ['USD', 'ZWG'],
  simulated: false,
  payInMethod: 'PHONE',
  payoutDestination: 'PHONE',
);

TopUp _topUp(TopUpStatus status, {String rail = 'PAYPAL', bool simulated = false}) => TopUp(
  id: 'tu-1',
  rail: rail,
  railName: rail == 'PAYPAL' ? 'PayPal' : 'Test money (simulated)',
  simulated: simulated,
  status: status,
  amount: 20,
  currency: 'USD',
  accountNumber: _usd.accountNumber,
  approvalUrl: status == TopUpStatus.created ? 'https://www.sandbox.paypal.com/checkoutnow?token=ORDER-1' : null,
  reference: status == TopUpStatus.completed ? 'VB261113ABC' : null,
);

void main() {
  late MockBankRepository bank;
  late List<Uri> opened;

  setUp(() {
    bank = MockBankRepository();
    opened = [];
    when(() => bank.accounts()).thenAnswer((_) async => [_usd, _zwg]);
    when(() => bank.rails()).thenAnswer((_) async => [_mock, _paypal]);
  });

  void stubStart(Future<TopUp> Function(Invocation) answer) => when(
    () => bank.startTopUp(
      accountNumber: any(named: 'accountNumber'),
      amount: any(named: 'amount'),
      rail: any(named: 'rail'),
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
          home: AddMoneyPage(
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

  testWidgets('PayPal: opens the approval page, then "I\'ve paid" finishes the top-up', (tester) async {
    stubStart((_) async => _topUp(TopUpStatus.created));
    when(() => bank.captureTopUp('tu-1')).thenAnswer((_) async => _topUp(TopUpStatus.completed));

    await open(tester);
    expect(find.text('PayPal'), findsOneWidget, reason: 'real rail listed first and selected');
    await tester.tap(find.text('20'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Continue to PayPal'));
    await tester.pumpAndSettle();

    expect(opened.single.toString(), contains('sandbox.paypal.com'));
    expect(find.text('Finish in PayPal'), findsOneWidget);

    await tester.tap(find.text("I've paid"));
    await tester.pumpAndSettle();
    expect(find.text('Money added'), findsOneWidget);
    expect(find.text('USD 20.00 from PayPal'), findsOneWidget);
    expect(find.text('Reference VB261113ABC'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('not approved yet keeps waiting and says so', (tester) async {
    stubStart((_) async => _topUp(TopUpStatus.created));
    when(() => bank.captureTopUp('tu-1')).thenAnswer((_) async => _topUp(TopUpStatus.created));

    await open(tester);
    await tester.tap(find.text('20'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Continue to PayPal'));
    await tester.pumpAndSettle();
    await tester.tap(find.text("I've paid"));
    await tester.pumpAndSettle();

    expect(find.text("PayPal hasn't confirmed yet."), findsOneWidget);
    expect(find.text('Finish in PayPal'), findsOneWidget);
  });

  testWidgets('the simulated rail finishes without opening a browser', (tester) async {
    stubStart((_) async => _topUp(TopUpStatus.created, rail: 'MOCK', simulated: true));
    when(
      () => bank.captureTopUp('tu-1'),
    ).thenAnswer((_) async => _topUp(TopUpStatus.completed, rail: 'MOCK', simulated: true));

    await open(tester);
    await tester.tap(find.text('Test money (simulated)'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('20'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'Add money'));
    await tester.pumpAndSettle();

    expect(opened, isEmpty);
    expect(find.text('Money added'), findsOneWidget);
    expect(find.text('Test money · simulated'), findsOneWidget);
  });

  testWidgets('arriving through the app link shows the finished top-up', (tester) async {
    when(() => bank.topUp('tu-1')).thenAnswer((_) async => _topUp(TopUpStatus.completed));
    tester.view.physicalSize = const Size(375, 667);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      RepositoryProvider<BankRepository>.value(
        value: bank,
        child: MaterialApp(
          theme: AppTheme.light(),
          home: const AddMoneyPage(resumeTopUpId: 'tu-1'),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Money added'), findsOneWidget);
    expect(find.text('USD 20.00 from PayPal'), findsOneWidget);
  });

  testWidgets('arriving before PayPal confirmed finishes it there and then', (tester) async {
    when(() => bank.topUp('tu-1')).thenAnswer((_) async => _topUp(TopUpStatus.created));
    when(() => bank.captureTopUp('tu-1')).thenAnswer((_) async => _topUp(TopUpStatus.completed));
    tester.view.physicalSize = const Size(375, 667);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      RepositoryProvider<BankRepository>.value(
        value: bank,
        child: MaterialApp(
          theme: AppTheme.light(),
          home: const AddMoneyPage(resumeTopUpId: 'tu-1'),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Money added'), findsOneWidget);
    verify(() => bank.captureTopUp('tu-1')).called(1);
  });

  testWidgets('EcoCash asks for the number, then waits for the PIN on the phone', (tester) async {
    when(() => bank.rails()).thenAnswer((_) async => [_ecocash, _paypal]);
    when(
      () => bank.startTopUp(
        accountNumber: any(named: 'accountNumber'),
        amount: any(named: 'amount'),
        rail: any(named: 'rail'),
        idempotencyKey: any(named: 'idempotencyKey'),
        payer: any(named: 'payer'),
      ),
    ).thenAnswer(
      (_) async => const TopUp(
        id: 'tu-2',
        rail: 'ECOCASH',
        railName: 'EcoCash',
        simulated: false,
        status: TopUpStatus.created,
        amount: 20,
        currency: 'USD',
        accountNumber: '1000234567',
      ),
    );
    when(() => bank.captureTopUp('tu-2')).thenAnswer(
      (_) async => const TopUp(
        id: 'tu-2',
        rail: 'ECOCASH',
        railName: 'EcoCash',
        simulated: false,
        status: TopUpStatus.completed,
        amount: 20,
        currency: 'USD',
        accountNumber: '1000234567',
        reference: 'VB1',
      ),
    );

    await open(tester);
    await tester.tap(find.text('EcoCash'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('20'));
    await tester.pumpAndSettle();
    expect(
      tester.widget<FilledButton>(find.widgetWithText(FilledButton, 'Pay with EcoCash')).onPressed,
      isNull,
      reason: 'no number yet',
    );

    await tester.enterText(find.byType(TextField), '077 200 0001');
    await tester.pump();
    await tester.tap(find.text('Pay with EcoCash'));
    await tester.pumpAndSettle();

    expect(opened, isEmpty, reason: 'no browser for a phone rail');
    expect(find.text('Approve on your phone'), findsOneWidget);
    expect(find.text('Enter your EcoCash PIN on 077 200 0001 when it asks'), findsOneWidget);
    verify(
      () => bank.startTopUp(
        accountNumber: any(named: 'accountNumber'),
        amount: '20',
        rail: 'ECOCASH',
        idempotencyKey: any(named: 'idempotencyKey'),
        payer: '263772000001',
      ),
    ).called(1);

    await tester.tap(find.text("I've approved"));
    await tester.pumpAndSettle();
    expect(find.text('Money added'), findsOneWidget);
  });

  testWidgets('a ZWG account only offers rails that take ZWG', (tester) async {
    await open(tester);
    await tester.tap(find.text('ZWG · 0.00'));
    await tester.pumpAndSettle();

    expect(find.text('PayPal'), findsNothing);
    expect(find.text('Test money (simulated)'), findsOneWidget);
  });

  testWidgets('a failed start shows the error and the retry reuses the idempotency key', (tester) async {
    final keys = <String>[];
    stubStart((inv) async {
      keys.add(inv.namedArguments[#idempotencyKey] as String);
      if (keys.length == 1) {
        throw const ApiException(code: 'RAIL_UNAVAILABLE', message: 'PayPal is not responding right now. Please try again shortly.', statusCode: 503);
      }
      return _topUp(TopUpStatus.created);
    });

    await open(tester);
    await tester.tap(find.text('20'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Continue to PayPal'));
    await tester.pumpAndSettle();
    expect(find.text('PayPal is not responding right now. Please try again shortly.'), findsOneWidget);

    await tester.tap(find.text('Continue to PayPal'));
    await tester.pumpAndSettle();
    expect(keys, hasLength(2));
    expect(keys[0], keys[1]);
    expect(find.text('Finish in PayPal'), findsOneWidget);
  });
}
