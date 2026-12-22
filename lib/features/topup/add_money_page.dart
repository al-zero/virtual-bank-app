import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:virtual_bank_app/features/auth/bloc/auth_bloc.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:virtual_bank_app/core/theme/app_colors.dart';
import 'package:virtual_bank_app/features/banking/data/bank_errors.dart';
import 'package:virtual_bank_app/features/banking/data/bank_models.dart';
import 'package:virtual_bank_app/features/banking/data/bank_repository.dart';
import 'package:virtual_bank_app/shared/format.dart';
import 'package:virtual_bank_app/shared/widgets/motion.dart';
import 'package:virtual_bank_app/shared/widgets/num_keypad.dart';
import 'package:virtual_bank_app/shared/widgets/rail_badge.dart';
import 'package:virtual_bank_app/shared/widgets/success_mark.dart';

/// Opens a provider page outside the app. Injectable for tests.
typedef UrlOpener = Future<bool> Function(Uri url);

Future<bool> _openExternally(Uri url) => launchUrl(url, mode: LaunchMode.externalApplication);

enum _Step { form, waiting, done }

/// Add money from a payment rail (PayPal first). The provider page opens in the browser; when the user comes back
/// to the app it asks the API to finish the top-up. The API credits the account only once the provider has
/// actually taken the money. Pops with `true` when money was added.
class AddMoneyPage extends StatefulWidget {
  const AddMoneyPage({super.key, this.accountNumber, this.resumeTopUpId, this.openUrl = _openExternally});

  /// Preselected account to top up.
  final String? accountNumber;

  /// Back from the provider through the app link: show (and finish) this top-up instead of the form.
  final String? resumeTopUpId;
  final UrlOpener openUrl;

  @override
  State<AddMoneyPage> createState() => _AddMoneyPageState();
}

class _AddMoneyPageState extends State<AddMoneyPage> with WidgetsBindingObserver {
  _Step _step = _Step.form;

  List<Account>? _accounts;
  List<PaymentRail>? _rails;
  String? _loadError;
  Account? _account;
  String? _railCode;
  String _raw = '';

  bool _busy = false;
  String? _error;
  TopUp? _topUp;

  /// The number to charge on phone rails (EcoCash), prefilled with the profile's mobile.
  final _payer = TextEditingController();

  /// Same key while the details are unchanged, so a double tap or retry cannot open two top-ups.
  String? _idempotencyKey;
  String _keyFor = '';

