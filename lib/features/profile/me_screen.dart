import '../../theme/appearance_settings_screen.dart';
import '../../theme/onespace_appearance.dart';
import '../../theme/theme_concept_card.dart';
import '../spaces/my_space_screen.dart';
import 'change_password_screen.dart';
import 'account_surfaces.dart';

import 'package:material_ui/material_ui.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../l10n/onespace_strings.dart';
import '../notifications/push_registration_gate.dart';
import '../../core/usage_events.dart';
import '../settings/account_data_screen.dart';
import '../settings/onespace_settings_screen.dart';
import '../support/support_screens.dart';
import '../support/whats_new.dart';
import 'profile_settings_screen.dart';

import 'package:onespace/l10n/phrases.dart';

/// Profile, settings, language, help &
/// support and my data; troubleshooting and sign out at the very bottom.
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

  void _open(Widget page) =>
      Navigator.of(context)
          .push<void>(MaterialPageRoute<void>(builder: (_) => page));

  Widget _page(String title, Widget body) => Scaffold(
    appBar: AppBar(title: Text(tt(title))),
    body: SafeArea(child: body),
  );

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final email = Supabase.instance.client.auth.currentUser?.email ?? '';
    Future<void> editProfile() async {
      await Navigator.of(context).push<void>(
        MaterialPageRoute<void>(
          builder: (_) =>
              _page(tr(context, 'profile'), const ProfileSettingsScreen()),
        ),
      );
      if (mounted) await _load();
    }

    void preferences() => _open(const OneSpaceSettingsScreen());
    void language() => _open(
      _page(
        'Language and currency',
        const ProfileSettingsScreen(settingsOnly: true, section: 'language'),
      ),
    );
    Widget tile(
      IconData icon,
      String title,
      String subtitle,
      VoidCallback onTap,
    ) => ListTile(
      leading: AccountGlyph(icon),
      title: Text(tt(title)),
      subtitle: subtitle.isEmpty ? null : Text(tt(subtitle)),
      trailing: const Icon(Icons.arrow_forward_ios_rounded, size: 15),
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
                onTap: () => _open(const AppearanceSettingsScreen()),
              ),
              AccountShortcut(
                icon: Icons.tune_rounded,
                title: tt('Settings'),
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
        Material(
          color: theme.colorScheme.surface.withValues(alpha: .84),
          clipBehavior: Clip.antiAlias,
          borderRadius: BorderRadius.circular(22),
          child: Column(
            children: [
              tile(
                Icons.people_outline,
                tt('My Space'),
                'Your partner and space membership',
                () => _open(const MySpaceScreen()),
              ),
              tile(Icons.translate, 'Language and currency', '', language),
              tile(
                Icons.lock_outline,
                'Change password',
                '',
                () => _open(const ChangePasswordScreen()),
              ),
              tile(
                Icons.shield_outlined,
                'Your data and account',
                'Download my data · Delete my account',
                () => _open(const AccountDataScreen()),
              ),
            ],
          ),
        ),
        const SizedBox(height: 14),
        AccountSectionTitle(tt('Help and support')),
        Material(
          color: theme.colorScheme.surface.withValues(alpha: .84),
          clipBehavior: Clip.antiAlias,
          borderRadius: BorderRadius.circular(22),
          child: Column(
            children: [
              tile(
                Icons.help_outline,
                'Questions and answers',
                'How OneSpace works, privacy, notifications',
                () => _open(const FaqScreen()),
              ),
              const Divider(height: 1, indent: 70),
              tile(
                Icons.mail_outline,
                'Contact us',
                'Questions, feedback or ideas',
                () => _open(const SupportFormScreen(kind: 'contact')),
              ),
              const Divider(height: 1, indent: 70),
              tile(
                Icons.bug_report_outlined,
                'Report a technical issue',
                'Something is broken or looks wrong',
                () => _open(const SupportFormScreen(kind: 'issue')),
              ),
              const Divider(height: 1, indent: 70),
              tile(
                Icons.forum_outlined,
                'Your messages',
                'What you sent us and its status',
                () => _open(const MySupportRequestsScreen()),
              ),
              const Divider(height: 1, indent: 70),
              tile(
                Icons.new_releases_outlined,
                "What's new",
                'The latest changes in OneSpace',
                () => WhatsNew.show(context),
              ),
              const Divider(height: 1, indent: 70),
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
          icon: const Icon(Icons.logout),
          label: Text(tr(context, 'signOut')),
        ),
        const SizedBox(height: 4),
        Center(
          child: TextButton.icon(
            onPressed: () => showTroubleshooting(context),
            icon: const Icon(Icons.speed_outlined, size: 18),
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
    return Material(
      color: c.surface,
      clipBehavior: Clip.antiAlias,
      borderRadius: BorderRadius.circular(26),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Stack(
            children: [
              SizedBox(
                height: 128,
                child: Horizon(
                  palette: OneSpaceAppearance.instance.palette,
                  dark: theme.brightness == Brightness.dark,
                ),
              ),
              PositionedDirectional(
                top: 10,
                end: 10,
                child: IconButton.filled(
                  style: IconButton.styleFrom(
                    backgroundColor: c.surface,
                    foregroundColor: c.primary,
                  ),
                  tooltip: tt('Edit profile'),
                  onPressed: onEdit,
                  icon: const Icon(Icons.edit_outlined, size: 20),
                ),
              ),
              Padding(
                padding: const EdgeInsetsDirectional.fromSTEB(17, 85, 17, 0),
                child: CircleAvatar(
                  radius: 40,
                  backgroundColor: c.surface,
                  child: CircleAvatar(
                    radius: 36,
                    backgroundColor: c.primaryContainer,
                    child: initial.isEmpty
                        ? Icon(
                            Icons.person_outline,
                            color: c.onPrimaryContainer,
                          )
                        : Text(
                            initial,
                            style: theme.textTheme.headlineMedium?.copyWith(
                              color: c.onPrimaryContainer,
                              fontFamily: OneSpacePhrases.arabic
                                  ? null
                                  : 'Editorial',
                            ),
                          ),
                  ),
                ),
              ),
            ],
          ),
          Padding(
            padding: const EdgeInsetsDirectional.fromSTEB(20, 3, 20, 18),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  name.isEmpty ? tr(context, 'profile') : name,
                  style: theme.textTheme.headlineMedium?.copyWith(
                    fontWeight: FontWeight.w700,
                    fontFamily: OneSpacePhrases.arabic ? null : 'Editorial',
                  ),
                ),
                if (email.isNotEmpty && email != name)
                  Text(
                    email,
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: c.onSurfaceVariant,
                    ),
                    textDirection: TextDirection.ltr,
                  ),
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
                            Icon(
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
        ],
      ),
    );
  }
}
