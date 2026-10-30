import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:virtual_bank_app/features/auth/bloc/activation_bloc.dart';
import 'package:virtual_bank_app/features/auth/bloc/auth_bloc.dart';
import 'package:virtual_bank_app/features/auth/bloc/forgot_password_bloc.dart';
import 'package:virtual_bank_app/features/auth/bloc/login_bloc.dart';
import 'package:virtual_bank_app/features/auth/bloc/register_bloc.dart';
import 'package:virtual_bank_app/features/auth/bloc/reset_password_bloc.dart';
import 'package:virtual_bank_app/features/auth/data/auth_repository.dart';
import 'package:virtual_bank_app/features/auth/presentation/activation_page.dart';
import 'package:virtual_bank_app/features/auth/presentation/forgot_password_page.dart';
import 'package:virtual_bank_app/features/auth/presentation/login_page.dart';
import 'package:virtual_bank_app/features/auth/presentation/register_page.dart';
import 'package:virtual_bank_app/features/auth/presentation/reset_password_page.dart';
import 'package:virtual_bank_app/features/auth/presentation/splash_page.dart';
import 'package:virtual_bank_app/features/home/home_cubit.dart';
import 'package:virtual_bank_app/features/home/home_page.dart';
import 'package:virtual_bank_app/features/settings/settings_page.dart';

/// Rebuilds the router's redirects whenever the auth state changes.
class GoRouterRefreshStream extends ChangeNotifier {
  GoRouterRefreshStream(Stream<dynamic> stream) {
    _sub = stream.listen((_) => notifyListeners());
  }

  late final StreamSubscription<dynamic> _sub;

  @override
  void dispose() {
    _sub.cancel();
    super.dispose();
  }
}

GoRouter createRouter(AuthBloc authBloc) {
  const signedOutRoutes = {'/login', '/register', '/activate', '/forgot', '/reset'};

  return GoRouter(
    initialLocation: '/splash',
    refreshListenable: GoRouterRefreshStream(authBloc.stream),
    redirect: (context, state) {
      final status = authBloc.state.status;
      final location = state.matchedLocation;
      switch (status) {
        case AuthStatus.unknown:
          return location == '/splash' ? null : '/splash';
        case AuthStatus.authenticated:
          return (signedOutRoutes.contains(location) || location == '/splash') ? '/home' : null;
        case AuthStatus.unauthenticated:
          return (location == '/home' || location == '/settings' || location == '/splash') ? '/login' : null;
      }
    },
    routes: [
      GoRoute(path: '/splash', builder: (context, state) => const SplashPage()),
      GoRoute(
        path: '/login',
        builder: (context, state) => BlocProvider(
          create: (ctx) => LoginBloc(ctx.read<AuthRepository>()),
          child: const LoginPage(),
        ),
      ),
      GoRoute(
        path: '/register',
        builder: (context, state) => BlocProvider(
          create: (ctx) => RegisterBloc(ctx.read<AuthRepository>()),
          child: const RegisterPage(),
        ),
      ),
      GoRoute(
        path: '/activate',
        builder: (context, state) {
          final email = state.uri.queryParameters['email'] ?? '';
          return BlocProvider(
            create: (ctx) => ActivationBloc(ctx.read<AuthRepository>(), email: email),
            child: ActivationPage(email: email),
          );
        },
      ),
      GoRoute(
        path: '/forgot',
        builder: (context, state) => BlocProvider(
          create: (ctx) => ForgotPasswordBloc(ctx.read<AuthRepository>()),
          child: const ForgotPasswordPage(),
        ),
      ),
      GoRoute(
        path: '/reset',
        builder: (context, state) => BlocProvider(
          create: (ctx) => ResetPasswordBloc(ctx.read<AuthRepository>()),
          child: ResetPasswordPage(initialToken: state.uri.queryParameters['token']),
        ),
      ),
      GoRoute(path: '/settings', builder: (context, state) => const SettingsPage()),
      GoRoute(
        path: '/home',
        builder: (context, state) => BlocProvider(
          create: (ctx) => HomeCubit(ctx.read<AuthRepository>())..load(),
          child: const HomePage(),
        ),
      ),
    ],
  );
}
