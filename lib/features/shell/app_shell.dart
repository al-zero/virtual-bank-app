import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import 'package:virtual_bank_app/core/theme/app_colors.dart';
import 'package:virtual_bank_app/shared/widgets/coming_soon.dart';
import 'package:virtual_bank_app/shared/widgets/motion.dart';

typedef _Tab = ({IconData icon, IconData selectedIcon, String label});

/// Frame for the signed-in tabs: the current tab's page above a notched bottom bar
/// with a raised Send button in the middle.
///
/// System back on any tab other than Home returns to Home instead of closing the app.
class AppShell extends StatelessWidget {
  const AppShell({super.key, required this.shell});

  final StatefulNavigationShell shell;

  /// Two tabs either side of the Send button.
  static const List<_Tab> _tabs = [
    (
      icon: Icons.home_outlined,
      selectedIcon: Icons.home_rounded,
      label: 'Home',
    ),
    (
      icon: Icons.swap_horiz_rounded,
      selectedIcon: Icons.swap_horizontal_circle_rounded,
      label: 'Payments',
    ),
    (
      icon: Icons.credit_card_outlined,
      selectedIcon: Icons.credit_card_rounded,
      label: 'Cards',
    ),
    (
      icon: Icons.settings_outlined,
      selectedIcon: Icons.settings_rounded,
      label: 'Settings',
    ),
  ];

  void _select(int i) {
    if (i != shell.currentIndex) HapticFeedback.selectionClick();
    // Tapping the current tab again returns it to its first screen.
    shell.goBranch(i, initialLocation: i == shell.currentIndex);
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final dark = Theme.of(context).brightness == Brightness.dark;

    Widget tab(int i) => Expanded(
      child: _TabItem(
        tab: _tabs[i],
        selected: i == shell.currentIndex,
        onTap: () => _select(i),
      ),
    );

    return PopScope(
      canPop: shell.currentIndex == 0,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) shell.goBranch(0);
      },
      child: Scaffold(
        // Lets page content show through the notch around the Send button.
        extendBody: true,
        body: shell,
        floatingActionButtonLocation: FloatingActionButtonLocation.centerDocked,
        floatingActionButton: const _SendButton(),
        bottomNavigationBar: BottomAppBar(
          height: 68,
          padding: EdgeInsets.zero,
          shape: const CircularNotchedRectangle(),
          notchMargin: 7,
          // Light mode: a white bar with a soft navy shadow over the tinted page background.
          color: dark ? scheme.surfaceContainer : scheme.surfaceContainerLowest,
          surfaceTintColor: Colors.transparent,
          elevation: dark ? 12 : 16,
          shadowColor: dark
              ? Colors.black.withValues(alpha: 0.6)
              : AppColors.brandNavy.withValues(alpha: 0.35),
          child: Row(
            children: [
              tab(0),
              tab(1),
              // Space under the Send button, labelled like the tabs.
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.only(bottom: 12),
                  child: Align(
                    alignment: Alignment.bottomCenter,
                    child: Text(
                      'Send',
                      style: Theme.of(context).textTheme.labelSmall?.copyWith(
                        color: scheme.primary,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ),
              ),
              tab(2),
              tab(3),
            ],
          ),
        ),
      ),
    );
  }
}

class _TabItem extends StatelessWidget {
  const _TabItem({
    required this.tab,
    required this.selected,
    required this.onTap,
  });

  final _Tab tab;
  final bool selected;
  final VoidCallback onTap;

  static const _duration = Duration(milliseconds: 280);

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final color = selected ? scheme.primary : scheme.onSurfaceVariant;

