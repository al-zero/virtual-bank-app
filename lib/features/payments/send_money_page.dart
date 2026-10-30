import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:virtual_bank_app/core/theme/app_colors.dart';
import 'package:virtual_bank_app/features/auth/data/auth_repository.dart';
import 'package:virtual_bank_app/features/auth/data/models.dart';
import 'package:virtual_bank_app/shared/format.dart';
import 'package:virtual_bank_app/shared/sample_data.dart';
import 'package:virtual_bank_app/shared/widgets/coming_soon.dart';
import 'package:virtual_bank_app/shared/widgets/motion.dart';
import 'package:virtual_bank_app/shared/widgets/user_avatar.dart';

enum _Step { recipient, amount, review, done }

/// Send money: pick a recipient, enter an amount on a keypad, review, confirm.
///
/// Payments are not live yet: the balance check uses the real account, but confirming only
/// simulates the transfer and every screen says no money moves. Swap [_send] for the real
/// API call when it exists.
class SendMoneyPage extends StatefulWidget {
  const SendMoneyPage({super.key, this.recipient});

  /// Skips the recipient step when set (e.g. opened from a favourite).
  final SamplePerson? recipient;

  @override
  State<SendMoneyPage> createState() => _SendMoneyPageState();
}

class _SendMoneyPageState extends State<SendMoneyPage> {
  late _Step _step = widget.recipient == null ? _Step.recipient : _Step.amount;
  late SamplePerson? _to = widget.recipient;
  bool _forward = true;

  AccountInfo? _account;
  String _raw = '';
  String _note = '';
  bool _sending = false;

  @override
  void initState() {
    super.initState();
    // Balance for the "available" line and the over-balance check. If it fails, sending is
    // still allowed and the server would be the one to refuse.
    context
        .read<AuthRepository>()
        .fetchAccount()
        .then((a) {
          if (mounted) setState(() => _account = a);
        })
        .catchError((Object _) {});
  }

  double get _amount => double.tryParse(_raw) ?? 0;
  String get _currency => _account?.currency ?? '';
  bool get _overBalance => _account != null && _amount > _account!.balance;

  void _go(_Step step) => setState(() {
    _forward = step.index > _step.index;
    _step = step;
  });

  bool get _canGoBack => _step == _Step.amount || _step == _Step.review;

  void _back() {
    if (_step == _Step.review) return _go(_Step.amount);
    if (_step == _Step.amount && widget.recipient == null) return _go(_Step.recipient);
    Navigator.of(context).pop();
  }

  Future<void> _send() async {
    setState(() => _sending = true);
    HapticFeedback.mediumImpact();
    await Future<void>.delayed(const Duration(milliseconds: 1200)); // Simulated: no API yet.
    if (!mounted) return;
    setState(() => _sending = false);
    HapticFeedback.heavyImpact();
    _go(_Step.done);
  }

  String get _title => switch (_step) {
    _Step.recipient => 'Send to',
    _Step.amount => 'Amount',
    _Step.review => 'Review',
    _Step.done => '',
  };

