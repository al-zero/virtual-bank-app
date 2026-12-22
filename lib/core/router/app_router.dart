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
import 'package:virtual_bank_app/features/banking/account_details_cubit.dart';
import 'package:virtual_bank_app/features/banking/account_details_page.dart';
import 'package:virtual_bank_app/features/banking/data/bank_repository.dart';
import 'package:virtual_bank_app/features/home/home_cubit.dart';
import 'package:virtual_bank_app/features/home/home_page.dart';
import 'package:virtual_bank_app/features/ops/paypal_account_page.dart';
import 'package:virtual_bank_app/features/settings/settings_page.dart';
import 'package:virtual_bank_app/features/topup/add_money_page.dart';
import 'package:virtual_bank_app/features/move/move_page.dart';
import 'package:virtual_bank_app/features/withdraw/withdraw_page.dart';
import 'package:virtual_bank_app/features/convert/convert_page.dart';
import 'package:virtual_bank_app/features/shell/app_shell.dart';
import 'package:virtual_bank_app/features/cards/cards_page.dart';
import 'package:virtual_bank_app/features/payments/payments_page.dart';
import 'package:virtual_bank_app/features/payments/send_money_page.dart';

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
  const signedOutRoutes = {
    '/login',
    '/register',
    '/activate',
    '/forgot',
    '/reset',
  };
  const signedInRoutes = {
    '/home',
    '/payments',
    '/cards',
    '/settings',
    '/send',
    '/add-money',
    '/withdraw',
    '/move',
    '/convert',
    '/operations/paypal',
  };

  return GoRouter(
    initialLocation: '/splash',
    refreshListenable: GoRouterRefreshStream(authBloc.stream),
    redirect: (context, state) {
      final status = authBloc.state.status;
      final location = state.matchedLocation;
      switch (status) {
        case AuthStatus.unknown:
          return location == '/splash' ? null : '/splash';
        // Once auth is known the splash page navigates on its own, after its intro animation.
        case AuthStatus.authenticated:
          return signedOutRoutes.contains(location) ? '/home' : null;
        case AuthStatus.unauthenticated:
          final signedIn =
              signedInRoutes.contains(location) ||
              location.startsWith('/accounts/') ||
              location.startsWith('/topup/') ||
              location.startsWith('/move/');
          return signedIn ? '/login' : null;
      }
    },
    routes: [
      GoRoute(path: '/splash', builder: (context, state) => const SplashPage()),
      // Full screen, above the tab bar. `?from=<account number>` preselects the paying account;
      // `?to=<account number>` prefills the recipient. Pops with true once money was sent.
      GoRoute(
        path: '/send',
        builder: (context, state) => SendMoneyPage(
          fromAccountNumber: state.uri.queryParameters['from'],
          toAccountNumber: state.uri.queryParameters['to'],
        ),
      ),
      // `?account=<account number>` preselects the account to top up. Pops with true once money was added.
      GoRoute(
        path: '/add-money',
        builder: (context, state) =>
            AddMoneyPage(accountNumber: state.uri.queryParameters['account']),
      ),
      // `?account=<account number>` preselects the account. Pops with true when money left the account.
      GoRoute(
        path: '/withdraw',
        builder: (context, state) =>
            WithdrawPage(accountNumber: state.uri.queryParameters['account']),
      ),
      // From one payment service to another (e.g. PayPal to EcoCash). Pops with true when money moved.
      GoRoute(path: '/move', builder: (context, state) => const MovePage()),
      // Between the user's own accounts in different currencies (e.g. AED to USD). `?from=<account number>`
      // preselects the account to convert from. Pops with true once money was converted.
      GoRoute(
        path: '/convert',
        builder: (context, state) =>
            ConvertPage(fromAccountNumber: state.uri.queryParameters['from']),
      ),
      // Back from a payment provider during a move (vbank://app/move/<id>).
      GoRoute(
        path: '/move/:id',
        builder: (context, state) =>
            MovePage(resumeMoveId: state.pathParameters['id']),
      ),
      // Operators only (the API refuses others): the bank's PayPal business account.
      GoRoute(
        path: '/operations/paypal',
        builder: (context, state) => const PayPalAccountPage(),
      ),
      // Back from a payment provider (vbank://app/topup/<id>): show how the top-up went.
      GoRoute(
        path: '/topup/:id',
        builder: (context, state) =>
            AddMoneyPage(resumeTopUpId: state.pathParameters['id']),
      ),
      GoRoute(
        path: '/accounts/:number',
        builder: (context, state) => BlocProvider(
          create: (ctx) => AccountDetailsCubit(
            ctx.read<BankRepository>(),
            state.pathParameters['number']!,
          )..load(),
          child: const AccountDetailsPage(),
        ),
      ),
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
            create: (ctx) =>
                ActivationBloc(ctx.read<AuthRepository>(), email: email),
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
          child: ResetPasswordPage(
            initialToken: state.uri.queryParameters['token'],
          ),
        ),
      ),
      // Signed-in tabs. Each branch keeps its own state while you switch between them.
      StatefulShellRoute(
        builder: (context, state, shell) => AppShell(shell: shell),
        navigatorContainerBuilder: (context, shell, children) =>
            AnimatedBranchContainer(
              currentIndex: shell.currentIndex,
              children: children,
            ),
        branches: [
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: '/home',
                builder: (context, state) => BlocProvider(
                  create: (ctx) => HomeCubit(
                    ctx.read<AuthRepository>(),
                    ctx.read<BankRepository>(),
                  )..load(),
                  child: const HomePage(),
                ),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: '/payments',
                builder: (context, state) => const PaymentsPage(),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: '/cards',
                builder: (context, state) => const CardsPage(),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: '/settings',
                builder: (context, state) => const SettingsPage(),
              ),
            ],
          ),
        ],
      ),
    ],
  );
}
