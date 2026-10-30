import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:virtual_bank_app/core/validation/validators.dart';
import 'package:virtual_bank_app/features/auth/bloc/reset_password_bloc.dart';
import 'package:virtual_bank_app/features/auth/bloc/submission_state.dart';
import 'package:virtual_bank_app/shared/widgets/auth_scaffold.dart';
import 'package:virtual_bank_app/shared/widgets/loading_button.dart';
import 'package:virtual_bank_app/shared/widgets/message_banner.dart';
import 'package:virtual_bank_app/shared/widgets/password_field.dart';

class ResetPasswordPage extends StatefulWidget {
  const ResetPasswordPage({super.key, this.initialToken});

  final String? initialToken;

  @override
  State<ResetPasswordPage> createState() => _ResetPasswordPageState();
}

class _ResetPasswordPageState extends State<ResetPasswordPage> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _token = TextEditingController(text: widget.initialToken ?? '');
  final _password = TextEditingController();
  final _confirm = TextEditingController();

  @override
  void dispose() {
    _token.dispose();
    _password.dispose();
    _confirm.dispose();
    super.dispose();
  }

  void _submit() {
    if (!_formKey.currentState!.validate()) return;
    context.read<ResetPasswordBloc>().add(
          ResetPasswordSubmitted(tokenOrLink: _token.text, newPassword: _password.text),
        );
  }

  @override
  Widget build(BuildContext context) {
    return BlocConsumer<ResetPasswordBloc, SubmissionState>(
      listener: (context, state) {
        if (state.status == FormStatus.success) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('Password updated. Sign in with your new password.')),
          );
          context.go('/login');
        }
      },
      builder: (context, state) {
        return AuthScaffold(
          title: 'Choose a new password',
          subtitle: 'Paste the link or token from the reset email, then pick a new password.',
          child: Form(
            key: _formKey,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (state.status == FormStatus.failure && state.errorMessage != null) ...[
                  MessageBanner(message: state.errorMessage!),
                  const SizedBox(height: 16),
                ],
                TextFormField(
                  controller: _token,
                  textInputAction: TextInputAction.next,
                  validator: (v) => Validators.notEmpty(v, 'Link or token'),
                  decoration: const InputDecoration(labelText: 'Reset link or token'),
                ),
                const SizedBox(height: 16),
                PasswordField(
                  controller: _password,
                  label: 'New password',
                  validator: Validators.newPassword,
                  textInputAction: TextInputAction.next,
                ),
                const SizedBox(height: 16),
                PasswordField(
                  controller: _confirm,
                  label: 'Confirm new password',
                  validator: (v) => Validators.confirmPassword(v, _password.text),
                  onSubmitted: _submit,
                ),
                const SizedBox(height: 24),
                LoadingButton(label: 'Update password', loading: state.isSubmitting, onPressed: _submit),
              ],
            ),
          ),
        );
      },
    );
  }
}
