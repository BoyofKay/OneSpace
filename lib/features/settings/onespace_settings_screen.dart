import '../profile/account_surfaces.dart';

import 'package:material_ui/material_ui.dart';

import '../profile/profile_settings_screen.dart';
import '../connect/partner_gestures_screen.dart';
import '../../core/current_space_cache.dart';
import '../hubs/section_hubs.dart';
import 'personal_days_off_screen.dart';
import '../../l10n/onespace_strings.dart';
import '../../theme/appearance_settings_screen.dart';
import '../../core/weather_unit_preference.dart';
import '../calendar/holiday_sources_panel.dart';
import '../../core/app_env.dart';
import '../calendar/account_holiday_countries.dart';
import 'special_dates.dart';
import '../../core/phone_calendar_sync.dart';

import 'package:onespace/l10n/phrases.dart';

import '../../core/usage_events.dart';

/// Central configuration hub, distinct from personal profile details.
class OneSpaceSettingsScreen extends StatelessWidget {
  const OneSpaceSettingsScreen({super.key});

  void _open(BuildContext context, String title, Widget child) {
    Navigator.of(context).push<void>(
      MaterialPageRoute<void>(
        builder: (_) => Scaffold(
          appBar: AppBar(title: Text(tt(title))),
          body: SafeArea(child: child),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: Text(tt('Settings'))),
    body: SafeArea(
      child: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          AccountSectionTitle(tt('Our relationship')),
          Material(
            type: MaterialType.transparency,
            child: ListTile(
              leading: const AccountGlyph(Icons.favorite_border),
              title: Text(tt('Living arrangement & meeting dates')),
              subtitle: Text(tt('Together or apart, last visit, next reunion')),
              trailing: const Icon(Icons.arrow_forward_ios_rounded, size: 15),
              onTap: () => _open(
                context,
                'Our relationship',
                const SingleChildScrollView(child: RelationshipSettings()),
              ),
            ),
          ),
          const SizedBox(height: 16),
          AccountSectionTitle(tt('My preferences')),
          Material(
            type: MaterialType.transparency,
            child: ListTile(
              leading: const AccountGlyph(Icons.palette_outlined),
              title: Text(tr(context, 'themeSettings')),
              subtitle: Text(
                OneSpacePhrases.lang == 'ar'
                    ? 'الألوان والخلفية والوضع الداكن'
                    : 'Colors, background and dark mode',
              ),
              trailing: const Icon(Icons.arrow_forward_ios_rounded, size: 15),
              onTap: () => Navigator.of(context).push<void>(
                MaterialPageRoute<void>(
                  builder: (_) => const AppearanceSettingsScreen(),
                ),
              ),
            ),
          ),
          Material(
            type: MaterialType.transparency,
            child: Column(
              children: [
                ListTile(
                  leading: const AccountGlyph(Icons.badge_outlined),
                  title: Text(tt('Preferred names & labels')),
                  subtitle: Text(tt('Manage the names used for your partner')),
                  trailing: const Icon(
                    Icons.arrow_forward_ios_rounded,
                    size: 15,
                  ),
                  onTap: () => _open(
                    context,
                    'Personalization',
                    const ProfileSettingsScreen(
                      settingsOnly: true,
                      section: 'labels',
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),
          AccountSectionTitle(tt('Daily schedule')),
          Material(
            type: MaterialType.transparency,
            child: Column(
              children: [
                ListTile(
                  leading: const AccountGlyph(Icons.access_time_outlined),
                  title: Text(tt('Working hours & sleep')),
                  subtitle: Text(
                    tt('Set days, hours and quiet-time preferences'),
                  ),
                  trailing: const Icon(
                    Icons.arrow_forward_ios_rounded,
                    size: 15,
                  ),
                  onTap: () => _open(
                    context,
                    'Daily schedule',
                    const ProfileSettingsScreen(
                      settingsOnly: true,
                      section: 'schedule',
                    ),
                  ),
                ),
                const Divider(height: 1, indent: 70),
                ListTile(
                  leading: const AccountGlyph(Icons.event_available_outlined),
                  title: Text(tt('Days off & sleep exceptions')),
                  subtitle: Text(
                    tt(
                      'Share days off on our calendar; adjust bedtime and wake-up',
                    ),
                  ),
                  trailing: const Icon(
                    Icons.arrow_forward_ios_rounded,
                    size: 15,
                  ),
                  onTap: () => Navigator.of(context).push<void>(
                    MaterialPageRoute<void>(
                      builder: (_) => const PersonalDaysOffScreen(),
                    ),
                  ),
                ),
                const Divider(height: 1, indent: 70),
                ListTile(
                  leading: const AccountGlyph(Icons.public_outlined),
                  title: Text(tt('Regional holidays')),
                  subtitle: Text(
                    tt('Choose the countries whose holidays you see'),
                  ),
                  trailing: const Icon(
                    Icons.arrow_forward_ios_rounded,
                    size: 15,
                  ),
                  onTap: () => Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (_) => const _HolidayPreferencesScreen(),
                    ),
                  ),
                ),
                const Divider(height: 1, indent: 70),
                ListTile(
                  leading: const AccountGlyph(Icons.celebration_outlined),
                  title: Text(tt('Birthdays, anniversary & special dates')),
                  subtitle: Text(
                    tt(
                      'Your birthday, your partner\'s, your anniversary and your own dates',
                    ),
                  ),
                  trailing: const Icon(
                    Icons.arrow_forward_ios_rounded,
                    size: 15,
                  ),
                  onTap: () => Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (_) => const SpecialDatesScreen(),
                    ),
                  ),
                ),
                const Divider(height: 1, indent: 70),
                // R74: one-way export to the phone's calendar app.
                ListTile(
                  leading: const AccountGlyph(Icons.event_available_outlined),
                  title: Text(tt('Show in my phone calendar')),
                  subtitle: Text(
                    tt(
                      'Events, trips and special dates in Google, Samsung or iPhone calendar',
                    ),
                  ),
                  trailing: const Icon(
                    Icons.arrow_forward_ios_rounded,
                    size: 15,
                  ),
                  onTap: () => Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (_) => const PhoneCalendarSettingsScreen(),
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),
          AccountSectionTitle(tt('Weather')),
          Material(
            type: MaterialType.transparency,
            child: Column(
              children: [
                _WeatherUnitsTile(),
                const Divider(height: 1, indent: 70),
                ListTile(
                  leading: const AccountGlyph(Icons.cloud_outlined),
                  title: Text(tt('Weather city')),
                  subtitle: Text(
                    tt(
                      'Choose your city; use the phone time zone automatically',
                    ),
                  ),
                  trailing: const Icon(
                    Icons.arrow_forward_ios_rounded,
                    size: 15,
                  ),
                  onTap: () => _open(
                    context,
                    'Weather city',
                    const ProfileSettingsScreen(
                      settingsOnly: true,
                      section: 'weather',
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          AccountSectionTitle(tt('Affection & notifications')),
          Material(
            type: MaterialType.transparency,
            child: Column(
              children: [
                ListTile(
                  leading: const AccountGlyph(
                    Icons.volunteer_activism_outlined,
                  ),
                  title: Text(tt('My love gestures')),
                  subtitle: Text(tt('Manage my gesture types and messages')),
                  trailing: const Icon(
                    Icons.arrow_forward_ios_rounded,
                    size: 15,
                  ),
                  onTap: () => Navigator.of(context).push<void>(
                    MaterialPageRoute<void>(
                      builder: (_) =>
                          const PartnerGesturesScreen(manageOnly: true),
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          AccountSectionTitle(tt('Privacy')),
          // D78: usage statistics — event names and times only, never content.
          Material(
            type: MaterialType.transparency,
            child: ValueListenableBuilder<bool>(
              valueListenable: UsageEvents.instance.enabled,
              builder: (context, on, _) => SwitchListTile(
                secondary: const Icon(Icons.insights_outlined),
                title: Text(tt('Share usage statistics')),
                subtitle: Text(
                  tt(
                    'Which tabs you open, how long the app is open and notification taps. Never your content.',
                  ),
                ),
                value: on,
                onChanged: (v) => UsageEvents.instance.setEnabled(v),
              ),
            ),
          ),
        ],
      ),
    ),
  );
}

class _WeatherUnitsTile extends StatelessWidget {
  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: WeatherUnitPreference.instance,
    builder: (context, _) {
      final prefs = WeatherUnitPreference.instance;
      return ListTile(
        leading: const AccountGlyph(Icons.thermostat_outlined),
        title: Text(tt('Weather temperature')),
        subtitle: Text(
          tt(
            prefs.fahrenheit
                ? tt('US · Fahrenheit (°F)')
                : tt('Metric · Celsius (°C)'),
          ),
        ),
        trailing: PopupMenuButton<bool>(
          tooltip: tt('Change temperature unit'),
          onSelected: (v) => prefs.setFahrenheit(v),
          itemBuilder: (_) => [
            PopupMenuItem(value: false, child: Text(tt('Metric · °C'))),
            PopupMenuItem(value: true, child: Text(tt('US · °F'))),
          ],
        ),
      );
    },
  );
}

class _HolidayPreferencesScreen extends StatefulWidget {
  const _HolidayPreferencesScreen();
  @override
  State<_HolidayPreferencesScreen> createState() =>
      _HolidayPreferencesScreenState();
}

class _HolidayPreferencesScreenState extends State<_HolidayPreferencesScreen> {
  String? space;
  bool loading = true;
  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final id = await CurrentSpaceCache.instance.get();
    if (mounted) {
      setState(() {
        space = id;
        loading = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: Text(tt('Regional holidays'))),
    body: SafeArea(
      child: ListView(
        padding: const EdgeInsets.all(18),
        children: [
          if (!OneSpaceEnv.usesLegacyBackend)
            const AccountHolidayCountriesPanel()
          else ...[
            Text(tt('Choose the countries in our shared calendar.')),
            const SizedBox(height: 12),
            if (loading)
              const LinearProgressIndicator()
            else if (space == null)
              Text(tt('Connect your shared space first.'))
            else
              HolidaySourcesPanel(spaceId: space!, onChanged: () {}),
          ],
        ],
      ),
    ),
  );
}
