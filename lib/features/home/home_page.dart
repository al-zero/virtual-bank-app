import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:virtual_bank_app/core/theme/app_colors.dart';
import 'package:virtual_bank_app/features/auth/data/models.dart';
import 'package:virtual_bank_app/features/banking/data/bank_models.dart';
import 'package:virtual_bank_app/features/banking/widgets/transaction_tile.dart';
import 'package:virtual_bank_app/features/home/home_cubit.dart';
import 'package:virtual_bank_app/features/home/widgets/spending_insights.dart';
import 'package:virtual_bank_app/shared/format.dart';
import 'package:virtual_bank_app/shared/widgets/coming_soon.dart';
import 'package:virtual_bank_app/shared/widgets/section_header.dart';
import 'package:virtual_bank_app/shared/widgets/message_banner.dart';
import 'package:virtual_bank_app/shared/widgets/motion.dart';
import 'package:virtual_bank_app/shared/widgets/user_avatar.dart';

/// Dashboard: greeting, balance card, quick actions and recent activity.
/// Profile, accounts and activity come from the API; spending insights are still sample data.
class HomePage extends StatelessWidget {
  const HomePage({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        // The tab dock floats over the bottom; list padding below keeps content clear of it.
        bottom: false,
        child: BlocBuilder<HomeCubit, HomeState>(
          builder: (context, state) {
            switch (state.status) {
              case HomeStatus.loading:
                return const Center(child: CircularProgressIndicator());
              case HomeStatus.failure:
                return Center(
                  child: Padding(
                    padding: const EdgeInsets.all(24),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        MessageBanner(message: state.error ?? 'Could not load your account.'),
                        const SizedBox(height: 16),
                        FilledButton(onPressed: () => context.read<HomeCubit>().load(), child: const Text('Try again')),
                      ],
                    ),
                  ),
                );
              case HomeStatus.loaded:
                if (state.account == null) {
                  return const Center(child: Text('No account yet. Pull to refresh.'));
                }
                return _Dashboard(state: state);
            }
          },
        ),
      ),
    );
  }
}

class _Dashboard extends StatelessWidget {
  const _Dashboard({required this.state});

  final HomeState state;

  /// Just the latest few; "See all" opens the account page with the full list.
  static const _recentCount = 3;

  @override
  Widget build(BuildContext context) {
    final profile = state.profile!;
    final account = state.account!;
    final cubit = context.read<HomeCubit>();
    final recent = state.recent.take(_recentCount).toList();

    Future<void> openDetails() async {
      await context.push('/accounts/${account.accountNumber}');
      if (context.mounted) await cubit.load();
    }

    return RefreshIndicator(
      onRefresh: () => context.read<HomeCubit>().load(),
      child: ListView(
        padding: EdgeInsets.fromLTRB(16, 8, 16, 16 + MediaQuery.paddingOf(context).bottom),
        children: [
          FadeSlideIn(child: _Header(profile: profile)),
          const SizedBox(height: 14),
          if (state.accounts.length > 1 || state.openableCurrencies.isNotEmpty) ...[
            FadeSlideIn(index: 1, child: _AccountSwitcher(state: state)),
            const SizedBox(height: 10),
          ],
          FadeSlideIn(
            index: 1,
            offset: 24,
            child: _BalanceCard(
              key: ValueKey(account.accountNumber),
              account: account,
              tier: profile.tier,
              recent: state.recent,
              onOpen: openDetails,
            ),
          ),
          const SizedBox(height: 16),
          FadeSlideIn(index: 2, child: _QuickActions(fromAccount: account.accountNumber)),
          const SizedBox(height: 12),
          const FadeSlideIn(index: 3, child: SectionHeader(title: 'Overview', sample: true)),
          const FadeSlideIn(index: 4, child: SpendingInsights()),
          const SizedBox(height: 8),
          FadeSlideIn(
            index: 5,
            child: SectionHeader(
              title: 'Recent activity',
              action: state.recent.isEmpty ? null : 'See all',
              onAction: openDetails,
            ),
          ),
          FadeSlideIn(
            index: 6,
            child: Card(
              margin: EdgeInsets.zero,
              child: state.recentError != null
                  ? Padding(
                      padding: const EdgeInsets.all(12),
                      child: MessageBanner(message: state.recentError!),
                    )
                  : recent.isEmpty
                  ? Padding(
                      padding: const EdgeInsets.all(24),
                      child: Text(
                        'No activity yet. Money you send or receive shows up here.',
                        textAlign: TextAlign.center,
                        style: Theme.of(
                          context,
                        ).textTheme.bodyMedium?.copyWith(color: Theme.of(context).colorScheme.onSurfaceVariant),
                      ),
                    )
                  : Column(
                      children: [
                        for (final (i, tx) in recent.indexed) ...[
                          if (i > 0) const Divider(height: 1, indent: 64),
                          TransactionTile(tx: tx, currency: account.currency),
                        ],
                      ],
                    ),
            ),
          ),
        ],
      ),
    );
  }
}

