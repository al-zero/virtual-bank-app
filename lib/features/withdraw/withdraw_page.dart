import 'dart:async';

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
import 'package:virtual_bank_app/shared/format.dart';
import 'package:virtual_bank_app/shared/widgets/num_keypad.dart';
import 'package:virtual_bank_app/shared/widgets/rail_badge.dart';
import 'package:virtual_bank_app/shared/widgets/success_mark.dart';

enum _Step { details, amount, review, result }

/// Withdraw to a payment rail: PayPal (to a PayPal email) or a clearly labelled simulated payout. The API takes and
/// holds the money first, then sends it; if the rail cannot pay, the money comes back by itself.
/// Pops with `true` when money left the account.
class WithdrawPage extends StatefulWidget {
  const WithdrawPage({super.key, this.accountNumber, this.pollEvery = const Duration(seconds: 4)});

  final String? accountNumber;

  /// How often the result screen asks the rail for news while the money is on its way.
  final Duration pollEvery;

  @override
  State<WithdrawPage> createState() => _WithdrawPageState();
}

class _WithdrawPageState extends State<WithdrawPage> {
  static final _email = RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$');

  _Step _step = _Step.details;
  List<Account>? _accounts;
  List<PaymentRail> _rails = const [];
  String? _loadError;
  Account? _account;
  TransferLimits? _limits;
  String? _railCode;
  final _destination = TextEditingController();
  String _raw = '';
  Withdrawal? _result;
  Timer? _poll;
  int _polls = 0;

  /// One key per reviewed withdrawal, reused on retries (wrong PIN, lost connection) so it is never sent twice.
  String? _idempotencyKey;

