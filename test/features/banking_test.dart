import 'dart:math';

import 'package:bloc_test/bloc_test.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:virtual_bank_app/core/api/api_exception.dart';
import 'package:virtual_bank_app/features/auth/data/auth_repository.dart';
import 'package:virtual_bank_app/features/auth/data/models.dart';
import 'package:virtual_bank_app/features/banking/account_details_cubit.dart';
import 'package:virtual_bank_app/features/banking/data/bank_errors.dart';
import 'package:virtual_bank_app/features/banking/data/bank_models.dart';
import 'package:virtual_bank_app/features/banking/data/bank_repository.dart';
import 'package:virtual_bank_app/features/home/home_cubit.dart';
import 'package:virtual_bank_app/shared/format.dart';

class MockAuthRepository extends Mock implements AuthRepository {}

class MockBankRepository extends Mock implements BankRepository {}

const _profile = UserProfile(
  id: 1,
  fullName: 'Rudo Moyo',
  email: 'rudo@example.com',
  mobile: '+263771234567',
  status: 'ACTIVE',
  tier: 'BASIC',
  emailVerified: true,
  mobileVerified: true,
  pinSet: true,
);
const _usd = Account(accountNumber: '1000234567', currency: 'USD', status: 'ACTIVE', balance: 500);
const _zwg = Account(accountNumber: '1000876543', currency: 'ZWG', status: 'ACTIVE', balance: 80);

BankTransaction _tx(String ref, {bool credit = false}) => BankTransaction(
  reference: ref,
  type: 'TRANSFER',
  isCredit: credit,
  amount: 10,
  balanceAfter: 490,
  counterpartyName: 'Tariro C.',
  counterpartyAccount: '******1117',
  description: null,
  createdAt: DateTime.utc(2026, 11, 13, 9),
);

TransactionPage _page(List<BankTransaction> items, {int page = 0, bool hasMore = false}) =>
    TransactionPage(items: items, page: page, hasMore: hasMore);

