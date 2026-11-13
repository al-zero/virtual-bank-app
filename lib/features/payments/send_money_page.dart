import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:virtual_bank_app/core/api/api_exception.dart';
import 'package:virtual_bank_app/core/theme/app_colors.dart';
import 'package:virtual_bank_app/features/banking/data/bank_errors.dart';
import 'package:virtual_bank_app/features/banking/data/bank_models.dart';
import 'package:virtual_bank_app/features/banking/data/bank_repository.dart';
import 'package:virtual_bank_app/features/payments/pin_sheet.dart';
import 'package:virtual_bank_app/features/payments/recent_recipients.dart';
import 'package:virtual_bank_app/shared/account_number_formatter.dart';
import 'package:virtual_bank_app/shared/format.dart';
import 'package:virtual_bank_app/shared/widgets/motion.dart';
import 'package:virtual_bank_app/shared/widgets/num_keypad.dart';
import 'package:virtual_bank_app/shared/widgets/user_avatar.dart';

enum _Step { recipient, amount, review, done }

/// Send money to another customer: recipient (checked with the server as the number is typed),
/// amount on a keypad, review, then the transaction PIN. Money moves for real (POST /transfers).
///
/// Transfers are same-currency, so a recipient's currency picks the paying account.
/// Pops with `true` once a transfer went through, so the caller can refresh.
class SendMoneyPage extends StatefulWidget {
  const SendMoneyPage({super.key, this.fromAccountNumber, this.toAccountNumber});

  /// Preferred paying account (e.g. opened from that account's page).
  final String? fromAccountNumber;

  /// Prefills the recipient's account number.
  final String? toAccountNumber;

  @override
  State<SendMoneyPage> createState() => _SendMoneyPageState();
}

class _SendMoneyPageState extends State<SendMoneyPage> {
  _Step _step = _Step.recipient;
  bool _forward = true;

  List<Account>? _accounts;
  String? _accountsError;
  Account? _from;
  TransferLimits? _limits;

  late final _number = TextEditingController(text: groupAccountDigits(widget.toAccountNumber ?? ''));
  bool _checking = false;
  Recipient? _to;
  String? _toError;
  List<Recipient> _recent = const [];

  String _raw = '';
  String _note = '';

  /// One key per reviewed transfer, reused when the same transfer is retried (wrong PIN,
  /// lost connection), so the server never sends it twice. A new one is made on each review.
  String? _idempotencyKey;
  TransferResult? _result;

  BankRepository get _bank => context.read<BankRepository>();

  @override
  void initState() {
    super.initState();
    _recent = context.read<RecentRecipients>().load();
    _loadAccounts();
  }

  @override
  void dispose() {
    _number.dispose();
    super.dispose();
  }

  Future<void> _loadAccounts() async {
    setState(() => _accountsError = null);
    try {
      final accounts = await _bank.accounts();
      if (!mounted) return;
      final active = accounts.where((a) => a.isActive).toList();
      setState(() => _accounts = active);
      final preferred = active.where((a) => a.accountNumber == widget.fromAccountNumber).firstOrNull;
      _useFrom(preferred ?? active.firstOrNull);
      if (_digits.length == AccountNumberFormatter.digits) _lookup();
    } catch (e) {
      if (mounted) setState(() => _accountsError = bankErrorText(e));
    }
  }

  /// Switches the paying account and fetches its fresh balance and today's limits.
  void _useFrom(Account? from) {
    if (from == null || from.accountNumber == _from?.accountNumber) return;
    setState(() {
      _from = from;
      _limits = null;
    });
    _bank
        .account(from.accountNumber)
        .then((d) {
          if (!mounted || _from?.accountNumber != from.accountNumber) return;
          setState(() {
            _from = d.account;
            _limits = d.limits;
          });
        })
        // The server checks limits anyway; only the hint is missing.
        .catchError((Object _) {});
  }

  String get _digits => _number.text.replaceAll(' ', '');