  BankRepository get _bank => context.read<BankRepository>();

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _poll?.cancel();
    _destination.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() => _loadError = null);
    try {
      final (accounts, rails) = await (_bank.accounts(), _bank.rails()).wait;
      if (!mounted) return;
      final active = accounts.where((a) => a.isActive).toList();
      setState(() {
        _accounts = active;
        _rails = rails;
      });
      _selectAccount(active.where((a) => a.accountNumber == widget.accountNumber).firstOrNull ?? active.firstOrNull);
    } catch (e) {
      final cause = e is ParallelWaitError ? (e.errors as (AsyncError?, AsyncError?)).$1?.error ?? e : e;
      if (mounted) setState(() => _loadError = bankErrorText(cause));
    }
  }

  void _selectAccount(Account? a) {
    if (a == null) return;
    setState(() {
      _account = a;
      _limits = null;
      if (!_methods.any((r) => r.code == _railCode)) _railCode = _methods.firstOrNull?.code;
    });
    _bank
        .account(a.accountNumber)
        .then((d) {
          if (mounted && _account?.accountNumber == a.accountNumber) {
            setState(() {
              _account = d.account;
              _limits = d.limits;
            });
          }
        })
        .catchError((Object _) {});
  }

  List<PaymentRail> get _methods {
    final ccy = _account?.currency;
    final list = [
      for (final r in _rails)
        if (ccy != null && r.canWithdraw(ccy)) r,
    ];
    list.sort((a, b) => (a.simulated ? 1 : 0) - (b.simulated ? 1 : 0));
    return list;
  }

  PaymentRail? get _rail => _methods.where((r) => r.code == _railCode).firstOrNull;
  bool get _wantsEmail => _rail?.payoutDestination == 'EMAIL';
  bool get _wantsPhone => _rail?.payoutDestination == 'PHONE';
  String get _dest => _destination.text.trim();
  double get _amount => double.tryParse(_raw) ?? 0;
  String get _currency => _account?.currency ?? '';

  String? get _destinationProblem {
    if (_dest.isEmpty) return null;
    if (_wantsEmail && !_email.hasMatch(_dest)) return 'Enter a valid email address';
    if (_wantsPhone && normalizeMsisdn(_dest) == null) return 'Enter a Zimbabwe mobile number';
    return null;
  }

  String? get _amountProblem {
    final a = _account;
    if (a == null || _amount <= 0) return null;
    if (_amount < 1) return 'At least ${formatAmount(1, _currency)}';
    final decimals = decimalsProblem(_amount, a.currency);
    if (decimals != null) return decimals;
    if (_amount > a.balance) return 'Not enough money';
    final l = _limits;
    if (l != null && _amount > l.perTransferMax) return 'Max ${formatAmount(l.perTransferMax, _currency)} at once';
    if (l != null && _amount > l.remainingToday) return '${formatAmount(l.remainingToday, _currency)} left today';
    return null;
  }

  void _go(_Step s) => setState(() => _step = s);

  void _back() {
    switch (_step) {
      case _Step.amount:
        _go(_Step.details);
      case _Step.review:
        _go(_Step.amount);
      case _Step.details:
      case _Step.result:
        Navigator.of(context).pop(_result != null && _result!.status != TopUpStatus.failed);
    }
  }

  void _press(String key) {
    var raw = _raw;
    if (key == NumKeypad.delete) {
      if (raw.isEmpty) return;
      raw = raw.substring(0, raw.length - 1);
    } else if (key == '.') {
      if (raw.contains('.') || currencyDecimals(_currency) == 0) return;
      raw = raw.isEmpty ? '0.' : '$raw.';
    } else {
      final parts = raw.split('.');
      if (parts.length == 2 && parts[1].length >= 2) return;
      if (parts.length == 1 && parts[0].length >= 6) return;
      raw = raw == '0' ? key : raw + key;
    }
    HapticFeedback.selectionClick();
    setState(() => _raw = raw);
  }

  void _review() {
    _idempotencyKey = BankRepository.newIdempotencyKey();
    _go(_Step.review);
  }

  Future<ApiException?> _send(String pin) async {
    try {
      final w = await _bank.withdraw(
        accountNumber: _account!.accountNumber,
        amount: _raw,
        rail: _rail!.code,
        destination: _dest,
        pin: pin,
        idempotencyKey: _idempotencyKey!,
      );
      if (!mounted) return null;
      HapticFeedback.heavyImpact();
      setState(() => _result = w);
      _go(_Step.result);
      if (w.status == TopUpStatus.created) _startPolling();
      return null;
    } on ApiException catch (e) {
      HapticFeedback.heavyImpact();
      return e;
    }
  }

  Future<void> _confirm() async {
    final outcome = await showPinSheet(
      context,
      summary: '$_currency ${formatAmount(_amount, _currency)} to $_dest',
      onSubmit: _send,
    );
    if (mounted && outcome == PinSheetOutcome.goToSettings) context.go('/settings');
  }

  void _startPolling() {
    _poll?.cancel();
    _polls = 0;
    _poll = Timer.periodic(widget.pollEvery, (_) => _refresh());
  }

  Future<void> _refresh() async {
    final w = _result;
    if (w == null) return;
    if (++_polls > 10) _poll?.cancel();
    try {
      final r = await _bank.refreshWithdrawal(w.id);
      if (!mounted) return;
      setState(() => _result = r);
      if (r.status != TopUpStatus.created) _poll?.cancel();
    } catch (_) {
      // Keep the last known state; the next tick or a manual check tries again.
    }
  }

  @override
  Widget build(BuildContext context) {
    final Widget body;
    if (_loadError != null) {
      body = Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(_loadError!),
            const SizedBox(height: 12),
            FilledButton(onPressed: _load, child: const Text('Try again')),
          ],
        ),
      );
    } else if (_accounts == null) {
      body = const Center(child: CircularProgressIndicator());
    } else {
      body = switch (_step) {
        _Step.details => _details(context),
        _Step.amount => _amountStep(context),
        _Step.review => _reviewStep(context),
        _Step.result => _ResultView(
          w: _result!,
          onCheck: _refresh,
          onDone: () => Navigator.of(context).pop(_result!.status != TopUpStatus.failed),
        ),
      };
    }
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _back();
      },
      child: Scaffold(
        appBar: AppBar(
          title: Text(switch (_step) {
            _Step.details => 'Withdraw',
            _Step.amount => 'Amount',
            _Step.review => 'Review',
            _Step.result => '',
          }),
          leading: _step == _Step.result
              ? const SizedBox.shrink()
              : IconButton(
                  tooltip: 'Back',
                  icon: Icon(_step == _Step.details ? Icons.close_rounded : Icons.arrow_back_rounded),
                  onPressed: _back,
                ),
        ),
        body: SafeArea(
          child: AnimatedSwitcher(
            duration: const Duration(milliseconds: 250),
            child: KeyedSubtree(key: ValueKey(_step), child: body),
          ),
        ),
      ),
    );
  }

  Widget _details(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final text = Theme.of(context).textTheme;
    final accounts = _accounts!;
    final rail = _rail;
    final ready = rail != null && _dest.isNotEmpty && _destinationProblem == null;

    return Column(
      children: [
        Expanded(
          child: ListView(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
            children: [
              Text('From', style: text.titleSmall),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                children: [
                  for (final a in accounts)
                    ChoiceChip(
                      label: Text('${a.currency} · ${formatAmount(a.balance, a.currency)}'),
                      selected: a.accountNumber == _account?.accountNumber,
                      onSelected: (_) => _selectAccount(a),
                    ),
                ],
              ),
              const SizedBox(height: 20),
              Text('To', style: text.titleSmall),
              const SizedBox(height: 8),
              if (_methods.isEmpty)
                Text("Can't withdraw $_currency yet.", style: TextStyle(color: scheme.onSurfaceVariant))
              else
                for (final r in _methods)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: _MethodTile(
                      rail: r,
                      selected: r.code == _railCode,
                      onTap: () => setState(() => _railCode = r.code),
                    ),
                  ),
              if (rail != null) ...[
                const SizedBox(height: 8),
                TextField(
                  controller: _destination,
                  keyboardType: _wantsEmail
                      ? TextInputType.emailAddress
                      : _wantsPhone
                      ? TextInputType.phone
                      : TextInputType.text,
                  autocorrect: false,
                  onChanged: (_) => setState(() {}),
                  decoration: InputDecoration(
                    labelText: _wantsEmail
                        ? 'PayPal email'
                        : _wantsPhone
                        ? '${rail.name} number'
                        : 'Where to',
                    hintText: _wantsEmail
                        ? 'name@example.com'
                        : _wantsPhone
                        ? '077 123 4567'
                        : 'e.g. EcoCash +263 77 123 4567',
                    prefixIcon: Icon(
                      _wantsEmail
                          ? Icons.alternate_email_rounded
                          : _wantsPhone
                          ? Icons.phone_android_rounded
                          : Icons.place_outlined,
                    ),
                    errorText: _destinationProblem,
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
            child: FilledButton(onPressed: ready ? () => _go(_Step.amount) : null, child: const Text('Continue')),
          ),
        ),
      ],
    );
  }

  Widget _amountStep(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final text = Theme.of(context).textTheme;
    final problem = _amountProblem;
    final canReview = _amount >= 1 && problem == null;

    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
      child: Column(
        children: [
          Text('To $_dest', style: text.labelLarge, overflow: TextOverflow.ellipsis),
          const Spacer(),
          FittedBox(
            fit: BoxFit.scaleDown,
            child: Text.rich(
              TextSpan(
                children: [
                  TextSpan(
                    text: '$_currency ',
                    style: text.titleLarge?.copyWith(color: scheme.onSurfaceVariant),
                  ),
                  TextSpan(text: _raw.isEmpty ? '0' : _raw),
                ],
              ),
              style: text.displayMedium?.copyWith(
                fontWeight: FontWeight.w800,
                letterSpacing: -1.5,
                color: problem != null ? scheme.error : (_raw.isEmpty ? scheme.outline : scheme.onSurface),
              ),
            ),
          ),
          const SizedBox(height: 4),
          Text(
            problem ?? 'Balance ${formatAmount(_account?.balance ?? 0, _currency)}',
            style: text.bodyMedium?.copyWith(
              color: problem != null ? scheme.error : scheme.onSurfaceVariant,
              fontWeight: problem != null ? FontWeight.w600 : null,
            ),
          ),
          Expanded(
            flex: 3,
            child: Align(
              alignment: Alignment.bottomCenter,
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxHeight: 260),
                child: NumKeypad(decimal: currencyDecimals(_currency) > 0, onKey: _press, onClear: () => setState(() => _raw = '')),
              ),
            ),
          ),
          const SizedBox(height: 8),
          SizedBox(
            width: double.infinity,
            child: FilledButton(onPressed: canReview ? _review : null, child: const Text('Review')),
          ),
        ],
      ),
    );
  }

  Widget _reviewStep(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final text = Theme.of(context).textTheme;
    final rail = _rail!;
    final money = '$_currency ${formatAmount(_amount, _currency)}';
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
              Center(
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(money, style: text.displaySmall?.copyWith(fontWeight: FontWeight.w800)),
                ),
              ),
              const SizedBox(height: 4),
              Center(
                child: Text('to $_dest', style: text.titleMedium?.copyWith(color: scheme.onSurfaceVariant)),
              ),
              const SizedBox(height: 20),
              Card(
                margin: EdgeInsets.zero,
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
                  child: Column(
                    children: [
                      row('From', '$_currency · ${formatAccountNumber(_account!.accountNumber)}'),
                      row('Via', rail.name),
                      row('Fee', 'Free'),
                    ],
                  ),
                ),
              ),
              if (rail.simulated) ...[
                const SizedBox(height: 12),
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: AppSemanticColors.of(context).warning.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: const Text('Simulated: the money leaves your account, but nothing reaches the destination.'),
                ),
              ],
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
          child: SizedBox(
            width: double.infinity,
            child: FilledButton.icon(
              onPressed: _confirm,
              icon: const Icon(Icons.lock_outline_rounded, size: 20),
              label: Text('Withdraw $money'),
            ),
          ),
        ),
      ],
    );
  }
}

