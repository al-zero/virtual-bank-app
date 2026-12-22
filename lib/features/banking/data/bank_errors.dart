import 'package:virtual_bank_app/core/api/api_exception.dart';

/// Text for ledger and transfer errors, worded the same as the web app. Unknown codes fall back
/// to the server's own message.
String bankErrorText(Object error) {
  if (error is! ApiException) return 'Something went wrong. Please try again.';
  final e = error;
  final d = e.details;
  switch (e.code) {
    case 'INVALID_PIN':
      final left = _int(d['attemptsLeft']);
      return left == null
          ? 'Wrong PIN.'
          : 'Wrong PIN. $left ${left == 1 ? 'try' : 'tries'} left.';
    case 'PIN_LOCKED':
      return 'PIN locked. Try again in ${_minutes(e)}.';
    case 'PIN_NOT_SET':
      return 'Set a transaction PIN first.';
    case 'WEAK_PIN':
      return e.message;
    case 'INSUFFICIENT_FUNDS':
      return 'Not enough money.';
    case 'SELF_TRANSFER':
      return "That's your own account.";
    case 'CURRENCY_MISMATCH':
    case 'LIMIT_PER_TRANSFER':
      // The server's message names the currency or the limit.
      return e.message;
    case 'LIMIT_DAILY':
      final left = d['remainingToday'];
      return left == null
          ? "Over today's limit."
          : "Over today's limit. $left left today.";
    case 'RECIPIENT_NOT_FOUND':
      return 'No account with that number.';
    case 'INVALID_ACCOUNT_NUMBER':
      return 'Check the account number.';
    case 'RECIPIENT_INACTIVE':
      return "This account can't receive money now.";
    case 'RAIL_UNAVAILABLE':
      // The server names the provider (PayPal, EcoCash, Ziina, ...).
      return e.message;
    case 'INVALID_PAYER':
    case 'INVALID_DESTINATION':
    case 'RAIL_NO_PAYOUT':
      return e.message;
    case 'OPERATOR_ONLY':
      return 'Only bank operators can see this.';
    case 'RAIL_NOT_AVAILABLE':
      return 'That payment method is off right now.';
    case 'TOPUP_LIMIT':
    case 'TOPUP_MINIMUM':
    case 'FX_QUOTE_EXPIRED':
    case 'FX_NOT_SUPPORTED':
    case 'FX_RATE_UNAVAILABLE':
    case 'FX_AMOUNT_TOO_SMALL':
    case 'FX_SAME_CURRENCY':
    case 'RAIL_CURRENCY':
    case 'RAIL_REJECTED':
      return e.message;
    case 'CONCURRENT_UPDATE':
      return 'Busy. Please try again.';
    case 'IDEMPOTENCY_KEY_REUSED':
      return 'This transfer changed. Review it again.';
    default:
      return e.userMessage;
  }
}

int? _int(Object? v) =>
    v is num ? v.toInt() : (v is String ? int.tryParse(v) : null);

String _minutes(ApiException e) {
  final s = e.retryAfterSeconds;
  if (s == null) return 'a few minutes';
  final m = (s / 60).ceil();
  return m <= 1 ? 'about a minute' : '$m minutes';
}
