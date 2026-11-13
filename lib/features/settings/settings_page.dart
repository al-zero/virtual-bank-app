import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:virtual_bank_app/core/theme/app_colors.dart';
import 'package:virtual_bank_app/core/theme/theme_cubit.dart';
import 'package:virtual_bank_app/features/auth/bloc/auth_bloc.dart';
import 'package:virtual_bank_app/features/auth/data/models.dart';
import 'package:virtual_bank_app/features/payments/recent_recipients.dart';
import 'package:virtual_bank_app/features/settings/set_pin_sheet.dart';
import 'package:virtual_bank_app/shared/widgets/app_logo.dart';
import 'package:virtual_bank_app/shared/widgets/coming_soon.dart';
import 'package:virtual_bank_app/shared/widgets/motion.dart';
import 'package:virtual_bank_app/shared/widgets/user_avatar.dart';

/// Profile, security, notification and app preferences.
///
/// Appearance, the transaction PIN and sign out work today. The other switches and rows are placeholders:
/// switches only hold their value for this visit and rows show "coming soon" until
/// the matching backend endpoints exist.
class SettingsPage extends StatefulWidget {
  const SettingsPage({super.key});

  static const appVersion = '1.0.0';

  @override
  State<SettingsPage> createState() => _SettingsPageState();
}

class _SettingsPageState extends State<SettingsPage> {
  bool _biometrics = false;
  bool _twoFactor = true;
  bool _hideBalance = false;
  bool _pushAlerts = true;
  bool _emailAlerts = true;
  bool _smsAlerts = false;
  bool _marketing = false;

  void _comingSoon(String feature) => showComingSoon(context, feature);