  @override
  Widget build(BuildContext context) {
    final body = switch (_step) {
      _Step.recipient => _RecipientStep(
        onPick: (p) {
          _to = p;
          _go(_Step.amount);
        },
      ),
      _Step.amount => _AmountStep(
        to: _to!,
        raw: _raw,
        currency: _currency,
        available: _account?.balance,
        overBalance: _overBalance,
        note: _note,
        onChanged: (raw) => setState(() => _raw = raw),
        onNote: (n) => setState(() => _note = n),
        onReview: () => _go(_Step.review),
      ),
      _Step.review => _ReviewStep(
        to: _to!,
        amount: _amount,
        currency: _currency,
        note: _note,
        sending: _sending,
        onConfirm: _send,
      ),
      _Step.done => _DoneStep(to: _to!, amount: _amount, currency: _currency),
    };

    return PopScope(
      canPop: !_canGoBack || (_step == _Step.amount && widget.recipient != null),
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop && !_sending) _back();
      },
      child: Scaffold(
        appBar: AppBar(
          title: Text(_title),
          leading: _step == _Step.done
              ? const SizedBox.shrink()
              : IconButton(
                  tooltip: 'Back',
                  icon: Icon(_step == _Step.recipient ? Icons.close_rounded : Icons.arrow_back_rounded),
                  onPressed: _sending ? null : _back,
                ),
        ),
        body: SafeArea(
          child: AnimatedSwitcher(
            duration: const Duration(milliseconds: 320),
            switchInCurve: Curves.easeOutCubic,
            switchOutCurve: Curves.easeInCubic,
            transitionBuilder: (child, anim) {
              final entering = child.key == ValueKey(_step);
              final dx = (entering == _forward) ? 0.12 : -0.12;
              return FadeTransition(
                opacity: anim,
                child: SlideTransition(
                  position: Tween(begin: Offset(dx, 0), end: Offset.zero).animate(anim),
                  child: child,
                ),
              );
            },
            child: KeyedSubtree(key: ValueKey(_step), child: body),
          ),
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------- recipient

class _RecipientStep extends StatefulWidget {
  const _RecipientStep({required this.onPick});

  final ValueChanged<SamplePerson> onPick;

  @override
  State<_RecipientStep> createState() => _RecipientStepState();
}

class _RecipientStepState extends State<_RecipientStep> {
  String _query = '';

  @override
  Widget build(BuildContext context) {
    final people = samplePeople.where((p) => p.name.toLowerCase().contains(_query.toLowerCase())).toList();
    final scheme = Theme.of(context).colorScheme;

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
      children: [
        TextField(
          autofocus: false,
          onChanged: (v) => setState(() => _query = v.trim()),
          decoration: const InputDecoration(hintText: 'Name or account number', prefixIcon: Icon(Icons.search_rounded)),
        ),
        const SizedBox(height: 12),
        Card(
          margin: EdgeInsets.zero,
          clipBehavior: Clip.antiAlias,
          child: ListTile(
            leading: CircleAvatar(
              backgroundColor: scheme.primaryContainer,
              child: Icon(Icons.person_add_alt_1_rounded, color: scheme.onPrimaryContainer),
            ),
            title: const Text('New recipient'),
            subtitle: const Text('Pay any bank account'),
            trailing: const Icon(Icons.chevron_right),
            onTap: () => showComingSoon(context, 'Adding recipients'),
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(4, 16, 4, 8),
          child: Text('Saved (sample)', style: Theme.of(context).textTheme.titleSmall),
        ),
        if (people.isEmpty)
          Padding(
            padding: const EdgeInsets.all(24),
            child: Text(
              'No one matches "$_query".',
              textAlign: TextAlign.center,
              style: TextStyle(color: scheme.onSurfaceVariant),
            ),
          )
        else
          Card(
            margin: EdgeInsets.zero,
            clipBehavior: Clip.antiAlias,
            child: Column(
              children: [
                for (final (i, p) in people.indexed) ...[
                  if (i > 0) const Divider(height: 1, indent: 72),
                  FadeSlideIn(
                    index: i,
                    offset: 8,
                    child: ListTile(
                      leading: UserAvatar(name: p.name),
                      title: Text(p.name),
                      subtitle: Text(p.bank),
                      trailing: const Icon(Icons.chevron_right),
                      onTap: () => widget.onPick(p),
                    ),
                  ),
                ],
              ],
            ),
          ),
      ],
    );
  }
}

// ---------------------------------------------------------------- amount

class _AmountStep extends StatefulWidget {
  const _AmountStep({
    required this.to,
    required this.raw,
    required this.currency,
    required this.available,
    required this.overBalance,
    required this.note,
    required this.onChanged,
    required this.onNote,
    required this.onReview,
  });

  final SamplePerson to;
  final String raw;
  final String currency;
  final double? available;
  final bool overBalance;
  final String note;
  final ValueChanged<String> onChanged;
  final ValueChanged<String> onNote;
  final VoidCallback onReview;

  @override
  State<_AmountStep> createState() => _AmountStepState();
}

class _AmountStepState extends State<_AmountStep> with SingleTickerProviderStateMixin {
  late final AnimationController _shake = AnimationController(vsync: this, duration: const Duration(milliseconds: 380));

  static const _maxWholeDigits = 7;

  @override
  void dispose() {
    _shake.dispose();
    super.dispose();
  }

  void _reject() {
    HapticFeedback.heavyImpact();
    _shake.forward(from: 0);
  }

  /// Applies one keypad press to the typed amount, refusing anything that would not be a
  /// valid amount (second dot, third decimal, too many digits).
  void _press(String key) {
    var raw = widget.raw;
    if (key == '⌫') {
      if (raw.isEmpty) return;
      raw = raw.substring(0, raw.length - 1);
    } else if (key == '.') {
      if (raw.contains('.')) return _reject();
      raw = raw.isEmpty ? '0.' : '$raw.';
    } else {
      final parts = raw.split('.');
      if (parts.length == 2 && parts[1].length >= 2) return _reject();
      if (parts.length == 1 && parts[0].length >= _maxWholeDigits) return _reject();
      raw = raw == '0' ? key : raw + key;
    }
    HapticFeedback.selectionClick();
    widget.onChanged(raw);
  }

  void _quick(double v) {
    HapticFeedback.selectionClick();
    widget.onChanged(v.toStringAsFixed(0));
  }

  /// "1234.5" → "1,234.5" while typing (keeps a trailing dot or partial decimals).
  String get _display {
    if (widget.raw.isEmpty) return '0';
    final parts = widget.raw.split('.');
    final whole = parts[0].replaceAllMapped(RegExp(r'\B(?=(\d{3})+(?!\d))'), (_) => ',');
    return parts.length == 2 ? '$whole.${parts[1]}' : whole;
  }

  Future<void> _editNote() async {
    final controller = TextEditingController(text: widget.note);
    final note = await showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (ctx) => Padding(
        padding: EdgeInsets.fromLTRB(16, 0, 16, 16 + MediaQuery.viewInsetsOf(ctx).bottom),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text('Add a note', style: Theme.of(ctx).textTheme.titleLarge),
            const SizedBox(height: 12),
            TextField(
              controller: controller,
              autofocus: true,
              maxLength: 50,
              textCapitalization: TextCapitalization.sentences,
              decoration: const InputDecoration(hintText: 'What is it for?'),
              onSubmitted: (v) => Navigator.pop(ctx, v.trim()),
            ),
            FilledButton(onPressed: () => Navigator.pop(ctx, controller.text.trim()), child: const Text('Save')),
          ],
        ),
      ),
    );
    controller.dispose();
    if (note != null) widget.onNote(note);
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final text = Theme.of(context).textTheme;
    final amount = double.tryParse(widget.raw) ?? 0;
    final canReview = amount > 0 && !widget.overBalance;

    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
      child: Column(
        children: [
          // Recipient chip.
          Container(
            padding: const EdgeInsets.fromLTRB(6, 6, 14, 6),
            decoration: BoxDecoration(
              color: Theme.of(context).cardTheme.color,
              borderRadius: BorderRadius.circular(30),
              border: Border.all(color: scheme.outlineVariant.withValues(alpha: 0.6)),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                UserAvatar(name: widget.to.name, size: 32),
                const SizedBox(width: 10),
                Flexible(
                  child: Text(
                    '${widget.to.name} · ${widget.to.bank}',
                    style: text.labelLarge,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ],
            ),
          ),
          const Spacer(),
          // Amount, shaking on a refused key.
          AnimatedBuilder(
            animation: _shake,
            builder: (context, child) => Transform.translate(
              offset: Offset(math.sin(_shake.value * math.pi * 4) * 10 * (1 - _shake.value), 0),
              child: child,
            ),
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: Text.rich(
                TextSpan(
                  children: [
                    if (widget.currency.isNotEmpty)
                      TextSpan(
                        text: '${widget.currency} ',
                        style: text.titleLarge?.copyWith(color: scheme.onSurfaceVariant),
                      ),
                    TextSpan(text: _display),
                  ],
                ),
                style: text.displayMedium?.copyWith(
                  fontWeight: FontWeight.w800,
                  letterSpacing: -1.5,
                  color: widget.overBalance ? scheme.error : (widget.raw.isEmpty ? scheme.outline : scheme.onSurface),
                ),
              ),
            ),
          ),
          const SizedBox(height: 4),
          AnimatedSwitcher(
            duration: const Duration(milliseconds: 200),
            child: Text(
              widget.overBalance
                  ? 'More than your available balance'
                  : widget.available == null
                  ? ' '
                  : 'Available ${widget.currency} ${formatAmount(widget.available!)}',
              key: ValueKey(widget.overBalance),
              style: text.bodyMedium?.copyWith(color: widget.overBalance ? scheme.error : scheme.onSurfaceVariant),
            ),
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            alignment: WrapAlignment.center,
            children: [
              for (final v in const [10.0, 20.0, 50.0, 100.0])
                ActionChip(label: Text(formatAmount(v).replaceAll('.00', '')), onPressed: () => _quick(v)),
            ],
          ),
          TextButton.icon(
            onPressed: _editNote,
            icon: Icon(widget.note.isEmpty ? Icons.edit_note_rounded : Icons.sticky_note_2_outlined, size: 20),
            label: Text(widget.note.isEmpty ? 'Add a note' : widget.note, overflow: TextOverflow.ellipsis),
          ),
          // The keypad takes what is left, up to a comfortable size, so it fits small phones.
          Expanded(
            flex: 3,
            child: Align(
              alignment: Alignment.bottomCenter,
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxHeight: 260),
                child: _Keypad(onKey: _press, onClear: () => widget.onChanged('')),
              ),
            ),
          ),
          const SizedBox(height: 8),
          AnimatedOpacity(
            duration: const Duration(milliseconds: 200),
            opacity: canReview ? 1 : 0.5,
            child: FilledButton(onPressed: canReview ? widget.onReview : null, child: const Text('Review')),
          ),
        ],
      ),
    );
  }
}

