import 'package:flutter/material.dart';
import 'package:virtual_bank_app/core/theme/app_colors.dart';
import 'package:virtual_bank_app/features/banking/data/bank_models.dart';
import 'package:virtual_bank_app/shared/format.dart';

/// One ledger movement: who, when, and a signed amount (green for money in).
class TransactionTile extends StatelessWidget {
  /// The account's currency; decides how many decimals are shown.
  final String? currency;

  const TransactionTile({super.key, required this.tx, this.showBalance = false, this.now, this.currency});

  final BankTransaction tx;

  /// Adds the balance after this movement under the amount (account page).
  final bool showBalance;

  /// For tests.
  final DateTime? now;

  String get _title {
    if (tx.type == 'FUNDING') return 'Test funding';
    if (tx.type == 'PAYIN') return 'Top up · ${tx.counterpartyName}';
    if (tx.type == 'PAYOUT') return tx.description ?? 'Withdrawal';
    if (tx.type == 'PAYOUT_RETURNED') return 'Withdrawal returned';
    if (tx.type == 'FX') return tx.isCredit ? 'Currency exchange · in' : 'Currency exchange · out';
    return tx.isCredit ? 'From ${tx.counterpartyName}' : 'To ${tx.counterpartyName}';
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final text = Theme.of(context).textTheme;
    final credit = tx.isCredit;
    final amountColor = credit ? AppSemanticColors.of(context).success : scheme.onSurface;
    final icon = tx.type == 'FUNDING' || tx.type == 'PAYIN'
        ? Icons.add_rounded
        : credit
        ? Icons.south_west_rounded
        : Icons.north_east_rounded;
    // For withdrawals the description is already the title.
    final note = tx.type == 'PAYOUT' ? null : tx.description;
    final subtitle = [if (note != null && note.isNotEmpty) note, formatWhen(tx.createdAt, now: now)].join(' · ');

    return ListTile(
      dense: true,
      visualDensity: const VisualDensity(vertical: -1),
      contentPadding: const EdgeInsets.symmetric(horizontal: 14),
      leading: Container(
        width: 38,
        height: 38,
        decoration: BoxDecoration(color: scheme.surfaceContainerHighest, borderRadius: BorderRadius.circular(12)),
        child: Icon(icon, color: scheme.onSurfaceVariant, size: 20),
      ),
      title: Text(
        _title,
        style: text.bodyMedium?.copyWith(fontWeight: FontWeight.w600),
        overflow: TextOverflow.ellipsis,
      ),
      subtitle: Text(
        subtitle,
        style: text.bodySmall?.copyWith(color: scheme.onSurfaceVariant),
        overflow: TextOverflow.ellipsis,
      ),
      trailing: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          Text('${credit ? '+' : '−'}${formatAmount(tx.amount, currency)}', style: text.titleSmall?.copyWith(color: amountColor)),
          if (showBalance)
            Text(formatAmount(tx.balanceAfter, currency), style: text.labelSmall?.copyWith(color: scheme.onSurfaceVariant)),
        ],
      ),
    );
  }
}
