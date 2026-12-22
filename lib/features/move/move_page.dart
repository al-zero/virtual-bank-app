import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:virtual_bank_app/core/api/api_exception.dart';
import 'package:virtual_bank_app/features/auth/bloc/auth_bloc.dart';
import 'package:virtual_bank_app/features/banking/data/bank_errors.dart';
import 'package:virtual_bank_app/features/banking/data/bank_models.dart';
import 'package:virtual_bank_app/features/banking/data/bank_repository.dart';
import 'package:virtual_bank_app/features/payments/pin_sheet.dart';
import 'package:virtual_bank_app/shared/format.dart';
import 'package:virtual_bank_app/shared/widgets/num_keypad.dart';
import 'package:virtual_bank_app/shared/widgets/rail_badge.dart';
import 'package:virtual_bank_app/shared/widgets/success_mark.dart';

Future<bool> _openExternally(Uri url) =>
    launchUrl(url, mode: LaunchMode.externalApplication);

enum _Step { route, amount, review, result }

/// Move money from one payment service to another in one go, e.g. PayPal to EcoCash. It passes through the
/// customer's account: the API takes it in from the source first and only then sends it on, so nothing leaves
/// before it has arrived. If it cannot be sent on, it stays in the account. Pops with `true` when money moved.
class MovePage extends StatefulWidget {
  const MovePage({
    super.key,
    this.resumeMoveId,
    this.openUrl = _openExternally,
    this.pollEvery = const Duration(seconds: 4),
  });

  /// Back from the provider's page (vbank://app/move/ID): show how that move is going.
  final String? resumeMoveId;
  final Future<bool> Function(Uri url) openUrl;
  final Duration pollEvery;

  @override
  State<MovePage> createState() => _MovePageState();
}

class _MovePageState extends State<MovePage> with WidgetsBindingObserver {
  static final _email = RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$');

  _Step _step = _Step.route;
  List<Account>? _accounts;
  List<PaymentRail> _rails = const [];
  String? _loadError;
  Account? _account;
  TransferLimits? _limits;
  String? _fromCode;
  String? _toCode;
  final _payer = TextEditingController();
  final _destination = TextEditingController();
  String _raw = '';
  Move? _move;
  Timer? _poll;
  int _polls = 0;
  bool _checking = false;

  /// One key per reviewed move, reused on retries (wrong PIN, lost connection) so it never starts twice.
  String? _idempotencyKey;