  Future<void> _editPin(bool pinSet) async {
    final authBloc = context.read<AuthBloc>();
    final messenger = ScaffoldMessenger.of(context);
    if (!await showSetPinSheet(context, pinSet: pinSet)) return;
    authBloc.add(const AuthProfileRefreshRequested());
    messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(pinSet ? 'Transaction PIN changed' : 'Transaction PIN set. You can now send money.'),
          behavior: SnackBarBehavior.floating,
        ),
      );
  }

  Future<void> _confirmSignOut() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Sign out?'),
        content: const Text('You will need your email and password to sign in again.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
          FilledButton(
            style: FilledButton.styleFrom(minimumSize: const Size(0, 40)),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Sign out'),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    // Recent recipients belong to this user; the next person on this phone should not see them.
    await context.read<RecentRecipients>().clear();
    if (mounted) context.read<AuthBloc>().add(const AuthLogoutRequested());
  }

  @override
  Widget build(BuildContext context) {
    final mode = context.watch<ThemeCubit>().state;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final user = context.select<AuthBloc, UserProfile?>((b) => b.state.user);
    final scheme = Theme.of(context).colorScheme;
    final text = Theme.of(context).textTheme;

    return Scaffold(
      appBar: AppBar(title: const Text('Settings'), automaticallyImplyLeading: false),
      body: SafeArea(
        // The tab dock floats over the bottom; list padding below keeps content clear of it.
        bottom: false,
        child: ListView(
          padding: EdgeInsets.fromLTRB(16, 4, 16, 24 + MediaQuery.paddingOf(context).bottom),
          children: [
            if (user != null) FadeSlideIn(child: _ProfileCard(user: user)),
            _SectionLabel('Account', index: 1),
            _Group(
              index: 1,
              children: [
                _Row(
                  icon: Icons.person_outline,
                  title: 'Personal details',
                  subtitle: user?.mobile,
                  onTap: () => _comingSoon('Editing personal details'),
                ),
                _Row(
                  icon: Icons.verified_user_outlined,
                  title: 'Verification',
                  trailing: _VerifiedChips(user: user),
                ),
                _Row(
                  icon: Icons.workspace_premium_outlined,
                  title: 'Account tier',
                  trailing: Text(user?.tier ?? '—', style: text.bodyMedium?.copyWith(color: scheme.onSurfaceVariant)),
                  onTap: () => _comingSoon('Tier upgrades'),
                ),
                _Row(icon: Icons.account_balance_outlined, title: 'Statements', onTap: () => _comingSoon('Statements')),
              ],
            ),
            if (user?.operator == true) ...[
              _SectionLabel('Operations', index: 2),
              _Group(
                index: 2,
                children: [
                  _Row(
                    icon: Icons.account_balance_wallet_outlined,
                    title: 'PayPal account',
                    subtitle: "The bank's PayPal balance and payments",
                    onTap: () => context.push('/operations/paypal'),
                  ),
                ],
              ),
            ],
            _SectionLabel('Security', index: 2),
            _Group(
              index: 2,
              children: [
                _Row(
                  icon: Icons.lock_outline,
                  title: 'Change password',
                  onTap: () => _comingSoon('Changing your password'),
                ),
                _Row(
                  icon: Icons.pin_outlined,
                  title: 'Transaction PIN',
                  subtitle: user?.pinSet == true ? 'Set · tap to change' : 'Not set · needed to send money',
                  onTap: () => _editPin(user?.pinSet == true),
                ),
                _SwitchRow(
                  icon: Icons.fingerprint,
                  title: 'Biometric sign-in',
                  subtitle: 'Use Face ID or fingerprint',
                  value: _biometrics,
                  onChanged: (v) => setState(() => _biometrics = v),
                ),
                _SwitchRow(
                  icon: Icons.shield_outlined,
                  title: 'Two-step verification',
                  subtitle: 'Code by SMS for new devices',
                  value: _twoFactor,
                  onChanged: (v) => setState(() => _twoFactor = v),
                ),
                _Row(
                  icon: Icons.devices_outlined,
                  title: 'Signed-in devices',
                  onTap: () => _comingSoon('Device management'),
                ),
              ],
            ),
            _SectionLabel('Notifications', index: 3),
            _Group(
              index: 3,
              children: [
                _SwitchRow(
                  icon: Icons.notifications_active_outlined,
                  title: 'Push notifications',
                  subtitle: 'Payments in and out',
                  value: _pushAlerts,
                  onChanged: (v) => setState(() => _pushAlerts = v),
                ),
                _SwitchRow(
                  icon: Icons.mail_outline,
                  title: 'Email alerts',
                  value: _emailAlerts,
                  onChanged: (v) => setState(() => _emailAlerts = v),
                ),
                _SwitchRow(
                  icon: Icons.sms_outlined,
                  title: 'SMS alerts',
                  value: _smsAlerts,
                  onChanged: (v) => setState(() => _smsAlerts = v),
                ),
                _SwitchRow(
                  icon: Icons.campaign_outlined,
                  title: 'News and offers',
                  value: _marketing,
                  onChanged: (v) => setState(() => _marketing = v),
                ),
              ],
            ),
            _SectionLabel('Preferences', index: 4),
            _Group(
              index: 4,
              children: [
                _SwitchRow(
                  icon: Icons.brightness_auto_outlined,
                  title: 'Match device theme',
                  subtitle: "Follow your phone's light or dark setting",
                  value: mode == ThemeMode.system,
                  // Turning this off keeps the look you have now, so nothing jumps.
                  onChanged: (v) => context.read<ThemeCubit>().setMode(
                    v ? ThemeMode.system : (isDark ? ThemeMode.dark : ThemeMode.light),
                  ),
                ),
                _SwitchRow(
                  icon: isDark ? Icons.dark_mode_rounded : Icons.light_mode_outlined,
                  title: 'Dark mode',
                  subtitle: mode == ThemeMode.system ? 'Turn off "Match device theme" to choose' : null,
                  value: isDark,
                  onChanged: mode == ThemeMode.system
                      ? null
                      : (v) => context.read<ThemeCubit>().setMode(v ? ThemeMode.dark : ThemeMode.light),
                ),
                _SwitchRow(
                  icon: Icons.visibility_off_outlined,
                  title: 'Hide balance on open',
                  value: _hideBalance,
                  onChanged: (v) => setState(() => _hideBalance = v),
                ),
                _Row(
                  icon: Icons.language,
                  title: 'Language',
                  trailing: Text('English', style: text.bodyMedium?.copyWith(color: scheme.onSurfaceVariant)),
                  onTap: () => _comingSoon('More languages'),
                ),
              ],
            ),
            _SectionLabel('Support', index: 5),
            _Group(
              index: 5,
              children: [
                _Row(icon: Icons.help_outline, title: 'Help centre', onTap: () => _comingSoon('Help centre')),
                _Row(icon: Icons.chat_bubble_outline, title: 'Contact us', onTap: () => _comingSoon('Contact us')),
                _Row(
                  icon: Icons.description_outlined,
                  title: 'Terms and conditions',
                  onTap: () => _comingSoon('Terms'),
                ),
                _Row(
                  icon: Icons.privacy_tip_outlined,
                  title: 'Privacy policy',
                  onTap: () => _comingSoon('Privacy policy'),
                ),
              ],
            ),
            const SizedBox(height: 16),
            OutlinedButton.icon(
              style: OutlinedButton.styleFrom(
                foregroundColor: scheme.error,
                side: BorderSide(color: scheme.error.withValues(alpha: 0.5)),
              ),
              onPressed: _confirmSignOut,
              icon: const Icon(Icons.logout),
              label: const Text('Sign out'),
            ),
            const SizedBox(height: 16),
            Center(
              child: Column(
                children: [
                  const AppWordmark(logoSize: 28),
                  const SizedBox(height: 6),
                  Text(
                    'Version ${SettingsPage.appVersion}',
                    style: text.bodySmall?.copyWith(color: scheme.onSurfaceVariant),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _ProfileCard extends StatelessWidget {
  const _ProfileCard({required this.user});

  final UserProfile user;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final scheme = Theme.of(context).colorScheme;

    return Card(
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Row(
          children: [
            UserAvatar(name: user.fullName, size: 48),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(user.fullName, style: text.titleMedium, overflow: TextOverflow.ellipsis),
                  const SizedBox(height: 2),
                  Text(
                    user.email,
                    style: text.bodyMedium?.copyWith(color: scheme.onSurfaceVariant),
                    overflow: TextOverflow.ellipsis,
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _VerifiedChips extends StatelessWidget {
  const _VerifiedChips({required this.user});

  final UserProfile? user;

  @override
  Widget build(BuildContext context) {
    final semantic = AppSemanticColors.of(context);
    Widget chip(String label, bool ok) => Padding(
      padding: const EdgeInsets.only(left: 6),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            ok ? Icons.check_circle : Icons.error_outline,
            size: 16,
            color: ok ? semantic.success : semantic.warning,
          ),
          const SizedBox(width: 4),
          Text(label, style: Theme.of(context).textTheme.labelMedium),
        ],
      ),
    );
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [chip('Email', user?.emailVerified ?? false), chip('Mobile', user?.mobileVerified ?? false)],
    );
  }
}

class _SectionLabel extends StatelessWidget {
  const _SectionLabel(this.label, {this.index = 0});

  final String label;
  final int index;

  @override
  Widget build(BuildContext context) {
    return FadeSlideIn(
      index: index,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(4, 16, 4, 6),
        child: Text(
          label.toUpperCase(),
          style: Theme.of(
            context,
          ).textTheme.labelMedium?.copyWith(color: Theme.of(context).colorScheme.primary, letterSpacing: 1.1),
        ),
      ),
    );
  }
}

/// A card of rows separated by hairlines.
class _Group extends StatelessWidget {
  const _Group({this.index = 0, required this.children});

  final int index;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    return FadeSlideIn(
      index: index,
      child: Card(
        margin: EdgeInsets.zero,
        clipBehavior: Clip.antiAlias,
        child: Column(
          children: [
            for (var i = 0; i < children.length; i++) ...[if (i > 0) const Divider(height: 1, indent: 56), children[i]],
          ],
        ),
      ),
    );
  }
}

class _Row extends StatelessWidget {
  const _Row({required this.icon, required this.title, this.subtitle, this.trailing, this.onTap});

  final IconData icon;
  final String title;
  final String? subtitle;
  final Widget? trailing;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return ListTile(
      visualDensity: VisualDensity.compact,
      leading: Icon(icon),
      title: Text(title),
      subtitle: subtitle == null ? null : Text(subtitle!),
      trailing: trailing ?? (onTap == null ? null : const Icon(Icons.chevron_right)),
      onTap: onTap,
    );
  }
}

class _SwitchRow extends StatelessWidget {
  const _SwitchRow({
    required this.icon,
    required this.title,
    this.subtitle,
    required this.value,
    required this.onChanged,
  });

  final IconData icon;
  final String title;
  final String? subtitle;
  final bool value;

  /// Null disables the switch.
  final ValueChanged<bool>? onChanged;

  @override
  Widget build(BuildContext context) {
    return SwitchListTile(
      visualDensity: VisualDensity.compact,
      secondary: Icon(icon),
      title: Text(title),
      subtitle: subtitle == null ? null : Text(subtitle!),
      value: value,
      onChanged: onChanged,
    );
  }
}
