import 'package:flutter/material.dart';
import 'package:virtual_bank_app/core/theme/app_colors.dart';

enum BannerKind { error, success, warning }

class MessageBanner extends StatelessWidget {
  const MessageBanner({super.key, required this.message, this.kind = BannerKind.error});

  final String message;
  final BannerKind kind;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final semantic = AppSemanticColors.of(context);
    final color = switch (kind) {
      BannerKind.error => scheme.error,
      BannerKind.success => semantic.success,
      BannerKind.warning => semantic.warning,
    };
    final icon = switch (kind) {
      BannerKind.error => Icons.error_outline,
      BannerKind.success => Icons.check_circle_outline,
      BannerKind.warning => Icons.lock_clock_outlined,
    };
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: color.withValues(alpha: 0.5)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, color: color),
          const SizedBox(width: 10),
          Expanded(child: Text(message)),
        ],
      ),
    );
  }
}
