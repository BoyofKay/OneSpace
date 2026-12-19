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
    void editProfile() =>
        _open(_page(tr(context, 'profile'), const ProfileSettingsScreen()));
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
      subtitle: Text(tt(subtitle)),
      trailing: const Icon(Icons.arrow_forward_ios_rounded, size: 15),
      onTap: onTap,
    );
    return ListView(
      padding: const EdgeInsetsDirectional.fromSTEB(16, 16, 16, 32),
      children: [
        AccountCover(
          title: name.isEmpty ? tr(context, 'profile') : name,
          detail: name == email ? null : email,
          emblem: Row(
            children: [
              CircleAvatar(
                radius: 32,
                backgroundColor: theme.colorScheme.primaryContainer,
                child: Text(
                  name.trim().isEmpty
                      ? '·'
                      : name.trim().characters.first.toUpperCase(),
                  style: theme.textTheme.headlineSmall?.copyWith(
                    color: theme.colorScheme.onPrimaryContainer,
                    fontFamily: OneSpacePhrases.arabic ? null : 'Editorial',
                    fontStyle: OneSpacePhrases.arabic
                        ? FontStyle.normal
                        : FontStyle.italic,
                  ),
                ),
              ),
              const Spacer(),
              IconButton.filledTonal(
                tooltip: tr(context, 'profile'),
                icon: const Icon(Icons.edit_outlined),
                onPressed: editProfile,
              ),
            ],
          ),
          footer: founder
              ? Align(
                  alignment: AlignmentDirectional.centerStart,
                  child: DecoratedBox(
                    key: const Key('founderBadge'),
                    decoration: BoxDecoration(
                      color: const Color(0xfff8d9e0),
                      borderRadius: BorderRadius.circular(99),
                    ),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 6,
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Icon(
                            Icons.workspace_premium_outlined,
                            size: 18,
                            color: Color(0xff482037),
                          ),
                          const SizedBox(width: 5),
                          Flexible(
                            child: Text(
                              tt('Founder Member'),
                              style: theme.textTheme.labelMedium?.copyWith(
                                color: const Color(0xff482037),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                )
              : null,
        ),
        const SizedBox(height: 22),
        LayoutBuilder(
          builder: (context, box) {
            final horizontal =
                box.maxWidth >= 300 &&
                MediaQuery.textScalerOf(context).scale(16) < 23;
            final settings = AccountShortcut(
              icon: Icons.settings_outlined,
              title: tt('Settings'),
              onTap: preferences,
            );
            final locale = AccountShortcut(
              icon: Icons.translate,
              title: tt('Language and currency'),
              onTap: language,
            );
            if (!horizontal)
              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [settings, const SizedBox(height: 10), locale],
              );
            return IntrinsicHeight(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Expanded(child: settings),
                  const SizedBox(width: 12),
                  Expanded(child: locale),
                ],
              ),
            );
          },
        ),
        const SizedBox(height: 12),
        Material(
          type: MaterialType.transparency,
          child: Column(
            children: [
              tile(
                Icons.person_outline,
                tr(context, 'profile'),
                'Name, partner and password',
                editProfile,
              ),
              const Divider(indent: 70),
              tile(
                Icons.shield_outlined,
                'Your data and account',
                'Download my data · Delete my account',
                () => _open(const AccountDataScreen()),
              ),
            ],
          ),
        ),
        const SizedBox(height: 18),
        AccountSectionTitle(tt('Help and support')),
        Material(
          type: MaterialType.transparency,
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