class _Header extends StatelessWidget {
  const _Header({required this.profile});

  final UserProfile profile;

  String get _greeting {
    final hour = DateTime.now().hour;
    if (hour < 12) return 'Good morning';
    if (hour < 17) return 'Good afternoon';
    return 'Good evening';
  }

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final scheme = Theme.of(context).colorScheme;
    final first = profile.fullName.trim().split(' ').first;

    return Row(
      children: [
        InkWell(
          customBorder: const CircleBorder(),
          onTap: () => context.go('/settings'),
          child: UserAvatar(name: profile.fullName),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(_greeting, style: text.bodySmall?.copyWith(color: scheme.onSurfaceVariant)),
              Text(first, style: text.titleMedium, overflow: TextOverflow.ellipsis),
            ],
          ),
        ),
        IconButton.filledTonal(
          tooltip: 'Notifications',
          onPressed: () => showComingSoon(context, 'Notifications'),
          icon: const Badge(
            smallSize: 8,
            backgroundColor: AppColors.brandAccent,
            child: Icon(Icons.notifications_none_rounded),
          ),
        ),
      ],
    );
  }
}

class _BalanceCard extends StatefulWidget {
  const _BalanceCard({
    super.key,
    required this.account,
    required this.tier,
    required this.recent,
    required this.onOpen,
  });

  final Account account;
  final String tier;

  /// Newest first; used for this month's in and out totals.
  final List<BankTransaction> recent;
  final VoidCallback onOpen;

  @override
  State<_BalanceCard> createState() => _BalanceCardState();
}

class _BalanceCardState extends State<_BalanceCard> {
  bool _hidden = false;

  void _copyNumber() {
    Clipboard.setData(ClipboardData(text: widget.account.accountNumber));
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(const SnackBar(content: Text('Account number copied'), behavior: SnackBarBehavior.floating));
  }

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final account = widget.account;
    final active = account.status == 'ACTIVE';
    const onCard = Colors.white;
    final muted = Colors.white.withValues(alpha: 0.75);
    final now = DateTime.now();
    final thisMonth = widget.recent.where((t) {
      final at = t.createdAt.toLocal();
      return at.year == now.year && at.month == now.month;
    });
    final moneyIn = thisMonth.where((t) => t.isCredit).fold<double>(0, (s, t) => s + t.amount);
    final moneyOut = thisMonth.where((t) => !t.isCredit).fold<double>(0, (s, t) => s + t.amount);

