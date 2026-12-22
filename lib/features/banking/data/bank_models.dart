import 'package:equatable/equatable.dart';

/// Shapes returned by the virtual-bank-api ledger endpoints. The API is the source of truth:
/// amounts here are for display only and all money maths happens on the server.

/// Currencies configured in the API (`app.accounts.currencies`).
const supportedCurrencies = ['USD', 'ZWG', 'AED', 'ZAR', 'GBP', 'SAR', 'CNY', 'JPY', 'RUB'];

double _money(Object? v) => (v as num).toDouble();

class Account extends Equatable {
  const Account({
    required this.accountNumber,
    required this.currency,
    required this.status,
    required this.balance,
  });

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
  double get maxNow =>
      perTransferMax < remainingToday ? perTransferMax : remainingToday;

  @override
  List<Object?> get props => [
    perTransferMax,
    dailyMax,
    usedToday,
    remainingToday,
  ];
}

class AccountDetails extends Equatable {
  const AccountDetails({
    required this.account,
    required this.createdAt,
    required this.limits,
  });

  factory AccountDetails.fromJson(Map<String, dynamic> json) => AccountDetails(
    account: Account.fromJson(json),
    createdAt: DateTime.parse(json['createdAt'] as String),
    limits: TransferLimits.fromJson(
      json['transferLimits'] as Map<String, dynamic>,
    ),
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

  factory BankTransaction.fromJson(Map<String, dynamic> json) =>
      BankTransaction(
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
  List<Object?> get props => [
    reference,
    isCredit,
    amount,
    balanceAfter,
    createdAt,
  ];
}

class TransactionPage extends Equatable {
  const TransactionPage({
    required this.items,
    required this.page,
    required this.hasMore,
  });

  factory TransactionPage.fromJson(Map<String, dynamic> json) =>
      TransactionPage(
        items: [
          for (final i in json['items'] as List)
            BankTransaction.fromJson(i as Map<String, dynamic>),
        ],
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
  const Recipient({
    required this.accountNumber,
    required this.currency,
    required this.holderName,
  });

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
  List<Object?> get props => [
    reference,
    status,
    currency,
    amount,
    recipientName,
    balanceAfter,
    createdAt,
  ];
}

/// A payment provider the API has switched on (GET /rails).
class PaymentRail extends Equatable {
  const PaymentRail({
    required this.code,
    required this.name,
    required this.canPayIn,
    required this.canPayOut,
    required this.currencies,
    required this.simulated,
    this.payoutDestination,
    this.payInMethod,
  });

  factory PaymentRail.fromJson(Map<String, dynamic> json) => PaymentRail(
    code: json['code'] as String,
    name: json['name'] as String,
    canPayIn: json['canPayIn'] as bool,
    canPayOut: json['canPayOut'] as bool,
    currencies: [for (final c in json['currencies'] as List) c as String],
    simulated: json['simulated'] as bool? ?? false,
    payoutDestination: json['payoutDestination'] as String?,
    payInMethod: json['payInMethod'] as String?,
  );

  final String code;
  final String name;
  final bool canPayIn;
  final bool canPayOut;
  final List<String> currencies;

  /// Moves no real money (local development only).
  final bool simulated;

  /// What a withdrawal asks for: EMAIL (PayPal), PHONE (EcoCash) or TEXT. Null when the rail cannot pay out.
  final String? payoutDestination;

  /// How a top-up is approved: REDIRECT (provider's web page) or PHONE (PIN prompt on the phone; needs a number).
  final String? payInMethod;

  bool get approvesOnPhone => payInMethod == 'PHONE';

  bool canTopUp(String currency) => canPayIn && currencies.contains(currency);

  bool canWithdraw(String currency) =>
      canPayOut && currencies.contains(currency);

  @override
  List<Object?> get props => [
    code,
    name,
    canPayIn,
    canPayOut,
    currencies,
    simulated,
  ];
}

enum TopUpStatus {
  created,
  completed,
  failed,
  cancelled;

  static TopUpStatus parse(String s) => switch (s) {
    'COMPLETED' => completed,
    'FAILED' => failed,
    'CANCELLED' => cancelled,
    _ => created,
  };

  bool get isFinal => this != created;
}

class TopUp extends Equatable {
  const TopUp({
    required this.id,
    required this.rail,
    required this.railName,
    required this.simulated,
    required this.status,
    required this.amount,
    required this.currency,
    required this.accountNumber,
    this.approvalUrl,
    this.reference,
    this.failureReason,
  });

  factory TopUp.fromJson(Map<String, dynamic> json) => TopUp(
    id: json['id'] as String,
    rail: json['rail'] as String,
    railName: json['railName'] as String,
    simulated: json['simulated'] as bool? ?? false,
    status: TopUpStatus.parse(json['status'] as String),
    amount: _money(json['amount']),
    currency: json['currency'] as String,
    accountNumber: json['accountNumber'] as String,
    approvalUrl: json['approvalUrl'] as String?,
    reference: json['reference'] as String?,
    failureReason: json['failureReason'] as String?,
  );

  final String id;
  final String rail;
  final String railName;
  final bool simulated;
  final TopUpStatus status;
  final double amount;
  final String currency;
  final String accountNumber;

  /// Where the user approves the payment; only while [TopUpStatus.created].
  final String? approvalUrl;

  /// Ledger reference once completed.
  final String? reference;
  final String? failureReason;

  @override
  List<Object?> get props => [
    id,
    status,
    amount,
    currency,
    approvalUrl,
    reference,
    failureReason,
  ];
}

/// Operators only: the bank's own account at a payment provider, set against our ledger.
class RailAccount extends Equatable {
  const RailAccount({
    required this.name,
    required this.asOf,
    required this.days,
    required this.ledger,
    required this.transactions,
    required this.openTopUps,
    required this.warnings,
  });

  factory RailAccount.fromJson(Map<String, dynamic> json) => RailAccount(
    name: json['name'] as String,
    asOf: DateTime.parse(json['asOf'] as String),
    days: (json['days'] as num).toInt(),
    ledger: [
      for (final l in json['ledger'] as List)
        LedgerCheck.fromJson(l as Map<String, dynamic>),
    ],
    transactions: [
      for (final t in json['transactions'] as List)
        ProviderTransaction.fromJson(t as Map<String, dynamic>),
    ],
    openTopUps: (json['openTopUps'] as num).toInt(),
    warnings: [for (final w in json['warnings'] as List) w as String],
  );

  final String name;
  final DateTime asOf;
  final int days;
  final List<LedgerCheck> ledger;
  final List<ProviderTransaction> transactions;
  final int openTopUps;
  final List<String> warnings;

  @override
  List<Object?> get props => [
    name,
    asOf,
    ledger,
    transactions,
    openTopUps,
    warnings,
  ];
}

/// Both figures are for [asOf], the provider's report time: [expected] is our ledger then, [reported] the provider
/// then. [expectedNow] is the ledger today, including payments the provider has not reported yet.
class LedgerCheck extends Equatable {
  const LedgerCheck({
    required this.currency,
    required this.expected,
    required this.expectedNow,
    this.reported,
    this.difference,
    this.asOf,
  });

  factory LedgerCheck.fromJson(Map<String, dynamic> json) => LedgerCheck(
    currency: json['currency'] as String,
    expected: _money(json['expected']),
    expectedNow: _money(json['expectedNow'] ?? json['expected']),
    reported: (json['reported'] as num?)?.toDouble(),
    difference: (json['difference'] as num?)?.toDouble(),
    asOf: json['asOf'] == null ? null : DateTime.parse(json['asOf'] as String),
  );

  final String currency;
  final double expected;
  final double expectedNow;
  final double? reported;
  final double? difference;
  final DateTime? asOf;

  @override
  List<Object?> get props => [currency, expected, reported, difference];
}

class ProviderTransaction extends Equatable {
  const ProviderTransaction({
    required this.id,
    required this.type,
    required this.status,
    required this.currency,
    this.amount,
    this.fee,
    this.payerName,
    this.payerEmail,
    this.at,
    this.topUpStatus,
  });

  factory ProviderTransaction.fromJson(Map<String, dynamic> json) {
    final match = json['matchedTopUp'] as Map<String, dynamic>?;
    final at = json['at'] as String?;
    return ProviderTransaction(
      id: json['id'] as String,
      type: json['type'] as String,
      status: json['status'] as String,
      currency: json['currency'] as String,
      amount: (json['amount'] as num?)?.toDouble(),
      fee: (json['fee'] as num?)?.toDouble(),
      payerName: json['payerName'] as String?,
      payerEmail: json['payerEmail'] as String?,
      at: at == null ? null : DateTime.parse(at),
      topUpStatus: match == null
          ? null
          : TopUpStatus.parse(match['status'] as String),
    );
  }

  final String id;
  final String type;
  final String status;
  final String currency;
  final double? amount;
  final double? fee;
  final String? payerName;
  final String? payerEmail;
  final DateTime? at;

  /// Status of our top-up this payment belongs to; null when it is not a top-up.
  final TopUpStatus? topUpStatus;

  @override
  List<Object?> get props => [id, type, status, amount, fee, at, topUpStatus];
}

/// A withdrawal. [TopUpStatus.created]: the money is held and the rail is still sending it;
/// [TopUpStatus.failed]: it came back to the account.
class Withdrawal extends Equatable {
  const Withdrawal({
    required this.id,
    required this.railName,
    required this.simulated,
    required this.status,
    required this.amount,
    required this.currency,
    required this.destination,
    this.providerStatus,
    this.reference,
    this.failureReason,
  });

  factory Withdrawal.fromJson(Map<String, dynamic> json) => Withdrawal(
    id: json['id'] as String,
    railName: json['railName'] as String,
    simulated: json['simulated'] as bool? ?? false,
    status: TopUpStatus.parse(json['status'] as String),
    amount: _money(json['amount']),
    currency: json['currency'] as String,
    destination: json['destination'] as String,
    providerStatus: json['providerStatus'] as String?,
    reference: json['reference'] as String?,
    failureReason: json['failureReason'] as String?,
  );

  final String id;
  final String railName;
  final bool simulated;
  final TopUpStatus status;
  final double amount;
  final String currency;
  final String destination;

  /// The provider's own word, e.g. UNCLAIMED (sent; the recipient has not accepted it yet).
  final String? providerStatus;
  final String? reference;
  final String? failureReason;

  @override
  List<Object?> get props => [id, status, providerStatus, failureReason];
}

/// Where a move between rails stands. See the API's MoveService.
enum MoveStatus {
  /// Waiting for the source rail: approve on its page or on the phone.
  payingIn,

  /// The money arrived and is on its way to the destination.
  sending,
  completed,

  /// Arrived but could not be sent on, so it is in the account ([Move.note] says why).
  kept,

  /// The source payment did not happen; nothing was taken.
  failed;

  static MoveStatus parse(String s) => switch (s) {
    'SENDING' => sending,
    'COMPLETED' => completed,
    'KEPT' => kept,
    'FAILED' => failed,
    _ => payingIn,
  };

  bool get isFinal => this == completed || this == kept || this == failed;
}

/// Money moved from one rail to another through the customer's account, e.g. PayPal to EcoCash.
class Move extends Equatable {
  const Move({
    required this.id,
    required this.status,
    required this.amount,
    required this.currency,
    required this.fromRail,
    required this.fromName,
    required this.toRail,
    required this.toName,
    required this.destination,
    this.payer,
    this.approvalUrl,
    this.providerStatus,
    this.note,
  });

  factory Move.fromJson(Map<String, dynamic> json) => Move(
    id: json['id'] as String,
    status: MoveStatus.parse(json['status'] as String),
    amount: _money(json['amount']),
    currency: json['currency'] as String,
    fromRail: json['fromRail'] as String,
    fromName: json['fromName'] as String,
    toRail: json['toRail'] as String,
    toName: json['toName'] as String,
    destination: json['destination'] as String,
    payer: json['payer'] as String?,
    approvalUrl: json['approvalUrl'] as String?,
    providerStatus: json['providerStatus'] as String?,
    note: json['note'] as String?,
  );

  final String id;
  final MoveStatus status;
  final double amount;
  final String currency;
  final String fromRail;
  final String fromName;
  final String toRail;
  final String toName;
  final String destination;
  final String? payer;
  final String? approvalUrl;
  final String? providerStatus;
  final String? note;

  @override
  List<Object?> get props => [id, status, amount, providerStatus, note];
}

/// Today's rate for a currency pair: 1 [from] = [rate] [to]. [source] is LIVE (market feed) or PEG (official peg,
/// used when the feed is down).
class FxRate extends Equatable {
  const FxRate({
    required this.from,
    required this.to,
    required this.rate,
    required this.source,
  });

  factory FxRate.fromJson(Map<String, dynamic> json) => FxRate(
    from: json['from'] as String,
    to: json['to'] as String,
    rate: (json['rate'] as num).toDouble(),
    source: json['source'] as String,
  );

  final String from;
  final String to;
  final double rate;
  final String source;

  @override
  List<Object?> get props => [from, to, rate, source];
}

/// A quoted rate between two of the user's own accounts ([isCompleted] false), or the conversion once made.
class FxConversion extends Equatable {
  const FxConversion({
    required this.quoteId,
    required this.status,
    required this.fromAccountNumber,
    required this.toAccountNumber,
    required this.fromCurrency,
    required this.toCurrency,
    required this.sellAmount,
    required this.buyAmount,
    required this.rate,
    required this.rateSource,
    required this.expiresAt,
    this.fromBalance,
    this.toBalance,
  });

  factory FxConversion.fromJson(Map<String, dynamic> json) => FxConversion(
    quoteId: json['quoteId'] as String,
    status: json['status'] as String,
    fromAccountNumber: json['fromAccountNumber'] as String,
    toAccountNumber: json['toAccountNumber'] as String,
    fromCurrency: json['fromCurrency'] as String,
    toCurrency: json['toCurrency'] as String,
    sellAmount: _money(json['sellAmount']),
    buyAmount: _money(json['buyAmount']),
    rate: _money(json['rate']),
    rateSource: json['rateSource'] as String,
    expiresAt: DateTime.parse(json['expiresAt'] as String),
    fromBalance: json['fromBalance'] == null
        ? null
        : _money(json['fromBalance']),
    toBalance: json['toBalance'] == null ? null : _money(json['toBalance']),
  );

  final String quoteId;

  /// QUOTED or COMPLETED.
  final String status;
  final String fromAccountNumber;
  final String toAccountNumber;
  final String fromCurrency;
  final String toCurrency;
  final double sellAmount;
  final double buyAmount;
  final double rate;
  final String rateSource;
  final DateTime expiresAt;
  final double? fromBalance;
  final double? toBalance;

  bool get isCompleted => status == 'COMPLETED';

  @override
  List<Object?> get props => [quoteId, status, sellAmount, buyAmount, rate];
}
