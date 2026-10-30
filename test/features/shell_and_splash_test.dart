import 'package:bloc_test/bloc_test.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:mocktail/mocktail.dart';
import 'package:virtual_bank_app/core/theme/app_theme.dart';
import 'package:virtual_bank_app/features/auth/bloc/auth_bloc.dart';
import 'package:virtual_bank_app/features/auth/presentation/splash_page.dart';
import 'package:virtual_bank_app/features/shell/app_shell.dart';

class MockAuthBloc extends MockBloc<AuthEvent, AuthState> implements AuthBloc {}

void main() {
  testWidgets('splash plays its intro, then goes to login when signed out', (tester) async {
    final auth = MockAuthBloc();
    when(() => auth.state).thenReturn(const AuthState.unauthenticated());
    final router = GoRouter(
      initialLocation: '/splash',
      routes: [
        GoRoute(path: '/splash', builder: (_, _) => const SplashPage()),
        GoRoute(path: '/login', builder: (_, _) => const Text('login screen')),
      ],
    );

    await tester.pumpWidget(
      BlocProvider<AuthBloc>.value(
        value: auth,
        child: MaterialApp.router(theme: AppTheme.light(), routerConfig: router),
      ),
    );

    // Still on the splash part-way through the intro.
    await tester.pump(const Duration(milliseconds: 1000));
    expect(find.text('login screen'), findsNothing);

    await tester.pumpAndSettle();
    expect(find.text('login screen'), findsOneWidget);
  });

  testWidgets('dock switches tabs both ways and back returns Home (small phone)', (tester) async {
    tester.view.physicalSize = const Size(360, 640);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    GoRoute page(String path) => GoRoute(
      path: path,
      builder: (_, _) => Center(child: Text('page $path')),
    );
    final router = GoRouter(
      initialLocation: '/home',
      routes: [
        StatefulShellRoute(
          builder: (_, _, shell) => AppShell(shell: shell),
          navigatorContainerBuilder: (_, shell, children) =>
              AnimatedBranchContainer(currentIndex: shell.currentIndex, children: children),
          branches: [
            for (final p in ['/home', '/payments', '/cards', '/settings']) StatefulShellBranch(routes: [page(p)]),
          ],
        ),
      ],
    );

    await tester.pumpWidget(MaterialApp.router(theme: AppTheme.light(), routerConfig: router));
    await tester.pumpAndSettle();
    expect(router.routerDelegate.currentConfiguration.uri.path, '/home');

    // What is actually drawn: only the current tab's page may be visible.
    // The tab container's own fade: the FadeTransition directly built by the AnimatedOpacity
    // around this page (page-route transitions further in have their own fades).
    double opacityOf(String path) {
      final tabFade = find.ancestor(of: find.text('page $path'), matching: find.byType(AnimatedOpacity)).last;
      return tester
          .widget<FadeTransition>(find.descendant(of: tabFade, matching: find.byType(FadeTransition)).first)
          .opacity
          .value;
    }

    await tester.tap(find.bySemanticsLabel('Cards'));
    await tester.pumpAndSettle();

    expect(router.routerDelegate.currentConfiguration.uri.path, '/cards');
    expect(tester.takeException(), isNull);

    // And back again.
    await tester.tap(find.bySemanticsLabel('Home'));
    await tester.pumpAndSettle();
    expect(router.routerDelegate.currentConfiguration.uri.path, '/home');
    expect(opacityOf('/home'), 1);
    expect(opacityOf('/cards'), 0, reason: 'the page you left must fade out, also when moving left');
    await tester.tap(find.bySemanticsLabel('Settings'));
    await tester.pumpAndSettle();
    await tester.tap(find.bySemanticsLabel('Payments'));
    await tester.pumpAndSettle();
    expect(router.routerDelegate.currentConfiguration.uri.path, '/payments');
    expect(opacityOf('/payments'), 1);
    expect(opacityOf('/settings'), 0);

    // System back from another tab returns to Home.
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(router.routerDelegate.currentConfiguration.uri.path, '/home');
    expect(opacityOf('/home'), 1);
    expect(opacityOf('/payments'), 0);
  });

  testWidgets('Send button opens the Move money sheet', (tester) async {
    final router = GoRouter(
      initialLocation: '/home',
      routes: [
        StatefulShellRoute(
          builder: (_, _, shell) => AppShell(shell: shell),
          navigatorContainerBuilder: (_, shell, children) =>
              AnimatedBranchContainer(currentIndex: shell.currentIndex, children: children),
          branches: [
            for (final p in ['/home', '/payments', '/cards', '/settings'])
              StatefulShellBranch(
                routes: [GoRoute(path: p, builder: (_, _) => Text('page $p'))],
              ),
          ],
        ),
      ],
    );

    await tester.pumpWidget(MaterialApp.router(theme: AppTheme.light(), routerConfig: router));
    await tester.pumpAndSettle();
    await tester.tap(find.bySemanticsLabel('Send money'));
    await tester.pumpAndSettle();

    expect(find.text('Move money'), findsOneWidget);
    expect(find.text('Pay bills'), findsOneWidget);
  });
}
