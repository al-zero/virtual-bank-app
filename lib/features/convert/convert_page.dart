import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:virtual_bank_app/core/api/api_exception.dart';
import 'package:virtual_bank_app/features/banking/data/bank_errors.dart';
import 'package:virtual_bank_app/features/banking/data/bank_models.dart';
import 'package:virtual_bank_app/features/banking/data/bank_repository.dart';
import 'package:virtual_bank_app/features/payments/pin_sheet.dart';
import 'package:virtual_bank_app/shared/format.dart';
import 'package:virtual_bank_app/shared/widgets/num_keypad.dart';
import 'package:virtual_bank_app/shared/widgets/success_mark.dart';

enum _Step { amount, review, result }

/// Converts money between two of the user's own accounts in different currencies (e.g. AED to USD) at the
/// international mid-market rate. The review step fixes the rate for a short time; the PIN then converts.
/// Pops with `true` once money was converted.
class ConvertPage extends StatefulWidget {
  const ConvertPage({super.key, this.fromAccountNumber});

  final String? fromAccountNumber;

  @override
  State<ConvertPage> createState() => _ConvertPageState();
}

class _ConvertPageState extends State<ConvertPage> {
  _Step _step = _Step.amount;
  List<Account>? _accounts;
  String? _loadError;
  Account? _from;
  Account? _to;
  FxRate? _rate;
  String? _rateError;
  String _raw = '';
  FxConversion? _quote;
  String? _quoteError;
  bool _quoting = false;
  FxConversion? _result;
  Timer? _tick;

