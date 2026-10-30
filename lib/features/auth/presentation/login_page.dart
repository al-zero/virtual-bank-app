import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:virtual_bank_app/core/validation/validators.dart';
import 'package:virtual_bank_app/features/auth/bloc/auth_bloc.dart';
import 'package:virtual_bank_app/features/auth/bloc/login_bloc.dart';
import 'package:virtual_bank_app/features/auth/bloc/submission_state.dart';
import 'package:virtual_bank_app/shared/widgets/auth_scaffold.dart';
import 'package:virtual_bank_app/shared/widgets/loading_button.dart';
import 'package:virtual_bank_app/shared/widgets/message_banner.dart';
import 'package:virtual_bank_app/shared/widgets/password_field.dart';

class LoginPage extends StatefulWidget {
  const LoginPage({super.key});

  @override
  State<LoginPage> createState() => _LoginPageState();
}

class _LoginPageState extends State<LoginPage> {
  final _formKey = GlobalKey<FormState>();
  final _email = TextEditingController();
  final _password = TextEditingController();
  Timer? _ticker;
  DateTime? _lockedUntil;

  @override
  void dispose() {
    _ticker?.cancel();
    _email.dispose();
    _password.dispose();
    super.dispose();
  }

  Duration? get _remaining {
    final until = _lockedUntil;
    if (until == null) return null;
    final left = until.difference(DateTime.now());
    return left.isNegative || left == Duration.zero ? null : left;
  }

  void _startCountdown(DateTime until) {
    _ticker?.cancel();
    setState(() => _lockedUntil = until);
    _ticker = Timer.periodic(const Duration(seconds: 1), (t) {
      if (!mounted) {
        t.cancel();
        return;
      }
      if (_remaining == null) {
        t.cancel();
        setState(() => _lockedUntil = null);
      } else {
        setState(() {});
      }
    });
  }

  static String _format(Duration d) {
    final m = d.inMinutes.remainder(60).toString().padLeft(2, '0');
    final s = d.inSeconds.remainder(60).toString().padLeft(2, '0');
    return '$m:$s';
  }

  void _submit() {
    if (!_formKey.currentState!.validate()) return;
    context.read<LoginBloc>().add(LoginSubmitted(email: _email.text, password: _password.text));
  }

  @override
  Widget build(BuildContext context) {
    return BlocConsumer<LoginBloc, LoginState>(
      listener: (context, state) {
        if (state.status == FormStatus.success) {
          context.read<AuthBloc>().add(const AuthSessionStarted());
        }
        final until = state.lockedUntil;
        if (until != null) _startCountdown(until);
      },
      builder: (context, state) {
        final busy = state.status == FormStatus.submitting || state.status == FormStatus.success;
        final remaining = _remaining;
        final locked = remaining != null;
        final notActivated = state.errorCode == 'ACCOUNT_NOT_ACTIVATED';

        return AuthScaffold(
          title: 'Welcome back',
          subtitle: 'Sign in to your virtual bank account.',
          child: AutofillGroup(
            child: Form(
              key: _formKey,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (locked) ...[
                    MessageBanner(
                      kind: BannerKind.warning,
                      message:
                          'Too many wrong passwords. Try again in ${_format(remaining)}, '
                          'or reset your password now.',
                    ),
                    const SizedBox(height: 16),
                  ] else if (state.status == FormStatus.failure && state.errorMessage != null) ...[
                    MessageBanner(message: state.errorMessage!),
                    const SizedBox(height: 16),
                  ],
                  TextFormField(
                    controller: _email,
                    keyboardType: TextInputType.emailAddress,
                    textInputAction: TextInputAction.next,
                    autofillHints: const [AutofillHints.email],
                    validator: Validators.email,
                    decoration: const InputDecoration(labelText: 'Email'),
                  ),
                  const SizedBox(height: 16),
                  PasswordField(
                    controller: _password,
                    label: 'Password',
                    validator: Validators.loginPassword,
                    autofillHints: const [AutofillHints.password],
                    onSubmitted: _submit,
                  ),
                  Align(
                    alignment: Alignment.centerRight,
                    child: TextButton(onPressed: () => context.push('/forgot'), child: const Text('Forgot password?')),
                  ),
                  const SizedBox(height: 8),
                  LoadingButton(
                    label: locked ? 'Locked ${_format(remaining)}' : 'Sign in',
                    loading: busy,
                    onPressed: locked ? null : _submit,
                  ),
                  if (notActivated) ...[
                    const SizedBox(height: 12),
                    OutlinedButton(
                      onPressed: () => context.go('/activate?email=${Uri.encodeQueryComponent(_email.text.trim())}'),
                      child: const Text('Activate my account'),
                    ),
                  ],
                  const SizedBox(height: 12),
                  Wrap(
                    alignment: WrapAlignment.center,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      const Text("Don't have an account?"),
                      TextButton(onPressed: () => context.push('/register'), child: const Text('Create one')),
                    ],
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}
