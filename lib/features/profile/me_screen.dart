import 'package:onespace/features/subscriptions/subscription_screen.dart';
import 'package:onespace/theme/space_icon.dart';

import '../../theme/appearance_settings_screen.dart';
import '../spaces/my_space_screen.dart';
import 'change_password_screen.dart';
import 'account_surfaces.dart';

import 'package:material_ui/material_ui.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../l10n/onespace_strings.dart';
import '../auth/auth_gate.dart';
import '../notifications/push_registration_gate.dart';
import '../../core/usage_events.dart';
import '../settings/account_data_screen.dart';
import '../settings/onespace_settings_screen.dart';
import '../support/rating_request.dart';
import '../support/support_screens.dart';
import '../support/whats_new.dart';
import 'profile_settings_screen.dart';

import 'package:onespace/l10n/phrases.dart';

/// Home for the profile, appearance, account, settings and support.
class MeScreen extends StatefulWidget {
  const MeScreen({super.key});
  @override
  State<MeScreen> createState() => _MeScreenState();
}

class _MeScreenState extends State<MeScreen> {
  String name = '';

  /// Founding 500 (Amr, 22 Nov 2026): a badge without any number.
  bool founder = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final db = Supabase.instance.client;
      final me = db.auth.currentUser;
      if (me == null) return;
      final p = await db
          .from('profiles')
          .select('display_name')
          .eq('id', me.id)
          .maybeSingle();
      if (mounted) {
        setState(() => name = p?['display_name']?.toString() ?? me.email ?? '');
      }
    } catch (_) {}
    try {
      final isFounder = await Supabase.instance.client.rpc('my_founder_status');
      if (mounted && isFounder == true) setState(() => founder = true);
    } catch (_) {} // the badge is optional; never block the Me screen
  }

  bool _leaving = false;

  Future<void> _signOutEverywhere() async {
    final yes = await showDialog<bool>(
      context: context,
      builder: (dialog) => AlertDialog(
        scrollable: true,
        title: Text(tt('Sign out of all devices?')),
        content: Text(
          tt(
            'Use this if you lost a phone. Every phone signed in to your '
            'account, including this one, will need your password again, and '
            'your other phones stop getting notifications. It can take up to '
            'an hour to reach a phone that is in use.',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialog, false),
            child: Text(tt('Cancel')),
          ),
          FilledButton(
            key: const Key('confirmSignOutEverywhere'),
            onPressed: () => Navigator.pop(dialog, true),
            child: Text(tt('Sign out everywhere')),
          ),
        ],
      ),
    );
    if (yes != true || !mounted) return;
    setState(() => _leaving = true);
    try {
      await signOutEverywhere();
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              tt(
                'Could not sign out the other devices. Check your connection '
                'and try again.',
              ),
            ),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _leaving = false);
    }
  }

  void _open(Widget page) =>
      Navigator.of(context)
          .push<void>(MaterialPageRoute<void>(builder: (_) => page))
          .then((_) {
            if (mounted && page is AppearanceSettingsScreen) setState(() {});
          });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final email = Supabase.instance.client.auth.currentUser?.email ?? '';
    Future<void> editProfile() async {
      await Navigator.of(context).push<void>(
        MaterialPageRoute<void>(builder: (_) => const ProfileSettingsScreen()),
      );
      if (mounted) await _load();
    }

    void preferences() => _open(const OneSpaceSettingsScreen());
    Widget tile(
      IconData icon,
      String title,
      String subtitle,
      VoidCallback onTap,
    ) => ListTile(
      leading: AccountGlyph(
        icon,
        tone: subtitle.isEmpty
            ? theme.colorScheme.secondary
            : theme.colorScheme.primary,
      ),
      contentPadding: const EdgeInsetsDirectional.fromSTEB(15, 5, 12, 5),
      title: Text(
        tt(title),
        style: theme.textTheme.titleMedium?.copyWith(
          fontWeight: FontWeight.w600,
        ),
      ),
      subtitle: subtitle.isEmpty ? null : Text(tt(subtitle)),
      trailing: const SpaceIcon(Icons.chevron_right_rounded, size: 21),
      onTap: onTap,
    );
    return ListView(
      padding: const EdgeInsetsDirectional.fromSTEB(16, 16, 16, 32),
      children: [
        IdentityCover(
          name: name,
          email: email,
          founder: founder,
          onEdit: editProfile,
        ),
        const SizedBox(height: 14),
        LayoutBuilder(
          builder: (context, box) {
            final links = [
              AccountShortcut(
                icon: Icons.palette_outlined,
                title: tr(context, 'themeSettings'),
                subtitle: AppearanceSettingsScreen.currentLabel,
                onTap: () => _open(const AppearanceSettingsScreen()),
              ),
              AccountShortcut(
                icon: Icons.tune_rounded,
                title: tt('Settings'),
                subtitle: OneSpacePhrases.arabic
                    ? 'اللغة والجدول والمزيد'
                    : 'Language, schedule & more',
                onTap: preferences,
              ),
            ];
            if (box.maxWidth < 285 ||
                MediaQuery.textScalerOf(context).scale(16) > 22) {
              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [links.first, const SizedBox(height: 8), links.last],
              );
            }
            return IntrinsicHeight(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Expanded(child: links.first),
                  const SizedBox(width: 12),
                  Expanded(child: links.last),
                ],
              ),
            );
          },
        ),
        const SizedBox(height: 12),
        AccountSectionTitle(tt('My account')),
        AccountPanel(
          padding: EdgeInsets.zero,
          child: Column(
            children: [
              tile(
                Icons.people_outline,
                tt('My Space'),
                OneSpacePhrases.arabic
                    ? 'العضوية ووضع المعيشة ومواعيد اللقاء'
                    : 'Membership, living arrangement & meetings',
                () => _open(const MySpaceScreen()),
              ),
              const Divider(height: 1, indent: 71, endIndent: 18),
              const SubscriptionTile(),
              tile(
                Icons.lock_outline,
                'Change password',
                '',
                () => _open(const ChangePasswordScreen()),
              ),
              const Divider(height: 1, indent: 71, endIndent: 18),
              tile(
                Icons.shield_outlined,
                'Your data and account',
                OneSpacePhrases.arabic
                    ? 'الأخبار والأفكار وإحصاءات الاستخدام وتنزيل البيانات وحذف الحساب'
                    : 'News and ideas, usage statistics, data export & account deletion',
                () => _open(const AccountDataScreen()),
              ),
            ],
          ),
        ),
        const SizedBox(height: 14),
        AccountSectionTitle(tt('Help and support')),
        AccountPanel(
          padding: EdgeInsets.zero,
          child: Column(
            children: [
              tile(
                Icons.help_outline,
                'Questions and answers',
                'How OneSpace works, privacy, notifications',
                () => _open(const FaqScreen()),
              ),
              const Divider(height: 1, indent: 71, endIndent: 18),
              tile(
                Icons.mail_outline,
                'Contact us',
                'Questions, feedback or ideas',
                () => _open(const SupportFormScreen(kind: 'contact')),
              ),
              const Divider(height: 1, indent: 71, endIndent: 18),
              tile(
                Icons.bug_report_outlined,
                'Report a technical issue',
                'Something is broken or looks wrong',
                () => _open(const SupportFormScreen(kind: 'issue')),
              ),
              const Divider(height: 1, indent: 71, endIndent: 18),
              tile(
                Icons.forum_outlined,
                'Your messages',
                'What you sent us and its status',
                () => _open(const MySupportRequestsScreen()),
              ),
              const Divider(height: 1, indent: 71, endIndent: 18),
              if (StorePage.uri != null) ...[
                tile(
                  Icons.star_outline_rounded,
                  'Rate OneSpace',
                  'Tell others what you think, in the store',
                  () => StorePage.open(context),
                ),
                const Divider(height: 1, indent: 71, endIndent: 18),
              ],
              tile(
                Icons.new_releases_outlined,
                "What's new",
                'The latest changes in OneSpace',
                () => WhatsNew.show(context),
              ),
              const Divider(height: 1, indent: 71, endIndent: 18),
              tile(
                Icons.privacy_tip_outlined,
                'About and privacy',
                'What we keep, what we never do',
                () => _open(const AboutPrivacyScreen()),
              ),
            ],
          ),
        ),
        const SizedBox(height: 20),
        OutlinedButton.icon(
          onPressed: () async {
            await UsageEvents.instance.flushBeforeSignOut();
            await disableCurrentPushDevice();
            await Supabase.instance.client.auth.signOut();
          },
          icon: const SpaceIcon(Icons.logout),
          label: Text(tr(context, 'signOut')),
        ),
        const SizedBox(height: 4),
        Center(
          child: TextButton.icon(
            key: const Key('signOutEverywhere'),
            onPressed: _leaving ? null : _signOutEverywhere,
            icon: const SpaceIcon(Icons.devices_outlined, size: 18),
            label: Text(tt('Sign out of all devices')),
          ),
        ),
        const SizedBox(height: 4),
        Center(
          child: TextButton.icon(
            onPressed: () => showTroubleshooting(context),
            icon: const SpaceIcon(Icons.speed_outlined, size: 18),
            label: Text(tt('Troubleshooting')),
          ),
        ),
        Center(
          child: Text(
            tt('OneSpace ${AppInfo.version}'),
            style: theme.textTheme.bodySmall,
          ),
        ),
      ],
    );
  }
}