  void _onNumberChanged(String _) {
    if (_digits.length == AccountNumberFormatter.digits) {
      _lookup();
    } else if (_to != null || _toError != null || _checking) {
      setState(() {
        _to = null;
        _toError = null;
        _checking = false;
      });
    }
  }

  Future<void> _lookup() async {
    final digits = _digits;
    final accounts = _accounts;
    if (accounts == null) return; // _loadAccounts looks up once accounts arrive.
    if (accounts.any((a) => a.accountNumber == digits)) {
      return setState(() => _toError = "That's your own account.");
    }
    setState(() {
      _checking = true;
      _to = null;
      _toError = null;
    });
    try {
      final r = await _bank.lookup(digits);
      if (!mounted || _digits != digits) return;
      final from = accounts.where((a) => a.currency == r.currency).firstOrNull;
      setState(() {
        _checking = false;
        if (from == null) {
          _toError = 'This is a ${r.currency} account. Open a ${r.currency} account to pay it.';
        } else {
          _to = r;
        }
      });
      if (from != null) _useFrom(from);
    } catch (e) {
      if (!mounted || _digits != digits) return;
      setState(() {
        _checking = false;
        _toError = bankErrorText(e);
      });
    }
  }

  void _pickRecent(Recipient r) {
    HapticFeedback.selectionClick();
    _number.text = groupAccountDigits(r.accountNumber);
    _lookup();
  }

