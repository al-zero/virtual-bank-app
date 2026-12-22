import 'dart:math';

import 'package:virtual_bank_app/core/api/api_client.dart';
import 'package:virtual_bank_app/features/banking/data/bank_models.dart';

/// Accounts, history, transfers and the transaction PIN (API phase 3).
class BankRepository {
  BankRepository(this._api);

  final ApiClient _api;

  static String _path(String accountNumber) =>
      Uri.encodeComponent(accountNumber);

  Future<List<Account>> accounts() async {
    final res = await _api.get('/api/v1/accounts', auth: true);
    return [
      for (final a in res.data as List)
        Account.fromJson(a as Map<String, dynamic>),
    ];
  }

  Future<Account> openAccount(String currency) async {
    final res = await _api.post(
      '/api/v1/accounts',
      data: {'currency': currency},
      auth: true,
    );
    return Account.fromJson(res.data as Map<String, dynamic>);
  }

  Future<AccountDetails> account(String accountNumber) async {
    final res = await _api.get(
      '/api/v1/accounts/${_path(accountNumber)}',
      auth: true,
    );
    return AccountDetails.fromJson(res.data as Map<String, dynamic>);
  }

  /// Newest first.
  Future<TransactionPage> transactions(
    String accountNumber, {
    int page = 0,
    int size = 20,
  }) async {
    final res = await _api.get(
      '/api/v1/accounts/${_path(accountNumber)}/transactions',
      query: {'page': page, 'size': size},
      auth: true,
    );
    return TransactionPage.fromJson(res.data as Map<String, dynamic>);
  }

  Future<Recipient> lookup(String accountNumber) async {
    final res = await _api.get(
      '/api/v1/accounts/lookup/${_path(accountNumber)}',
      auth: true,
    );
    return Recipient.fromJson(res.data as Map<String, dynamic>);
  }

  /// Reuse the same [idempotencyKey] when retrying the same transfer, so it is never sent twice.
  Future<TransferResult> transfer({
    required String fromAccountNumber,
    required String toAccountNumber,
    required String amount,
    required String pin,
    required String idempotencyKey,
    String? description,
  }) async {
    final res = await _api.post(
      '/api/v1/transfers',
      auth: true,
      headers: {'Idempotency-Key': idempotencyKey},
      data: {
        'fromAccountNumber': fromAccountNumber,
        'toAccountNumber': toAccountNumber,
        // Sent as a number parsed from the typed text, so no binary rounding is added.
        'amount': num.parse(amount),
        'pin': pin,
        if (description != null && description.isNotEmpty)
          'description': description,
      },
    );
    return TransferResult.fromJson(res.data as Map<String, dynamic>);
  }

  /// Takes and holds the money, then sends it through [rail]. Reuse [idempotencyKey] when retrying.
  Future<Withdrawal> withdraw({
    required String accountNumber,
    required String amount,
    required String rail,
    required String destination,
    required String pin,
    required String idempotencyKey,
  }) async {
    final res = await _api.post(
      '/api/v1/withdrawals',
      auth: true,
      headers: {'Idempotency-Key': idempotencyKey},
      data: {
        'accountNumber': accountNumber,
        'amount': num.parse(amount),
        'rail': rail,
        'destination': destination,
        'pin': pin,
      },
    );
    return Withdrawal.fromJson(res.data as Map<String, dynamic>);
  }

  /// Asks the rail for news on a withdrawal that is still being sent.
  Future<Withdrawal> refreshWithdrawal(String id) async {
    final res = await _api.post(
      '/api/v1/withdrawals/${_path(id)}/refresh',
      auth: true,
    );
    return Withdrawal.fromJson(res.data as Map<String, dynamic>);
  }

  /// Operators only: the bank's account at [rail] over the last [days] days.
  Future<RailAccount> railAccount(String rail, {int days = 30}) async {
    final res = await _api.get(
      '/api/v1/admin/rails/${_path(rail)}/account',
      query: {'days': days},
      auth: true,
    );
    return RailAccount.fromJson(res.data as Map<String, dynamic>);
  }

  Future<List<PaymentRail>> rails() async {
    final res = await _api.get('/api/v1/rails', auth: true);
    return [
      for (final r in res.data as List)
        PaymentRail.fromJson(r as Map<String, dynamic>),
    ];
  }

