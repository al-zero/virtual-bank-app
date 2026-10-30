/// `1234.5` → `1,234.50`. Display only; money maths happens on the server.
String formatAmount(double value) {
  final fixed = value.abs().toStringAsFixed(2);
  final whole = fixed.substring(0, fixed.length - 3);
  final grouped = whole.replaceAllMapped(RegExp(r'\B(?=(\d{3})+(?!\d))'), (_) => ',');
  return '$grouped${fixed.substring(fixed.length - 3)}';
}