  BankRepository get _bank => context.read<BankRepository>();

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    try {
      _payer.text = context.read<AuthBloc>().state.user?.mobile ?? '';
    } on ProviderNotFoundException {
      // Opened without the signed-in shell (tests): the user types the number.
    }
    _load();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _payer.dispose();
    super.dispose();
  }

  /// Back from the browser: check whether the payment went through.
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && _step == _Step.waiting && !_busy) _check(quiet: true);
  }

  Future<void> _load() async {
    setState(() => _loadError = null);
    try {
      final (accounts, rails) = await (_bank.accounts(), _bank.rails()).wait;
      if (!mounted) return;
      final active = accounts.where((a) => a.isActive).toList();
      final wanted = active.where((a) => a.accountNumber == widget.accountNumber).firstOrNull;
      final usd = active.where((a) => a.currency == 'USD').firstOrNull;
      setState(() {
        _accounts = active;
        _rails = rails;
        _account = wanted ?? usd ?? active.firstOrNull;
        _railCode = _methods.firstOrNull?.code;
      });
      final resume = widget.resumeTopUpId;
      if (resume != null && _topUp == null) {
        final t = await _bank.topUp(resume);
        if (!mounted) return;
        setState(() => _topUp = t);
        if (t.status.isFinal) {
          _finish(t);
        } else {
          _go(_Step.waiting);
          await _check(quiet: true);
        }
      }
    } catch (e) {
      final cause = e is ParallelWaitError ? (e.errors as (AsyncError?, AsyncError?)).$1?.error ?? e : e;
      if (mounted) setState(() => _loadError = bankErrorText(cause));
    }
  }

  /// Rails that can take money into the chosen account's currency; real ones first.
  List<PaymentRail> get _methods {
    final ccy = _account?.currency;
    final list = [
      for (final r in _rails ?? const <PaymentRail>[])
        if (ccy != null && r.canTopUp(ccy)) r,
    ];
    list.sort((a, b) => (a.simulated ? 1 : 0) - (b.simulated ? 1 : 0));
    return list;
  }

  PaymentRail? get _rail => _methods.where((r) => r.code == _railCode).firstOrNull;

  double get _amount => double.tryParse(_raw) ?? 0;

  bool get _onPhone => _rail?.approvesOnPhone ?? false;
  String? get _payerNumber => normalizeMsisdn(_payer.text);

  bool get _canStart =>
      _account != null && _rail != null && _amount >= 1 && !_busy && (!_onPhone || _payerNumber != null);

  void _selectAccount(Account a) {
    setState(() {
      _account = a;
      if (!_methods.any((r) => r.code == _railCode)) _railCode = _methods.firstOrNull?.code;
      _error = null;
    });
  }

  void _press(String key) {
    var raw = _raw;
    if (key == NumKeypad.delete) {
      if (raw.isEmpty) return;
      raw = raw.substring(0, raw.length - 1);
    } else if (key == '.') {
      if (raw.contains('.') || currencyDecimals(_account?.currency) == 0) return;
      raw = raw.isEmpty ? '0.' : '$raw.';
    } else {
      final parts = raw.split('.');
      if (parts.length == 2 && parts[1].length >= 2) return;
      if (parts.length == 1 && parts[0].length >= 6) return;
      raw = raw == '0' ? key : raw + key;
    }
    HapticFeedback.selectionClick();
    setState(() {
      _raw = raw;
      _error = null;
    });
  }

  Future<void> _start() async {
    final rail = _rail;
    final account = _account;
    if (!_canStart || rail == null || account == null) return;
    final payer = _onPhone ? _payerNumber : null;
    final fingerprint = '${account.accountNumber}|${rail.code}|$_raw|$payer';
    if (fingerprint != _keyFor || _idempotencyKey == null) {
      _idempotencyKey = BankRepository.newIdempotencyKey();
      _keyFor = fingerprint;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final t = await _bank.startTopUp(
        accountNumber: account.accountNumber,
        amount: _raw,
        rail: rail.code,
        idempotencyKey: _idempotencyKey!,
        payer: payer,
      );
      if (!mounted) return;
      setState(() {
        _busy = false;
        _topUp = t;
      });
      if (t.status.isFinal) return _finish(t);
      // The simulated rail needs no approval: finish straight away.
      if (rail.simulated) return _check();
      _go(_Step.waiting);
      // Phone rails: the customer approves with their PIN on the phone, there is no page to open.
      if (t.approvalUrl != null) await _openProvider();
    } catch (e) {
      if (mounted) {
        setState(() {
          _busy = false;
          _error = bankErrorText(e);
        });
      }
    }
  }

  Future<void> _openProvider() async {
    final url = _topUp?.approvalUrl;
    if (url == null) return;
    final opened = await widget.openUrl(Uri.parse(url));
    if (!opened && mounted) setState(() => _error = "Couldn't open ${_topUp!.railName}. Try again.");
  }

  /// Asks the API to finish the top-up (it captures if the user approved). [quiet] skips the "not yet" message.
  Future<void> _check({bool quiet = false}) async {
    final t = _topUp;
    if (t == null) return;
    setState(() {
      _busy = true;
      if (!quiet) _error = null;
    });
    try {
      final r = await _bank.captureTopUp(t.id);
      if (!mounted) return;
      setState(() {
        _busy = false;
        _topUp = r;
        if (!r.status.isFinal && !quiet) _error = "${r.railName} hasn't confirmed yet.";
      });
      if (r.status.isFinal) _finish(r);
    } catch (e) {
      if (mounted) {
        setState(() {
          _busy = false;
          _error = bankErrorText(e);
        });
      }
    }
  }

  void _finish(TopUp t) {
    HapticFeedback.heavyImpact();
    _idempotencyKey = null;
    _keyFor = '';
    setState(() => _topUp = t);
    _go(_Step.done);
  }

  /// Opened from the app link the page is alone on the stack, so "close" means going home.
  void _close(bool added) {
    if (Navigator.of(context).canPop()) {
      Navigator.of(context).pop(added);
    } else {
      GoRouter.of(context).go('/home');
    }
  }

  void _go(_Step s) => setState(() {
    _step = s;
    _error = null;
  });

  void _again() {
    setState(() {
      _topUp = null;
      _raw = '';
    });
    _go(_Step.form);
  }

  @override
  Widget build(BuildContext context) {
    final added = _topUp?.status == TopUpStatus.completed;
    final Widget body;
    if (_loadError != null) {
      body = _LoadError(message: _loadError!, onRetry: _load);
    } else if (_accounts == null) {
      body = const Center(child: CircularProgressIndicator());
    } else {
      body = switch (_step) {
        _Step.form => _form(context),
        _Step.waiting => _Waiting(
          payer: _onPhone ? _payerNumber : null,
          topUp: _topUp!,
          busy: _busy,
          error: _error,
          onOpen: _openProvider,
          onCheck: _check,
          onCancel: _again,
        ),
        _Step.done => _Done(topUp: _topUp!, onDone: () => _close(added), onAgain: _again),
      };
    }

    return PopScope(
      canPop: _step != _Step.done,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _close(added);
      },
      child: Scaffold(
        appBar: AppBar(
          title: Text(_step == _Step.done ? '' : 'Add money'),
          leading: _step == _Step.done
              ? const SizedBox.shrink()
              : IconButton(tooltip: 'Close', icon: const Icon(Icons.close_rounded), onPressed: () => _close(false)),
        ),
        body: SafeArea(
          child: AnimatedSwitcher(
            duration: const Duration(milliseconds: 280),
            child: KeyedSubtree(key: ValueKey(_step), child: body),
          ),
        ),
      ),
    );
  }

  Widget _form(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final text = Theme.of(context).textTheme;
    final accounts = _accounts!;
    final account = _account;
    final methods = _methods;
    final currency = account?.currency ?? '';

    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (accounts.length > 1) ...[
            Wrap(
              spacing: 8,
              children: [
                for (final a in accounts)
                  ChoiceChip(
                    label: Text('${a.currency} · ${formatAmount(a.balance, a.currency)}'),
                    selected: a.accountNumber == account?.accountNumber,
                    onSelected: (_) => _selectAccount(a),
                  ),
              ],
            ),
            const SizedBox(height: 12),
          ],
          if (methods.isEmpty)
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(color: scheme.surfaceContainerHighest, borderRadius: BorderRadius.circular(14)),
              child: Text('No way to add $currency right now. You can add another currency and convert it.', style: text.bodyMedium),
            )
          else
            for (final r in methods)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: _MethodTile(
                  rail: r,
                  selected: r.code == _railCode,
                  onTap: () => setState(() => _railCode = r.code),
                ),
              ),
          if (_onPhone)
            TextField(
              controller: _payer,
              keyboardType: TextInputType.phone,
              onChanged: (_) => setState(() => _error = null),
              decoration: InputDecoration(
                isDense: true,
                labelText: '${_rail!.name} number',
                hintText: '077 123 4567',
                prefixIcon: const Icon(Icons.phone_android_rounded),
                errorText: _payer.text.trim().isNotEmpty && _payerNumber == null
                    ? 'Enter a Zimbabwe mobile number'
                    : null,
              ),
            ),
          const Spacer(),
          Center(
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: Text.rich(
                TextSpan(
                  children: [
                    TextSpan(
                      text: '$currency ',
                      style: text.titleLarge?.copyWith(color: scheme.onSurfaceVariant),
                    ),
                    TextSpan(text: _raw.isEmpty ? '0' : _raw),
                  ],
                ),
                style: text.displayMedium?.copyWith(
                  fontWeight: FontWeight.w800,
                  letterSpacing: -1.5,
                  color: _raw.isEmpty ? scheme.outline : scheme.onSurface,
                ),
              ),
            ),
          ),
          const SizedBox(height: 4),
          Center(
            child: Text(
              _error ?? (account == null ? ' ' : 'Balance ${formatAmount(account.balance, account.currency)}'),
              textAlign: TextAlign.center,
              style: text.bodyMedium?.copyWith(
                color: _error != null ? scheme.error : scheme.onSurfaceVariant,
                fontWeight: _error != null ? FontWeight.w600 : null,
              ),
            ),
          ),
          const SizedBox(height: 10),
          Wrap(
            spacing: 8,
            alignment: WrapAlignment.center,
            children: [
              for (final v in quickAmounts(_account?.currency).map((v) => '$v'))
                ActionChip(
                  label: Text(v),
                  onPressed: () => setState(() {
                    _raw = v;
                    _error = null;
                  }),
                ),
            ],
          ),
          Expanded(
            flex: 3,
            child: Align(
              alignment: Alignment.bottomCenter,
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxHeight: 240),
                child: NumKeypad(decimal: currencyDecimals(_account?.currency) > 0, onKey: _press, onClear: () => setState(() => _raw = '')),
              ),
            ),
          ),
          const SizedBox(height: 8),
          FilledButton(
            onPressed: _canStart ? _start : null,
            child: _busy
                ? const SizedBox.square(dimension: 22, child: CircularProgressIndicator(strokeWidth: 2.5))
                : Text(
                    _rail == null || _rail!.simulated
                        ? 'Add money'
                        : _onPhone
                        ? 'Pay with ${_rail!.name}'
                        : 'Continue to ${_rail!.name}',
                  ),
          ),
        ],
      ),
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
                    Text(rail.code == 'STRIPE' ? 'Card (Stripe)' : rail.name, style: text.titleSmall),
                    Text(
                      rail.simulated
                          ? 'Test only · no real money'
                          : rail.approvesOnPhone
                          ? 'Approve with your PIN on your phone'
                          : 'Pay in your browser',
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

class _Waiting extends StatelessWidget {
  const _Waiting({
    this.payer,
    required this.topUp,
    required this.busy,
    required this.error,
    required this.onOpen,
    required this.onCheck,
    required this.onCancel,
  });

  final TopUp topUp;
  final bool busy;
  final String? error;
  final VoidCallback onOpen;

  /// Set for phone rails: the number that gets the PIN prompt.
  final String? payer;
  final VoidCallback onCheck;
  final VoidCallback onCancel;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final text = Theme.of(context).textTheme;
    return Padding(
      padding: const EdgeInsets.fromLTRB(24, 0, 24, 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Spacer(),
          Center(
            child: Container(
              width: 88,
              height: 88,
              decoration: BoxDecoration(shape: BoxShape.circle, color: scheme.primaryContainer),
              child: Icon(Icons.open_in_browser_rounded, size: 40, color: scheme.onPrimaryContainer),
            ),
          ),
          const SizedBox(height: 20),
          Text(
            payer != null ? 'Approve on your phone' : 'Finish in ${topUp.railName}',
            textAlign: TextAlign.center,
            style: text.headlineSmall?.copyWith(fontWeight: FontWeight.w800),
          ),
          const SizedBox(height: 6),
          Text(
            payer != null
                ? 'Enter your ${topUp.railName} PIN on ${formatMsisdn(payer!)} when it asks'
                : '${topUp.currency} ${formatAmount(topUp.amount, topUp.currency)} · you\'ll come back here after paying',
            textAlign: TextAlign.center,
            style: text.bodyMedium?.copyWith(color: scheme.onSurfaceVariant),
          ),
          if (error != null) ...[
            const SizedBox(height: 12),
            Text(
              error!,
              textAlign: TextAlign.center,
              style: text.bodyMedium?.copyWith(color: scheme.error, fontWeight: FontWeight.w600),
            ),
          ],
          const Spacer(),
          FilledButton(
            onPressed: busy ? null : onCheck,
            child: busy
                ? const SizedBox.square(dimension: 22, child: CircularProgressIndicator(strokeWidth: 2.5))
                : Text(payer != null ? "I've approved" : "I've paid"),
          ),
          const SizedBox(height: 8),
          if (payer == null) OutlinedButton(onPressed: onOpen, child: Text('Open ${topUp.railName} again')),
          TextButton(onPressed: onCancel, child: const Text('Cancel')),
        ],
      ),
    );
  }
}