  BankRepository get _bank => context.read<BankRepository>();

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    try {
      _payer.text = context.read<AuthBloc>().state.user?.mobile ?? '';
    } on ProviderNotFoundException {
      // Opened without the signed-in shell (tests).
    }
    final resume = widget.resumeMoveId;
    if (resume != null) {
      _step = _Step.result;
      _accounts = const [];
      _resume(resume);
    } else {
      _load();
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _poll?.cancel();
    _payer.dispose();
    _destination.dispose();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // Back from the provider's page: see whether it went through.
    if (state == AppLifecycleState.resumed &&
        _move != null &&
        !_move!.status.isFinal) {
      _check();
    }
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
      _selectAccount(
        active.where((a) => a.currency == 'USD').firstOrNull ??
            active.firstOrNull,
      );
    } catch (e) {
      final cause = e is ParallelWaitError
          ? (e.errors as (AsyncError?, AsyncError?)).$1?.error ?? e
          : e;
      if (mounted) setState(() => _loadError = bankErrorText(cause));
    }
  }

  Future<void> _resume(String id) async {
    try {
      final m = await _bank.refreshMove(id);
      if (!mounted) return;
      setState(() => _move = m);
      if (!m.status.isFinal) _startPolling();
    } catch (e) {
      if (mounted) setState(() => _loadError = bankErrorText(e));
    }
  }

  void _selectAccount(Account? a) {
    if (a == null) return;
    setState(() {
      _account = a;
      _limits = null;
      if (!_sources.any((r) => r.code == _fromCode)) {
        _fromCode = _sources.firstOrNull?.code;
      }
      if (!_targets.any((r) => r.code == _toCode)) {
        _toCode = _targets.firstOrNull?.code;
      }
    });
    _bank
        .account(a.accountNumber)
        .then((d) {
          if (mounted && _account?.accountNumber == a.accountNumber) {
            setState(() => _limits = d.limits);
          }
        })
        .catchError((Object _) {});
  }

  String get _currency => _account?.currency ?? '';

  /// Real services first; a move needs real money coming in, so simulated sources are left out.
  List<PaymentRail> get _sources => [
    for (final r in _rails)
      if (r.canTopUp(_currency) && !r.simulated) r,
  ];

  List<PaymentRail> get _targets {
    final list = [
      for (final r in _rails)
        if (r.canWithdraw(_currency) && r.code != _fromCode) r,
    ];
    list.sort((a, b) => (a.simulated ? 1 : 0) - (b.simulated ? 1 : 0));
    return list;
  }

  PaymentRail? get _from =>
      _sources.where((r) => r.code == _fromCode).firstOrNull;
  PaymentRail? get _to => _targets.where((r) => r.code == _toCode).firstOrNull;
  String get _dest => _destination.text.trim();
  double get _amount => double.tryParse(_raw) ?? 0;

  void _pickFrom(String code) {
    setState(() {
      _fromCode = code;
      if (!_targets.any((r) => r.code == _toCode)) {
        _toCode = _targets.firstOrNull?.code;
      }
    });
  }

  String? get _payerProblem {
    if (_from?.approvesOnPhone != true || _payer.text.trim().isEmpty) {
      return null;
    }
    return normalizeMsisdn(_payer.text) == null
        ? 'Enter a Zimbabwe mobile number'
        : null;
  }

  String? get _destinationProblem {
    final to = _to;
    if (to == null || _dest.isEmpty) return null;
    if (to.payoutDestination == 'EMAIL' && !_email.hasMatch(_dest)) {
      return 'Enter a valid email address';
    }
    if (to.payoutDestination == 'PHONE' && normalizeMsisdn(_dest) == null) {
      return 'Enter a Zimbabwe mobile number';
    }
    return null;
  }

  String? get _amountProblem {
    if (_amount <= 0) return null;
    if (_amount < 1) return 'At least ${formatAmount(1, _currency)}';
    final decimals = decimalsProblem(_amount, _currency);
    if (decimals != null) return decimals;
    final l = _limits;
    if (l != null && _amount > l.perTransferMax) {
      return 'Max ${formatAmount(l.perTransferMax, _currency)} at once';
    }
    if (l != null && _amount > l.remainingToday) {
      return '${formatAmount(l.remainingToday, _currency)} left today';
    }
    return null;
  }

  bool get _routeReady {
    final from = _from;
    if (from == null ||
        _to == null ||
        _dest.isEmpty ||
        _destinationProblem != null) {
      return false;
    }
    if (from.approvesOnPhone &&
        (_payer.text.trim().isEmpty || _payerProblem != null)) {
      return false;
    }
    return true;
  }

  void _go(_Step s) => setState(() => _step = s);

  void _back() {
    switch (_step) {
      case _Step.amount:
        _go(_Step.route);
      case _Step.review:
        _go(_Step.amount);
      case _Step.route:
      case _Step.result:
        final m = _move;
        Navigator.of(context).pop(m != null && m.status != MoveStatus.failed);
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
      final m = await _bank.startMove(
        accountNumber: _account!.accountNumber,
        amount: _raw,
        fromRail: _from!.code,
        payer: _from!.approvesOnPhone ? _payer.text.trim() : null,
        toRail: _to!.code,
        destination: _dest,
        pin: pin,
        idempotencyKey: _idempotencyKey!,
      );
      if (!mounted) return null;
      HapticFeedback.mediumImpact();
      setState(() => _move = m);
      _go(_Step.result);
      final url = m.approvalUrl;
      if (m.status == MoveStatus.payingIn && url != null) {
        await widget.openUrl(Uri.parse(url));
      }
      if (!m.status.isFinal) _startPolling();
      return null;
    } on ApiException catch (e) {
      HapticFeedback.heavyImpact();
      return e;
    }
  }

  Future<void> _confirm() async {
    final outcome = await showPinSheet(
      context,
      summary:
          '$_currency ${formatAmount(_amount, _currency)} from ${_from!.name} to ${_to!.name}',
      onSubmit: _send,
    );
    if (mounted && outcome == PinSheetOutcome.goToSettings) {
      context.go('/settings');
    }
  }

  void _startPolling() {
    _poll?.cancel();
    _polls = 0;
    _poll = Timer.periodic(widget.pollEvery, (_) {
      // A web approval is checked when the user comes back; a phone approval or an onward payout is polled.
      final m = _move;
      if (m == null) return;
      if (m.status == MoveStatus.payingIn && m.approvalUrl != null) return;
      _check();
    });
  }

  Future<void> _check() async {
    final m = _move;
    if (m == null || _checking) return;
    if (++_polls > 30) _poll?.cancel();
    _checking = true;
    try {
      final r = await _bank.refreshMove(m.id);
      if (!mounted) return;
      if (r.status.isFinal && r.status != m.status) {
        HapticFeedback.heavyImpact();
      }
      setState(() => _move = r);
      if (r.status.isFinal) _poll?.cancel();
    } catch (_) {
      // Keep the last known state; the next tick or a manual check tries again.
    } finally {
      _checking = false;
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
            FilledButton(
              onPressed: widget.resumeMoveId != null
                  ? () => _resume(widget.resumeMoveId!)
                  : _load,
              child: const Text('Try again'),
            ),
          ],
        ),
      );
    } else if (_accounts == null || (_step == _Step.result && _move == null)) {
      body = const Center(child: CircularProgressIndicator());
    } else {
      body = switch (_step) {
        _Step.route => _routeStep(context),
        _Step.amount => _amountStep(context),
        _Step.review => _reviewStep(context),
        _Step.result => _MoveResult(
          m: _move!,
          onCheck: _check,
          onOpen: _move!.approvalUrl == null
              ? null
              : () => widget.openUrl(Uri.parse(_move!.approvalUrl!)),
          onDone: () =>
              Navigator.of(context).pop(_move!.status != MoveStatus.failed),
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
            _Step.route => 'Move money',
            _Step.amount => 'Amount',
            _Step.review => 'Review',
            _Step.result => '',
          }),
          leading: _step == _Step.result
              ? const SizedBox.shrink()
              : IconButton(
                  tooltip: 'Back',
                  icon: Icon(
                    _step == _Step.route
                        ? Icons.close_rounded
                        : Icons.arrow_back_rounded,
                  ),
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

  Widget _routeStep(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final text = Theme.of(context).textTheme;
    final accounts = _accounts!;
    final from = _from;
    final to = _to;
    final wantsEmail = to?.payoutDestination == 'EMAIL';
    final wantsPhone = to?.payoutDestination == 'PHONE';

    return Column(
      children: [
        Expanded(
          child: ListView(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
            children: [
              if (accounts.length > 1) ...[
                Wrap(
                  spacing: 8,
                  children: [
                    for (final a in accounts)
                      ChoiceChip(
                        label: Text(a.currency),
                        selected: a.accountNumber == _account?.accountNumber,
                        onSelected: (_) => _selectAccount(a),
                      ),
                  ],
                ),
                const SizedBox(height: 16),
              ],
              Text('From', style: text.titleSmall),
              const SizedBox(height: 8),
              if (_sources.isEmpty)
                Text(
                  "Nothing can send $_currency yet.",
                  style: TextStyle(color: scheme.onSurfaceVariant),
                )
              else
                for (final r in _sources)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: _ServiceTile(
                      rail: r,
                      subtitle: r.approvesOnPhone
                          ? 'Approve with your PIN on your phone'
                          : 'Approve on ${r.name}',
                      selected: r.code == _fromCode,
                      onTap: () => _pickFrom(r.code),
                    ),
                  ),
              if (from?.approvesOnPhone == true)
                TextField(
                  controller: _payer,
                  keyboardType: TextInputType.phone,
                  onChanged: (_) => setState(() {}),
                  decoration: InputDecoration(
                    labelText: '${from!.name} number to pay from',
                    hintText: '077 123 4567',
                    prefixIcon: const Icon(Icons.phone_android_rounded),
                    errorText: _payerProblem,
                  ),
                ),
              const SizedBox(height: 12),
              Center(
                child: Icon(
                  Icons.arrow_downward_rounded,
                  color: scheme.outline,
                ),
              ),
              const SizedBox(height: 4),
              Text('To', style: text.titleSmall),
              const SizedBox(height: 8),
              if (_targets.isEmpty)
                Text(
                  "Nothing can receive $_currency yet.",
                  style: TextStyle(color: scheme.onSurfaceVariant),
                )
              else
                for (final r in _targets)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: _ServiceTile(
                      rail: r,
                      subtitle: r.simulated
                          ? 'No real money is sent'
                          : r.payoutDestination == 'PHONE'
                          ? 'To a ${r.name} number'
                          : 'To a ${r.name} account email',
                      selected: r.code == _toCode,
                      onTap: () => setState(() => _toCode = r.code),
                    ),
                  ),
              if (to != null)
                TextField(
                  controller: _destination,
                  keyboardType: wantsEmail
                      ? TextInputType.emailAddress
                      : wantsPhone
                      ? TextInputType.phone
                      : TextInputType.text,
                  autocorrect: false,
                  onChanged: (_) => setState(() {}),
                  decoration: InputDecoration(
                    labelText: wantsEmail
                        ? '${to.name} email'
                        : wantsPhone
                        ? '${to.name} number'
                        : 'Where to',
                    hintText: wantsEmail
                        ? 'name@example.com'
                        : wantsPhone
                        ? '077 123 4567'
                        : 'A note for the simulated payout',
                    prefixIcon: Icon(
                      wantsEmail
                          ? Icons.alternate_email_rounded
                          : wantsPhone
                          ? Icons.phone_android_rounded
                          : Icons.place_outlined,
                    ),
                    errorText: _destinationProblem,
                  ),
                ),
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
          child: SizedBox(
            width: double.infinity,
            child: FilledButton(
              onPressed: _routeReady ? () => _go(_Step.amount) : null,
              child: const Text('Continue'),
            ),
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
          Text('${_from!.name} → ${_to!.name}', style: text.labelLarge),
          const Spacer(),
          FittedBox(
            fit: BoxFit.scaleDown,
            child: Text.rich(
              TextSpan(
                children: [
                  TextSpan(
                    text: '$_currency ',
                    style: text.titleLarge?.copyWith(
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
                  TextSpan(text: _raw.isEmpty ? '0' : _raw),
                ],
              ),
              style: text.displayMedium?.copyWith(
                fontWeight: FontWeight.w800,
                letterSpacing: -1.5,
                color: problem != null
                    ? scheme.error
                    : (_raw.isEmpty ? scheme.outline : scheme.onSurface),
              ),
            ),
          ),
          const SizedBox(height: 4),
          Text(
            problem ?? 'To $_dest',
            style: text.bodyMedium?.copyWith(
              color: problem != null ? scheme.error : scheme.onSurfaceVariant,
              fontWeight: problem != null ? FontWeight.w600 : null,
            ),
            overflow: TextOverflow.ellipsis,
          ),
          Expanded(
            flex: 3,
            child: Align(
              alignment: Alignment.bottomCenter,
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxHeight: 260),
                child: NumKeypad(
                  decimal: currencyDecimals(_currency) > 0,
                  onKey: _press,
                  onClear: () => setState(() => _raw = ''),
                ),
              ),
            ),
          ),
          const SizedBox(height: 8),
          SizedBox(
            width: double.infinity,
            child: FilledButton(
              onPressed: canReview ? _review : null,
              child: const Text('Review'),
            ),
          ),
        ],
      ),
    );
  }

  Widget _reviewStep(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final text = Theme.of(context).textTheme;
    final from = _from!;
    final to = _to!;
    final money = '$_currency ${formatAmount(_amount, _currency)}';
    Widget row(String label, String value) => Padding(
      padding: const EdgeInsets.symmetric(vertical: 9),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            style: text.bodyMedium?.copyWith(color: scheme.onSurfaceVariant),
          ),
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
                  child: Text(
                    money,
                    style: text.displaySmall?.copyWith(
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 12),
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  RailBadge(code: from.code),
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 12),
                    child: Icon(
                      Icons.arrow_forward_rounded,
                      color: scheme.outline,
                    ),
                  ),
                  RailBadge(code: to.code),
                ],
              ),
              const SizedBox(height: 20),
              Card(
                margin: EdgeInsets.zero,
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 6,
                  ),
                  child: Column(
                    children: [
                      row(
                        'From',
                        from.approvesOnPhone
                            ? '${from.name} · ${formatMsisdn(_payer.text)}'
                            : from.name,
                      ),
                      row(
                        'To',
                        '${to.name} · ${to.payoutDestination == 'PHONE' ? formatMsisdn(_dest) : _dest}',
                      ),
                      row(
                        'Through',
                        '$_currency · ${formatAccountNumber(_account!.accountNumber)}',
                      ),
                      row('Fee', 'Free'),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 12),
              Text(
                'It comes into your account from ${from.name} first, then goes straight on to ${to.name}. '
                "If it can't be sent on, it stays in your account.",
                style: text.bodySmall?.copyWith(color: scheme.onSurfaceVariant),
              ),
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
              label: Text('Move $money'),
            ),
          ),
        ),
      ],
    );
  }
}