  /// Starts a top-up. Reuse [idempotencyKey] when retrying, so a retry returns the first top-up.
  Future<TopUp> startTopUp({
    required String accountNumber,
    required String amount,
    required String rail,
    required String idempotencyKey,
    String? payer,
  }) async {
    final res = await _api.post(
      '/api/v1/topups',
      auth: true,
      headers: {'Idempotency-Key': idempotencyKey},
      // MOBILE: after paying, the API sends the browser back into this app (vbank://app/topup/<id>).
      data: {
        'accountNumber': accountNumber,
        'amount': num.parse(amount),
        'rail': rail,
        'client': 'MOBILE',
        'payer': ?payer,
      },
    );
    return TopUp.fromJson(res.data as Map<String, dynamic>);
  }

  Future<TopUp> topUp(String id) async {
    final res = await _api.get('/api/v1/topups/${_path(id)}', auth: true);
    return TopUp.fromJson(res.data as Map<String, dynamic>);
  }

  /// Finishes an approved top-up (captures with the provider). Safe to repeat; returns the current state.
  Future<TopUp> captureTopUp(String id) async {
    final res = await _api.post(
      '/api/v1/topups/${_path(id)}/capture',
      auth: true,
    );
    return TopUp.fromJson(res.data as Map<String, dynamic>);
  }

  /// Moves money from one rail to another in one step (e.g. PayPal in, EcoCash out). Reuse [idempotencyKey]
  /// when retrying. [payer] is the number paying, for a phone source like EcoCash.
  Future<Move> startMove({
    required String accountNumber,
    required String amount,
    required String fromRail,
    required String toRail,
    required String destination,
    required String pin,
    required String idempotencyKey,
    String? payer,
  }) async {
    final res = await _api.post(
      '/api/v1/moves',
      auth: true,
      headers: {'Idempotency-Key': idempotencyKey},
      data: {
        'accountNumber': accountNumber,
        'amount': num.parse(amount),
        'fromRail': fromRail,
        'payer': ?payer,
        'toRail': toRail,
        'destination': destination,
        'pin': pin,
        'client': 'MOBILE',
      },
    );
    return Move.fromJson(res.data as Map<String, dynamic>);
  }

  Future<Move> move(String id) async {
    final res = await _api.get('/api/v1/moves/${_path(id)}', auth: true);
    return Move.fromJson(res.data as Map<String, dynamic>);
  }

  /// Checks the source payment and moves it along. Safe to repeat.
  Future<Move> refreshMove(String id) async {
    final res = await _api.post(
      '/api/v1/moves/${_path(id)}/refresh',
      auth: true,
    );
    return Move.fromJson(res.data as Map<String, dynamic>);
  }

  /// Today's conversion rate, for display. A quote fixes the rate used.
  Future<FxRate> fxRate({required String from, required String to}) async {
    final res = await _api.get(
      '/api/v1/fx/rates',
      query: {'from': from, 'to': to},
      auth: true,
    );
    return FxRate.fromJson(res.data as Map<String, dynamic>);
  }

  /// Fixes a rate for converting [amount] between two of the user's accounts. Nothing moves yet.
  Future<FxConversion> fxQuote({
    required String fromAccountNumber,
    required String toAccountNumber,
    required String amount,
  }) async {
    final res = await _api.post(
      '/api/v1/fx/quotes',
      auth: true,
      data: {
        'fromAccountNumber': fromAccountNumber,
        'toAccountNumber': toAccountNumber,
        'amount': num.parse(amount),
      },
    );
    return FxConversion.fromJson(res.data as Map<String, dynamic>);
  }

  /// Converts at a quoted rate. Sending the same quote again returns the same conversion.
  Future<FxConversion> fxConvert({
    required String quoteId,
    required String pin,
  }) async {
    final res = await _api.post(
      '/api/v1/fx/conversions',
      auth: true,
      data: {'quoteId': quoteId, 'pin': pin},
    );
    return FxConversion.fromJson(res.data as Map<String, dynamic>);
  }

  /// Sets the PIN the first time and changes it afterwards. The password confirms it is the owner.
  Future<void> setPin({required String password, required String pin}) =>
      _api.put(
        '/api/v1/me/pin',
        data: {'password': password, 'pin': pin},
        auth: true,
      );

  /// A random 32-character key for one transfer attempt.
  static String newIdempotencyKey([Random? random]) {
    final r = random ?? Random.secure();
    return List.generate(
      16,
      (_) => r.nextInt(256).toRadixString(16).padLeft(2, '0'),
    ).join();
  }
}
