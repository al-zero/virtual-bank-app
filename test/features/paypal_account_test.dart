import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:virtual_bank_app/core/api/api_exception.dart';
import 'package:virtual_bank_app/core/theme/app_theme.dart';
import 'package:virtual_bank_app/features/banking/data/bank_models.dart';
import 'package:virtual_bank_app/features/banking/data/bank_repository.dart';
import 'package:virtual_bank_app/features/ops/paypal_account_page.dart';

class MockBankRepository extends Mock implements BankRepository {}

void main() {
  late MockBankRepository bank;

  setUp(() => bank = MockBankRepository());

  Future<void> open(WidgetTester tester) async {
    tester.view.physicalSize = const Size(375, 667);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      RepositoryProvider<BankRepository>.value(
        value: bank,
        child: MaterialApp(theme: AppTheme.light(), home: const PayPalAccountPage()),
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets('shows the PayPal balance next to the ledger and marks credited payments', (tester) async {
    when(() => bank.railAccount('paypal')).thenAnswer(
      (_) async => RailAccount.fromJson({
        'rail': 'PAYPAL',
        'name': 'PayPal',
        'asOf': '2026-11-13T10:00:00Z',
        'days': 30,
        'balances': [],
        'ledger': [
          {
            'currency': 'USD',
            'expected': 20.0,
            'reported': 18.42,
            'difference': -1.58,
            'asOf': '2026-11-13T09:00:00Z',
            'expectedNow': 40.0,
          },
        ],
        'transactions': [
          {
            'id': 'TX-1',
            'type': 'Payment received',
            'status': 'Completed',
            'amount': 9.0,
            'currency': 'USD',
            'fee': -0.62,
            'payerName': 'John Doe',
            'payerEmail': 'buyer@personal.example.com',
            'at': '2026-11-13T10:01:05Z',
            'matchedTopUp': {'id': 'tu-8', 'status': 'COMPLETED', 'amount': 9.0},
          },
          {
            'id': 'TX-0',
            'type': 'Withdrawal to bank',
            'status': 'Pending',
            'amount': -5.0,
            'currency': 'USD',
            'fee': null,
            'payerName': null,
            'payerEmail': null,
            'at': null,
            'matchedTopUp': null,
          },
        ],
        'openTopUps': 1,
        'warnings': ['PayPal can take up to 3 hours to list a new transaction.'],
      }),
    );

    await open(tester);

    expect(find.text('USD 18.42'), findsOneWidget);
    expect(find.text('USD 20.00'), findsOneWidget, reason: 'ledger at PayPal\'s report time');
    expect(find.text('USD 40.00'), findsOneWidget, reason: 'ledger now');
    expect(find.textContaining('PayPal balance · as of'), findsOneWidget);
    expect(find.text('John Doe'), findsOneWidget);
    expect(find.text('Credited to customer'), findsOneWidget);
    expect(find.text('Not a top-up'), findsOneWidget);
    expect(find.text('1 waiting for the customer'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('a refused request shows the reason', (tester) async {
    when(
      () => bank.railAccount('paypal'),
    ).thenThrow(const ApiException(code: 'OPERATOR_ONLY', message: 'x', statusCode: 403));

    await open(tester);

    expect(find.text('Only bank operators can see this.'), findsOneWidget);
  });
}
