import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:virtual_bank_app/core/theme/app_theme.dart';
import 'package:virtual_bank_app/features/auth/data/auth_repository.dart';
import 'package:virtual_bank_app/features/auth/data/models.dart';
import 'package:virtual_bank_app/features/payments/send_money_page.dart';
import 'package:virtual_bank_app/shared/sample_data.dart';

class MockAuthRepository extends Mock implements AuthRepository {}

void main() {
  late MockAuthRepository repo;

  setUp(() {
    repo = MockAuthRepository();
    when(() => repo.fetchAccount()).thenAnswer(
      (_) async => const AccountInfo(accountNumber: '1000234567', currency: 'USD', status: 'ACTIVE', balance: 500),
    );
  });

  Future<void> open(WidgetTester tester, {SamplePerson? to}) async {
    // Small phone, so the keypad layout is checked where space is tightest.
    tester.view.physicalSize = const Size(375, 667);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      RepositoryProvider<AuthRepository>.value(
        value: repo,
        child: MaterialApp(
          theme: AppTheme.light(),
          home: SendMoneyPage(recipient: to),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  Future<void> type(WidgetTester tester, String keys) async {
    for (final k in keys.split('')) {
      await tester.tap(find.bySemanticsLabel(k));
      await tester.pump();
    }
    await tester.pumpAndSettle();
  }

  Finder amount(String shown) => find.textContaining(shown, findRichText: true);

  FilledButton reviewButton(WidgetTester tester) =>
      tester.widget<FilledButton>(find.widgetWithText(FilledButton, 'Review'));

  testWidgets('full journey: amount, review, confirm, success', (tester) async {
    await open(tester, to: samplePeople.first);
    expect(find.text('Available USD 500.00'), findsOneWidget);
    expect(reviewButton(tester).onPressed, isNull, reason: 'nothing typed yet');

    await type(tester, '120');
    expect(amount('120'), findsWidgets);

    await tester.tap(find.text('Review'));
    await tester.pumpAndSettle();
    expect(find.text('USD 120.00'), findsWidgets);
    expect(find.textContaining('no money will move'), findsOneWidget);

    await tester.tap(find.text('Confirm and send'));
    await tester.pump(const Duration(milliseconds: 1300));
    await tester.pumpAndSettle();
    expect(find.text('Sent'), findsOneWidget);
    expect(find.textContaining('no money moved'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('blocks amounts above the available balance', (tester) async {
    await open(tester, to: samplePeople.first);
    await type(tester, '999');

    expect(find.text('More than your available balance'), findsOneWidget);
    expect(reviewButton(tester).onPressed, isNull);
  });

  testWidgets('keypad refuses a second dot and a third decimal', (tester) async {
    await open(tester, to: samplePeople.first);
    await type(tester, '.5.55');

    expect(amount('0.55'), findsOneWidget);
    expect(amount('0.555'), findsNothing);
  });

  testWidgets('without a preset recipient, picking someone moves to the amount', (tester) async {
    await open(tester);
    expect(find.text('Send to'), findsOneWidget);

    await tester.tap(find.text('Mum'));
    await tester.pumpAndSettle();

    expect(find.text('Mum · CBZ'), findsOneWidget);
    expect(find.text('Amount'), findsOneWidget);
  });
}
