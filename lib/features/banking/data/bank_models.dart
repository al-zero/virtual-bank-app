import 'package:equatable/equatable.dart';

/// Shapes returned by the virtual-bank-api ledger endpoints. The API is the source of truth:
/// amounts here are for display only and all money maths happens on the server.

/// Currencies configured in the API (`app.accounts.currencies`).
const supportedCurrencies = ['USD', 'ZWG'];

double _money(Object? v) => (v as num).toDouble();

class Account extends Equatable {
  const Account({required this.accountNumber, required this.currency, required this.status, required this.balance});

  factory Account.fromJson(Map<String, dynamic> json) => Account(
    accountNumber: json['accountNumber'] as String,
    currency: json['currency'] as String,
    status: json['status'] as String,
    balance: _money(json['balance']),
  );

  final String accountNumber;
  final String currency;
  final String status;
  final double balance;

  bool get isActive => status == 'ACTIVE';

  @override
  List<Object?> get props => [accountNumber, currency, status, balance];
}

class TransferLimits extends Equatable {
  const TransferLimits({
    required this.perTransferMax,
    required this.dailyMax,
    required this.usedToday,
    required this.remainingToday,
  });

  factory TransferLimits.fromJson(Map<String, dynamic> json) => TransferLimits(
    perTransferMax: _money(json['perTransferMax']),
    dailyMax: _money(json['dailyMax']),
    usedToday: _money(json['usedToday']),
    remainingToday: _money(json['remainingToday']),
  );

  final double perTransferMax;
  final double dailyMax;
  final double usedToday;
  final double remainingToday;

  /// The most that can be sent in one transfer right now.
  double get maxNow => perTransferMax < remainingToday ? perTransferMax : remainingToday;

  @override
  List<Object?> get props => [perTransferMax, dailyMax, usedToday, remainingToday];
}

class AccountDetails extends Equatable {
  const AccountDetails({required this.account, required this.createdAt, required this.limits});

  factory AccountDetails.fromJson(Map<String, dynamic> json) => AccountDetails(
    account: Account.fromJson(json),
    createdAt: DateTime.parse(json['createdAt'] as String),
    limits: TransferLimits.fromJson(json['transferLimits'] as Map<String, dynamic>),
  );

  final Account account;
  final DateTime createdAt;
  final TransferLimits limits;

  @override
  List<Object?> get props => [account, createdAt, limits];
}

class BankTransaction extends Equatable {
  const BankTransaction({
    required this.reference,
    required this.type,
    required this.isCredit,
    required this.amount,
    required this.balanceAfter,
    required this.counterpartyName,
    required this.counterpartyAccount,
    required this.description,
    required this.createdAt,
  });

  factory BankTransaction.fromJson(Map<String, dynamic> json) => BankTransaction(
    reference: json['reference'] as String,
    type: json['type'] as String,
    isCredit: json['direction'] == 'CREDIT',
    amount: _money(json['amount']),
    balanceAfter: _money(json['balanceAfter']),
    counterpartyName: json['counterpartyName'] as String,
    counterpartyAccount: json['counterpartyAccount'] as String?,
    description: json['description'] as String?,
    createdAt: DateTime.parse(json['createdAt'] as String),
  );

  final String reference;

  /// TRANSFER or FUNDING.
  final String type;
  final bool isCredit;

  /// Always positive; [isCredit] says which way it went.
  final double amount;
  final double balanceAfter;

  /// Masked by the server, e.g. "Tariro C.", or "Virtual Bank" for funding.
  final String counterpartyName;

  /// Masked account number, or null for the bank's own accounts.
  final String? counterpartyAccount;
  final String? description;
  final DateTime createdAt;

  /// Positive for money in, negative for money out.
  double get signedAmount => isCredit ? amount : -amount;

  @override
  List<Object?> get props => [reference, isCredit, amount, balanceAfter, createdAt];
}

class TransactionPage extends Equatable {
  const TransactionPage({required this.items, required this.page, required this.hasMore});

  factory TransactionPage.fromJson(Map<String, dynamic> json) => TransactionPage(
    items: [for (final i in json['items'] as List) BankTransaction.fromJson(i as Map<String, dynamic>)],
    page: (json['page'] as num).toInt(),
    hasMore: json['hasMore'] as bool,
  );

  final List<BankTransaction> items;
  final int page;
  final bool hasMore;

  @override
  List<Object?> get props => [items, page, hasMore];
}

/// Who an account number belongs to, checked before sending. The name is masked by the server.
class Recipient extends Equatable {
  const Recipient({required this.accountNumber, required this.currency, required this.holderName});

  factory Recipient.fromJson(Map<String, dynamic> json) => Recipient(
    accountNumber: json['accountNumber'] as String,
    currency: json['currency'] as String,
    holderName: json['holderName'] as String,
  );

  final String accountNumber;
  final String currency;
  final String holderName;

  @override
  List<Object?> get props => [accountNumber, currency, holderName];
}

class TransferResult extends Equatable {
  const TransferResult({
    required this.reference,
    required this.status,
    required this.currency,
    required this.amount,
    required this.recipientName,
    required this.balanceAfter,
    required this.createdAt,
  });

  factory TransferResult.fromJson(Map<String, dynamic> json) => TransferResult(
    reference: json['reference'] as String,
    status: json['status'] as String,
    currency: json['currency'] as String,
    amount: _money(json['amount']),
    recipientName: json['recipientName'] as String,
    balanceAfter: _money(json['balanceAfter']),
    createdAt: DateTime.parse(json['createdAt'] as String),
  );

  final String reference;
  final String status;
  final String currency;
  final double amount;
  final String recipientName;
  final double balanceAfter;
  final DateTime createdAt;

  @override
  List<Object?> get props => [reference, status, currency, amount, recipientName, balanceAfter, createdAt];
}
