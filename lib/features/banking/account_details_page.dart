import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:virtual_bank_app/features/banking/account_details_cubit.dart';
import 'package:virtual_bank_app/features/banking/data/bank_models.dart';
import 'package:virtual_bank_app/features/banking/widgets/transaction_tile.dart';
import 'package:virtual_bank_app/shared/format.dart';
import 'package:virtual_bank_app/shared/widgets/message_banner.dart';
import 'package:virtual_bank_app/shared/widgets/section_header.dart';

/// One account: balance, number, today's transfer limits and the full history (paged).
class AccountDetailsPage extends StatelessWidget {
  const AccountDetailsPage({super.key});

  @override
  Widget build(BuildContext context) {
    return BlocBuilder<AccountDetailsCubit, AccountDetailsState>(
      builder: (context, state) {
        final cubit = context.read<AccountDetailsCubit>();
        final details = state.details;
        return Scaffold(
          appBar: AppBar(title: Text(details == null ? 'Account' : '${details.account.currency} account')),
          body: switch (state.status) {
            DetailsStatus.loading => const Center(child: CircularProgressIndicator()),
            DetailsStatus.failure => Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    MessageBanner(message: state.error ?? 'Could not load this account.'),
                    const SizedBox(height: 16),
                    FilledButton(onPressed: cubit.load, child: const Text('Try again')),
                  ],
                ),
              ),
            ),
            DetailsStatus.loaded => _Loaded(state: state),
          },
        );
      },
    );
  }
}

class _Loaded extends StatelessWidget {
  const _Loaded({required this.state});

  final AccountDetailsState state;

  @override
  Widget build(BuildContext context) {
    final cubit = context.read<AccountDetailsCubit>();
    final details = state.details!;
    final account = details.account;

    return RefreshIndicator(
      onRefresh: cubit.load,
      child: NotificationListener<ScrollNotification>(
        // Load the next page a little before the end of the list.
        onNotification: (n) {
          if (n.metrics.extentAfter < 300) cubit.loadMore();
          return false;
        },
        child: ListView(
          padding: EdgeInsets.fromLTRB(16, 4, 16, 24 + MediaQuery.paddingOf(context).bottom),
          children: [
            _Summary(account: account),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: account.isActive
                        ? () async {
                            final added = await context.push<bool>('/add-money?account=${account.accountNumber}');
                            if (added == true) await cubit.load();
                          }
                        : null,
                    icon: const Icon(Icons.add_rounded),
                    label: const Text('Add money'),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: FilledButton.icon(
                    onPressed: account.isActive
                        ? () async {
                            final sent = await context.push<bool>('/send?from=${account.accountNumber}');
                            if (sent == true) await cubit.load();
                          }
                        : null,
                    icon: const Icon(Icons.north_east_rounded),
                    label: const Text('Send'),
                  ),
                ),
              ],
            ),
            TextButton.icon(
              onPressed: account.isActive
                  ? () async {
                      final out = await context.push<bool>('/withdraw?account=${account.accountNumber}');
                      if (out == true) await cubit.load();
                    }
                  : null,
              icon: const Icon(Icons.outbound_outlined),
              label: const Text('Withdraw'),
            ),
            const SizedBox(height: 8),
            _Limits(limits: details.limits, currency: account.currency),
            const SizedBox(height: 8),
            const SectionHeader(title: 'History'),
            if (state.items.isEmpty)
              Card(
                margin: EdgeInsets.zero,
                child: Padding(
                  padding: const EdgeInsets.all(24),
                  child: Text(
                    'No activity yet.',
                    textAlign: TextAlign.center,
                    style: TextStyle(color: Theme.of(context).colorScheme.onSurfaceVariant),
                  ),
                ),
              )
            else
              Card(
                margin: EdgeInsets.zero,
                child: Column(
                  children: [
                    for (final (i, tx) in state.items.indexed) ...[
                      if (i > 0) const Divider(height: 1, indent: 64),
                      TransactionTile(tx: tx, showBalance: true, currency: account.currency),
                    ],
                  ],
                ),
              ),
            if (state.loadingMore)
              const Padding(
                padding: EdgeInsets.all(16),
                child: Center(child: CircularProgressIndicator()),
              ),
            if (state.moreError != null)
              Padding(
                padding: const EdgeInsets.only(top: 12),
                child: Column(
                  children: [
                    MessageBanner(message: state.moreError!),
                    TextButton(onPressed: cubit.loadMore, child: const Text('Load more')),
                  ],
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _Summary extends StatelessWidget {
  const _Summary({required this.account});

  final Account account;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final text = Theme.of(context).textTheme;
    return Card(
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 14, 8, 14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Balance', style: text.bodySmall?.copyWith(color: scheme.onSurfaceVariant)),
            FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerLeft,
              child: Text(
                '${account.currency} ${formatAmount(account.balance, account.currency)}',
                style: text.headlineMedium?.copyWith(fontWeight: FontWeight.w800),
              ),
            ),
            const SizedBox(height: 4),
            Row(
              children: [
                Expanded(
                  child: Text(
                    '${formatAccountNumber(account.accountNumber)} · ${account.isActive ? 'Active' : account.status}',
                    style: text.bodyMedium?.copyWith(color: scheme.onSurfaceVariant),
                  ),
                ),
                IconButton(
                  tooltip: 'Copy account number',
                  icon: const Icon(Icons.copy_rounded, size: 18),
                  onPressed: () {
                    Clipboard.setData(ClipboardData(text: account.accountNumber));
                    ScaffoldMessenger.of(context)
                      ..hideCurrentSnackBar()
                      ..showSnackBar(
                        const SnackBar(content: Text('Account number copied'), behavior: SnackBarBehavior.floating),
                      );
                  },
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _Limits extends StatelessWidget {
  const _Limits({required this.limits, required this.currency});

  final TransferLimits limits;
  final String currency;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final text = Theme.of(context).textTheme;
    final used = limits.dailyMax <= 0 ? 1.0 : (limits.usedToday / limits.dailyMax).clamp(0.0, 1.0);
    return Card(
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text("Today's sending limit", style: text.titleSmall),
            const SizedBox(height: 10),
            ClipRRect(
              borderRadius: BorderRadius.circular(6),
              child: LinearProgressIndicator(value: used, minHeight: 8),
            ),
            const SizedBox(height: 8),
            Text(
              '$currency ${formatAmount(limits.usedToday, currency)} of ${formatAmount(limits.dailyMax, currency)} used · '
              '${formatAmount(limits.remainingToday, currency)} left',
              style: text.bodySmall?.copyWith(color: scheme.onSurfaceVariant),
            ),
            const SizedBox(height: 2),
            Text(
              'Up to $currency ${formatAmount(limits.perTransferMax, currency)} per transfer. Resets at midnight UTC.',
              style: text.bodySmall?.copyWith(color: scheme.onSurfaceVariant),
            ),
          ],
        ),
      ),
    );
  }
}