    return Semantics(
      button: true,
      selected: selected,
      label: tab.label,
      excludeSemantics: true,
      child: InkResponse(
        onTap: onTap,
        radius: 32,
        highlightShape: BoxShape.circle,
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            AnimatedScale(
              scale: selected ? 1.08 : 1,
              duration: _duration,
              curve: Curves.easeOutBack,
              child: AnimatedSwitcher(
                duration: _duration,
                transitionBuilder: (child, anim) => FadeTransition(
                  opacity: anim,
                  child: ScaleTransition(
                    scale: Tween(begin: 0.75, end: 1.0).animate(anim),
                    child: child,
                  ),
                ),
                child: Icon(
                  selected ? tab.selectedIcon : tab.icon,
                  key: ValueKey(selected),
                  color: color,
                  size: 24,
                ),
              ),
            ),
            const SizedBox(height: 3),
            AnimatedDefaultTextStyle(
              duration: _duration,
              style: Theme.of(context).textTheme.labelSmall!.copyWith(
                color: color,
                fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
              ),
              child: Text(
                tab.label,
                maxLines: 1,
                overflow: TextOverflow.fade,
                softWrap: false,
              ),
            ),
            const SizedBox(height: 4),
            // Active marker: grows out from the centre under the label.
            AnimatedContainer(
              duration: _duration,
              curve: Curves.easeOutCubic,
              width: selected ? 18 : 0,
              height: 3,
              decoration: BoxDecoration(
                gradient: const LinearGradient(
                  colors: [AppColors.brandBlue, AppColors.brandCyan],
                ),
                borderRadius: BorderRadius.circular(2),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Raised gradient button in the bar's notch. Opens the "Move money" sheet.
class _SendButton extends StatelessWidget {
  const _SendButton();

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: 'Send money',
      excludeSemantics: true,
      child: Pressable(
        scale: 0.9,
        onTap: () => _showMoveMoneySheet(context),
        child: Container(
          width: 60,
          height: 60,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            gradient: AppColors.brandGradient,
            boxShadow: [
              BoxShadow(
                color: AppColors.brandBlue.withValues(alpha: 0.45),
                blurRadius: 18,
                offset: const Offset(0, 8),
              ),
            ],
          ),
          child: const Icon(
            Icons.north_east_rounded,
            color: Colors.white,
            size: 28,
          ),
        ),
      ),
    );
  }
}

void _showMoveMoneySheet(BuildContext context) {
  const options = [
    (Icons.north_east_rounded, 'Send', 'To any account'),
    (Icons.outbound_outlined, 'Withdraw', 'To PayPal or EcoCash'),
    (Icons.add_rounded, 'Top up', 'Add money to your account'),
    (
      Icons.swap_horiz_rounded,
      'Between services',
      'PayPal to EcoCash and back',
    ),
    (
      Icons.currency_exchange_rounded,
      'Convert',
      'Between your currencies, e.g. AED to USD',
    ),
    (Icons.receipt_long_outlined, 'Pay bills', 'Electricity, water, TV'),
  ];

  showModalBottomSheet<void>(
    context: context,
    showDragHandle: true,
    useRootNavigator: true,
    // Size to the content (up to the full screen) instead of the default 9/16 cap.
    isScrollControlled: true,
    builder: (sheetContext) {
      final scheme = Theme.of(sheetContext).colorScheme;
      final text = Theme.of(sheetContext).textTheme;
      return SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(4, 0, 4, 12),
                child: Text('Move money', style: text.titleLarge),
              ),
              for (final (i, (icon, title, subtitle)) in options.indexed)
                FadeSlideIn(
                  index: i,
                  offset: 12,
                  child: ListTile(
                    contentPadding: const EdgeInsets.symmetric(horizontal: 4),
                    leading: Container(
                      width: 44,
                      height: 44,
                      decoration: BoxDecoration(
                        color: scheme.primaryContainer,
                        borderRadius: BorderRadius.circular(14),
                      ),
                      child: Icon(icon, color: scheme.onPrimaryContainer),
                    ),
                    title: Text(title, style: text.titleSmall),
                    subtitle: Text(subtitle),
                    trailing: const Icon(Icons.chevron_right),
                    onTap: () {
                      Navigator.pop(sheetContext);
                      if (title == 'Send') {
                        context.push('/send');
                      } else if (title == 'Top up') {
                        context.push('/add-money');
                      } else if (title == 'Withdraw') {
                        context.push('/withdraw');
                      } else if (title == 'Between services') {
                        context.push('/move');
                      } else if (title == 'Convert') {
                        context.push('/convert');
                      } else {
                        showComingSoon(context, title);
                      }
                    },
                  ),
                ),
            ],
          ),
        ),
      );
    },
  );
}

/// Holds every tab's navigator (so each keeps its state). When the tab changes, the new page
/// slides in from the side you are moving toward while the old one drifts out the other way.
class AnimatedBranchContainer extends StatelessWidget {
  const AnimatedBranchContainer({
    super.key,
    required this.currentIndex,
    required this.children,
  });

  final int currentIndex;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    const duration = Duration(milliseconds: 340);
    return Stack(
      children: [
        for (var i = 0; i < children.length; i++)
          IgnorePointer(
            ignoring: i != currentIndex,
            child: RepaintBoundary(
              child: AnimatedSlide(
                duration: duration,
                curve: Curves.easeOutCubic,
                offset: Offset(
                  i == currentIndex ? 0 : (i < currentIndex ? -0.06 : 0.06),
                  0,
                ),
                child: AnimatedOpacity(
                  duration: duration,
                  curve: i == currentIndex ? Curves.easeOut : Curves.easeIn,
                  opacity: i == currentIndex ? 1 : 0,
                  // Pause animations inside hidden tabs, but keep the slide and fade above running:
                  // muting those too would freeze the page you leave at full opacity on top.
                  child: TickerMode(
                    enabled: i == currentIndex,
                    child: children[i],
                  ),
                ),
              ),
            ),
          ),
      ],
    );
  }
}
