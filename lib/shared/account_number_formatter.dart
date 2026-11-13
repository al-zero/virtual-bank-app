import 'package:flutter/services.dart';
import 'package:virtual_bank_app/shared/format.dart';

/// Keeps only digits (max 10) and shows them as "100 023 4567". Pasted text with spaces or
/// dashes is cleaned up the same way.
class AccountNumberFormatter extends TextInputFormatter {
  static const digits = 10;

  @override
  TextEditingValue formatEditUpdate(TextEditingValue oldValue, TextEditingValue newValue) {
    var d = newValue.text.replaceAll(RegExp(r'\D'), '');
    if (d.length > digits) d = d.substring(0, digits);
    final text = groupAccountDigits(d);
    return TextEditingValue(
      text: text,
      selection: TextSelection.collapsed(offset: text.length),
    );
  }
}