class _Done extends StatelessWidget {
  const _Done({required this.topUp, required this.onDone, required this.onAgain});

  final TopUp topUp;
  final VoidCallback onDone;
  final VoidCallback onAgain;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final text = Theme.of(context).textTheme;
    final ok = topUp.status == TopUpStatus.completed;
    final money = '${topUp.currency} ${formatAmount(topUp.amount, topUp.currency)}';

    return Padding(
      padding: const EdgeInsets.fromLTRB(24, 0, 24, 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Spacer(),
          if (ok)
            const Center(child: SuccessMark())
          else
            Center(
              child: CircleAvatar(
                radius: 44,
                backgroundColor: scheme.errorContainer,
                child: Icon(Icons.close_rounded, size: 44, color: scheme.onErrorContainer),
              ),
            ),
          const SizedBox(height: 24),
          FadeSlideIn(
            index: 4,
            child: Text(
              ok ? 'Money added' : (topUp.status == TopUpStatus.cancelled ? 'Top-up cancelled' : 'Top-up failed'),
              textAlign: TextAlign.center,
              style: text.headlineMedium?.copyWith(fontWeight: FontWeight.w800),
            ),
          ),
          const SizedBox(height: 6),
          FadeSlideIn(
            index: 5,
            child: Text(
              ok ? '$money from ${topUp.railName}' : (topUp.failureReason ?? 'No money was taken.'),
              textAlign: TextAlign.center,
              style: text.titleMedium?.copyWith(color: scheme.onSurfaceVariant),
            ),
          ),
          if (ok && topUp.simulated) ...[
            const SizedBox(height: 6),
            Text(
              'Test money · simulated',
              textAlign: TextAlign.center,
              style: text.bodySmall?.copyWith(color: AppSemanticColors.of(context).warning),
            ),
          ],
          if (ok && topUp.reference != null) ...[
            const SizedBox(height: 16),
            Text(
              'Reference ${topUp.reference}',
              textAlign: TextAlign.center,
              style: text.bodySmall?.copyWith(color: scheme.onSurfaceVariant),
            ),
          ],
          const Spacer(),
          FilledButton(onPressed: onDone, child: const Text('Done')),
          const SizedBox(height: 8),
          OutlinedButton(onPressed: onAgain, child: Text(ok ? 'Add more' : 'Try again')),
        ],
      ),
    );
  }
}

class _LoadError extends StatelessWidget {
  const _LoadError({required this.message, required this.onRetry});

  final String message;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) => Center(
    child: Padding(
      padding: const EdgeInsets.all(24),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(message, textAlign: TextAlign.center),
          const SizedBox(height: 12),
          FilledButton(onPressed: onRetry, child: const Text('Try again')),
        ],
      ),
    ),
  );
}