  BankRepository get _bank => context.read<BankRepository>();

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _tick?.cancel();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() => _loadError = null);
    try {
      final accounts = (await _bank.accounts())
          .where((a) => a.isActive)
          .toList();
      if (!mounted) return;
      final from =
          accounts
              .where((a) => a.accountNumber == widget.fromAccountNumber)
              .firstOrNull ??
          accounts.where((a) => a.currency != 'USD').firstOrNull ??
          accounts.firstOrNull;
      setState(() => _accounts = accounts);
      _pick(from: from);
    } catch (e) {
      if (mounted) setState(() => _loadError = bankErrorText(e));
    }
  }

  /// Picks the accounts; "to" defaults to another currency, USD first.
  void _pick({Account? from, Account? to}) {
    final accounts = _accounts ?? const <Account>[];
    final f = from ?? _from;
    if (f == null) return;
    final others = accounts.where((a) => a.currency != f.currency).toList();
    var t = to ?? _to;
    if (t == null || t.currency == f.currency) {
      t =
          others.where((a) => a.currency == 'USD').firstOrNull ??
          others.firstOrNull;
    }
    setState(() {
      _from = f;
      _to = t;
      _rate = null;
      _rateError = null;
    });
    if (t != null) _loadRate(f.currency, t.currency);
  }

  Future<void> _loadRate(String from, String to) async {
    try {
      final r = await _bank.fxRate(from: from, to: to);
      if (mounted && _from?.currency == from && _to?.currency == to) {
        setState(() => _rate = r);
      }
    } catch (e) {
      if (mounted && _from?.currency == from && _to?.currency == to) {
        setState(() => _rateError = bankErrorText(e));
      }
    }
  }

  double get _amount => double.tryParse(_raw) ?? 0;

  String? get _amountProblem {
    final f = _from;
    if (f == null || _amount <= 0) return null;
    final decimals = decimalsProblem(_amount, f.currency);
    if (decimals != null) return decimals;
    if (_amount > f.balance) return 'Not enough money';
    return null;
  }

  double? get _estimate => _rate == null
      ? null
      : convertAmount(_amount, _rate!.rate, _rate!.to);

  void _press(String key) {
    var raw = _raw;
    if (key == NumKeypad.delete) {
      if (raw.isEmpty) return;
      raw = raw.substring(0, raw.length - 1);
    } else if (key == '.') {
      if (raw.contains('.') || currencyDecimals(_from?.currency) == 0) return;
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

  void _back() {
    switch (_step) {
      case _Step.review:
        _tick?.cancel();
        setState(() => _step = _Step.amount);
      case _Step.amount:
      case _Step.result:
        Navigator.of(context).pop(_result != null);
    }
  }

  /// Fixes the rate for this amount and shows the review.
  Future<void> _getQuote() async {
    setState(() {
      _step = _Step.review;
      _quoting = true;
      _quoteError = null;
      _quote = null;
    });
    try {
      final q = await _bank.fxQuote(
        fromAccountNumber: _from!.accountNumber,
        toAccountNumber: _to!.accountNumber,
        amount: _raw,
      );
      if (!mounted) return;
      setState(() {
        _quote = q;
        _quoting = false;
      });
      _tick?.cancel();
      _tick = Timer.periodic(const Duration(seconds: 1), (_) {
        if (mounted) setState(() {});
      });
    } catch (e) {
      if (mounted) {
        setState(() {
          _quoting = false;
          _quoteError = bankErrorText(e);
        });
      }
    }
  }

  int get _secondsLeft {
    final q = _quote;
    if (q == null) return 0;
    final left = q.expiresAt.difference(DateTime.now()).inSeconds;
    return left < 0 ? 0 : left;
  }

  Future<ApiException?> _convert(String pin) async {
    try {
      final c = await _bank.fxConvert(quoteId: _quote!.quoteId, pin: pin);
      if (!mounted) return null;
      HapticFeedback.heavyImpact();
      _tick?.cancel();
      setState(() {
        _result = c;
        _step = _Step.result;
      });
      return null;
    } on ApiException catch (e) {
      HapticFeedback.heavyImpact();
      return e;
    }
  }

  Future<void> _confirm() async {
    final q = _quote!;
    final outcome = await showPinSheet(
      context,
      summary:
          '${q.fromCurrency} ${formatAmount(q.sellAmount, q.fromCurrency)} to ${q.toCurrency} ${formatAmount(q.buyAmount, q.toCurrency)}',
      onSubmit: _convert,
    );
    if (mounted && outcome == PinSheetOutcome.goToSettings) {
      context.go('/settings');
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
    } else if (_accounts!.map((a) => a.currency).toSet().length < 2) {
      body = const _NeedsTwoCurrencies();
    } else {
      body = switch (_step) {
        _Step.amount => _amountStep(context),
        _Step.review => _reviewStep(context),
        _Step.result => _ResultView(
          c: _result!,
          onDone: () => Navigator.of(context).pop(true),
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
            _Step.amount => 'Convert',
            _Step.review => 'Review',
            _Step.result => '',
          }),
          leading: _step == _Step.result
              ? const SizedBox.shrink()
              : IconButton(
                  tooltip: 'Back',
                  icon: Icon(
                    _step == _Step.amount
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

  Widget _amountStep(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final text = Theme.of(context).textTheme;
    final accounts = _accounts!;
    final from = _from!;
    final to = _to;
    final problem = _amountProblem;
    final estimate = _estimate;
    final canReview =
        to != null && _rate != null && _amount > 0 && problem == null;

    Widget chips(
      List<Account> list,
      Account? selected,
      void Function(Account) onPick,
    ) => Wrap(
      spacing: 8,
      runSpacing: 4,
      children: [
        for (final a in list)
          ChoiceChip(
            label: Text('${a.currency} · ${formatAmount(a.balance, a.currency)}'),
            selected: a.accountNumber == selected?.accountNumber,
            onSelected: (_) => onPick(a),
          ),
      ],
    );

    final String line;
    if (_rateError != null) {
      line = _rateError!;
    } else if (problem != null) {
      line = problem;
    } else if (to == null || _rate == null) {
      line = 'Getting the rate…';
    } else if (_amount > 0 && estimate != null) {
      line =
          '≈ ${to.currency} ${formatAmount(estimate, to.currency)}  ·  1 ${from.currency} = ${formatRate(_rate!.rate)} ${to.currency}';
    } else {
      line = '1 ${from.currency} = ${formatRate(_rate!.rate)} ${to.currency}';
    }
    final bad = _rateError != null || problem != null;

    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('From', style: text.titleSmall),
          const SizedBox(height: 6),
          chips(accounts, from, (a) => _pick(from: a)),
          const SizedBox(height: 10),
          Text('To', style: text.titleSmall),
          const SizedBox(height: 6),
          chips(
            accounts.where((a) => a.currency != from.currency).toList(),
            to,
            (a) => _pick(to: a),
          ),
          const Spacer(),
          Center(
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: Text.rich(
                TextSpan(
                  children: [
                    TextSpan(
                      text: '${from.currency} ',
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
          ),
          const SizedBox(height: 4),
          Center(
            child: Text(
              line,
              textAlign: TextAlign.center,
              style: text.bodyMedium?.copyWith(
                color: bad ? scheme.error : scheme.onSurfaceVariant,
                fontWeight: bad ? FontWeight.w600 : null,
              ),
            ),
          ),
          Expanded(
            flex: 3,
            child: Align(
              alignment: Alignment.bottomCenter,
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxHeight: 240),
                child: NumKeypad(
                  decimal: currencyDecimals(_from?.currency) > 0,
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
              onPressed: canReview ? _getQuote : null,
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
    if (_quoting) return const Center(child: CircularProgressIndicator());
    final q = _quote;
    if (q == null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                _quoteError ?? 'Something went wrong',
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 12),
              FilledButton(
                onPressed: _getQuote,
                child: const Text('Try again'),
              ),
            ],
          ),
        ),
      );
    }
    final left = _secondsLeft;
    final expired = left == 0;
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
                    '${q.toCurrency} ${formatAmount(q.buyAmount, q.toCurrency)}',
                    style: text.displaySmall?.copyWith(
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 4),
              Center(
                child: Text(
                  'for ${q.fromCurrency} ${formatAmount(q.sellAmount, q.fromCurrency)}',
                  style: text.titleMedium?.copyWith(
                    color: scheme.onSurfaceVariant,
                  ),
                ),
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
                        '${q.fromCurrency} · ${formatAccountNumber(q.fromAccountNumber)}',
                      ),
                      row(
                        'To',
                        '${q.toCurrency} · ${formatAccountNumber(q.toAccountNumber)}',
                      ),
                      row(
                        'Rate',
                        '1 ${q.fromCurrency} = ${formatRate(q.rate)} ${q.toCurrency}',
                      ),
                      row('Fee', 'None, international rate'),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 12),
              Text(
                expired
                    ? 'This rate has expired. Get a new one to continue.'
                    : 'Rate held for $left s${q.rateSource == 'PEG' ? ' · official peg (live rates unavailable)' : ''}',
                textAlign: TextAlign.center,
                style: text.bodySmall?.copyWith(
                  color: expired ? scheme.error : scheme.onSurfaceVariant,
                ),
              ),
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
          child: SizedBox(
            width: double.infinity,
            child: expired
                ? FilledButton.icon(
                    onPressed: _getQuote,
                    icon: const Icon(Icons.refresh_rounded, size: 20),
                    label: const Text('Get a new rate'),
                  )
                : FilledButton.icon(
                    onPressed: _confirm,
                    icon: const Icon(Icons.lock_outline_rounded, size: 20),
                    label: Text(
                      'Convert ${q.fromCurrency} ${formatAmount(q.sellAmount, q.fromCurrency)}',
                    ),
                  ),
          ),
        ),
      ],
    );
  }
}

class _NeedsTwoCurrencies extends StatelessWidget {
  const _NeedsTwoCurrencies();

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              Icons.currency_exchange_rounded,
              size: 48,
              color: scheme.primary,
            ),
            const SizedBox(height: 12),
            const Text(
              'Open an account in another currency to convert between them.',
              textAlign: TextAlign.center,
            ),
          ],
        ),
      ),
    );
  }
}

class _ResultView extends StatelessWidget {
  const _ResultView({required this.c, required this.onDone});

  final FxConversion c;
  final VoidCallback onDone;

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
          const Center(child: SuccessMark()),
          const SizedBox(height: 24),
          Text(
            'Converted',
            textAlign: TextAlign.center,
            style: text.headlineMedium?.copyWith(fontWeight: FontWeight.w800),
          ),
          const SizedBox(height: 6),
          Text(
            '${c.fromCurrency} ${formatAmount(c.sellAmount, c.fromCurrency)} → ${c.toCurrency} ${formatAmount(c.buyAmount, c.toCurrency)}',
            textAlign: TextAlign.center,
            style: text.titleMedium?.copyWith(color: scheme.onSurfaceVariant),
          ),
          if (c.toBalance != null) ...[
            const SizedBox(height: 10),
            Text(
              '${c.toCurrency} balance ${formatAmount(c.toBalance!, c.toCurrency)}',
              textAlign: TextAlign.center,
              style: text.bodySmall?.copyWith(color: scheme.onSurfaceVariant),
            ),
          ],
          const Spacer(),
          FilledButton(onPressed: onDone, child: const Text('Done')),
        ],
      ),
    );
  }
}
