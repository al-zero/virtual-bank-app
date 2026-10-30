import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:virtual_bank_app/core/theme/app_colors.dart';
import 'package:virtual_bank_app/features/auth/bloc/auth_bloc.dart';
import 'package:virtual_bank_app/features/home/home_cubit.dart';
import 'package:virtual_bank_app/shared/widgets/message_banner.dart';

/// Placeholder for the real dashboard (phase 3): shows the profile and virtual account.
class HomePage extends StatelessWidget {
  const HomePage({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('My account'),
        actions: [
          IconButton(
            tooltip: 'Settings',
            icon: const Icon(Icons.settings_outlined),
            onPressed: () => context.push('/settings'),
          ),
          IconButton(
            tooltip: 'Sign out',
            icon: const Icon(Icons.logout),
            onPressed: () => context.read<AuthBloc>().add(const AuthLogoutRequested()),
          ),
        ],
      ),
      body: SafeArea(
        child: BlocBuilder<HomeCubit, HomeState>(
          builder: (context, state) {
            switch (state.status) {
              case HomeStatus.loading:
                return const Center(child: CircularProgressIndicator());
              case HomeStatus.failure:
                return Center(
                  child: Padding(
                    padding: const EdgeInsets.all(24),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        MessageBanner(message: state.error ?? 'Could not load your account.'),
                        const SizedBox(height: 16),
                        FilledButton(
                          onPressed: () => context.read<HomeCubit>().load(),
                          child: const Text('Try again'),
                        ),
                      ],
                    ),
                  ),
                );
              case HomeStatus.loaded:
                return _Loaded(state: state);
            }
          },
        ),
      ),
    );
  }
}

class _Loaded extends StatelessWidget {
  const _Loaded({required this.state});

  final HomeState state;

  @override
  Widget build(BuildContext context) {
    final profile = state.profile!;
    final account = state.account!;
    final text = Theme.of(context).textTheme;
    final scheme = Theme.of(context).colorScheme;
    final active = account.status == 'ACTIVE';

    return RefreshIndicator(
      onRefresh: () => context.read<HomeCubit>().load(),
      child: ListView(
        padding: const EdgeInsets.all(24),
        children: [
          Text('Hello, ${profile.fullName.split(' ').first}', style: text.headlineMedium),
          const SizedBox(height: 4),
          Text(profile.email, style: text.bodyMedium?.copyWith(color: scheme.onSurfaceVariant)),
          const SizedBox(height: 24),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(20),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Text('Virtual account', style: text.titleMedium),
                      const Spacer(),
                      Chip(
                        label: Text(account.status),
                        side: BorderSide.none,
                        backgroundColor:
                            (active ? AppSemanticColors.of(context).success : AppSemanticColors.of(context).warning)
                                .withValues(alpha: 0.15),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  Text('${account.currency} ${account.balance.toStringAsFixed(2)}', style: text.headlineMedium),
                  const SizedBox(height: 8),
                  SelectableText('Account number  ${account.accountNumber}', style: text.bodyLarge),
                  const SizedBox(height: 4),
                  Text('Tier  ${profile.tier}', style: text.bodyMedium?.copyWith(color: scheme.onSurfaceVariant)),
                ],
              ),
            ),
          ),
          const SizedBox(height: 16),
          Text(
            'Payments and transfers arrive in the next phases.',
            style: text.bodyMedium?.copyWith(color: scheme.onSurfaceVariant),
          ),
        ],
      ),
    );
  }
}
