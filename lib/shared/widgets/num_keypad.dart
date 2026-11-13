import 'package:flutter/material.dart';

/// Phone-style number pad. Sends '0'-'9', '.' (when [decimal]) and '⌫'.
class NumKeypad extends StatelessWidget {
  const NumKeypad({super.key, required this.onKey, this.onClear, this.decimal = true});

  final ValueChanged<String> onKey;

  /// Long-press on delete.
  final VoidCallback? onClear;

  /// Shows the '.' key; the PIN pad leaves that slot empty.
  final bool decimal;

  static const delete = '⌫';

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final keys = ['1', '2', '3', '4', '5', '6', '7', '8', '9', decimal ? '.' : '', '0', delete];
    return Column(
      children: [
        for (var row = 0; row < 4; row++)
          Expanded(
            child: Row(
              children: [
                for (final key in keys.sublist(row * 3, row * 3 + 3))
                  Expanded(
                    child: key.isEmpty
                        ? const SizedBox.shrink()
                        : Semantics(
                            button: true,
                            label: key == delete ? 'Delete' : key,
                            excludeSemantics: true,
                            child: InkWell(
                              borderRadius: BorderRadius.circular(16),
                              onTap: () => onKey(key),
                              onLongPress: key == delete ? onClear : null,
                              child: Center(
                                child: key == delete
                                    ? const Icon(Icons.backspace_outlined)
                                    : Text(key, style: text.headlineSmall?.copyWith(fontWeight: FontWeight.w600)),
                              ),
                            ),
                          ),
                  ),
              ],
            ),
          ),
      ],
    );
  }
}
