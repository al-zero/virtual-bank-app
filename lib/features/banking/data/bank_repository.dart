import 'dart:math';

import 'package:virtual_bank_app/core/api/api_client.dart';
import 'package:virtual_bank_app/features/banking/data/bank_models.dart';

/// Accounts, history, transfers and the transaction PIN (API phase 3).
class BankRepository {
  BankRepository(this._api);

  final ApiClient _api;

  static String _path(String accountNumber) => Uri.encodeComponent(accountNumber);

  Future<List<Account>> accounts() async {
    final res = await _api.get('/api/v1/accounts', auth: true);
    return [for (final a in res.data as List) Account.fromJson(a as Map<String, dynamic>)];
  }

  Future<Account> openAccount(String currency) async {
    final res = await _api.post('/api/v1/accounts', data: {'currency': currency}, auth: true);
    return Account.fromJson(res.data as Map<String, dynamic>);
  }

  Future<AccountDetails> account(String accountNumber) async {
    final res = await _api.get('/api/v1/accounts/${_path(accountNumber)}', auth: true);
    return AccountDetails.fromJson(res.data as Map<String, dynamic>);
  }

  /// Newest first.
  Future<TransactionPage> transactions(String accountNumber, {int page = 0, int size = 20}) async {
    final res = await _api.get(
      '/api/v1/accounts/${_path(accountNumber)}/transactions',
      query: {'page': page, 'size': size},
      auth: true,
    );
    return TransactionPage.fromJson(res.data as Map<String, dynamic>);
  }

  Future<Recipient> lookup(String accountNumber) async {
    final res = await _api.get('/api/v1/accounts/lookup/${_path(accountNumber)}', auth: true);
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
        if (description != null && description.isNotEmpty) 'description': description,
      },
    );
    return TransferResult.fromJson(res.data as Map<String, dynamic>);
  }

  /// Sets the PIN the first time and changes it afterwards. The password confirms it is the owner.
  Future<void> setPin({required String password, required String pin}) =>
      _api.put('/api/v1/me/pin', data: {'password': password, 'pin': pin}, auth: true);

  /// A random 32-character key for one transfer attempt.
  static String newIdempotencyKey([Random? random]) {
    final r = random ?? Random.secure();
    return List.generate(16, (_) => r.nextInt(256).toRadixString(16).padLeft(2, '0')).join();
  }
}