class _Keypad extends StatelessWidget {
  const _Keypad({required this.onKey, required this.onClear});

  final ValueChanged<String> onKey;
  final VoidCallback onClear;

  static const _keys = ['1', '2', '3', '4', '5', '6', '7', '8', '9', '.', '0', '⌫'];

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return Column(
      children: [
        for (var row = 0; row < 4; row++)
          Expanded(
            child: Row(
              children: [
                for (final key in _keys.sublist(row * 3, row * 3 + 3))
                  Expanded(
                    child: Semantics(
                      button: true,
                      label: key == '⌫' ? 'Delete' : key,
                      excludeSemantics: true,
                      child: InkWell(
                        borderRadius: BorderRadius.circular(16),
                        onTap: () => onKey(key),
                        // Hold delete to clear the whole amount.
                        onLongPress: key == '⌫' ? onClear : null,
                        child: Center(
                          child: key == '⌫'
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

// ---------------------------------------------------------------- review

class _ReviewStep extends StatelessWidget {
  const _ReviewStep({
    required this.to,
    required this.amount,
    required this.currency,
    required this.note,
    required this.sending,
    required this.onConfirm,
  });

  final SamplePerson to;
  final double amount;
  final String currency;
  final String note;
  final bool sending;
  final VoidCallback onConfirm;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final text = Theme.of(context).textTheme;
    final money = '${currency.isEmpty ? '' : '$currency '}${formatAmount(amount)}';

    Widget row(String label, String value, {bool strong = false}) => Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label, style: text.bodyMedium?.copyWith(color: scheme.onSurfaceVariant)),
          const SizedBox(width: 16),
          Expanded(
            child: Text(
              value,
              textAlign: TextAlign.end,
              style: strong ? text.titleMedium : text.bodyMedium?.copyWith(fontWeight: FontWeight.w600),
            ),
          ),
        ],
      ),
    );

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
      children: [
        FadeSlideIn(
          child: Column(
            children: [
              UserAvatar(name: to.name, size: 64),
              const SizedBox(height: 10),
              Text('You are sending', style: text.bodyMedium?.copyWith(color: scheme.onSurfaceVariant)),
              const SizedBox(height: 2),
              Text(money, style: text.headlineMedium?.copyWith(fontWeight: FontWeight.w800)),
              const SizedBox(height: 2),
              Text('to ${to.name}', style: text.titleMedium),
            ],
          ),
        ),
        const SizedBox(height: 20),
        FadeSlideIn(
          index: 1,
          child: Card(
            margin: EdgeInsets.zero,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
              child: Column(
                children: [
                  row('To', to.name),
                  row('Bank', to.bank),
                  if (note.isNotEmpty) row('Note', note),
                  row('Fee', formatAmount(0)),
                  const Divider(),
                  row('Total', money, strong: true),
                ],
              ),
            ),
          ),
        ),
        const SizedBox(height: 12),
        FadeSlideIn(
          index: 2,
          child: Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: scheme.tertiaryContainer.withValues(alpha: 0.6),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Row(
              children: [
                Icon(Icons.info_outline_rounded, size: 20, color: scheme.onTertiaryContainer),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    "Preview: payments aren't live yet, so no money will move.",
                    style: text.bodySmall?.copyWith(color: scheme.onTertiaryContainer),
                  ),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 20),
        FadeSlideIn(
          index: 3,
          child: FilledButton(
            onPressed: sending ? null : onConfirm,
            child: AnimatedSwitcher(
              duration: const Duration(milliseconds: 200),
              child: sending
                  ? const SizedBox.square(
                      key: ValueKey('busy'),
                      dimension: 22,
                      child: CircularProgressIndicator(strokeWidth: 2.5),
                    )
                  : const Text('Confirm and send', key: ValueKey('idle')),
            ),
          ),
        ),
      ],
    );
  }
}

// ---------------------------------------------------------------- done

class _DoneStep extends StatelessWidget {
  const _DoneStep({required this.to, required this.amount, required this.currency});

  final SamplePerson to;
  final double amount;
  final String currency;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final text = Theme.of(context).textTheme;
    final money = '${currency.isEmpty ? '' : '$currency '}${formatAmount(amount)}';

    return Padding(
      padding: const EdgeInsets.fromLTRB(24, 0, 24, 16),
      child: Column(
        children: [
          const Spacer(),
          const _SuccessMark(),
          const SizedBox(height: 24),
          FadeSlideIn(
            index: 6,
            child: Text('Sent', style: text.headlineMedium?.copyWith(fontWeight: FontWeight.w800)),
          ),
          const SizedBox(height: 6),
          FadeSlideIn(
            index: 7,
            child: Text(
              '$money to ${to.name}',
              textAlign: TextAlign.center,
              style: text.titleMedium?.copyWith(color: scheme.onSurfaceVariant),
            ),
          ),
          const SizedBox(height: 12),
          FadeSlideIn(
            index: 8,
            child: Text(
              "Preview only. Payments aren't live yet, so no money moved.",
              textAlign: TextAlign.center,
              style: text.bodySmall?.copyWith(color: scheme.onSurfaceVariant),
            ),
          ),
          const Spacer(),
          FadeSlideIn(
            index: 9,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                FilledButton(onPressed: () => Navigator.of(context).pop(), child: const Text('Done')),
                const SizedBox(height: 8),
                OutlinedButton.icon(
                  onPressed: () => showComingSoon(context, 'Receipts'),
                  icon: const Icon(Icons.ios_share_rounded),
                  label: const Text('Share receipt'),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Gradient circle that pops in, then a check mark that draws itself.
class _SuccessMark extends StatelessWidget {
  const _SuccessMark();

  @override
  Widget build(BuildContext context) {
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: 1),
      duration: const Duration(milliseconds: 1100),
      builder: (context, t, _) {
        final pop = Curves.elasticOut.transform((t / 0.55).clamp(0.0, 1.0));
        final draw = Curves.easeOutCubic.transform(((t - 0.35) / 0.65).clamp(0.0, 1.0));
        return Transform.scale(
          scale: pop,
          child: Container(
            width: 112,
            height: 112,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              gradient: AppColors.brandGradient,
              boxShadow: [
                BoxShadow(
                  color: AppColors.brandBlue.withValues(alpha: 0.4),
                  blurRadius: 30,
                  offset: const Offset(0, 12),
                ),
              ],
            ),
            child: CustomPaint(painter: _CheckPainter(draw)),
          ),
        );
      },
    );
  }
}

class _CheckPainter extends CustomPainter {
  _CheckPainter(this.progress);

  final double progress;

  @override
  void paint(Canvas canvas, Size size) {
    if (progress <= 0) return;
    final s = size.width;
    final path = Path()
      ..moveTo(s * 0.3, s * 0.52)
      ..lineTo(s * 0.45, s * 0.66)
      ..lineTo(s * 0.72, s * 0.38);
    final metric = path.computeMetrics().first;
    canvas.drawPath(
      metric.extractPath(0, metric.length * progress),
      Paint()
        ..color = Colors.white
        ..style = PaintingStyle.stroke
        ..strokeWidth = s * 0.08
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round,
    );
  }

  @override
  bool shouldRepaint(_CheckPainter old) => old.progress != progress;
}
