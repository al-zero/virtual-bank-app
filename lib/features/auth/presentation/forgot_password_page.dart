import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:virtual_bank_app/core/validation/validators.dart';
import 'package:virtual_bank_app/features/auth/bloc/forgot_password_bloc.dart';
import 'package:virtual_bank_app/features/auth/bloc/submission_state.dart';
import 'package:virtual_bank_app/shared/widgets/auth_scaffold.dart';
import 'package:virtual_bank_app/shared/widgets/loading_button.dart';
import 'package:virtual_bank_app/shared/widgets/message_banner.dart';

class ForgotPasswordPage extends StatefulWidget {
  const ForgotPasswordPage({super.key});

  @override
  State<ForgotPasswordPage> createState() => _ForgotPasswordPageState();
}

class _ForgotPasswordPageState extends State<ForgotPasswordPage> {
  final _formKey = GlobalKey<FormState>();
  final _email = TextEditingController();

  @override
  void dispose() {
    _email.dispose();
    super.dispose();
  }

  void _submit() {
    if (!_formKey.currentState!.validate()) return;
    context.read<ForgotPasswordBloc>().add(ForgotPasswordSubmitted(_email.text));
  }

  @override
  Widget build(BuildContext context) {
    return BlocBuilder<ForgotPasswordBloc, SubmissionState>(
      builder: (context, state) {
        final sent = state.status == FormStatus.success;
        return AuthScaffold(
          title: 'Reset your password',
          subtitle: 'Enter your email and we will send you a reset link.',
          child: Form(
            key: _formKey,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (sent) ...[
                  const MessageBanner(
                    kind: BannerKind.success,
                    message: 'If that email is registered, a reset link is on its way. It expires in 30 minutes.',
                  ),
                  const SizedBox(height: 16),
                ] else if (state.status == FormStatus.failure && state.errorMessage != null) ...[
                  MessageBanner(message: state.errorMessage!),
                  const SizedBox(height: 16),
                ],
                TextFormField(
                  controller: _email,
                  keyboardType: TextInputType.emailAddress,
                  textInputAction: TextInputAction.done,
                  validator: Validators.email,
                  onFieldSubmitted: (_) => _submit(),
                  decoration: const InputDecoration(labelText: 'Email'),
                ),
                const SizedBox(height: 20),
                LoadingButton(
                  label: sent ? 'Send again' : 'Send reset link',
                  loading: state.isSubmitting,
                  onPressed: _submit,
                ),
                const SizedBox(height: 12),
                OutlinedButton(
                  onPressed: () => context.push('/reset'),
                  child: const Text('I have my reset link'),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}
