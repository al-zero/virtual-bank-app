import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:virtual_bank_app/core/api/api_exception.dart';
import 'package:virtual_bank_app/features/banking/data/bank_errors.dart';
import 'package:virtual_bank_app/shared/widgets/num_keypad.dart';

enum PinSheetOutcome { sent, cancelled, goToSettings }

/// Asks for the 6-digit transaction PIN on an in-app keypad and calls [onSubmit] once all six
/// digits are in. [onSubmit] returns null on success (the sheet closes) or the error to show
/// (the sheet stays open, so a wrong PIN can be retried for the same transfer).
Future<PinSheetOutcome> showPinSheet(
  BuildContext context, {
  required String summary,
  required Future<ApiException?> Function(String pin) onSubmit,
}) async {
  final outcome = await showModalBottomSheet<PinSheetOutcome>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (_) => _PinSheet(summary: summary, onSubmit: onSubmit),
  );
  return outcome ?? PinSheetOutcome.cancelled;
}

class _PinSheet extends StatefulWidget {
  const _PinSheet({required this.summary, required this.onSubmit});

  final String summary;
  final Future<ApiException?> Function(String pin) onSubmit;

  @override
  State<_PinSheet> createState() => _PinSheetState();
}

class _PinSheetState extends State<_PinSheet> with SingleTickerProviderStateMixin {
  static const _length = 6;

  late final _shake = AnimationController(vsync: this, duration: const Duration(milliseconds: 380));
  String _pin = '';
  bool _sending = false;
  ApiException? _error;

  @override
  void dispose() {
    _shake.dispose();
    super.dispose();
  }

  bool get _blocked => _error?.code == 'PIN_LOCKED' || _error?.code == 'PIN_NOT_SET';

  void _press(String key) {
    if (_sending || _blocked) return;
    HapticFeedback.selectionClick();
    setState(() {
      if (key == NumKeypad.delete) {
        if (_pin.isNotEmpty) _pin = _pin.substring(0, _pin.length - 1);
      } else if (_pin.length < _length) {
        _pin += key;
        _error = null;
      }
    });
    if (_pin.length == _length) _submit();
  }

  Future<void> _submit() async {
    setState(() => _sending = true);
    final error = await widget.onSubmit(_pin);
    if (!mounted) return;
    if (error == null) {
      Navigator.pop(context, PinSheetOutcome.sent);
      return;
    }
    _shake.forward(from: 0);
    setState(() {
      _sending = false;
      _error = error;
      _pin = '';
    });
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final text = Theme.of(context).textTheme;
    final error = _error;

    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(24, 0, 24, 12),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text('Enter PIN', style: text.titleLarge?.copyWith(fontWeight: FontWeight.w700)),
            const SizedBox(height: 4),
            Text(widget.summary, style: text.bodyMedium?.copyWith(color: scheme.onSurfaceVariant)),
            const SizedBox(height: 24),
            SizedBox(
              height: 24,
              child: _sending
                  ? const SizedBox.square(dimension: 24, child: CircularProgressIndicator(strokeWidth: 2.5))
                  : AnimatedBuilder(
                      animation: _shake,
                      builder: (context, child) => Transform.translate(
                        offset: Offset(math.sin(_shake.value * math.pi * 4) * 10 * (1 - _shake.value), 0),
                        child: child,
                      ),
                      child: _Dots(filled: _pin.length, length: _length, error: error != null),
                    ),
            ),
            const SizedBox(height: 14),
            SizedBox(
              height: 20,
              child: error == null
                  ? null
                  : Text(
                      bankErrorText(error),
                      style: text.bodyMedium?.copyWith(color: scheme.error, fontWeight: FontWeight.w600),
                    ),
            ),
            const SizedBox(height: 8),
            SizedBox(
              height: 248,
              child: Opacity(
                opacity: _blocked ? 0.35 : 1,
                child: NumKeypad(decimal: false, onKey: _press, onClear: () => setState(() => _pin = '')),
              ),
            ),
            const SizedBox(height: 4),
            if (_blocked)
              FilledButton(
                onPressed: () => Navigator.pop(context, PinSheetOutcome.goToSettings),
                child: Text(error?.code == 'PIN_NOT_SET' ? 'Set PIN' : 'Go to Settings'),
              )
            else
              TextButton(
                onPressed: _sending ? null : () => Navigator.pop(context, PinSheetOutcome.goToSettings),
                child: const Text('Forgot PIN?'),
              ),
          ],
        ),
      ),
    );
  }
}

class _Dots extends StatelessWidget {
  const _Dots({required this.filled, required this.length, required this.error});

  final int filled;
  final int length;
  final bool error;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final on = error ? scheme.error : scheme.primary;
    return Semantics(
      label: '$filled of $length digits entered',
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (var i = 0; i < length; i++)
            AnimatedContainer(
              duration: const Duration(milliseconds: 150),
              margin: const EdgeInsets.symmetric(horizontal: 8),
              width: 16,
              height: 16,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: i < filled ? on : Colors.transparent,
                border: Border.all(color: i < filled ? on : (error ? scheme.error : scheme.outline), width: 2),
              ),
            ),
        ],
      ),
    );
  }
}
