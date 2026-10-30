import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:virtual_bank_app/core/theme/app_colors.dart';
import 'package:virtual_bank_app/features/auth/bloc/auth_bloc.dart';
import 'package:virtual_bank_app/shared/format.dart';
import 'package:virtual_bank_app/shared/widgets/app_logo.dart';
import 'package:virtual_bank_app/shared/widgets/coming_soon.dart';
import 'package:virtual_bank_app/shared/widgets/motion.dart';
import 'package:virtual_bank_app/shared/widgets/section_header.dart';

/// One card's preview data and the controls the holder can change. Placeholder until the
/// cards API exists: the numbers are not real and changes only last for this visit.
class _CardModel {
  _CardModel({
    required this.name,
    required this.last4,
    required this.expiry,
    required this.gradient,
    required this.spent,
    required this.limit,
  });

  final String name;
  final String last4;
  final String expiry;
  final Gradient gradient;
  final double spent;
  final double limit;

  bool frozen = false;
  bool online = true;
  bool contactless = true;
  bool international = false;
  bool atm = true;
}

class CardsPage extends StatefulWidget {
  const CardsPage({super.key});

  @override
  State<CardsPage> createState() => _CardsPageState();
}

class _CardsPageState extends State<CardsPage> {
  final _pager = PageController(viewportFraction: 0.88);
  final _flipKeys = [GlobalKey<_FlipCardState>(), GlobalKey<_FlipCardState>()];
  int _index = 0;

