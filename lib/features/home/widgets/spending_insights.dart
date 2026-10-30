import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:virtual_bank_app/core/theme/app_colors.dart';
import 'package:virtual_bank_app/features/home/sample_transactions.dart';
import 'package:virtual_bank_app/shared/format.dart';
import 'package:virtual_bank_app/shared/sample_data.dart';

/// Where the money went this month, as one stacked bar by category, plus a nudge
/// about bills due soon. Built from sample data until the transactions API exists.
class SpendingInsights extends StatelessWidget {
  const SpendingInsights({super.key});

  static const _palette = [
    AppColors.brandBlue,
    AppColors.brandCyan,
    AppColors.brandAccent,
    Color(0xFFF59E0B),
    Color(0xFFA78BFA),
  ];

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final text = Theme.of(context).textTheme;

    final byCategory = <String, double>{};
    for (final t in sampleTransactions.where((t) => !t.isCredit)) {
      byCategory.update(t.category, (v) => v - t.amount, ifAbsent: () => -t.amount);
    }
    final categories = byCategory.entries.toList()..sort((a, b) => b.value.compareTo(a.value));
    final total = categories.fold<double>(0, (s, e) => s + e.value);
    final dueSoon = sampleBills.where((b) => b.dueInDays <= 7).toList();

    return Card(
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Spent this month', style: text.bodySmall?.copyWith(color: scheme.onSurfaceVariant)),
            const SizedBox(height: 2),
            Text(formatAmount(total), style: text.headlineSmall?.copyWith(fontWeight: FontWeight.w700)),
            const SizedBox(height: 12),
            // The bar grows in from the left the first time it appears.
            TweenAnimationBuilder<double>(
              tween: Tween(begin: 0, end: 1),
              duration: const Duration(milliseconds: 900),
              curve: Curves.easeOutCubic,
              builder: (context, t, _) => ClipRRect(
                borderRadius: BorderRadius.circular(6),
                child: Align(
                  alignment: Alignment.centerLeft,
                  widthFactor: 1,
                  child: FractionallySizedBox(
                    widthFactor: t,
                    child: SizedBox(
                      height: 12,
                      child: Row(
                        children: [
                          for (final (i, e) in categories.indexed)
                            Expanded(
                              flex: (e.value * 100).round(),
                              child: Container(
                                margin: EdgeInsets.only(right: i == categories.length - 1 ? 0 : 2),
                                color: _palette[i % _palette.length],
                              ),
                            ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
            const SizedBox(height: 12),
            Wrap(
              spacing: 14,
              runSpacing: 6,
              children: [
                for (final (i, e) in categories.indexed)
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Container(
                        width: 8,
                        height: 8,
                        decoration: BoxDecoration(color: _palette[i % _palette.length], shape: BoxShape.circle),
                      ),
                      const SizedBox(width: 6),
                      Text(e.key, style: text.labelMedium?.copyWith(color: scheme.onSurfaceVariant)),
                      const SizedBox(width: 4),
                      Text(formatAmount(e.value), style: text.labelMedium),
                    ],
                  ),
              ],
            ),
            if (dueSoon.isNotEmpty) ...[
              const SizedBox(height: 14),
              Material(
                color: scheme.secondaryContainer.withValues(alpha: 0.6),
                borderRadius: BorderRadius.circular(12),
                child: InkWell(
                  borderRadius: BorderRadius.circular(12),
                  onTap: () => context.go('/payments'),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                    child: Row(
                      children: [
                        Icon(Icons.event_note_rounded, size: 20, color: scheme.onSecondaryContainer),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Text(
                            '${dueSoon.length} bills due this week · '
                            '${formatAmount(dueSoon.fold<double>(0, (s, b) => s + b.amount))}',
                            style: text.bodyMedium?.copyWith(color: scheme.onSecondaryContainer),
                          ),
                        ),
                        Icon(Icons.chevron_right_rounded, color: scheme.onSecondaryContainer),
                      ],
                    ),
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
