/// `1234.5` → `1,234.50`. Display only; money maths happens on the server.
String formatAmount(double value) {
  final fixed = value.abs().toStringAsFixed(2);
  final whole = fixed.substring(0, fixed.length - 3);
  final grouped = whole.replaceAllMapped(RegExp(r'\B(?=(\d{3})+(?!\d))'), (_) => ',');
  return '$grouped${fixed.substring(fixed.length - 3)}';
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
