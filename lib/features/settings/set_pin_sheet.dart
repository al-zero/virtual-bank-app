import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:virtual_bank_app/features/banking/data/bank_errors.dart';
import 'package:virtual_bank_app/features/banking/data/bank_repository.dart';
import 'package:virtual_bank_app/shared/widgets/loading_button.dart';
import 'package:virtual_bank_app/shared/widgets/message_banner.dart';
import 'package:virtual_bank_app/shared/widgets/password_field.dart';
import 'package:virtual_bank_app/shared/widgets/pin_field.dart';

/// Sets or changes the transaction PIN. Returns true when the server saved it.
Future<bool> showSetPinSheet(BuildContext context, {required bool pinSet}) async {
  final saved = await showModalBottomSheet<bool>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (_) => RepositoryProvider.value(
      value: context.read<BankRepository>(),
      child: _SetPinSheet(pinSet: pinSet),
    ),
  );
  return saved ?? false;
}

class _SetPinSheet extends StatefulWidget {
  const _SetPinSheet({required this.pinSet});

  final bool pinSet;

  @override
  State<_SetPinSheet> createState() => _SetPinSheetState();
}

class _SetPinSheetState extends State<_SetPinSheet> {
  final _form = GlobalKey<FormState>();
  final _password = TextEditingController();
  final _pin = TextEditingController();
  final _confirm = TextEditingController();
  bool _saving = false;
  String? _error;

  @override
  void dispose() {
    _password.dispose();
    _pin.dispose();
    _confirm.dispose();
    super.dispose();
  }

  /// Checked here only for quick feedback; the server also refuses weak PINs (WEAK_PIN).
  String? _pinProblem() {
    if (_pin.text.length != PinField.length) return 'The PIN must be exactly 6 digits.';
    if (_pin.text != _confirm.text) return 'The two PINs do not match.';
    return null;
  }

  Future<void> _save() async {
    if (!_form.currentState!.validate()) return;
    final problem = _pinProblem();
    if (problem != null) return setState(() => _error = problem);
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      await context.read<BankRepository>().setPin(password: _password.text, pin: _pin.text);
      if (mounted) Navigator.pop(context, true);
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _saving = false;
        _error = bankErrorText(e);
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return Padding(
      padding: EdgeInsets.fromLTRB(20, 0, 20, 20 + MediaQuery.viewInsetsOf(context).bottom),
      child: Form(
        key: _form,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(widget.pinSet ? 'Change transaction PIN' : 'Set a transaction PIN', style: text.titleLarge),
              const SizedBox(height: 4),
              Text(
                'You enter this 6-digit PIN to approve every transfer. Avoid repeated digits and sequences '
                'like 123456.',
                style: text.bodySmall,
              ),
              const SizedBox(height: 16),
              PasswordField(
                controller: _password,
                label: 'Your password',
                textInputAction: TextInputAction.next,
                autofillHints: const [AutofillHints.password],
                validator: (v) => (v == null || v.isEmpty) ? 'Enter your password to confirm it is you' : null,
              ),
              const SizedBox(height: 12),
              PinField(controller: _pin, label: 'New PIN', textInputAction: TextInputAction.next),
              const SizedBox(height: 12),
              PinField(controller: _confirm, label: 'Repeat new PIN', textInputAction: TextInputAction.done),
              if (_error != null) ...[const SizedBox(height: 12), MessageBanner(message: _error!)],
              const SizedBox(height: 16),
              LoadingButton(loading: _saving, onPressed: _save, label: 'Save PIN'),
            ],
          ),
        ),
      ),
    );
  }
}