void main() {
  late MockAuthRepository auth;
  late MockBankRepository bank;

  setUp(() {
    auth = MockAuthRepository();
    bank = MockBankRepository();
    when(() => auth.fetchProfile()).thenAnswer((_) async => _profile);
    when(() => bank.accounts()).thenAnswer((_) async => [_usd, _zwg]);
    when(
      () => bank.transactions(
        any(),
        page: any(named: 'page'),
        size: any(named: 'size'),
      ),
    ).thenAnswer((inv) async => _page([_tx('for-${inv.positionalArguments.first}')]));
  });

  group('HomeCubit', () {
    blocTest<HomeCubit, HomeState>(
      'loads profile, all accounts and the first account\'s activity',
      build: () => HomeCubit(auth, bank),
      act: (c) => c.load(),
      expect: () => [
        const HomeState(),
        HomeState(
          status: HomeStatus.loaded,
          profile: _profile,
          accounts: const [_usd, _zwg],
          selected: _usd.accountNumber,
          recent: [_tx('for-1000234567')],
        ),
      ],
    );

    blocTest<HomeCubit, HomeState>(
      'switching account loads that account\'s activity',
      build: () => HomeCubit(auth, bank),
      seed: () => HomeState(
        status: HomeStatus.loaded,
        profile: _profile,
        accounts: const [_usd, _zwg],
        selected: _usd.accountNumber,
        recent: [_tx('old')],
      ),
      act: (c) => c.select(_zwg.accountNumber),
      expect: () => [
        const HomeState(status: HomeStatus.loaded, profile: _profile, accounts: [_usd, _zwg], selected: '1000876543'),
        HomeState(
          status: HomeStatus.loaded,
          profile: _profile,
          accounts: const [_usd, _zwg],
          selected: '1000876543',
          recent: [_tx('for-1000876543')],
        ),
      ],
    );

    blocTest<HomeCubit, HomeState>(
      'a failing activity list still shows the dashboard',
      build: () {
        when(
          () => bank.transactions(
            any(),
            page: any(named: 'page'),
            size: any(named: 'size'),
          ),
        ).thenThrow(const ApiException(code: 'NETWORK_ERROR', message: 'Cannot reach the server.'));
        return HomeCubit(auth, bank);
      },
      act: (c) => c.load(),
      skip: 1,
      expect: () => [
        const HomeState(
          status: HomeStatus.loaded,
          profile: _profile,
          accounts: [_usd, _zwg],
          selected: '1000234567',
          recentError: 'Cannot reach the server.',
        ),
      ],
    );

    test('offers only currencies the user does not hold', () {
      expect(const HomeState(accounts: [_usd]).openableCurrencies, ['ZWG', 'AED', 'ZAR', 'GBP', 'SAR', 'CNY', 'JPY', 'RUB']);
      expect(const HomeState(accounts: [_usd, _zwg]).openableCurrencies, ['AED', 'ZAR', 'GBP', 'SAR', 'CNY', 'JPY', 'RUB']);
    });
  });

  group('AccountDetailsCubit', () {
    const limits = TransferLimits(perTransferMax: 300, dailyMax: 1000, usedToday: 100, remainingToday: 900);
    final details = AccountDetails(account: _usd, createdAt: DateTime.utc(2026), limits: limits);

    blocTest<AccountDetailsCubit, AccountDetailsState>(
      'loads details and first page, then appends the next page',
      build: () {
        when(() => bank.account(_usd.accountNumber)).thenAnswer((_) async => details);
        when(
          () => bank.transactions(_usd.accountNumber, page: 0, size: any(named: 'size')),
        ).thenAnswer((_) async => _page([_tx('a')], hasMore: true));
        when(
          () => bank.transactions(_usd.accountNumber, page: 1, size: any(named: 'size')),
        ).thenAnswer((_) async => _page([_tx('b')], page: 1));
        return AccountDetailsCubit(bank, _usd.accountNumber);
      },
      act: (c) async {
        await c.load();
        await c.loadMore();
        await c.loadMore(); // no more pages: ignored
      },
      skip: 2,
      expect: () => [
        AccountDetailsState(
          status: DetailsStatus.loaded,
          details: details,
          items: [_tx('a')],
          hasMore: true,
          loadingMore: true,
        ),
        AccountDetailsState(status: DetailsStatus.loaded, details: details, items: [_tx('a'), _tx('b')], page: 1),
      ],
    );

    blocTest<AccountDetailsCubit, AccountDetailsState>(
      'shows the server error when the account cannot be loaded',
      build: () {
        when(
          () => bank.account(any()),
        ).thenThrow(const ApiException(code: 'ACCOUNT_NOT_FOUND', message: 'You have no account with that number'));
        return AccountDetailsCubit(bank, '1000000000');
      },
      act: (c) => c.load(),
      skip: 1,
      expect: () => [
        const AccountDetailsState(status: DetailsStatus.failure, error: 'You have no account with that number'),
      ],
    );
  });

  group('models', () {
    test('parse the API shapes', () {
      final d = AccountDetails.fromJson({
        'accountNumber': '1000234567',
        'currency': 'USD',
        'status': 'ACTIVE',
        'balance': 12.5,
        'createdAt': '2026-11-01T10:00:00Z',
        'transferLimits': {'perTransferMax': 5000, 'dailyMax': 10000, 'usedToday': 9000.5, 'remainingToday': 999.5},
      });
      expect(d.account.balance, 12.5);
      expect(d.limits.maxNow, 999.5);

      final tx = BankTransaction.fromJson({
        'reference': 'TRF-1',
        'type': 'TRANSFER',
        'direction': 'DEBIT',
        'amount': 20,
        'balanceAfter': 480,
        'counterpartyName': 'Tariro C.',
        'counterpartyAccount': '******1117',
        'description': 'Lunch',
        'createdAt': '2026-11-13T09:00:00Z',
      });
      expect(tx.isCredit, isFalse);
      expect(tx.signedAmount, -20);
    });

    test('idempotency keys are 32 hex characters and differ', () {
      final a = BankRepository.newIdempotencyKey(Random(1));
      final b = BankRepository.newIdempotencyKey(Random(2));
      expect(a, matches(RegExp(r'^[0-9a-f]{32}$')));
      expect(a, isNot(b));
    });
  });

  group('bankErrorText', () {
    test('words the common codes for people', () {
      expect(
        bankErrorText(const ApiException(code: 'INVALID_PIN', message: 'x', details: {'attemptsLeft': 1})),
        'Wrong PIN. 1 try left.',
      );
      expect(
        bankErrorText(const ApiException(code: 'PIN_LOCKED', message: 'x', details: {'retryAfterSeconds': 1500})),
        contains('25 minutes'),
      );
      expect(
        bankErrorText(const ApiException(code: 'CURRENCY_MISMATCH', message: 'The recipient account is in ZWG.')),
        'The recipient account is in ZWG.',
      );
      expect(bankErrorText(const ApiException(code: 'SOMETHING_NEW', message: 'Server says')), 'Server says');
      expect(bankErrorText(StateError('boom')), 'Something went wrong. Please try again.');
    });
  });

  group('format', () {
    final now = DateTime(2026, 11, 13, 18);
    test('formatWhen', () {
      expect(formatWhen(DateTime(2026, 11, 13, 9, 5), now: now), 'Today 09:05');
      expect(formatWhen(DateTime(2026, 11, 12, 22), now: now), 'Yesterday 22:00');
      expect(formatWhen(DateTime(2026, 3, 2, 8), now: now), '2 Mar 08:00');
      expect(formatWhen(DateTime(2025, 12, 31, 8), now: now), '31 Dec 2025');
    });

    test('formatAccountNumber', () => expect(formatAccountNumber('1000234567'), '100 023 4567'));

    test('normalizeMsisdn matches the API', () {
      for (final s in ['0771234567', '+263 77 123 4567', '263771234567', '771234567']) {
        expect(normalizeMsisdn(s), '263771234567', reason: s);
      }
      for (final s in ['', '0242123456', '27821234567', 'abc']) {
        expect(normalizeMsisdn(s), isNull, reason: s);
      }
      expect(formatMsisdn('263772000001'), '077 200 0001');
    });
  });
}
