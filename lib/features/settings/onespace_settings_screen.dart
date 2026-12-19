import 'package:onespace/theme/space_icon.dart';
import 'package:onespace/theme/scene.dart';

import '../profile/change_password_screen.dart';
import 'account_data_screen.dart';
import '../spaces/my_space_screen.dart';
import '../../theme/onespace_appearance.dart';
import '../../theme/space_look.dart';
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
class OneSpaceSettingsScreen extends StatefulWidget {
  const OneSpaceSettingsScreen({super.key});
  @override
  State<OneSpaceSettingsScreen> createState() => _SettingsState();
}

class _SettingsState extends State<OneSpaceSettingsScreen> {
  final search = TextEditingController();
  int? _focusGroup;
  @override
  void dispose() {
    search.dispose();
    super.dispose();
  }

  void push(Widget screen) {
    FocusManager.instance.primaryFocus?.unfocus();
    Navigator.of(context)
        .push<void>(MaterialPageRoute<void>(builder: (_) => screen))
        .then((_) {
          if (mounted && screen is AppearanceSettingsScreen) setState(() {});
        });
  }

  void page(String title, Widget child) => push(
    Scaffold(
      appBar: AppBar(title: Text(tt(title))),
      body: SafeArea(child: child),
    ),
  );
  void preference(String title, String section) =>
      page(title, ProfileSettingsScreen(settingsOnly: true, section: section));
  @override
  Widget build(BuildContext context) {
    final query = search.text.trim().toLowerCase();
    final theme = Theme.of(context);
    final groups = <Widget>[];
    final headings = <String>[];
    void group(String title, List<(String, Widget)> entries) {
      final index = headings.length;
      headings.add(title);
      if (query.isEmpty && _focusGroup != null && _focusGroup != index) return;
      final results = entries
          .where((entry) => '$title ${entry.$1}'.toLowerCase().contains(query))
          .toList();
      if (results.isEmpty) return;
      groups.add(AccountSectionTitle(title));
      groups.add(
        AccountPanel(
          padding: EdgeInsets.zero,
          child: Column(
            children: [
              for (final (i, entry) in results.indexed) ...[
                if (i > 0) const Divider(height: 1, indent: 72, endIndent: 18),
                entry.$2,
              ],
            ],
          ),
        ),
      );
      groups.add(const SizedBox(height: 14));
    }

    (String, Widget) item(
      IconData icon,
      String title,
      VoidCallback onTap, {
      String? hint,
      String? tags,
    }) => (
      '$title ${hint ?? ""} ${tags ?? ""}',
      ListTile(
        leading: AccountGlyph(
          icon,
          tone: switch (headings.length) {
            1 => theme.colorScheme.tertiary,
            2 => theme.colorScheme.secondary,
            _ => theme.colorScheme.primary,
          },
        ),
        title: Text(title),
        subtitle: hint == null ? null : Text(hint),
        contentPadding: const EdgeInsetsDirectional.fromSTEB(18, 4, 12, 4),
        trailing: const SpaceIcon(Icons.chevron_right_rounded, size: 21),
        onTap: onTap,
      ),
    );
    group(tt('Personal'), [
      item(
        Icons.palette_outlined,
        tr(context, 'themeSettings'),
        () => push(const AppearanceSettingsScreen()),
        hint: SpaceLook.current.label(OneSpacePhrases.arabic),
        tags: [
          tt('Colors, background and dark mode'),
          tt('Seasons'),
          tr(context, 'themeBrightness'),
          for (final look in [
            ...SpaceLook.everyday,
            ...SpaceLook.special,
            SpaceLook.automatic(SpaceLook.everyday.first),
          ])
            look.label(OneSpacePhrases.arabic),
          for (final p in OneSpacePalette.values)
            AppearanceSettingsScreen.paletteLabel(context, p),
          for (final b in BackgroundStyle.values)
            tt(OneSpaceAppearance.backgroundName(b)),
        ].join(' '),
      ),
      item(
        Icons.language_rounded,
        tt('Language and currency'),
        () => preference('Language and currency', 'language'),
        tags: tt('Preferred currency'),
      ),
    ]);
    group(tt('Our relationship'), [
      item(
        Icons.favorite_border,
        tt('Living arrangement & meeting dates'),
        () => page(
          'Our relationship',
          const SingleChildScrollView(child: RelationshipSettings()),
        ),
        tags: tt('Together or apart, last visit, next reunion'),
      ),
      item(
        Icons.badge_outlined,
        tt('Preferred names & labels'),
        () => preference('Personalization', 'labels'),
        tags: tt('Manage the names used for your partner'),
      ),
      item(
        Icons.volunteer_activism_outlined,
        tt('My love gestures'),
        () => push(const PartnerGesturesScreen(manageOnly: true)),
        tags: tt('Manage my gesture types and messages'),
      ),
      item(
        Icons.cake_outlined,
        tt('Birthdays, anniversary & special dates'),
        () => push(const SpecialDatesScreen()),
      ),
    ]);
    group(tt('Daily schedule'), [
      item(
        Icons.bedtime_outlined,
        tt('Working hours & sleep'),
        () => preference('Daily schedule', 'schedule'),
        tags: tt('Set days, hours and quiet-time preferences'),
      ),
      item(
        Icons.event_available_outlined,
        tt('Days off & sleep exceptions'),
        () => push(const PersonalDaysOffScreen()),
      ),
      item(
        Icons.public_outlined,
        tt('Regional holidays'),
        () => push(const _HolidayPreferencesScreen()),
        tags: tt('Choose the countries whose holidays you see'),
      ),
      item(
        Icons.calendar_month_outlined,
        tt('Show in my phone calendar'),
        () => push(const PhoneCalendarSettingsScreen()),
        tags: tt(
          'Events, trips and special dates in Google, Samsung or iPhone calendar',
        ),
      ),
    ]);
    group(tt('Weather'), [
      item(
        Icons.cloud_outlined,
        tt('Weather city'),
        () => preference('Weather city', 'weather'),
        tags: tt('Choose your city; use the phone time zone automatically'),
      ),
      (
        '${tt('Weather temperature')} ${tt('Metric · Celsius (°C)')} ${tt('US · Fahrenheit (°F)')}',
        _WeatherUnitsTile(),
      ),
    ]);
    group(tt('My account'), [
      item(
        Icons.people_outline,
        tt('My Space'),
        () => push(const MySpaceScreen()),
        tags: tt('Your partner and space membership'),
      ),
      item(
        Icons.lock_outline,
        tt('Change password'),
        () => push(const ChangePasswordScreen()),
      ),
      item(
        Icons.shield_outlined,
        tt('Your data and account'),
        () => push(const AccountDataScreen()),
        tags: tt('Download my data · Delete my account'),
      ),
    ]);
    group(tt('Privacy'), [
      (
        tt('Share usage statistics'),
        ValueListenableBuilder<bool>(
          valueListenable: UsageEvents.instance.enabled,
          builder: (context, on, _) => SwitchListTile(
            secondary: const AccountGlyph(Icons.insights_outlined),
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
    ]);
    return Scaffold(
      appBar: AppBar(
        title: Text(tt('Settings')),
        backgroundColor: Colors.transparent,
      ),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 720),
            child: ListView(
              keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
              padding: const EdgeInsets.fromLTRB(18, 6, 18, 36),
              children: [
                AccountOrbit(
                  child: Padding(
                    padding: const EdgeInsetsDirectional.fromSTEB(
                      15,
                      5,
                      15,
                      15,
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        AccountSectionTitle(
                          OneSpacePhrases.arabic
                              ? 'تفضيلاتك'
                              : 'Your preferences',
                        ),
                        TextField(
                          key: const Key('settingsSearch'),
                          controller: search,
                          onChanged: (_) => setState(() {
                            _focusGroup = null;
                          }),
                          textInputAction: TextInputAction.search,
                          decoration: InputDecoration(
                            hintText: tt('Search settings'),
                            prefixIcon: const SpaceIcon(Icons.search_rounded),
                            suffixIcon: search.text.isEmpty
                                ? null
                                : IconButton(
                                    tooltip: MaterialLocalizations.of(context)
                                        .clearButtonTooltip,
                                    onPressed: () => setState(search.clear),
                                    icon: const SpaceIcon(Icons.close_rounded),
                                  ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 10),
                if (query.isEmpty)
                  SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: Row(
                      children: [
                        ChoiceChip(
                          side: BorderSide.none,
                          backgroundColor: Colors.transparent,
                          shape: const StadiumBorder(),
                          label: Text(OneSpacePhrases.arabic ? 'الكل' : 'All'),
                          selected: _focusGroup == null,
                          onSelected: (_) => setState(() => _focusGroup = null),
                        ),
                        for (final (index, title) in headings.indexed) ...[
                          const SizedBox(width: 7),
                          ChoiceChip(
                            side: BorderSide.none,
                            backgroundColor: Colors.transparent,
                            shape: const StadiumBorder(),
                            label: Text(title),
                            selected: _focusGroup == index,
                            onSelected: (on) =>
                                setState(() => _focusGroup = on ? index : null),
                          ),
                        ],
                      ],
                    ),
                  ),
                if (groups.isEmpty)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 38),
                    child: Text(
                      tt('No matching settings'),
                      textAlign: TextAlign.center,
                    ),
                  ),
                ...groups,
              ],
            ),
          ),
        ),
      ),
    );
  }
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
          SceneHeader(
            title: tt('Choose the countries whose holidays you see'),
            icon: Icons.public_outlined,
            mode: SceneMode.travel,
          ),
          const SizedBox(height: 14),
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
