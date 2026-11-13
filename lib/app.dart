import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:virtual_bank_app/core/router/app_router.dart';
import 'package:virtual_bank_app/core/theme/app_theme.dart';
import 'package:virtual_bank_app/core/theme/theme_cubit.dart';
import 'package:virtual_bank_app/core/theme/theme_preferences.dart';
import 'package:virtual_bank_app/features/auth/bloc/auth_bloc.dart';
import 'package:virtual_bank_app/features/auth/data/auth_repository.dart';
import 'package:virtual_bank_app/features/banking/data/bank_repository.dart';
import 'package:virtual_bank_app/features/payments/recent_recipients.dart';

class VirtualBankApp extends StatefulWidget {
  const VirtualBankApp({
    super.key,
    required this.authRepository,
    required this.bankRepository,
    required this.recentRecipients,
    required this.themePreferences,
  });

  final AuthRepository authRepository;
  final BankRepository bankRepository;
  final RecentRecipients recentRecipients;
  final ThemePreferences themePreferences;

  @override
  State<VirtualBankApp> createState() => _VirtualBankAppState();
}

class _VirtualBankAppState extends State<VirtualBankApp> {
  late final AuthBloc _authBloc;
  late final ThemeCubit _themeCubit;
  late final GoRouter _router;

  @override
  void initState() {
    super.initState();
    // Created once: the saved theme is read here, before the first frame.
    _themeCubit = ThemeCubit(widget.themePreferences);
    _authBloc = AuthBloc(widget.authRepository)..add(const AuthStarted());
    _router = createRouter(_authBloc);
  }

  @override
  void dispose() {
    _authBloc.close();
    _themeCubit.close();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return MultiRepositoryProvider(
      providers: [
        RepositoryProvider.value(value: widget.authRepository),
        RepositoryProvider.value(value: widget.bankRepository),
        RepositoryProvider.value(value: widget.recentRecipients),
      ],
      child: MultiBlocProvider(
        providers: [
          BlocProvider.value(value: _authBloc),
          BlocProvider.value(value: _themeCubit),
        ],
        child: BlocBuilder<ThemeCubit, ThemeMode>(
          builder: (context, mode) => MaterialApp.router(
            title: 'Virtual Bank',
            debugShowCheckedModeBanner: false,
            theme: AppTheme.light(),
            darkTheme: AppTheme.dark(),
            themeMode: mode,
            routerConfig: _router,
          ),
        ),
      ),
    );
  }
}