  final _cards = [
    _CardModel(
      name: 'Everyday',
      last4: '4821',
      expiry: '12/29',
      gradient: AppColors.brandGradient,
      spent: 320,
      limit: 1000,
    ),
    _CardModel(
      name: 'Online shopping',
      last4: '0937',
      expiry: '06/27',
      gradient: const LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: [Color(0xFF3B0764), Color(0xFF7C3AED), Color(0xFFDB2777)],
      ),
      spent: 86,
      limit: 250,
    ),
  ];

  _CardModel get _card => _cards[_index];

  @override
  void dispose() {
    _pager.dispose();
    super.dispose();
  }

  void _toggleFreeze() {
    HapticFeedback.mediumImpact();
    setState(() => _card.frozen = !_card.frozen);
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(_card.frozen ? '${_card.name} card frozen' : '${_card.name} card unfrozen'),
          behavior: SnackBarBehavior.floating,
        ),
      );
  }

  @override
  Widget build(BuildContext context) {
    final holder = context.select<AuthBloc, String>((b) => b.state.user?.fullName ?? '').toUpperCase();
    final scheme = Theme.of(context).colorScheme;
    final text = Theme.of(context).textTheme;
    final card = _card;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Cards'),
        actions: [
          IconButton(
            tooltip: 'New card',
            onPressed: () => showComingSoon(context, 'New cards'),
            icon: const Icon(Icons.add_card_rounded),
          ),
        ],
      ),
      body: SafeArea(
        // The tab bar floats over the bottom; list padding below keeps content clear of it.
        bottom: false,
        child: ListView(
          padding: EdgeInsets.only(bottom: 16 + MediaQuery.paddingOf(context).bottom),
          children: [
            FadeSlideIn(
              offset: 24,
              child: AspectRatio(
                aspectRatio: 1.586 / 0.88,
                child: PageView.builder(
                  controller: _pager,
                  itemCount: _cards.length,
                  onPageChanged: (i) => setState(() => _index = i),
                  itemBuilder: (context, i) => AnimatedBuilder(
                    animation: _pager,
                    // Cards beside the current one sit slightly smaller.
                    builder: (context, child) {
                      final page = _pager.hasClients && _pager.position.haveDimensions ? _pager.page! : 0.0;
                      final scale = 1 - (page - i).abs().clamp(0.0, 1.0) * 0.08;
                      return Transform.scale(scale: scale, child: child);
                    },
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
                      child: _FlipCard(key: _flipKeys[i], card: _cards[i], holder: holder),
                    ),
                  ),
                ),
              ),
            ),
            const SizedBox(height: 10),
            _Dots(count: _cards.length, index: _index),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  FadeSlideIn(
                    index: 1,
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceAround,
                      children: [
                        _RoundAction(
                          icon: card.frozen ? Icons.lock_open_rounded : Icons.ac_unit_rounded,
                          label: card.frozen ? 'Unfreeze' : 'Freeze',
                          active: card.frozen,
                          onTap: _toggleFreeze,
                        ),
                        _RoundAction(
                          icon: Icons.flip_rounded,
                          label: 'Details',
                          onTap: () => _flipKeys[_index].currentState?.flip(),
                        ),
                        _RoundAction(
                          icon: Icons.pin_outlined,
                          label: 'PIN',
                          onTap: () => showComingSoon(context, 'Card PIN'),
                        ),
                        _RoundAction(
                          icon: Icons.tune_rounded,
                          label: 'Limits',
                          onTap: () => showComingSoon(context, 'Card limits'),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 12),
                  FadeSlideIn(index: 2, child: _LimitCard(card: card)),
                  const SizedBox(height: 8),
                  const FadeSlideIn(index: 3, child: SectionHeader(title: 'Card controls')),
                  FadeSlideIn(
                    index: 4,
                    child: Card(
                      margin: EdgeInsets.zero,
                      clipBehavior: Clip.antiAlias,
                      child: Column(
                        children: [
                          _ControlRow(
                            icon: Icons.language_rounded,
                            title: 'Online payments',
                            value: card.online,
                            onChanged: (v) => setState(() => card.online = v),
                          ),
                          _ControlRow(
                            icon: Icons.contactless_outlined,
                            title: 'Contactless',
                            value: card.contactless,
                            onChanged: (v) => setState(() => card.contactless = v),
                          ),
                          _ControlRow(
                            icon: Icons.flight_takeoff_rounded,
                            title: 'Payments abroad',
                            value: card.international,
                            onChanged: (v) => setState(() => card.international = v),
                          ),
                          _ControlRow(
                            icon: Icons.local_atm_rounded,
                            title: 'ATM withdrawals',
                            value: card.atm,
                            onChanged: (v) => setState(() => card.atm = v),
                            last: true,
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),
                  FadeSlideIn(
                    index: 5,
                    child: Text(
                      'Swipe for your other card, tap a card to flip it. These are previews, not real cards.',
                      textAlign: TextAlign.center,
                      style: text.bodySmall?.copyWith(color: scheme.onSurfaceVariant),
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

class _Dots extends StatelessWidget {
  const _Dots({required this.count, required this.index});

  final int count;
  final int index;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        for (var i = 0; i < count; i++)
          AnimatedContainer(
            duration: const Duration(milliseconds: 250),
            curve: Curves.easeOutCubic,
            margin: const EdgeInsets.symmetric(horizontal: 3),
            width: i == index ? 20 : 6,
            height: 6,
            decoration: BoxDecoration(
              color: i == index ? scheme.primary : scheme.outlineVariant,
              borderRadius: BorderRadius.circular(3),
            ),
          ),
      ],
    );
  }
}

class _RoundAction extends StatelessWidget {
  const _RoundAction({required this.icon, required this.label, required this.onTap, this.active = false});

  final IconData icon;
  final String label;
  final VoidCallback onTap;
  final bool active;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Pressable(
      onTap: onTap,
      child: SizedBox(
        width: 72,
        child: Column(
          children: [
            AnimatedContainer(
              duration: const Duration(milliseconds: 250),
              width: 52,
              height: 52,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: active ? AppColors.brandCyan.withValues(alpha: 0.18) : scheme.primaryContainer,
                border: active ? Border.all(color: AppColors.brandCyan, width: 1.5) : null,
              ),
              child: AnimatedSwitcher(
                duration: const Duration(milliseconds: 250),
                transitionBuilder: (child, anim) => RotationTransition(
                  turns: Tween(begin: 0.75, end: 1.0).animate(anim),
                  child: FadeTransition(opacity: anim, child: child),
                ),
                child: Icon(icon, key: ValueKey(icon), color: scheme.onPrimaryContainer),
              ),
            ),
            const SizedBox(height: 6),
            Text(label, style: Theme.of(context).textTheme.labelMedium),
          ],
        ),
      ),
    );
  }
}

class _LimitCard extends StatelessWidget {
  const _LimitCard({required this.card});

  final _CardModel card;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final text = Theme.of(context).textTheme;
    final ratio = (card.spent / card.limit).clamp(0.0, 1.0);

    return Card(
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Flexible(
                  child: Text('Monthly spending', style: text.titleSmall, overflow: TextOverflow.ellipsis),
                ),
                const SizedBox(width: 8),
                const SampleTag(),
                const Spacer(),
                const SizedBox(width: 8),
                Text(
                  '${formatAmount(card.limit - card.spent)} left',
                  style: text.labelLarge?.copyWith(color: scheme.primary),
                ),
              ],
            ),
            const SizedBox(height: 10),
            // Re-animates whenever you swipe to a card with a different ratio.
            TweenAnimationBuilder<double>(
              tween: Tween(end: ratio),
              duration: const Duration(milliseconds: 600),
              curve: Curves.easeOutCubic,
              builder: (context, value, _) => ClipRRect(
                borderRadius: BorderRadius.circular(6),
                child: LinearProgressIndicator(
                  value: value,
                  minHeight: 10,
                  backgroundColor: scheme.surfaceContainerHighest,
                  color: AppColors.brandBlue,
                ),
              ),
            ),
            const SizedBox(height: 8),
            Text(
              '${formatAmount(card.spent)} of ${formatAmount(card.limit)} limit',
              style: text.bodySmall?.copyWith(color: scheme.onSurfaceVariant),
            ),
          ],
        ),
      ),
    );
  }
}

