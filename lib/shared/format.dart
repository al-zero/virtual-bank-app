/// Decimals a currency has: none for yen, 2 for the rest.
int currencyDecimals(String? currency) => currency == 'JPY' ? 0 : 2;

/// `1234.5` → `1,234.50`, or `1,235` for a currency without decimals (JPY).
/// Display only; money maths happens on the server.
String formatAmount(double value, [String? currency]) {
  final parts = value.abs().toStringAsFixed(currencyDecimals(currency)).split('.');
  final whole = parts[0].replaceAllMapped(RegExp(r'\B(?=(\d{3})+(?!\d))'), (_) => ',');
  return parts.length == 2 ? '$whole.${parts[1]}' : whole;
}

/// One-tap amounts worth roughly the same in every currency.
List<int> quickAmounts(String? currency) => switch (currency) {
  'JPY' => const [1000, 3000, 5000, 10000],
  'RUB' => const [1000, 2000, 5000, 10000],
  'ZAR' || 'ZWG' => const [100, 200, 500, 1000],
  'CNY' || 'AED' || 'SAR' => const [50, 100, 200, 500],
  _ => const [10, 20, 50, 100],
};

/// Why [amount] cannot be used in [currency], or null when it can. Catches an amount typed before switching to JPY.
String? decimalsProblem(double amount, String? currency) =>
    currencyDecimals(currency) == 0 && amount != amount.truncateToDouble()
    ? '$currency has no decimals. Enter a whole amount'
    : null;

/// [amount] at [rate], rounded down to the target currency's smallest unit, like the API.
double convertAmount(double amount, double rate, String currency) {
  final unit = currencyDecimals(currency) == 0 ? 1 : 100;
  // toStringAsFixed first: 100 * 0.2723 * 100 is 2722.9999… in floating point and would lose a cent.
  return double.parse((amount * rate * unit).toStringAsFixed(6)).floorToDouble() / unit;
}

/// An exchange rate for display: 4 decimals, or 6 for small ones such as 1 JPY = 0.006186 USD.
String formatRate(double rate) {
  var s = rate.toStringAsFixed(rate < 0.1 ? 6 : 4);
  while (s.contains('.') && (s.endsWith('0') || s.endsWith('.'))) {
    s = s.substring(0, s.length - 1);
  }
  return s;
}

const _months = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];

/// "Today 14:05", "Yesterday 09:30", "12 Nov 14:05", or "12 Nov 2025" for an earlier year.
/// [now] is injectable for tests.
String formatWhen(DateTime at, {DateTime? now}) {
  final local = at.toLocal();
  final today = now ?? DateTime.now();
  final day = DateTime(local.year, local.month, local.day);
  final diff = DateTime(today.year, today.month, today.day).difference(day).inDays;
  final time = '${local.hour.toString().padLeft(2, '0')}:${local.minute.toString().padLeft(2, '0')}';
  if (diff == 0) return 'Today $time';
  if (diff == 1) return 'Yesterday $time';
  final date = '${local.day} ${_months[local.month - 1]}';
  return local.year == today.year ? '$date $time' : '$date ${local.year}';
}

/// "1000234567" → "100 023 4567", easier to read back.
String formatAccountNumber(String n) =>
    n.length == 10 ? '${n.substring(0, 3)} ${n.substring(3, 6)} ${n.substring(6)}' : n;

/// Groups digits as typed: "1000234" → "100 023 4". Same 3-3-4 shape as [formatAccountNumber].
String groupAccountDigits(String digits) {
  final b = StringBuffer();
  for (var i = 0; i < digits.length; i++) {
    if (i == 3 || i == 6) b.write(' ');
    b.write(digits[i]);
  }
  return b.toString();
}

/// Zimbabwe mobile number in the 263XXXXXXXXX form mobile-money providers use, or null when it isn't one.
/// Accepts "0771 234 567", "+263 77 123 4567", "771234567" and "263771234567". Mirrors the API's check.
String? normalizeMsisdn(String raw) {
  var d = raw.replaceAll(RegExp(r'[\s()+-]'), '');
  if (!RegExp(r'^\d+$').hasMatch(d)) return null;
  if (d.startsWith('263')) {
    d = d.substring(3);
  } else if (d.startsWith('0')) {
    d = d.substring(1);
  }
  return RegExp(r'^7\d{8}$').hasMatch(d) ? '263$d' : null;
}

/// "263772000001" → "077 200 0001".
String formatMsisdn(String msisdn) {
  final n = msisdn.startsWith('263') ? '0${msisdn.substring(3)}' : msisdn;
  return n.length == 10 ? '${n.substring(0, 3)} ${n.substring(3, 6)} ${n.substring(6)}' : n;
}
