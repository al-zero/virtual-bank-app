import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

/// Six hidden digits for the transaction PIN.
class PinField extends StatelessWidget {
  const PinField({
    super.key,
    required this.controller,
    this.label,
    this.autofocus = false,
    this.enabled = true,
    this.onChanged,
    this.textInputAction,
  });

  static const length = 6;

  final TextEditingController controller;
  final String? label;
  final bool autofocus;
  final bool enabled;
  final ValueChanged<String>? onChanged;
  final TextInputAction? textInputAction;

  @override
  Widget build(BuildContext context) {
    return TextField(
      controller: controller,
      autofocus: autofocus,
      enabled: enabled,
      obscureText: true,
      obscuringCharacter: '●',
      keyboardType: TextInputType.number,
      textInputAction: textInputAction,
      textAlign: label == null ? TextAlign.center : TextAlign.start,
      enableSuggestions: false,
      autocorrect: false,
      inputFormatters: [FilteringTextInputFormatter.digitsOnly, LengthLimitingTextInputFormatter(length)],
      style: Theme.of(context).textTheme.headlineSmall?.copyWith(letterSpacing: 10),
      decoration: InputDecoration(labelText: label, hintText: label == null ? '••••••' : null, counterText: ''),
      onChanged: onChanged,
    );
  }
}
