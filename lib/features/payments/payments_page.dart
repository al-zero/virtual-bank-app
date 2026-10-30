import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:virtual_bank_app/core/theme/app_colors.dart';
import 'package:virtual_bank_app/features/auth/bloc/auth_bloc.dart';
import 'package:virtual_bank_app/features/home/sample_transactions.dart';
import 'package:virtual_bank_app/shared/format.dart';
import 'package:virtual_bank_app/shared/sample_data.dart';
import 'package:virtual_bank_app/shared/widgets/coming_soon.dart';
import 'package:virtual_bank_app/shared/widgets/motion.dart';
import 'package:virtual_bank_app/shared/widgets/section_header.dart';

/// Payments hub: search, then Transfer / Bills / Airtime tabs. The Send tile opens the
/// Send money flow; the rest are placeholders until the API exists.
class PaymentsPage extends StatefulWidget {
  const PaymentsPage({super.key});

  @override
  State<PaymentsPage> createState() => _PaymentsPageState();
}

class _PaymentsPageState extends State<PaymentsPage> {
  static const _tabs = ['Transfer', 'Bills', 'Airtime'];
  int _tab = 0;
  bool _forward = true;

  void _selectTab(int i) {
    if (i == _tab) return;
    HapticFeedback.selectionClick();
    setState(() {
      _forward = i > _tab;
      _tab = i;
    });
  }

  @override
  Widget build(BuildContext context) {
    final content = switch (_tab) {
      0 => const _TransferTab(),
      1 => const _BillsTab(),
      _ => const _AirtimeTab(),
    };

    return Scaffold(
      appBar: AppBar(title: const Text('Payments')),
      body: SafeArea(
        // The tab bar floats over the bottom; list padding below keeps content clear of it.
        bottom: false,
        child: ListView(
          padding: EdgeInsets.fromLTRB(16, 0, 16, 16 + MediaQuery.paddingOf(context).bottom),
          children: [
            const SizedBox(height: 4),
            FadeSlideIn(
              child: SearchBar(
                hintText: 'Search people, banks or billers',
                leading: const Icon(Icons.search_rounded),
                elevation: const WidgetStatePropertyAll(0),
                backgroundColor: WidgetStatePropertyAll(Theme.of(context).cardTheme.color),
                side: WidgetStatePropertyAll(
                  BorderSide(color: Theme.of(context).colorScheme.outlineVariant.withValues(alpha: 0.6)),
                ),
                constraints: const BoxConstraints(minHeight: 48),
                onTap: () => showComingSoon(context, 'Search'),
              ),
            ),
            const SizedBox(height: 14),
            FadeSlideIn(
              index: 1,
              child: _SegmentedTabs(labels: _tabs, index: _tab, onChanged: _selectTab),
            ),
            const SizedBox(height: 6),
            AnimatedSwitcher(
              duration: const Duration(milliseconds: 280),
              switchInCurve: Curves.easeOutCubic,
              switchOutCurve: Curves.easeInCubic,
              layoutBuilder: (current, previous) =>
                  Stack(alignment: Alignment.topCenter, children: [...previous, ?current]),
              transitionBuilder: (child, anim) {
                final entering = child.key == ValueKey(_tab);
                final dx = (entering == _forward) ? 0.08 : -0.08;
                return FadeTransition(
                  opacity: anim,
                  child: SlideTransition(
                    position: Tween(begin: Offset(dx, 0), end: Offset.zero).animate(anim),
                    child: child,
                  ),
                );
              },
              child: KeyedSubtree(key: ValueKey(_tab), child: content),
            ),
          ],
        ),
      ),
    );
  }
}

/// Pill-shaped segmented control whose highlight glides between options.
class _SegmentedTabs extends StatelessWidget {
  const _SegmentedTabs({required this.labels, required this.index, required this.onChanged});

