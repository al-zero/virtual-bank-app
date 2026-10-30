import 'package:flutter/material.dart';
import 'package:virtual_bank_app/shared/widgets/app_logo.dart';
import 'package:virtual_bank_app/shared/widgets/motion.dart';

/// Common frame for the signed-out screens: logo centred above a centred heading, then the form.
/// Scrolls when the keyboard opens; the back bar only appears when there is somewhere to go back to.
class AuthScaffold extends StatelessWidget {
  const AuthScaffold({super.key, required this.title, this.subtitle, required this.child});

  final String title;
  final String? subtitle;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return Scaffold(
      appBar: Navigator.canPop(context) ? AppBar(toolbarHeight: 48) : null,
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(24, 12, 24, 24),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 420),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Center(
                    child: FadeSlideIn(
                      // A sweep of light across the logo once it has settled.
                      child: TweenAnimationBuilder<double>(
                        tween: Tween(begin: 0, end: 1),
                        duration: const Duration(milliseconds: 1400),
                        curve: const Interval(0.3, 1, curve: Curves.easeInOut),
                        builder: (context, t, _) => AppLogo(size: 64, shine: t),
                      ),
                    ),
                  ),
                  const SizedBox(height: 16),
                  FadeSlideIn(
                    index: 1,
                    child: Text(
                      title,
                      style: text.headlineSmall?.copyWith(fontWeight: FontWeight.w700),
                      textAlign: TextAlign.center,
                    ),
                  ),
                  if (subtitle != null) ...[
                    const SizedBox(height: 6),
                    FadeSlideIn(
                      index: 2,
                      child: Text(
                        subtitle!,
                        textAlign: TextAlign.center,
                        style: text.bodyMedium?.copyWith(color: Theme.of(context).colorScheme.onSurfaceVariant),
                      ),
                    ),
                  ],
                  const SizedBox(height: 24),
                  FadeSlideIn(index: 3, offset: 24, child: child),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
