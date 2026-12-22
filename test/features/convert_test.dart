import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:virtual_bank_app/core/api/api_exception.dart';
import 'package:virtual_bank_app/core/theme/app_theme.dart';
import 'package:virtual_bank_app/features/banking/data/bank_models.dart';
import 'package:virtual_bank_app/features/banking/data/bank_repository.dart';
import 'package:virtual_bank_app/features/convert/convert_page.dart';

class MockBankRepository extends Mock implements BankRepository {}

const _usd = Account(
  accountNumber: '1000000002',
  currency: 'USD',
  status: 'ACTIVE',
  balance: 10,
);
const _aed = Account(
  accountNumber: '1000000001',
  currency: 'AED',
  status: 'ACTIVE',
  balance: 500,
);
const _rate = FxRate(from: 'AED', to: 'USD', rate: 0.27229408, source: 'LIVE');

FxConversion _conversion({String status = 'QUOTED', DateTime? expiresAt}) =>
    FxConversion(
      quoteId: 'q-1',
      status: status,
      fromAccountNumber: _aed.accountNumber,
      toAccountNumber: _usd.accountNumber,
      fromCurrency: 'AED',
      toCurrency: 'USD',
      sellAmount: 100,
      buyAmount: 27.22,
      rate: 0.27229408,
      rateSource: 'LIVE',
      expiresAt: expiresAt ?? DateTime.now().add(const Duration(seconds: 60)),
      fromBalance: status == 'COMPLETED' ? 400 : 500,
      toBalance: status == 'COMPLETED' ? 37.22 : 10,
    );

void main() {
  late MockBankRepository bank;

  setUp(() {
    bank = MockBankRepository();
    when(() => bank.accounts()).thenAnswer((_) async => [_usd, _aed]);
    when(
      () => bank.fxRate(from: 'AED', to: 'USD'),
    ).thenAnswer((_) async => _rate);
    when(
      () => bank.fxQuote(
        fromAccountNumber: any(named: 'fromAccountNumber'),
        toAccountNumber: any(named: 'toAccountNumber'),
        amount: any(named: 'amount'),
      ),
    ).thenAnswer((_) async => _conversion());
  });

  Future<void> open(WidgetTester tester, {List<Account>? accounts}) async {
    if (accounts != null) {
      when(() => bank.accounts()).thenAnswer((_) async => accounts);
    }
    tester.view.physicalSize = const Size(375, 667);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      RepositoryProvider<BankRepository>.value(
        value: bank,
        child: MaterialApp(theme: AppTheme.light(), home: const ConvertPage()),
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

  testWidgets('AED to USD: estimate, fixed rate, PIN, converted', (
    tester,
  ) async {
    when(
      () => bank.fxConvert(quoteId: 'q-1', pin: '482915'),
    ).thenAnswer((_) async => _conversion(status: 'COMPLETED'));

    await open(tester);
    expect(
      find.text('1 AED = 0.2723 USD'),
      findsOneWidget,
      reason: 'starts from the non-USD account, to USD',
    );

    await tapKeys(tester, '100');
    expect(find.text('≈ USD 27.22  ·  1 AED = 0.2723 USD'), findsOneWidget);

    await tester.tap(find.text('Review'));
    await tester.pumpAndSettle();
    expect(find.text('USD 27.22'), findsOneWidget);
    expect(find.text('for AED 100.00'), findsOneWidget);
    expect(find.textContaining('Rate held for'), findsOneWidget);
    verify(
      () => bank.fxQuote(
        fromAccountNumber: '1000000001',
        toAccountNumber: '1000000002',
        amount: '100',
      ),
    ).called(1);

    await tester.tap(find.text('Convert AED 100.00'));
    await tester.pumpAndSettle();
    await tapKeys(tester, '482915');
    await tester.pump(const Duration(milliseconds: 300));
    await tester.pumpAndSettle();

    expect(find.text('Converted'), findsOneWidget);
    expect(find.text('AED 100.00 → USD 27.22'), findsOneWidget);
    expect(find.text('USD balance 37.22'), findsOneWidget);
  });

  testWidgets('more than the balance cannot be reviewed', (tester) async {
    await open(tester);
    await tapKeys(tester, '600');
    expect(find.text('Not enough money'), findsOneWidget);
    expect(
      tester
          .widget<FilledButton>(find.widgetWithText(FilledButton, 'Review'))
          .onPressed,
      isNull,
    );
  });

  testWidgets('an expired rate asks for a new one', (tester) async {
    when(
      () => bank.fxQuote(
        fromAccountNumber: any(named: 'fromAccountNumber'),
        toAccountNumber: any(named: 'toAccountNumber'),
        amount: any(named: 'amount'),
      ),
    ).thenAnswer(
      (_) async => _conversion(
        expiresAt: DateTime.now().subtract(const Duration(seconds: 1)),
      ),
    );

    await open(tester);
    await tapKeys(tester, '100');
    await tester.tap(find.text('Review'));
    await tester.pumpAndSettle();

    expect(
      find.text('This rate has expired. Get a new one to continue.'),
      findsOneWidget,
    );
    expect(find.text('Get a new rate'), findsOneWidget);
  });

  testWidgets('a pair the bank cannot convert says so', (tester) async {
    when(() => bank.fxRate(from: 'AED', to: 'USD')).thenThrow(
      const ApiException(
        code: 'FX_NOT_SUPPORTED',
        message: 'Converting AED to USD is not available',
        statusCode: 422,
      ),
    );
    await open(tester);
    expect(find.text('Converting AED to USD is not available'), findsOneWidget);
  });

  testWidgets('one currency only explains what to do', (tester) async {
    await open(tester, accounts: [_usd]);
    expect(
      find.text('Open an account in another currency to convert between them.'),
      findsOneWidget,
    );
  });
}