/// The identity content also renders while the optional founder check loads.
class IdentityCover extends StatelessWidget {
  const IdentityCover({
    super.key,
    required this.name,
    required this.email,
    required this.founder,
    required this.onEdit,
  });
  final String name, email;
  final bool founder;
  final VoidCallback onEdit;
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final c = theme.colorScheme;
    final initial = name.trim().isEmpty
        ? ''
        : name.trim().characters.first.toUpperCase();
    return AccountOrbit(
      child: Padding(
        padding: const EdgeInsetsDirectional.fromSTEB(21, 20, 21, 18),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(4),
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    border: Border.all(color: c.primary.withValues(alpha: .48)),
                  ),
                  child: CircleAvatar(
                    radius: 31,
                    backgroundColor: c.primary,
                    child: initial.isEmpty
                        ? SpaceIcon(
                            Icons.person_outline_rounded,
                            color: c.onPrimary,
                          )
                        : FittedBox(
                            fit: BoxFit.scaleDown,
                            child: Text(
                              initial,
                              style: theme.textTheme.headlineMedium?.copyWith(
                                color: c.onPrimary,
                                fontFamily: OneSpacePhrases.arabic
                                    ? null
                                    : 'Editorial',
                              ),
                            ),
                          ),
                  ),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Align(
                    alignment: AlignmentDirectional.centerEnd,
                    child: FilledButton.tonalIcon(
                      onPressed: onEdit,
                      style: FilledButton.styleFrom(
                        backgroundColor: c.surface,
                        foregroundColor: c.onSurface,
                        padding: const EdgeInsets.symmetric(horizontal: 14),
                      ),
                      icon: const SpaceIcon(Icons.edit_outlined, size: 17),
                      label: Text(
                        tt('Edit profile'),
                        textAlign: TextAlign.center,
                      ),
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 20),
            Text(
              name.isEmpty ? tr(context, 'profile') : name,
              style: theme.textTheme.headlineMedium?.copyWith(
                fontSize: 31,
                height: 1.16,
                fontWeight: FontWeight.w600,
                fontFamily: OneSpacePhrases.arabic ? null : 'Editorial',
              ),
            ),
            if (email.isNotEmpty && email != name) ...[
              const SizedBox(height: 4),
              Text(
                email,
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: c.onSurfaceVariant,
                ),
                textDirection: TextDirection.ltr,
              ),
            ],
            if (founder)
              Padding(
                padding: const EdgeInsets.only(top: 10),
                child: DecoratedBox(
                  key: const Key('founderBadge'),
                  decoration: BoxDecoration(
                    color: c.primaryContainer,
                    borderRadius: BorderRadius.circular(24),
                  ),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 6,
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        SpaceIcon(
                          Icons.auto_awesome,
                          size: 16,
                          color: c.onPrimaryContainer,
                        ),
                        const SizedBox(width: 6),
                        Flexible(
                          child: Text(
                            tt('Founder Member'),
                            style: theme.textTheme.labelMedium?.copyWith(
                              color: c.onPrimaryContainer,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}
