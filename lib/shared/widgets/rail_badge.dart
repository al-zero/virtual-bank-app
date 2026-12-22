import 'package:flutter/material.dart';

/// Small square mark for a payment method: PayPal's "P", EcoCash's "EC", a flask for simulated rails.
class RailBadge extends StatelessWidget {
  const RailBadge({super.key, required this.code, this.size = 36});

  final String code;
  final double size;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final (Color? bg, String? label) = switch (code) {
      'PAYPAL' => (const Color(0xFF003087), 'P'),
      'ECOCASH' => (const Color(0xFF0A4FA0), 'EC'),
      'ZIINA' => (const Color(0xFF5B3FD9), 'Z'),
      'STRIPE' => (const Color(0xFF635BFF), 'S'),
      _ => (null, null),
    };
    return Container(
      width: size,
      height: size,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: bg ?? scheme.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(size * 0.28),
      ),
      child: label == null
          ? Icon(Icons.science_outlined, size: size * 0.55, color: scheme.onSurfaceVariant)
          : Text(
              label,
              style: TextStyle(
                color: Colors.white,
                fontWeight: FontWeight.w900,
                fontStyle: code == 'PAYPAL' ? FontStyle.italic : FontStyle.normal,
                fontSize: size * (label.length > 1 ? 0.36 : 0.45),
              ),
            ),
    );
  }
}
