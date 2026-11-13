import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:virtual_bank_app/core/api/api_exception.dart';
import 'package:virtual_bank_app/core/theme/app_theme.dart';
import 'package:virtual_bank_app/features/banking/data/bank_models.dart';
import 'package:virtual_bank_app/features/banking/data/bank_repository.dart';
import 'package:virtual_bank_app/features/payments/recent_recipients.dart';
import 'package:virtual_bank_app/features/payments/send_money_page.dart';

class MockBankRepository extends Mock implements BankRepository {}

const _usd = Account(accountNumber: '1000234567', currency: 'USD', status: 'ACTIVE', balance: 500);
const _zwg = Account(accountNumber: '1000876543', currency: 'ZWG', status: 'ACTIVE', balance: 80);
const _limits = TransferLimits(perTransferMax: 300, dailyMax: 1000, usedToday: 0, remainingToday: 1000);
const _tariro = Recipient(accountNumber: '1000111117', currency: 'USD', holderName: 'Tariro C.');

void main() {
  late MockBankRepository bank;
  late RecentRecipients recents;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    recents = RecentRecipients(await SharedPreferences.getInstance());
    bank = MockBankRepository();
    when(() => bank.accounts()).thenAnswer((_) async => [_usd, _zwg]);
    when(() => bank.account(any())).thenAnswer(
      (inv) async => AccountDetails(
        account: inv.positionalArguments.first == _zwg.accountNumber ? _zwg : _usd,
        createdAt: DateTime.utc(2026),
        limits: _limits,
      ),
    );
    when(() => bank.lookup(_tariro.accountNumber)).thenAnswer((_) async => _tariro);
  });

  Future<void> open(WidgetTester tester) async {
    // Small phone, so the keypad layout is checked where space is tightest.
    tester.view.physicalSize = const Size(375, 667);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MultiRepositoryProvider(
        providers: [
          RepositoryProvider<BankRepository>.value(value: bank),
          RepositoryProvider<RecentRecipients>.value(value: recents),
        ],
        child: MaterialApp(theme: AppTheme.light(), home: const SendMoneyPage()),
      ),
    );
    await tester.pumpAndSettle();
  }

  /// Typing the tenth digit checks the number by itself.
  Future<void> enterNumber(WidgetTester tester, String number) async {
    await tester.enterText(find.byType(TextField), number);
    await tester.pumpAndSettle();
  }

  Future<void> pickRecipient(WidgetTester tester) async {
    await enterNumber(tester, _tariro.accountNumber);
    await tester.tap(find.text('Continue'));
    await tester.pumpAndSettle();
  }

  Future<void> tapKeys(WidgetTester tester, String keys) async {
    for (final k in keys.split('')) {
      await tester.tap(find.bySemanticsLabel(k));
      await tester.pump();
    }
    await tester.pumpAndSettle();
  }

  Finder amount(String shown) => find.textContaining(shown, findRichText: true);

  FilledButton button(WidgetTester tester, String label) =>
      tester.widget<FilledButton>(find.widgetWithText(FilledButton, label));

  TransferResult result() => TransferResult(
    reference: 'TRF-20261113-ABC',
    status: 'COMPLETED',
    currency: 'USD',
    amount: 120,
    recipientName: 'Tariro C.',
    balanceAfter: 380,
    createdAt: DateTime.utc(2026, 11, 13),
  );

  void stubTransfer(Future<TransferResult> Function(Invocation) answer) => when(
    () => bank.transfer(
      fromAccountNumber: any(named: 'fromAccountNumber'),
      toAccountNumber: any(named: 'toAccountNumber'),
      amount: any(named: 'amount'),
      pin: any(named: 'pin'),
      idempotencyKey: any(named: 'idempotencyKey'),
      description: any(named: 'description'),
    ),
  ).thenAnswer(answer);

  Future<void> toPinSheet(WidgetTester tester) async {
    await open(tester);
    await pickRecipient(tester);
    await tapKeys(tester, '120');
    await tester.tap(find.text('Review'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Send USD 120.00'));
    await tester.pumpAndSettle();
  }

  testWidgets('full journey: recipient, amount, review, PIN, success', (tester) async {
    stubTransfer((_) async => result());

    await open(tester);
    expect(find.text('100 023 4567'), findsOneWidget, reason: 'pays from the first account');
    expect(button(tester, 'Continue').onPressed, isNull);

    await enterNumber(tester, '1000111117');
    expect(find.text('100 011 1117'), findsOneWidget, reason: 'digits are grouped');
    expect(find.text('Tariro C.'), findsOneWidget);
    expect(find.text('Virtual Bank · USD'), findsOneWidget);

    await tester.tap(find.text('Continue'));
    await tester.pumpAndSettle();
    expect(find.text('Balance 500.00'), findsOneWidget);
    expect(button(tester, 'Review').onPressed, isNull, reason: 'nothing typed yet');

    await tapKeys(tester, '120');
    await tester.tap(find.text('Review'));
    await tester.pumpAndSettle();
    expect(find.text('USD · 100 023 4567'), findsOneWidget);
    expect(find.text('Free'), findsOneWidget);

    await tester.tap(find.text('Send USD 120.00'));
    await tester.pumpAndSettle();
    expect(find.text('Enter PIN'), findsOneWidget);
    expect(find.text('USD 120.00 to Tariro C.'), findsOneWidget);
    await tapKeys(tester, '482915');

    expect(find.text('Sent'), findsOneWidget);
    expect(find.text('TRF-20261113-ABC'), findsOneWidget);
    verify(
      () => bank.transfer(
        fromAccountNumber: '1000234567',
        toAccountNumber: '1000111117',
        amount: '120',
        pin: '482915',
        idempotencyKey: any(named: 'idempotencyKey'),
        description: '',
      ),
    ).called(1);
    expect(recents.load(), [_tariro], reason: 'remembered for next time');
    expect(tester.takeException(), isNull);
  });

  testWidgets('a recent recipient fills in and is checked again', (tester) async {
    await recents.add(_tariro);
    await open(tester);

    expect(find.text('Recent'), findsOneWidget);
    await tester.tap(find.text('Tariro C.'));
    await tester.pumpAndSettle();

    expect(find.text('100 011 1117'), findsOneWidget);
    expect(find.text('Virtual Bank · USD'), findsOneWidget);
    expect(button(tester, 'Continue').onPressed, isNotNull);
    verify(() => bank.lookup(_tariro.accountNumber)).called(1);
  });

  testWidgets('a ZWG recipient switches the paying account to ZWG', (tester) async {
    when(
      () => bank.lookup('1000222224'),
    ).thenAnswer((_) async => const Recipient(accountNumber: '1000222224', currency: 'ZWG', holderName: 'Farai D.'));
    await open(tester);
    await enterNumber(tester, '1000222224');

    expect(find.text('100 087 6543'), findsOneWidget);
    expect(find.text('ZWG 80.00'), findsOneWidget);
  });

  testWidgets('a wrong PIN shakes, shows tries left, and the retry reuses the idempotency key', (tester) async {
    final keys = <String>[];
    stubTransfer((inv) async {
      keys.add(inv.namedArguments[#idempotencyKey] as String);
      if (keys.length == 1) {
        throw const ApiException(code: 'INVALID_PIN', message: 'Wrong PIN', details: {'attemptsLeft': 2});
      }
      return result();
    });

    await toPinSheet(tester);
    await tapKeys(tester, '111112');
    expect(find.text('Wrong PIN. 2 tries left.'), findsOneWidget);

    await tapKeys(tester, '482915');
    expect(find.text('Sent'), findsOneWidget);
    expect(keys, hasLength(2));
    expect(keys[0], keys[1]);
  });

  testWidgets('PIN not set offers a way to set one', (tester) async {
    stubTransfer((_) async => throw const ApiException(code: 'PIN_NOT_SET', message: 'No PIN'));

    await toPinSheet(tester);
    await tapKeys(tester, '482915');

    expect(find.text('Set a transaction PIN first.'), findsOneWidget);
    expect(find.text('Set PIN'), findsOneWidget);
  });

  testWidgets('blocks amounts above today\'s limit and above the balance', (tester) async {
    when(() => bank.account(_usd.accountNumber)).thenAnswer(
      (_) async => AccountDetails(
        account: _usd,
        createdAt: DateTime.utc(2026),
        limits: const TransferLimits(perTransferMax: 1000, dailyMax: 5000, usedToday: 4800, remainingToday: 200),
      ),
    );
    await open(tester);
    await pickRecipient(tester);

    await tapKeys(tester, '250');
    expect(find.text('200.00 left today'), findsOneWidget);
    expect(button(tester, 'Review').onPressed, isNull);

    await tapKeys(tester, '0');
    expect(find.text('Not enough money'), findsOneWidget);
    expect(button(tester, 'Review').onPressed, isNull);
  });

  testWidgets('keypad refuses a second dot and a third decimal', (tester) async {
    await open(tester);
    await pickRecipient(tester);
    await tapKeys(tester, '.5.55');

    expect(amount('0.55'), findsOneWidget);
    expect(amount('0.555'), findsNothing);
  });

  testWidgets('explains recipients that cannot be paid', (tester) async {
    when(
      () => bank.lookup('1000222224'),
    ).thenAnswer((_) async => const Recipient(accountNumber: '1000222224', currency: 'EUR', holderName: 'Farai D.'));
    when(
      () => bank.lookup('1000999990'),
    ).thenThrow(const ApiException(code: 'RECIPIENT_NOT_FOUND', message: 'No active account', statusCode: 404));
    await open(tester);

    await enterNumber(tester, '1000222224');
    expect(find.textContaining('Open a EUR account'), findsOneWidget);

    await enterNumber(tester, _zwg.accountNumber);
    expect(find.text("That's your own account."), findsOneWidget);

    await enterNumber(tester, '1000999990');
    expect(find.text('No account with that number.'), findsOneWidget);
    expect(button(tester, 'Continue').onPressed, isNull);
  });
}