  Future<void> _pickFrom() async {
    final accounts = _accounts ?? const <Account>[];
    final picked = await showModalBottomSheet<Account>(
      context: context,
      showDragHandle: true,
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text('Pay from', style: Theme.of(ctx).textTheme.titleLarge),
            const SizedBox(height: 8),
            for (final a in accounts)
              ListTile(
                leading: _CurrencyBadge(currency: a.currency),
                title: Text('${a.currency} account'),
                subtitle: Text(formatAccountNumber(a.accountNumber)),
                trailing: Text(formatAmount(a.balance), style: Theme.of(ctx).textTheme.titleSmall),
                selected: a.accountNumber == _from?.accountNumber,
                onTap: () => Navigator.pop(ctx, a),
              ),
            const SizedBox(height: 8),
          ],
        ),
      ),
    );
    if (picked == null) return;
    _useFrom(picked);
    final to = _to;
    if (to != null && to.currency != picked.currency) {
      setState(() {
        _to = null;
        _toError = 'This recipient takes ${to.currency} only.';
      });
    }
  }

  double get _amount => double.tryParse(_raw) ?? 0;
  String get _currency => _from?.currency ?? '';

  /// Why the typed amount cannot be sent, or null when it can.
  String? get _amountProblem {
    final from = _from;
    if (from == null || _amount <= 0) return null;
    if (_amount > from.balance) return 'Not enough money';
    final limits = _limits;
    if (limits != null && _amount > limits.perTransferMax) {
      return 'Max ${formatAmount(limits.perTransferMax)} per transfer';
    }
    if (limits != null && _amount > limits.remainingToday) {
      return '${formatAmount(limits.remainingToday)} left today';
    }
    return null;
  }

  void _go(_Step step) => setState(() {
    _forward = step.index > _step.index;
    _step = step;
  });

  bool get _canGoBack => _step == _Step.amount || _step == _Step.review;

  void _back() {
    if (_step == _Step.review) return _go(_Step.amount);
    if (_step == _Step.amount) return _go(_Step.recipient);
    Navigator.of(context).pop(_result != null);
  }

  void _review() {
    _idempotencyKey = BankRepository.newIdempotencyKey();
    _go(_Step.review);
  }

  /// Sends with [pin]. Returns null on success, otherwise the error for the PIN sheet.
  Future<ApiException?> _send(String pin) async {
    try {
      final result = await _bank.transfer(
        fromAccountNumber: _from!.accountNumber,
        toAccountNumber: _to!.accountNumber,
        amount: _raw,
        description: _note,
        pin: pin,
        idempotencyKey: _idempotencyKey!,
      );
      if (!mounted) return null;
      HapticFeedback.heavyImpact();
      context.read<RecentRecipients>().add(_to!);
      setState(() => _result = result);
      _go(_Step.done);
      return null;
    } on ApiException catch (e) {
      HapticFeedback.heavyImpact();
      return e;
    }
  }

  Future<void> _confirm() async {
    HapticFeedback.mediumImpact();
    final outcome = await showPinSheet(
      context,
      summary: '$_currency ${formatAmount(_amount)} to ${_to!.holderName}',
      onSubmit: _send,
    );
    if (!mounted || outcome != PinSheetOutcome.goToSettings) return;
    context.go('/settings');
  }

  String get _title => switch (_step) {
    _Step.recipient => 'Send money',
    _Step.amount => 'Amount',
    _Step.review => 'Review',
    _Step.done => '',
  };

  @override
  Widget build(BuildContext context) {
    final body = switch (_step) {
      _Step.recipient => _RecipientStep(
        from: _from,
        canSwitchFrom: (_accounts?.length ?? 0) > 1,
        onPickFrom: _pickFrom,
        accountsError: _accountsError,
        onRetryAccounts: _loadAccounts,
        number: _number,
        onNumberChanged: _onNumberChanged,
        checking: _checking,
        to: _to,
        toError: _toError,
        recent: _recent,
        onRecent: _pickRecent,
        onContinue: () => _go(_Step.amount),
      ),
      _Step.amount => _AmountStep(
        to: _to!,
        raw: _raw,
        currency: _currency,
        available: _from?.balance,
        problem: _amountProblem,
        note: _note,
        onChanged: (raw) => setState(() => _raw = raw),
        onNote: (n) => setState(() => _note = n),
        onReview: _review,
      ),
      _Step.review => _ReviewStep(
        to: _to!,
        from: _from!,
        amount: _amount,
        currency: _currency,
        note: _note,
        onConfirm: _confirm,
      ),
      _Step.done => _DoneStep(result: _result!, onDone: () => Navigator.of(context).pop(true)),
    };

    return PopScope(
      canPop: !_canGoBack,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _back();
      },
      child: Scaffold(
        appBar: AppBar(
          title: Text(_title),
          leading: _step == _Step.done
              ? const SizedBox.shrink()
              : IconButton(
                  tooltip: 'Back',
                  icon: Icon(_step == _Step.recipient ? Icons.close_rounded : Icons.arrow_back_rounded),
                  onPressed: _back,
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

// ---------------------------------------------------------------- shared bits

/// Round badge with the currency code, used for accounts.
class _CurrencyBadge extends StatelessWidget {
  const _CurrencyBadge({required this.currency, this.onCard = false});

  final String currency;
  final bool onCard;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      width: 40,
      height: 40,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: onCard ? Colors.white.withValues(alpha: 0.18) : scheme.primaryContainer,
      ),
      child: Text(
        currency,
        style: Theme.of(context).textTheme.labelMedium?.copyWith(
          fontWeight: FontWeight.w800,
          color: onCard ? Colors.white : scheme.onPrimaryContainer,
        ),
      ),
    );
  }
}

/// The paying account as a small brand-gradient card.
class _FromCard extends StatelessWidget {
  const _FromCard({required this.from, required this.onTap});

  final Account? from;

  /// Null when there is only one account to pay from.
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final muted = Colors.white.withValues(alpha: 0.75);
    final from = this.from;
    return Material(
      color: Colors.transparent,
      child: Ink(
        decoration: BoxDecoration(gradient: AppColors.brandGradient, borderRadius: BorderRadius.circular(18)),
        child: InkWell(
          borderRadius: BorderRadius.circular(18),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(14, 12, 10, 12),
            child: from == null
                ? const SizedBox(
                    height: 40,
                    child: Center(
                      child: SizedBox.square(
                        dimension: 20,
                        child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                      ),
                    ),
                  )
                : Row(
                    children: [
                      _CurrencyBadge(currency: from.currency, onCard: true),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text('From', style: text.labelSmall?.copyWith(color: muted)),
                            Text(
                              formatAccountNumber(from.accountNumber),
                              style: text.titleSmall?.copyWith(color: Colors.white, letterSpacing: 0.5),
                            ),
                          ],
                        ),
                      ),
                      Text(
                        '${from.currency} ${formatAmount(from.balance)}',
                        style: text.titleSmall?.copyWith(color: Colors.white, fontWeight: FontWeight.w700),
                      ),
                      if (onTap != null) const Icon(Icons.expand_more_rounded, color: Colors.white),
                    ],
                  ),
          ),
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------- recipient

class _RecipientStep extends StatelessWidget {
  const _RecipientStep({
    required this.from,
    required this.canSwitchFrom,
    required this.onPickFrom,
    required this.accountsError,
    required this.onRetryAccounts,
    required this.number,
    required this.onNumberChanged,
    required this.checking,
    required this.to,
    required this.toError,
    required this.recent,
    required this.onRecent,
    required this.onContinue,
  });

  final Account? from;
  final bool canSwitchFrom;
  final VoidCallback onPickFrom;
  final String? accountsError;
  final VoidCallback onRetryAccounts;
  final TextEditingController number;
  final ValueChanged<String> onNumberChanged;
  final bool checking;
  final Recipient? to;
  final String? toError;
  final List<Recipient> recent;
  final ValueChanged<Recipient> onRecent;
  final VoidCallback onContinue;

  Future<void> _paste() async {
    final data = await Clipboard.getData(Clipboard.kTextPlain);
    final text = data?.text;
    if (text == null) return;
    final value = AccountNumberFormatter().formatEditUpdate(TextEditingValue.empty, TextEditingValue(text: text));
    number.value = value;
    onNumberChanged(value.text);
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final text = Theme.of(context).textTheme;
    final to = this.to;
    final error = toError ?? accountsError;

    final Widget suffix = checking
        ? const Padding(
            padding: EdgeInsets.all(14),
            child: SizedBox.square(dimension: 20, child: CircularProgressIndicator(strokeWidth: 2)),
          )
        : to != null
        ? Icon(Icons.check_circle_rounded, color: AppSemanticColors.of(context).success)
        : IconButton(tooltip: 'Paste', icon: const Icon(Icons.content_paste_rounded), onPressed: _paste);

    return Column(
      children: [
        Expanded(
          child: ListView(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
            children: [
              FadeSlideIn(
                child: _FromCard(from: from, onTap: canSwitchFrom ? onPickFrom : null),
              ),
              const SizedBox(height: 20),
              Text('To', style: text.titleSmall),
              const SizedBox(height: 8),
              TextField(
                controller: number,
                keyboardType: TextInputType.number,
                inputFormatters: [AccountNumberFormatter()],
                onChanged: onNumberChanged,
                style: text.titleLarge?.copyWith(letterSpacing: 1.5, fontWeight: FontWeight.w600),
                decoration: InputDecoration(
                  hintText: 'Account number',
                  hintStyle: text.titleMedium?.copyWith(color: scheme.outline, letterSpacing: 0),
                  prefixIcon: const Icon(Icons.person_search_rounded),
                  suffixIcon: suffix,
                ),
              ),
              AnimatedSize(
                duration: const Duration(milliseconds: 220),
                curve: Curves.easeOutCubic,
                child: Padding(
                  padding: const EdgeInsets.only(top: 10),
                  child: to != null
                      ? _RecipientCard(to: to)
                      : error != null
                      ? Row(
                          children: [
                            Icon(Icons.error_outline_rounded, size: 18, color: scheme.error),
                            const SizedBox(width: 6),
                            Expanded(
                              child: Text(error, style: text.bodyMedium?.copyWith(color: scheme.error)),
                            ),
                            if (accountsError != null)
                              TextButton(onPressed: onRetryAccounts, child: const Text('Retry')),
                          ],
                        )
                      : const SizedBox(width: double.infinity),
                ),
              ),
              if (recent.isNotEmpty && to == null) ...[
                const SizedBox(height: 16),
                Text('Recent', style: text.titleSmall),
                const SizedBox(height: 8),
                Card(
                  margin: EdgeInsets.zero,
                  clipBehavior: Clip.antiAlias,
                  child: Column(
                    children: [
                      for (final (i, r) in recent.indexed) ...[
                        if (i > 0) const Divider(height: 1, indent: 72),
                        FadeSlideIn(
                          index: i,
                          offset: 8,
                          child: ListTile(
                            leading: UserAvatar(name: r.holderName),
                            title: Text(r.holderName),
                            subtitle: Text('${formatAccountNumber(r.accountNumber)} · ${r.currency}'),
                            trailing: const Icon(Icons.chevron_right),
                            onTap: () => onRecent(r),
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ],
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
          child: SizedBox(
            width: double.infinity,
            child: FilledButton(onPressed: to == null ? null : onContinue, child: const Text('Continue')),
          ),
        ),
      ],
    );
  }
}

class _RecipientCard extends StatelessWidget {
  const _RecipientCard({required this.to});

  final Recipient to;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final text = Theme.of(context).textTheme;
    final ok = AppSemanticColors.of(context).success;
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: ok.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: ok.withValues(alpha: 0.35)),
      ),
      child: Row(
        children: [
          UserAvatar(name: to.holderName, size: 44),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(to.holderName, style: text.titleMedium?.copyWith(fontWeight: FontWeight.w700)),
                Text('Virtual Bank · ${to.currency}', style: text.bodySmall?.copyWith(color: scheme.onSurfaceVariant)),
              ],
            ),
          ),
          Icon(Icons.verified_rounded, color: ok),
        ],
      ),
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
    required this.problem,
    required this.note,
    required this.onChanged,
    required this.onNote,
    required this.onReview,
  });

  final Recipient to;
  final String raw;
  final String currency;
  final double? available;

  /// Why this amount cannot be sent (balance or limits), shown in red; null when fine.
  final String? problem;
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

  /// Applies one keypad press, refusing anything that would not be a valid amount
  /// (second dot, third decimal, too many digits).
  void _press(String key) {
    var raw = widget.raw;
    if (key == NumKeypad.delete) {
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
            TextField(
              controller: controller,
              autofocus: true,
              maxLength: 50,
              textCapitalization: TextCapitalization.sentences,
              decoration: const InputDecoration(hintText: "What's it for?"),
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
    final problem = widget.problem;
    final canReview = amount > 0 && problem == null;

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
                UserAvatar(name: widget.to.holderName, size: 32),
                const SizedBox(width: 10),
                Flexible(
                  child: Text(widget.to.holderName, style: text.labelLarge, overflow: TextOverflow.ellipsis),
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
                  color: problem != null ? scheme.error : (widget.raw.isEmpty ? scheme.outline : scheme.onSurface),
                ),
              ),
            ),
          ),
          const SizedBox(height: 4),
          AnimatedSwitcher(
            duration: const Duration(milliseconds: 200),
            child: Text(
              problem ?? (widget.available == null ? ' ' : 'Balance ${formatAmount(widget.available!)}'),
              key: ValueKey(problem),
              style: text.bodyMedium?.copyWith(
                color: problem != null ? scheme.error : scheme.onSurfaceVariant,
                fontWeight: problem != null ? FontWeight.w600 : null,
              ),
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
            label: Text(widget.note.isEmpty ? 'Add note' : widget.note, overflow: TextOverflow.ellipsis),
          ),
          // The keypad takes what is left, up to a comfortable size, so it fits small phones.
          Expanded(
            flex: 3,
            child: Align(
              alignment: Alignment.bottomCenter,
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxHeight: 260),
                child: NumKeypad(onKey: _press, onClear: () => widget.onChanged('')),
              ),
            ),
          ),
          const SizedBox(height: 8),
          SizedBox(
            width: double.infinity,
            child: FilledButton(onPressed: canReview ? widget.onReview : null, child: const Text('Review')),
          ),
        ],
      ),
    );
  }
}

