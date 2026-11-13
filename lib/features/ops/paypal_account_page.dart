import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:virtual_bank_app/core/theme/app_colors.dart';
import 'package:virtual_bank_app/features/banking/data/bank_errors.dart';
import 'package:virtual_bank_app/features/banking/data/bank_models.dart';
import 'package:virtual_bank_app/features/banking/data/bank_repository.dart';
import 'package:virtual_bank_app/shared/format.dart';
import 'package:virtual_bank_app/shared/widgets/message_banner.dart';
import 'package:virtual_bank_app/shared/widgets/section_header.dart';

/// Operators only: the bank's PayPal business account (balance and payments straight from PayPal), set against what
/// our ledger says PayPal should hold. Payments that paid for a top-up are marked "Credited".
class PayPalAccountPage extends StatefulWidget {
  const PayPalAccountPage({super.key});

  @override
  State<PayPalAccountPage> createState() => _PayPalAccountPageState();
}

class _PayPalAccountPageState extends State<PayPalAccountPage> {
  RailAccount? _data;
  String? _error;
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final d = await context.read<BankRepository>().railAccount('paypal');
      if (mounted) setState(() => _data = d);
    } catch (e) {
      if (mounted) setState(() => _error = bankErrorText(e));
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final d = _data;
    return Scaffold(
      appBar: AppBar(title: const Text('PayPal account')),
      body: _loading && d == null
          ? const Center(child: CircularProgressIndicator())
          : RefreshIndicator(
              onRefresh: _load,
              child: ListView(
                padding: EdgeInsets.fromLTRB(16, 4, 16, 24 + MediaQuery.paddingOf(context).bottom),
                children: [
                  if (_error != null) ...[MessageBanner(message: _error!), const SizedBox(height: 12)],
                  if (d != null) ...[
                    for (final w in d.warnings) ...[
                      MessageBanner(message: w, kind: BannerKind.warning),
                      const SizedBox(height: 8),
                    ],
                    for (final c in d.ledger) _BalanceCard(check: c),
                    const SizedBox(height: 8),
                    _OpenTopUps(count: d.openTopUps),
                    const SizedBox(height: 8),
                    SectionHeader(title: 'Payments · last ${d.days} days'),
                    if (d.transactions.isEmpty)
                      Card(
                        margin: EdgeInsets.zero,
                        child: Padding(
                          padding: const EdgeInsets.all(24),
                          child: Text(
                            'No PayPal payments in this period.',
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
                            for (final (i, t) in d.transactions.indexed) ...[
                              if (i > 0) const Divider(height: 1, indent: 16),
                              _TransactionRow(tx: t),
                            ],
                          ],
                        ),
                      ),
                    const SizedBox(height: 12),
                    Text(
                      'As of ${formatWhen(d.asOf)}. Pull down to refresh.',
                      textAlign: TextAlign.center,
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                  ],
                ],
              ),
            ),
    );
  }
}

class _BalanceCard extends StatelessWidget {
  const _BalanceCard({required this.check});

  final LedgerCheck check;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final muted = Colors.white.withValues(alpha: 0.75);
    final c = check.currency;
    Widget line(String label, String value) => Padding(
      padding: const EdgeInsets.only(top: 4),
      child: Row(
        children: [
          Expanded(
            child: Text(label, style: text.bodySmall?.copyWith(color: muted)),
          ),
          Text(value, style: text.labelLarge?.copyWith(color: Colors.white)),
        ],
      ),
    );

    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.fromLTRB(18, 14, 18, 14),
      decoration: BoxDecoration(gradient: AppColors.brandGradient, borderRadius: BorderRadius.circular(20)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            check.asOf == null ? 'PayPal balance' : 'PayPal balance · as of ${formatWhen(check.asOf!)}',
            style: text.bodySmall?.copyWith(color: muted),
          ),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(
              check.reported == null ? '—' : '$c ${formatAmount(check.reported!)}',
              style: text.headlineMedium?.copyWith(color: Colors.white, fontWeight: FontWeight.w800),
            ),
          ),
          const SizedBox(height: 6),
          line('Our ledger at that time', '$c ${formatAmount(check.expected)}'),
          if (check.difference != null)
            line(
              'Difference (mostly PayPal fees)',
              '${check.difference! < 0 ? '−' : ''}$c ${formatAmount(check.difference!)}',
            ),
          line('Our ledger now', '$c ${formatAmount(check.expectedNow)}'),
        ],
      ),
    );
  }
}

class _OpenTopUps extends StatelessWidget {
  const _OpenTopUps({required this.count});

  final int count;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Card(
      margin: EdgeInsets.zero,
      child: ListTile(
        leading: Icon(Icons.hourglass_empty_rounded, color: scheme.onSurfaceVariant),
        title: Text('$count waiting for the customer'),
        subtitle: const Text('Top-ups started but not approved at PayPal. No money moved.'),
      ),
    );
  }
}

class _TransactionRow extends StatelessWidget {
  const _TransactionRow({required this.tx});

  final ProviderTransaction tx;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final text = Theme.of(context).textTheme;
    final amount = tx.amount;
    final positive = (amount ?? 0) >= 0;
    final who = tx.payerName ?? tx.payerEmail ?? tx.type;
    final details = [tx.type, if (tx.at != null) formatWhen(tx.at!), tx.status].join(' · ');
    final matched = tx.topUpStatus;

    return ListTile(
      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 2),
      title: Text(
        who,
        style: text.bodyMedium?.copyWith(fontWeight: FontWeight.w600),
        overflow: TextOverflow.ellipsis,
      ),
      subtitle: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(details, style: text.bodySmall?.copyWith(color: scheme.onSurfaceVariant)),
          const SizedBox(height: 4),
          _Tag(
            label: matched == null
                ? 'Not a top-up'
                : matched == TopUpStatus.completed
                ? 'Credited to customer'
                : 'Top-up ${matched.name}',
            ok: matched == TopUpStatus.completed,
          ),
        ],
      ),
      trailing: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          Text(
            amount == null ? '—' : '${positive ? '+' : '−'}${formatAmount(amount)}',
            style: text.titleSmall?.copyWith(
              color: positive ? AppSemanticColors.of(context).success : scheme.onSurface,
            ),
          ),
          if (tx.fee != null)
            Text('fee ${formatAmount(tx.fee!)}', style: text.labelSmall?.copyWith(color: scheme.onSurfaceVariant)),
        ],
      ),
    );
  }
}

class _Tag extends StatelessWidget {
  const _Tag({required this.label, required this.ok});

  final String label;
  final bool ok;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final color = ok ? AppSemanticColors.of(context).success : scheme.onSurfaceVariant;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
      decoration: BoxDecoration(color: color.withValues(alpha: 0.12), borderRadius: BorderRadius.circular(8)),
      child: Text(label, style: Theme.of(context).textTheme.labelSmall?.copyWith(color: color)),
    );
  }
}