class _ServiceTile extends StatelessWidget {
  const _ServiceTile({
    required this.rail,
    required this.subtitle,
    required this.selected,
    required this.onTap,
  });

  final PaymentRail rail;
  final String subtitle;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final text = Theme.of(context).textTheme;
    return Material(
      color: selected
          ? scheme.primaryContainer.withValues(alpha: 0.45)
          : Theme.of(context).cardTheme.color,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: BorderSide(
          color: selected ? scheme.primary : scheme.outlineVariant,
          width: selected ? 1.6 : 1,
        ),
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
                      subtitle,
                      style: text.bodySmall?.copyWith(
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
              Icon(
                selected
                    ? Icons.radio_button_checked_rounded
                    : Icons.radio_button_off_rounded,
                color: selected ? scheme.primary : scheme.outline,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _MoveResult extends StatelessWidget {
  const _MoveResult({
    required this.m,
    required this.onCheck,
    required this.onDone,
    this.onOpen,
  });

  final Move m;
  final VoidCallback onCheck;
  final VoidCallback onDone;

  /// Reopens the provider's page while the source payment is not approved yet.
  final VoidCallback? onOpen;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final text = Theme.of(context).textTheme;
    final money = '${m.currency} ${formatAmount(m.amount, m.currency)}';
    final to = m.toRail == 'ECOCASH'
        ? formatMsisdn(m.destination)
        : m.destination;
    final onPhone = m.approvalUrl == null;
    final (title, line, note) = switch (m.status) {
      MoveStatus.payingIn => (
        onPhone ? 'Approve on your phone' : 'Approve on ${m.fromName}',
        '$money from ${m.fromName}',
        onPhone
            ? 'Enter your ${m.fromName} PIN on ${formatMsisdn(m.payer ?? '')} when asked.'
            : 'Finish on the ${m.fromName} page, then come back here.',
      ),
      MoveStatus.sending => (
        'On its way',
        '$money to $to',
        'It arrived from ${m.fromName}; ${m.toName} is sending it.',
      ),
      MoveStatus.completed => (
        'Moved',
        '$money to $to',
        '${m.fromName} → ${m.toName}',
      ),
      MoveStatus.kept => (
        'Kept in your account',
        "$money arrived but wasn't sent on",
        m.note ?? "${m.toName} couldn't take it. You can withdraw it later.",
      ),
      MoveStatus.failed => (
        "Didn't go through",
        'Nothing was taken',
        m.note ?? '${m.fromName} did not confirm the payment.',
      ),
    };

    return Padding(
      padding: const EdgeInsets.fromLTRB(24, 0, 24, 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Spacer(),
          Center(
            child: switch (m.status) {
              MoveStatus.completed => const SuccessMark(),
              MoveStatus.payingIn || MoveStatus.sending => SizedBox(
                width: 88,
                height: 88,
                child: Stack(
                  alignment: Alignment.center,
                  children: [
                    const SizedBox.square(
                      dimension: 88,
                      child: CircularProgressIndicator(strokeWidth: 3),
                    ),
                    Icon(
                      m.status == MoveStatus.payingIn && onPhone
                          ? Icons.phone_android_rounded
                          : Icons.swap_horiz_rounded,
                      size: 36,
                      color: scheme.primary,
                    ),
                  ],
                ),
              ),
              MoveStatus.kept => CircleAvatar(
                radius: 44,
                backgroundColor: scheme.secondaryContainer,
                child: Icon(
                  Icons.account_balance_wallet_outlined,
                  size: 40,
                  color: scheme.onSecondaryContainer,
                ),
              ),
              MoveStatus.failed => CircleAvatar(
                radius: 44,
                backgroundColor: scheme.errorContainer,
                child: Icon(
                  Icons.close_rounded,
                  size: 40,
                  color: scheme.onErrorContainer,
                ),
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
          const Spacer(),
          if (m.status == MoveStatus.payingIn && onOpen != null) ...[
            FilledButton(onPressed: onOpen, child: Text('Open ${m.fromName}')),
            const SizedBox(height: 8),
            OutlinedButton(
              onPressed: onCheck,
              child: const Text("I've approved"),
            ),
          ] else ...[
            FilledButton(onPressed: onDone, child: const Text('Done')),
            if (!m.status.isFinal) ...[
              const SizedBox(height: 8),
              OutlinedButton(
                onPressed: onCheck,
                child: const Text('Check again'),
              ),
            ],
          ],
        ],
      ),
    );
  }
}
