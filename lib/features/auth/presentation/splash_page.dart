import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:virtual_bank_app/core/theme/app_colors.dart';
import 'package:virtual_bank_app/features/auth/bloc/auth_bloc.dart';
import 'package:virtual_bank_app/shared/widgets/app_logo.dart';

/// Launch screen: plays the logo intro while the saved session is restored, then moves on.
///
/// The first frame matches the native launch screen exactly (navy background, 112px logo in the
/// centre; see `flutter_native_splash` in pubspec.yaml), so the hand-over from the OS is invisible.
/// The router leaves this page alone once auth is known; this page navigates itself so the
/// intro always finishes before the next screen appears.
class SplashPage extends StatefulWidget {
  const SplashPage({super.key});

  static const logoSize = 112.0;

  @override
  State<SplashPage> createState() => _SplashPageState();
}

class _SplashPageState extends State<SplashPage> with TickerProviderStateMixin {
  late final AnimationController _intro = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 2000),
  );
  late final AnimationController _pulse = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1600),
  );
  late final AnimationController _exit = AnimationController(vsync: this, duration: const Duration(milliseconds: 320));

  // Logo dips, then springs back as the rings ripple out.
  late final _dip = CurvedAnimation(
    parent: _intro,
    curve: const Interval(0, 0.2, curve: Curves.easeInCubic),
  );
  late final _spring = CurvedAnimation(
    parent: _intro,
    curve: const Interval(0.2, 0.5, curve: Curves.elasticOut),
  );
  late final _ripple = CurvedAnimation(
    parent: _intro,
    curve: const Interval(0.2, 0.85, curve: Curves.easeOut),
  );
  late final _shine = CurvedAnimation(
    parent: _intro,
    curve: const Interval(0.35, 0.7, curve: Curves.easeInOut),
  );
  late final _lift = CurvedAnimation(
    parent: _intro,
    curve: const Interval(0.45, 0.8, curve: Curves.easeOutCubic),
  );
  late final _name = CurvedAnimation(
    parent: _intro,
    curve: const Interval(0.55, 0.9, curve: Curves.easeOutCubic),
  );
  late final _tagline = CurvedAnimation(
    parent: _intro,
    curve: const Interval(0.7, 1, curve: Curves.easeOutCubic),
  );

  bool _introDone = false;
  bool _left = false;

  @override
  void initState() {
    super.initState();
    _intro.addStatusListener((status) {
      if (status == AnimationStatus.completed) {
        _introDone = true;
        // Still waiting on the server: keep a gentle pulse going behind the logo.
        if (!_maybeContinue()) _pulse.repeat();
      }
    });
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_intro.isAnimating || _introDone) return;
    if (MediaQuery.of(context).disableAnimations) {
      _intro.value = 1;
      _introDone = true;
      WidgetsBinding.instance.addPostFrameCallback((_) => _maybeContinue());
    } else {
      _intro.forward();
    }
  }

  @override
  void dispose() {
    _intro.dispose();
    _pulse.dispose();
    _exit.dispose();
    super.dispose();
  }

  /// Leaves the splash once both the intro has played and the session check has finished.
  bool _maybeContinue() {
    if (_left || !_introDone || !mounted) return _left;
    final status = context.read<AuthBloc>().state.status;
    if (status == AuthStatus.unknown) return false;
    _left = true;
    _pulse.stop();
    final target = status == AuthStatus.authenticated ? '/home' : '/login';
    final reduceMotion = MediaQuery.of(context).disableAnimations;
    (reduceMotion ? Future<void>.value() : _exit.forward().orCancel.catchError((_) {})).then((_) {
      if (mounted) context.go(target);
    });
    return true;
  }

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;

    return BlocListener<AuthBloc, AuthState>(
      listener: (context, state) => _maybeContinue(),
      child: AnnotatedRegion<SystemUiOverlayStyle>(
        value: SystemUiOverlayStyle.light,
        child: Scaffold(
          backgroundColor: AppColors.brandNavy,
          body: AnimatedBuilder(
            animation: Listenable.merge([_intro, _pulse, _exit]),
            builder: (context, _) {
              final scale = 1 - 0.12 * _dip.value + 0.12 * _spring.value + 0.15 * _exit.value;
              final lift = -52 * _lift.value;
              return Opacity(
                opacity: 1 - _exit.value,
                child: Stack(
                  alignment: Alignment.center,
                  children: [
                    // Blue glow rises behind the logo.
                    Positioned.fill(
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          gradient: RadialGradient(
                            center: const Alignment(0, -0.1),
                            radius: 0.85,
                            colors: [
                              AppColors.brandBlue.withValues(alpha: 0.45 * _lift.value),
                              AppColors.brandNavy.withValues(alpha: 0),
                            ],
                          ),
                        ),
                      ),
                    ),
                    Transform.translate(
                      offset: Offset(0, lift),
                      child: SizedBox.square(
                        dimension: 260,
                        child: Stack(
                          alignment: Alignment.center,
                          children: [
                            if (_ripple.value > 0 && _ripple.value < 1) ...[
                              _Ring(t: _ripple.value),
                              _Ring(t: (_ripple.value - 0.25).clamp(0, 1) / 0.75),
                            ],
                            if (_pulse.isAnimating) _Ring(t: _pulse.value),
                            Transform.scale(
                              scale: scale,
                              child: AppLogo(size: SplashPage.logoSize, shine: _shine.value),
                            ),
                          ],
                        ),
                      ),
                    ),
                    Transform.translate(
                      offset: Offset(0, 64 + 20 * (1 - _name.value)),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Opacity(opacity: _name.value, child: const AppName(fontSize: 30, onBrand: true)),
                          const SizedBox(height: 8),
                          Opacity(
                            opacity: _tagline.value,
                            child: Transform.translate(
                              offset: Offset(0, 10 * (1 - _tagline.value)),
                              child: Text(
                                'Banking, simplified.',
                                style: text.bodyLarge?.copyWith(color: Colors.white.withValues(alpha: 0.7)),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              );
            },
          ),
        ),
      ),
    );
  }
}

/// An expanding, fading rounded-square outline around the logo. [t] runs 0–1.
class _Ring extends StatelessWidget {
  const _Ring({required this.t});

  final double t;

  @override
  Widget build(BuildContext context) {
    if (t <= 0) return const SizedBox.shrink();
    final grow = SplashPage.logoSize + 140 * t;
    return Container(
      width: grow,
      height: grow,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(grow * 0.3),
        border: Border.all(color: AppColors.brandCyan.withValues(alpha: 0.5 * (1 - t)), width: 2),
      ),
    );
  }
}