class _ControlRow extends StatelessWidget {
  const _ControlRow({
    required this.icon,
    required this.title,
    required this.value,
    required this.onChanged,
    this.last = false,
  });

  final IconData icon;
  final String title;
  final bool value;
  final ValueChanged<bool> onChanged;
  final bool last;

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        SwitchListTile(
          visualDensity: VisualDensity.compact,
          secondary: Icon(icon),
          title: Text(title),
          value: value,
          onChanged: onChanged,
        ),
        if (!last) const Divider(height: 1, indent: 56),
      ],
    );
  }
}

/// The card preview; tap (or "Details") flips it over in 3D. Frozen cards frost over.
class _FlipCard extends StatefulWidget {
  const _FlipCard({super.key, required this.card, required this.holder});

  final _CardModel card;
  final String holder;

  @override
  State<_FlipCard> createState() => _FlipCardState();
}

class _FlipCardState extends State<_FlipCard> {
  bool _back = false;

  void flip() => setState(() => _back = !_back);

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label:
          '${widget.card.name} card${widget.card.frozen ? ', frozen' : ''}. '
          '${_back ? 'Showing the back' : 'Showing the front'}. Tap to flip',
      child: GestureDetector(
        onTap: flip,
        child: TweenAnimationBuilder<double>(
          tween: Tween(end: _back ? math.pi : 0),
          duration: const Duration(milliseconds: 650),
          curve: Curves.easeInOutCubic,
          builder: (context, angle, _) {
            final showingBack = angle > math.pi / 2;
            return Transform(
              alignment: Alignment.center,
              transform: Matrix4.identity()
                ..setEntry(3, 2, 0.0012)
                ..rotateY(angle),
              child: showingBack
                  ? Transform(
                      alignment: Alignment.center,
                      transform: Matrix4.rotationY(math.pi),
                      child: _CardBack(card: widget.card),
                    )
                  : _CardFront(card: widget.card, holder: widget.holder),
            );
          },
        ),
      ),
    );
  }
}