// ---------------------------------------------------------------- review

class _ReviewStep extends StatelessWidget {
  const _ReviewStep({
    required this.to,
    required this.from,
    required this.amount,
    required this.currency,
    required this.note,
    required this.onConfirm,
  });

  final Recipient to;
  final Account from;
  final double amount;
  final String currency;
  final String note;
  final VoidCallback onConfirm;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final text = Theme.of(context).textTheme;
    final money = '$currency ${formatAmount(amount)}';

    Widget row(String label, String value) => Padding(
      padding: const EdgeInsets.symmetric(vertical: 9),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label, style: text.bodyMedium?.copyWith(color: scheme.onSurfaceVariant)),
          const SizedBox(width: 16),
          Expanded(
            child: Text(
              value,
              textAlign: TextAlign.end,
              style: text.bodyMedium?.copyWith(fontWeight: FontWeight.w600),
            ),
          ),
        ],
      ),
    );

    return Column(
      children: [
        Expanded(
          child: ListView(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
            children: [
              FadeSlideIn(
                child: Column(
                  children: [
                    UserAvatar(name: to.holderName, size: 64),
                    const SizedBox(height: 10),
                    Text(to.holderName, style: text.titleMedium?.copyWith(fontWeight: FontWeight.w700)),
                    Text(
                      formatAccountNumber(to.accountNumber),
                      style: text.bodyMedium?.copyWith(color: scheme.onSurfaceVariant, letterSpacing: 0.5),
                    ),
                    const SizedBox(height: 14),
                    FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text(money, style: text.displaySmall?.copyWith(fontWeight: FontWeight.w800)),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 20),
              FadeSlideIn(
                index: 1,
                child: Card(
                  margin: EdgeInsets.zero,
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
                    child: Column(
                      children: [
                        row('From', '$currency · ${formatAccountNumber(from.accountNumber)}'),
                        if (note.isNotEmpty) row('Note', note),
                        row('Fee', 'Free'),
                        row('Arrives', 'Instantly'),
                      ],
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
          child: SizedBox(
            width: double.infinity,
            child: FilledButton.icon(
              onPressed: onConfirm,
              icon: const Icon(Icons.lock_outline_rounded, size: 20),
              label: Text('Send $money'),
            ),
          ),
        ),
      ],
    );
  }
}

// ---------------------------------------------------------------- done

class _DoneStep extends StatelessWidget {
  const _DoneStep({required this.result, required this.onDone});

  final TransferResult result;
  final VoidCallback onDone;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final text = Theme.of(context).textTheme;
    final money = '${result.currency} ${formatAmount(result.amount)}';

    return Padding(
      padding: const EdgeInsets.fromLTRB(24, 0, 24, 12),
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
              '$money to ${result.recipientName}',
              textAlign: TextAlign.center,
              style: text.titleMedium?.copyWith(color: scheme.onSurfaceVariant),
            ),
          ),
          const SizedBox(height: 20),
          FadeSlideIn(
            index: 8,
            child: Card(
              margin: EdgeInsets.zero,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 4, 4, 4),
                child: Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text('Reference', style: text.labelSmall?.copyWith(color: scheme.onSurfaceVariant)),
                          Text(result.reference, style: text.bodyMedium?.copyWith(fontWeight: FontWeight.w600)),
                        ],
                      ),
                    ),
                    IconButton(
                      tooltip: 'Copy reference',
                      icon: const Icon(Icons.copy_rounded, size: 18),
                      onPressed: () {
                        Clipboard.setData(ClipboardData(text: result.reference));
                        ScaffoldMessenger.of(context)
                          ..hideCurrentSnackBar()
                          ..showSnackBar(const SnackBar(content: Text('Copied'), behavior: SnackBarBehavior.floating));
                      },
                    ),
                  ],
                ),
              ),
            ),
          ),
          const SizedBox(height: 8),
          FadeSlideIn(
            index: 8,
            child: Text(
              'Balance ${result.currency} ${formatAmount(result.balanceAfter)}',
              style: text.bodySmall?.copyWith(color: scheme.onSurfaceVariant),
            ),
          ),
          const Spacer(),
          FadeSlideIn(
            index: 9,
            child: SizedBox(
              width: double.infinity,
              child: FilledButton(onPressed: onDone, child: const Text('Done')),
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
