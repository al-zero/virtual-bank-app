import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:virtual_bank_app/core/validation/validators.dart';
import 'package:virtual_bank_app/features/auth/bloc/activation_bloc.dart';
import 'package:virtual_bank_app/shared/widgets/auth_scaffold.dart';
import 'package:virtual_bank_app/shared/widgets/loading_button.dart';
import 'package:virtual_bank_app/shared/widgets/message_banner.dart';

class ActivationPage extends StatefulWidget {
  const ActivationPage({super.key, required this.email});

  final String email;

  @override
  State<ActivationPage> createState() => _ActivationPageState();
}

class _ActivationPageState extends State<ActivationPage> {
  final _emailKey = GlobalKey<FormState>();
  final _mobileKey = GlobalKey<FormState>();
  final _emailToken = TextEditingController();
  final _code = TextEditingController();

  @override
  void dispose() {
    _emailToken.dispose();
    _code.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return BlocBuilder<ActivationBloc, ActivationState>(
      builder: (context, state) {
        final bloc = context.read<ActivationBloc>();
        return AuthScaffold(
          title: 'Activate your account',
          subtitle: 'Both steps are needed before you can sign in. Messages were sent to ${widget.email}.',
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (state.error != null) ...[
                MessageBanner(message: state.error!),
                const SizedBox(height: 16),
              ] else if (state.info != null) ...[
                MessageBanner(message: state.info!, kind: BannerKind.success),
                const SizedBox(height: 16),
              ],
              _StepCard(
                title: '1. Confirm your email',
                done: state.emailVerified,
                child: Form(
                  key: _emailKey,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      TextFormField(
                        controller: _emailToken,
                        validator: (v) => Validators.notEmpty(v, 'Link or token'),
                        decoration: const InputDecoration(labelText: 'Paste the link or token from the email'),
                      ),
                      const SizedBox(height: 12),
                      LoadingButton(
                        label: 'Verify email',
                        loading: state.busy,
                        onPressed: () {
                          if (_emailKey.currentState!.validate()) {
                            bloc.add(ActivationEmailSubmitted(_emailToken.text));
                          }
                        },
                      ),
                      TextButton(
                        onPressed: state.busy
                            ? null
                            : () => bloc.add(const ActivationResendRequested(ResendChannel.email)),
                        child: const Text('Resend email'),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 16),
              _StepCard(
                title: '2. Confirm your phone',
                done: state.mobileVerified,
                child: Form(
                  key: _mobileKey,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      TextFormField(
                        controller: _code,
                        keyboardType: TextInputType.number,
                        maxLength: 6,
                        validator: Validators.sixDigitCode,
                        decoration: const InputDecoration(labelText: '6-digit code from the SMS', counterText: ''),
                      ),
                      const SizedBox(height: 12),
                      LoadingButton(
                        label: 'Verify phone',
                        loading: state.busy,
                        onPressed: () {
                          if (_mobileKey.currentState!.validate()) {
                            bloc.add(ActivationMobileSubmitted(_code.text));
                          }
                        },
                      ),
                      TextButton(
                        onPressed: state.busy
                            ? null
                            : () => bloc.add(const ActivationResendRequested(ResendChannel.mobile)),
                        child: const Text('Resend SMS'),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 24),
              FilledButton(
                onPressed: state.completed ? () => context.go('/login') : null,
                child: const Text('Continue to sign in'),
              ),
              TextButton(onPressed: () => context.go('/login'), child: const Text('Back to sign in')),
            ],
          ),
        );
      },
    );
  }
}

class _StepCard extends StatelessWidget {
  const _StepCard({required this.title, required this.done, required this.child});

  final String title;
  final bool done;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Expanded(child: Text(title, style: Theme.of(context).textTheme.titleMedium)),
                if (done) const Icon(Icons.check_circle, color: Colors.green),
              ],
            ),
            if (!done) ...[const SizedBox(height: 12), child],
          ],
        ),
      ),
    );
  }
}