    return GestureDetector(
      onTap: widget.onOpen,
      child: Container(
        clipBehavior: Clip.antiAlias,
        decoration: BoxDecoration(
          gradient: AppColors.brandGradient,
          borderRadius: BorderRadius.circular(22),
          boxShadow: [
            BoxShadow(color: AppColors.brandBlue.withValues(alpha: 0.25), blurRadius: 18, offset: const Offset(0, 8)),
          ],
        ),
        child: Stack(
          children: [
            const Positioned(right: -50, top: -50, child: _Ring(size: 160, alpha: 0.10)),
            const Positioned(right: 60, bottom: -80, child: _Ring(size: 140, alpha: 0.06)),
            Padding(
              padding: const EdgeInsets.fromLTRB(18, 14, 10, 14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Flexible(
                        child: Text(
                          'Available balance',
                          style: text.bodySmall?.copyWith(color: muted),
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      const SizedBox(width: 8),
                      _StatusPill(label: active ? 'Active' : account.status, ok: active),
                      const Spacer(),
                      IconButton(
                        tooltip: _hidden ? 'Show balance' : 'Hide balance',
                        color: onCard,
                        visualDensity: VisualDensity.compact,
                        onPressed: () => setState(() => _hidden = !_hidden),
                        icon: Icon(_hidden ? Icons.visibility_outlined : Icons.visibility_off_outlined, size: 20),
                      ),
                    ],
                  ),
                  AnimatedSwitcher(
                    duration: const Duration(milliseconds: 200),
                    child: FittedBox(
                      key: ValueKey(_hidden),
                      fit: BoxFit.scaleDown,
                      alignment: Alignment.centerLeft,
                      child: Text.rich(
                        TextSpan(
                          children: [
                            TextSpan(
                              text: '${account.currency} ',
                              style: text.titleMedium?.copyWith(color: muted),
                            ),
                            if (_hidden)
                              const TextSpan(text: '••••••')
                            else
                              // Counts up from zero the first time the card appears.
                              WidgetSpan(
                                alignment: PlaceholderAlignment.baseline,
                                baseline: TextBaseline.alphabetic,
                                child: TweenAnimationBuilder<double>(
                                  tween: Tween(begin: 0, end: account.balance),
                                  duration: const Duration(milliseconds: 1100),
                                  curve: Curves.easeOutExpo,
                                  builder: (context, value, _) => Text(
                                    formatAmount(value, account.currency),
                                    style: text.headlineMedium?.copyWith(
                                      color: onCard,
                                      fontWeight: FontWeight.w800,
                                      letterSpacing: -0.5,
                                    ),
                                  ),
                                ),
                              ),
                          ],
                        ),
                        style: text.headlineMedium?.copyWith(
                          color: onCard,
                          fontWeight: FontWeight.w800,
                          letterSpacing: -0.5,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 6),
                  InkWell(
                    borderRadius: BorderRadius.circular(8),
                    onTap: _copyNumber,
                    child: Padding(
                      padding: const EdgeInsets.symmetric(vertical: 4),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            '${account.accountNumber} · ${widget.tier}',
                            style: text.labelMedium?.copyWith(color: muted, letterSpacing: 0.6),
                          ),
                          const SizedBox(width: 6),
                          Icon(Icons.copy_rounded, size: 14, color: muted),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 10),
                  // Money in and out this month, from the latest activity page.
                  Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: Row(
                      children: [
                        Expanded(
                          child: _Flow(label: 'In', amount: moneyIn, currency: account.currency, icon: Icons.south_west_rounded),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: _Flow(label: 'Out', amount: moneyOut, currency: account.currency, icon: Icons.north_east_rounded),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Money in or out this month, as a frosted chip on the balance card.
class _Flow extends StatelessWidget {
  const _Flow({required this.label, required this.amount, required this.currency, required this.icon});

  final String currency;

  final String label;
  final double amount;
  final IconData icon;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      decoration: BoxDecoration(color: Colors.white.withValues(alpha: 0.14), borderRadius: BorderRadius.circular(12)),
      child: Row(
        children: [
          Icon(icon, size: 16, color: Colors.white),
          const SizedBox(width: 6),
          Text(label, style: text.labelMedium?.copyWith(color: Colors.white.withValues(alpha: 0.75))),
          const SizedBox(width: 6),
          Expanded(
            child: FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerRight,
              child: Text(formatAmount(amount, currency), style: text.labelLarge?.copyWith(color: Colors.white)),
            ),
          ),
        ],
      ),
    );
  }
}

class _Ring extends StatelessWidget {
  const _Ring({required this.size, required this.alpha});

  final double size;
  final double alpha;

  @override
  Widget build(BuildContext context) => Container(
    width: size,
    height: size,
    decoration: BoxDecoration(
      shape: BoxShape.circle,
      border: Border.all(color: Colors.white.withValues(alpha: alpha), width: 24),
    ),
  );
}

class _StatusPill extends StatelessWidget {
  const _StatusPill({required this.label, required this.ok});

  final String label;
  final bool ok;

  @override
  Widget build(BuildContext context) {
    final dot = ok ? AppColors.brandAccent : AppColors.warningDark;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
      decoration: BoxDecoration(color: Colors.white.withValues(alpha: 0.16), borderRadius: BorderRadius.circular(20)),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 6,
            height: 6,
            decoration: BoxDecoration(color: dot, shape: BoxShape.circle),
          ),
          const SizedBox(width: 5),
          Text(label, style: Theme.of(context).textTheme.labelSmall?.copyWith(color: Colors.white)),
        ],
      ),
    );
  }
}

class _QuickActions extends StatelessWidget {
  const _QuickActions({required this.fromAccount});

  final String fromAccount;

  static const _actions = [
    (Icons.north_east_rounded, 'Send'),
    (Icons.outbound_outlined, 'Withdraw'),
    (Icons.add_rounded, 'Top up'),
    (Icons.receipt_long_outlined, 'Bills'),
  ];

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final text = Theme.of(context).textTheme;
    return Row(
      children: [
        for (final (icon, label) in _actions)
          Expanded(
            child: Pressable(
              onTap: () async {
                final route = switch (label) {
                  'Send' => '/send?from=$fromAccount',
                  'Top up' => '/add-money?account=$fromAccount',
                  'Withdraw' => '/withdraw?account=$fromAccount',
                  _ => null,
                };
                if (route == null) return showComingSoon(context, label);
                final cubit = context.read<HomeCubit>();
                final changed = await context.push<bool>(route);
                if (changed == true) await cubit.load();
              },
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 4),
                child: Column(
                  children: [
                    Container(
                      width: 48,
                      height: 48,
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          begin: Alignment.topLeft,
                          end: Alignment.bottomRight,
                          colors: [scheme.primaryContainer, scheme.primaryContainer.withValues(alpha: 0.55)],
                        ),
                        borderRadius: BorderRadius.circular(16),
                        border: Border.all(color: scheme.primary.withValues(alpha: 0.12)),
                      ),
                      child: Icon(icon, size: 22, color: scheme.onPrimaryContainer),
                    ),
                    const SizedBox(height: 6),
                    Text(label, style: text.labelMedium),
                  ],
                ),
              ),
            ),
          ),
      ],
    );
  }
}

/// Currency chips above the balance card, plus "Open account" for currencies not held yet.
class _AccountSwitcher extends StatelessWidget {
  const _AccountSwitcher({required this.state});