  final List<String> labels;
  final int index;
  final ValueChanged<int> onChanged;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final text = Theme.of(context).textTheme;
    return Container(
      height: 46,
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: scheme.surfaceContainerHighest.withValues(alpha: 0.7),
        borderRadius: BorderRadius.circular(23),
      ),
      child: Stack(
        children: [
          AnimatedAlign(
            duration: const Duration(milliseconds: 300),
            curve: Curves.easeOutBack,
            alignment: Alignment(-1 + 2 * index / (labels.length - 1), 0),
            child: FractionallySizedBox(
              widthFactor: 1 / labels.length,
              heightFactor: 1,
              child: Container(
                decoration: BoxDecoration(
                  color: Theme.of(context).cardTheme.color,
                  borderRadius: BorderRadius.circular(19),
                  boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: 0.08), blurRadius: 8)],
                ),
              ),
            ),
          ),
          Row(
            children: [
              for (var i = 0; i < labels.length; i++)
                Expanded(
                  child: Semantics(
                    button: true,
                    selected: i == index,
                    child: GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onTap: () => onChanged(i),
                      child: Center(
                        child: AnimatedDefaultTextStyle(
                          duration: const Duration(milliseconds: 200),
                          style: text.labelLarge!.copyWith(
                            color: i == index ? scheme.primary : scheme.onSurfaceVariant,
                            fontWeight: i == index ? FontWeight.w700 : FontWeight.w500,
                          ),
                          child: Text(labels[i]),
                        ),
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }
}

/// Icon tile used by the "ways to pay" and "billers" grids.
class _IconTile extends StatelessWidget {
  const _IconTile({required this.icon, required this.label, required this.onTap});

  final IconData icon;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Pressable(
      onTap: onTap,
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Container(
            width: 48,
            height: 48,
            decoration: BoxDecoration(
              color: scheme.primaryContainer.withValues(alpha: 0.7),
              borderRadius: BorderRadius.circular(16),
            ),
            child: Icon(icon, size: 22, color: scheme.onPrimaryContainer),
          ),
          const SizedBox(height: 6),
          Text(
            label,
            style: Theme.of(context).textTheme.labelSmall,
            textAlign: TextAlign.center,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
        ],
      ),
    );
  }
}

class _IconGrid extends StatelessWidget {
  const _IconGrid({required this.items, required this.onTap});

  final List<(IconData, String)> items;
  final ValueChanged<String> onTap;

  @override
  Widget build(BuildContext context) {
    return Card(
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 4),
        child: GridView.count(
          crossAxisCount: 4,
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          mainAxisSpacing: 8,
          childAspectRatio: 0.95,
          children: [
            for (final (i, (icon, label)) in items.indexed)
              FadeSlideIn(
                index: i,
                offset: 8,
                child: _IconTile(icon: icon, label: label, onTap: () => onTap(label)),
              ),
          ],
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------- Transfer

class _TransferTab extends StatelessWidget {
  const _TransferTab();

  static const _ways = [
    (Icons.north_east_rounded, 'Send'),
    (Icons.south_west_rounded, 'Request'),
    (Icons.qr_code_scanner_rounded, 'Scan QR'),
    (Icons.account_balance_outlined, 'Bank transfer'),
    (Icons.call_split_rounded, 'Split bill'),
    (Icons.event_repeat_rounded, 'Scheduled'),
    (Icons.public_rounded, 'Abroad'),
    (Icons.local_atm_rounded, 'Cash out'),
  ];

  @override
  Widget build(BuildContext context) {
    final recent = sampleTransactions.where((t) => !t.isCredit).take(3).toList();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SectionHeader(title: 'Ways to pay'),
        _IconGrid(
          items: _ways,
          onTap: (label) => label == 'Send' ? context.push('/send') : showComingSoon(context, label),
        ),
        const SizedBox(height: 8),
        const SectionHeader(title: 'Pay again', sample: true),
        Card(
          margin: EdgeInsets.zero,
          child: Column(
            children: [
              for (final (i, tx) in recent.indexed) ...[
                if (i > 0) const Divider(height: 1, indent: 64),
                FadeSlideIn(
                  index: i,
                  offset: 8,
                  child: _RepeatTile(title: tx.title, category: tx.category, icon: tx.icon, amount: -tx.amount),
                ),
              ],
            ],
          ),
        ),
      ],
    );
  }
}

class _RepeatTile extends StatelessWidget {
  const _RepeatTile({required this.title, required this.category, required this.icon, required this.amount});

  final String title;
  final String category;
  final IconData icon;
  final double amount;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return ListTile(
      contentPadding: const EdgeInsets.only(left: 14, right: 6),
      leading: Container(
        width: 38,
        height: 38,
        decoration: BoxDecoration(color: scheme.surfaceContainerHighest, borderRadius: BorderRadius.circular(12)),
        child: Icon(icon, size: 20, color: scheme.onSurfaceVariant),
      ),
      title: Text(title, style: Theme.of(context).textTheme.bodyMedium?.copyWith(fontWeight: FontWeight.w600)),
      subtitle: Text('$category · ${formatAmount(amount)}'),
      trailing: FilledButton.tonal(
        style: FilledButton.styleFrom(minimumSize: const Size(0, 36), visualDensity: VisualDensity.compact),
        onPressed: () => showComingSoon(context, 'Paying $title again'),
        child: const Text('Repeat'),
      ),
    );
  }
}

// ---------------------------------------------------------------- Bills

class _BillsTab extends StatelessWidget {
  const _BillsTab();

  static const _billers = [
    (Icons.bolt_outlined, 'Electricity'),
    (Icons.water_drop_outlined, 'Water'),
    (Icons.tv_rounded, 'TV'),
    (Icons.wifi_rounded, 'Internet'),
    (Icons.school_outlined, 'School'),
    (Icons.health_and_safety_outlined, 'Insurance'),
    (Icons.location_city_outlined, 'Council'),
    (Icons.more_horiz_rounded, 'More'),
  ];

  @override
  Widget build(BuildContext context) {
    final total = sampleBills.fold<double>(0, (s, b) => s + b.amount);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SectionHeader(
          title: 'Coming up · ${formatAmount(total)}',
          sample: true,
          action: 'Schedule',
          onAction: () => showComingSoon(context, 'Scheduled payments'),
        ),
        Card(
          margin: EdgeInsets.zero,
          child: Column(
            children: [
              for (final (i, bill) in sampleBills.indexed) ...[
                if (i > 0) const Divider(height: 1, indent: 64),
                FadeSlideIn(
                  index: i,
                  offset: 8,
                  child: _BillTile(bill: bill),
                ),
              ],
            ],
          ),
        ),
        const SizedBox(height: 8),
        const SectionHeader(title: 'Pay a biller'),
        _IconGrid(items: _billers, onTap: (label) => showComingSoon(context, '$label payments')),
      ],
    );
  }
}