class _MethodTile extends StatelessWidget {
  const _MethodTile({required this.rail, required this.selected, required this.onTap});

  final PaymentRail rail;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final text = Theme.of(context).textTheme;
    return Material(
      color: selected ? scheme.primaryContainer.withValues(alpha: 0.45) : Theme.of(context).cardTheme.color,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: BorderSide(color: selected ? scheme.primary : scheme.outlineVariant, width: selected ? 1.6 : 1),
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          child: Row(
            children: [
              RailBadge(code: rail.code),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(rail.name, style: text.titleSmall),
                    Text(
                      rail.simulated
                          ? 'No real money is sent'
                          : rail.payoutDestination == 'PHONE'
                          ? 'To a ${rail.name} number'
                          : 'To a ${rail.name} account email',
                      style: text.bodySmall?.copyWith(color: scheme.onSurfaceVariant),
                    ),
                  ],
                ),
              ),
              Icon(
                selected ? Icons.radio_button_checked_rounded : Icons.radio_button_off_rounded,
                color: selected ? scheme.primary : scheme.outline,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ResultView extends StatelessWidget {
  const _ResultView({required this.w, required this.onCheck, required this.onDone});

  final Withdrawal w;
  final VoidCallback onCheck;
  final VoidCallback onDone;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final text = Theme.of(context).textTheme;
    final money = '${w.currency} ${formatAmount(w.amount, w.currency)}';
    final unclaimed = w.providerStatus == 'UNCLAIMED';
    final (title, line, note) = switch (w.status) {
      TopUpStatus.completed => (
        'Sent',
        '$money to ${w.destination}',
        w.simulated ? 'Simulated: no real money was sent.' : '${w.railName} has paid it.',
      ),
      TopUpStatus.created => (
        unclaimed ? 'Waiting to be accepted' : 'On its way',
        '$money to ${w.destination}',
        unclaimed
            ? "That email has no ${w.railName} account yet. If it isn't claimed in 30 days, the money comes back to you."
            : 'The money is held while ${w.railName} sends it.',
      ),
      _ => ('Returned', '$money is back in your account', w.failureReason ?? 'It could not be sent.'),
    };

    return Padding(
      padding: const EdgeInsets.fromLTRB(24, 0, 24, 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Spacer(),
          Center(
            child: switch (w.status) {
              TopUpStatus.completed => const SuccessMark(),
              TopUpStatus.created => SizedBox(
                width: 88,
                height: 88,
                child: Stack(
                  alignment: Alignment.center,
                  children: [
                    const SizedBox.square(dimension: 88, child: CircularProgressIndicator(strokeWidth: 3)),
                    Icon(Icons.outbound_outlined, size: 36, color: scheme.primary),
                  ],
                ),
              ),
              _ => CircleAvatar(
                radius: 44,
                backgroundColor: scheme.errorContainer,
                child: Icon(Icons.undo_rounded, size: 40, color: scheme.onErrorContainer),
              ),
            },
          ),
          const SizedBox(height: 24),
          Text(
            title,
            textAlign: TextAlign.center,
            style: text.headlineMedium?.copyWith(fontWeight: FontWeight.w800),
          ),
          const SizedBox(height: 6),
          Text(
            line,
            textAlign: TextAlign.center,
            style: text.titleMedium?.copyWith(color: scheme.onSurfaceVariant),
          ),
          const SizedBox(height: 10),
          Text(
            note,
            textAlign: TextAlign.center,
            style: text.bodySmall?.copyWith(color: scheme.onSurfaceVariant),
          ),
          if (w.reference != null) ...[
            const SizedBox(height: 10),
            Text(
              'Reference ${w.reference}',
              textAlign: TextAlign.center,
              style: text.bodySmall?.copyWith(color: scheme.onSurfaceVariant),
            ),
          ],
          const Spacer(),
          FilledButton(onPressed: onDone, child: const Text('Done')),
          if (w.status == TopUpStatus.created) ...[
            const SizedBox(height: 8),
            OutlinedButton(onPressed: onCheck, child: const Text('Check again')),
          ],
        ],
      ),
    );
  }
}