  final HomeState state;

  Future<void> _open(BuildContext context) async {
    final cubit = context.read<HomeCubit>();
    final messenger = ScaffoldMessenger.of(context);
    final currency = await showModalBottomSheet<String>(
      context: context,
      showDragHandle: true,
      // Scrolls: the list of currencies is taller than the sheet on small phones.
      builder: (ctx) => SafeArea(
        child: ListView(
          shrinkWrap: true,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 4),
              child: Text('Open an account', style: Theme.of(ctx).textTheme.titleLarge),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
              child: Text(
                'You can hold one account per currency. Transfers go between accounts in the same currency.',
                style: Theme.of(ctx).textTheme.bodySmall,
              ),
            ),
            for (final c in state.openableCurrencies)
              ListTile(
                leading: const Icon(Icons.account_balance_wallet_outlined),
                title: Text('$c account'),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => Navigator.pop(ctx, c),
              ),
            const SizedBox(height: 8),
          ],
        ),
      ),
    );
    if (currency == null) return;
    final error = await cubit.openAccount(currency);
    messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(content: Text(error ?? 'Your $currency account is open.'), behavior: SnackBarBehavior.floating),
      );
  }

  @override
  Widget build(BuildContext context) {
    final selected = state.account?.accountNumber;
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Row(
        children: [
          for (final a in state.accounts) ...[
            ChoiceChip(
              label: Text(a.currency),
              selected: a.accountNumber == selected,
              onSelected: (_) => context.read<HomeCubit>().select(a.accountNumber),
            ),
            const SizedBox(width: 8),
          ],
          if (state.openableCurrencies.isNotEmpty)
            ActionChip(
              avatar: const Icon(Icons.add_rounded, size: 18),
              label: const Text('Open account'),
              onPressed: () => _open(context),
            ),
        ],
      ),
    );
  }
}