class _CardFront extends StatelessWidget {
  const _CardFront({required this.card, required this.holder});

  final _CardModel card;
  final String holder;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final muted = Colors.white.withValues(alpha: 0.75);
    final radius = BorderRadius.circular(22);

    return Container(
      decoration: BoxDecoration(
        borderRadius: radius,
        boxShadow: [
          BoxShadow(color: Colors.black.withValues(alpha: 0.25), blurRadius: 18, offset: const Offset(0, 10)),
        ],
      ),
      child: ClipRRect(
        borderRadius: radius,
        child: Stack(
          fit: StackFit.expand,
          children: [
            DecoratedBox(decoration: BoxDecoration(gradient: card.gradient)),
            // Soft light sweeps for depth.
            Positioned(
              right: -60,
              top: -80,
              child: Container(
                width: 220,
                height: 220,
                decoration: BoxDecoration(shape: BoxShape.circle, color: Colors.white.withValues(alpha: 0.08)),
              ),
            ),
            Padding(
              padding: const EdgeInsets.all(20),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      const AppLogo(size: 30),
                      const SizedBox(width: 10),
                      Text(card.name, style: text.titleSmall?.copyWith(color: Colors.white)),
                      const Spacer(),
                      Icon(Icons.contactless_rounded, color: muted),
                    ],
                  ),
                  const Spacer(),
                  FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(
                      '••••  ••••  ••••  ${card.last4}',
                      style: text.titleLarge?.copyWith(color: Colors.white, letterSpacing: 1.5),
                    ),
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          holder.isEmpty ? 'CARD HOLDER' : holder,
                          style: text.labelLarge?.copyWith(color: Colors.white, letterSpacing: 1),
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      Text(card.expiry, style: text.labelLarge?.copyWith(color: muted)),
                      const SizedBox(width: 12),
                      Text(
                        'VIRTUAL',
                        style: text.labelSmall?.copyWith(color: muted, letterSpacing: 1.5, fontWeight: FontWeight.w700),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            // Frost overlay when frozen.
            IgnorePointer(
              child: AnimatedOpacity(
                duration: const Duration(milliseconds: 350),
                opacity: card.frozen ? 1 : 0,
                child: BackdropFilter(
                  filter: ui.ImageFilter.blur(sigmaX: 6, sigmaY: 6),
                  child: Container(
                    color: Colors.white.withValues(alpha: 0.18),
                    alignment: Alignment.center,
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(Icons.ac_unit_rounded, color: Colors.white, size: 36),
                        const SizedBox(height: 6),
                        Text('Frozen', style: text.titleMedium?.copyWith(color: Colors.white)),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _CardBack extends StatelessWidget {
  const _CardBack({required this.card});

  final _CardModel card;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return Container(
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topRight,
          end: Alignment.bottomLeft,
          colors: card.gradient.colors.reversed.toList(),
        ),
        borderRadius: BorderRadius.circular(22),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const SizedBox(height: 22),
          Container(height: 38, color: Colors.black.withValues(alpha: 0.75)),
          const SizedBox(height: 14),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 20),
            child: Row(
              children: [
                Expanded(child: Container(height: 32, color: Colors.white.withValues(alpha: 0.85))),
                Container(
                  height: 32,
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                  alignment: Alignment.center,
                  color: Colors.white,
                  child: Text('CVV •••', style: text.labelLarge?.copyWith(color: Colors.black87)),
                ),
              ],
            ),
          ),
          const Spacer(),
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 16),
            child: Text(
              'Preview only. Not a real card.',
              style: text.labelSmall?.copyWith(color: Colors.white.withValues(alpha: 0.75)),
            ),
          ),
        ],
      ),
    );
  }
}