/// A bill due soon. The due tag turns amber within three days.
class _BillTile extends StatelessWidget {
  const _BillTile({required this.bill});

  final SampleBill bill;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final text = Theme.of(context).textTheme;
    final urgent = bill.dueInDays <= 3;
    final tagColor = urgent ? AppSemanticColors.of(context).warning : scheme.primary;

    return ListTile(
      contentPadding: const EdgeInsets.only(left: 14, right: 6),
      leading: Container(
        width: 38,
        height: 38,
        decoration: BoxDecoration(color: scheme.surfaceContainerHighest, borderRadius: BorderRadius.circular(12)),
        child: Icon(bill.icon, size: 20, color: scheme.onSurfaceVariant),
      ),
      title: Text(bill.title, style: text.bodyMedium?.copyWith(fontWeight: FontWeight.w600)),
      subtitle: Row(
        children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
            decoration: BoxDecoration(color: tagColor.withValues(alpha: 0.12), borderRadius: BorderRadius.circular(6)),
            child: Text('Due in ${bill.dueInDays}d', style: text.labelSmall?.copyWith(color: tagColor)),
          ),
          const SizedBox(width: 8),
          Flexible(child: Text(formatAmount(bill.amount), overflow: TextOverflow.ellipsis)),
        ],
      ),
      trailing: FilledButton.tonal(
        style: FilledButton.styleFrom(minimumSize: const Size(0, 36), visualDensity: VisualDensity.compact),
        onPressed: () => showComingSoon(context, 'Paying ${bill.title}'),
        child: const Text('Pay'),
      ),
    );
  }
}

// ---------------------------------------------------------------- Airtime

class _AirtimeTab extends StatefulWidget {
  const _AirtimeTab();

  @override
  State<_AirtimeTab> createState() => _AirtimeTabState();
}

class _AirtimeTabState extends State<_AirtimeTab> {
  static const _networks = ['Econet', 'NetOne', 'Telecel'];
  static const _amounts = [1.0, 2.0, 5.0, 10.0, 20.0];

  bool _data = false;
  String _network = _networks.first;
  double _amount = 5;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final text = Theme.of(context).textTheme;
    final mobile = context.select<AuthBloc, String?>((b) => b.state.user?.mobile);

    Widget label(String s) => Padding(
      padding: const EdgeInsets.only(top: 14, bottom: 8),
      child: Text(s, style: text.labelLarge?.copyWith(color: scheme.onSurfaceVariant)),
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SizedBox(height: 10),
        Card(
          margin: EdgeInsets.zero,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SegmentedButton<bool>(
                  showSelectedIcon: false,
                  segments: const [
                    ButtonSegment(value: false, icon: Icon(Icons.phone_in_talk_outlined), label: Text('Airtime')),
                    ButtonSegment(value: true, icon: Icon(Icons.signal_cellular_alt_rounded), label: Text('Data')),
                  ],
                  selected: {_data},
                  onSelectionChanged: (s) => setState(() => _data = s.first),
                ),
                label('For'),
                Row(
                  children: [
                    Icon(Icons.phone_iphone_rounded, color: scheme.primary),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        mobile == null ? 'My number' : 'My number · $mobile',
                        style: text.bodyLarge,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    TextButton(
                      onPressed: () => showComingSoon(context, 'Buying for someone else'),
                      child: const Text('Change'),
                    ),
                  ],
                ),
                label('Network'),
                Wrap(
                  spacing: 8,
                  children: [
                    for (final n in _networks)
                      ChoiceChip(
                        label: Text(n),
                        selected: _network == n,
                        onSelected: (_) => setState(() => _network = n),
                      ),
                  ],
                ),
                label('Amount'),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    for (final a in _amounts)
                      ChoiceChip(
                        label: Text(formatAmount(a).replaceAll('.00', '')),
                        selected: _amount == a,
                        onSelected: (_) => setState(() => _amount = a),
                      ),
                  ],
                ),
                const SizedBox(height: 18),
                FilledButton(
                  onPressed: () => showComingSoon(context, _data ? 'Buying data' : 'Buying airtime'),
                  child: Text('Buy ${formatAmount(_amount)} ${_data ? 'data' : 'airtime'}'),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}
