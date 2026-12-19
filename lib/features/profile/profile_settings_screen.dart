import 'package:onespace/theme/space_icon.dart';

import 'account_surfaces.dart';

import 'package:material_ui/material_ui.dart';
import 'package:onespace/core/world_currencies.dart';

import 'change_password_screen.dart';
import '../spaces/my_space_screen.dart';

import 'package:supabase_flutter/supabase_flutter.dart';

import '../../l10n/onespace_locale_controller.dart';
import '../../core/preferred_currency.dart';
import '../../core/form_kit.dart';
import '../../l10n/onespace_strings.dart';
import '../../core/device_time_zone.dart';
import '../../core/device_weather_service.dart';
import '../../core/shared_weather.dart';
import '../../core/weather_city_picker.dart';

import 'package:onespace/l10n/phrases.dart';

/// Personal settings belong to an individual account, not to the shared space.
class ProfileSettingsScreen extends StatefulWidget {
  const ProfileSettingsScreen({
    super.key,
    this.settingsOnly = false,
    this.section = 'labels',
  });
  final bool settingsOnly;
  final String section;

  Map<String, dynamic> profileFields(Map<String, dynamic> values) {
    final allowed = !settingsOnly
        ? const ['display_name']
        : switch (section) {
            'language' => const ['locale', 'preferred_currency'],
            'labels' => const ['partner_label', 'partner_labels'],
            'schedule' => const [
              'work_start_local',
              'work_end_local',
              'sleep_start_local',
              'sleep_end_local',
              'work_days',
            ],
            _ => const <String>[],
          };
    return {
      for (final key in allowed)
        if (values.containsKey(key)) key: values[key],
    };
  }

  @override
  State<ProfileSettingsScreen> createState() => _ProfileSettingsScreenState();
}

class _ProfileSettingsScreenState extends State<ProfileSettingsScreen> {
  final _client = Supabase.instance.client;
  final _name = TextEditingController();
  bool _loading = true;
  bool _loaded = false;
  bool _saving = false;
  String _language = 'en';
  String _currency = 'USD';
  String? _timeZone;
  bool _shareCityWeather = false;
  bool _weatherBusy = false;
  String? _city;
  num? _temperature;
  int? _weatherCode;
  num? _high, _low, _rain;
  String? _error;
  String? _status;
  final _partnerLabel = TextEditingController();
  final _labelEntry = TextEditingController();
  List<String> _partnerLabels = [];
  TimeOfDay? _workStart, _workEnd, _bedTime, _wakeTime;
  Set<int> _workDays = {7, 1, 2, 3, 4};

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _name.dispose();
    _partnerLabel.dispose();
    _labelEntry.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final id = _client.auth.currentUser!.id;
      final profile = await _client
          .from('profiles')
          .select(
            'display_name,locale,preferred_currency,time_zone,city_weather_shared,city_name,temperature_c,weather_code,weather_high_c,weather_low_c,weather_rain_pct,partner_label,partner_labels,work_start_local,work_end_local,sleep_start_local,sleep_end_local,work_days',
          )
          .eq('id', id)
          .single();
      if (!mounted) return;
      setState(() {
        _name.text = (profile['display_name'] as String?) ?? '';
        _partnerLabel.text = profile['partner_label']?.toString() ?? '';
        _partnerLabels = [
          for (final item
              in (profile['partner_labels'] as List<dynamic>? ?? const []))
            item.toString(),
        ];
        _workStart = _parseTime(profile['work_start_local']);
        _workEnd = _parseTime(profile['work_end_local']);
        _bedTime = _parseTime(profile['sleep_start_local']);
        _wakeTime = _parseTime(profile['sleep_end_local']);
        _workDays = {
          for (final day
              in (profile['work_days'] as List<dynamic>? ?? const []))
            if (day is num) day.toInt(),
        };
        _language = (profile['locale'] as String?) ?? 'en';
        _currency =
            (profile['preferred_currency'] as String?) ??
            PreferredCurrency.code;
        _timeZone = profile['time_zone']?.toString();
        _shareCityWeather = profile['city_weather_shared'] == true;
        _city = profile['city_name']?.toString();
        _temperature = profile['temperature_c'] as num?;
        _weatherCode = (profile['weather_code'] as num?)?.toInt();
        _high = profile['weather_high_c'] as num?;
        _low = profile['weather_low_c'] as num?;
        _loaded = true;
        _rain = profile['weather_rain_pct'] as num?;
      });
      final zone = await DeviceTimeZone.sync(_client, storedZone: _timeZone);
      if (mounted && zone != null) setState(() => _timeZone = zone);
    } on PostgrestException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } catch (_) {
      if (mounted) setState(() => _error = 'Unable to load your settings.');
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  TimeOfDay? _parseTime(Object? value) {
    final parts = value?.toString().split(':');
    if (parts == null || parts.length < 2) return null;
    final h = int.tryParse(parts[0]);
    final m = int.tryParse(parts[1]);
    if (h == null || m == null) return null;
    return TimeOfDay(hour: h, minute: m);
  }

  String? _formatTime(TimeOfDay? t) {
    if (t == null) return null;
    final h = t.hour.toString().padLeft(2, '0');
    final m = t.minute.toString().padLeft(2, '0');
    return '$h:$m:00';
  }

  Future<void> _chooseTime(String kind) async {
    final chosen = await showTimePicker(
      context: context,
      initialTime:
          switch (kind) {
            'start' => _workStart,
            'end' => _workEnd,
            'bed' => _bedTime,
            _ => _wakeTime,
          } ??
          const TimeOfDay(hour: 9, minute: 0),
    );
    if (chosen == null || !mounted) return;
    setState(() {
      if (kind == 'start') {
        _workStart = chosen;
      } else if (kind == 'end') {
        _workEnd = chosen;
      } else if (kind == 'bed') {
        _bedTime = chosen;
      } else {
        _wakeTime = chosen;
      }
    });
  }

  Widget _timeRow(String label, String kind, TimeOfDay? value) => ListTile(
    contentPadding: EdgeInsets.zero,
    leading: AccountGlyph(switch (kind) {
      'start' => Icons.work_outline,
      'end' => Icons.home_outlined,
      'bed' => Icons.bedtime_outlined,
      _ => Icons.wb_sunny_outlined,
    }),
    title: Text(tt(label)),
    subtitle: Text(
      value?.format(context) ?? tt('Not set'),
      style: Theme.of(context).textTheme.titleMedium
          ?.copyWith(color: Theme.of(context).colorScheme.primary),
    ),
    trailing: const SpaceIcon(Icons.chevron_right_rounded),
    onTap: () => _chooseTime(kind),
  );

  Future<void> _chooseWeatherCity() async {
    final selected = await showModalBottomSheet<WeatherCity>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (_) => const WeatherCityPicker(),
    );
    if (selected == null || !mounted) return;
    setState(() {
      _weatherBusy = true;
      _error = null;
      _status = null;
    });
    try {
      final weather = await DeviceWeatherService.selectCity(_client, selected);
      if (!mounted) return;
      setState(() {
        _city = selected.label;
        _shareCityWeather = true;
        _temperature = weather.current.temperatureC;
        _weatherCode = weather.current.code;
        _high = weather.high;
        _low = weather.low;
        _rain = weather.rainPct;
        _status = 'Monitoring ${selected.label}. Shared with your partner.';
      });
    } catch (_) {
      if (mounted) {
        setState(
          () => _error = tt(
            'Unable to save this city or load its '
            'weather. Please retry.',
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _weatherBusy = false);
    }
  }

  Future<void> _stopWeatherSharing() async {
    if (_weatherBusy) return;
    setState(() {
      _weatherBusy = true;
      _error = null;
      _status = null;
    });
    try {
      await DeviceWeatherService.disable(_client);
      if (mounted) {
        setState(() {
          _shareCityWeather = false;
          _city = null;
          _temperature = null;
          _weatherCode = null;
          _high = null;
          _low = null;
          _rain = null;
          _status = 'Weather sharing stopped and saved city cleared.';
        });
      }
    } catch (_) {
      if (mounted) {
        setState(() => _error = 'Could not stop sharing. Try again.');
      }
    } finally {
      if (mounted) setState(() => _weatherBusy = false);
    }
  }

  Future<void> _save() async {
    final name = _name.text.trim();
    if (!widget.settingsOnly && (name.isEmpty || name.length > 80)) {
      setState(() => _error = 'Your display name must be 1–80 characters.');
      return;
    }
    setState(() {
      _saving = true;
      _error = null;
      _status = null;
    });
    try {
      // Only save the fields shown here. Other preferences may have changed on a second device.
      final fields = widget.profileFields({
        'display_name': name,
        'locale': _language,
        'preferred_currency': _currency,
        'partner_label': _partnerLabel.text.trim().isEmpty
            ? null
            : _partnerLabel.text.trim(),
        'partner_labels': _partnerLabels,
        'work_start_local': _formatTime(_workStart),
        'work_end_local': _formatTime(_workEnd),
        'sleep_start_local': _formatTime(_bedTime),
        'sleep_end_local': _formatTime(_wakeTime),
        'work_days': _workDays.toList()..sort(),
      });
      if (fields.isEmpty) return;
      await _client
          .from('profiles')
          .update(fields)
          .eq('id', _client.auth.currentUser!.id);
      if (widget.settingsOnly && widget.section == 'language') {
        OneSpaceLocaleController.instance.selectLanguage(_language);
        await PreferredCurrency.save(_currency);
      }
      if (mounted) setState(() => _status = tr(context, 'profileSaved'));
    } on PostgrestException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } catch (_) {
      if (mounted) setState(() => _error = 'Unable to save your profile.');
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  void _changePassword() {
    Navigator.of(context).push<void>(
      MaterialPageRoute<void>(builder: (_) => const ChangePasswordScreen()),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) {
      return const Center(child: CircularProgressIndicator());
    }
    if (!_loaded) {
      return Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(tt('Unable to load your settings.')),
              const SizedBox(height: 16),
              FilledButton.icon(
                icon: const SpaceIcon(Icons.refresh),
                onPressed: () {
                  setState(() {
                    _loading = true;
                    _error = null;
                  });
                  _load();
                },
                label: Text(tt('Retry')),
              ),
            ],
          ),
        ),
      );
    }
    return ListView(
      keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
      padding: const EdgeInsets.all(20),
      children: [
        if (!widget.settingsOnly) ...[
          ValueListenableBuilder<TextEditingValue>(
            valueListenable: _name,
            builder: (context, value, _) => AccountCover(
              title: value.text.trim().isEmpty
                  ? tt('My profile')
                  : value.text.trim(),
              detail: _client.auth.currentUser?.email ?? tt('Signed in'),
              emblem: const AccountGlyph(Icons.person_outline, inverted: true),
            ),
          ),
          const SizedBox(height: 16),
          TextField(
            controller: _name,
            maxLength: 80,
            textCapitalization: TextCapitalization.words,
            decoration: InputDecoration(
              labelText: tr(context, 'yourName'),
              prefixIcon: const SpaceIcon(Icons.person_outline_rounded),
            ),
          ),
          const SizedBox(height: 10),
        ],
        if (widget.settingsOnly) ...[
          AccountCover(
            emblem: AccountGlyph(switch (widget.section) {
              'labels' => Icons.favorite_outline_rounded,
              'schedule' => Icons.bedtime_outlined,
              'language' => Icons.translate_rounded,
              _ => Icons.cloud_outlined,
            }, inverted: true),
            title: tt(
              widget.section == 'labels'
                  ? 'Preferred names'
                  : widget.section == 'schedule'
                  ? 'Schedule & days off'
                  : widget.section == 'language'
                  ? 'Language and currency'
                  : 'Weather city',
            ),
            detail: tt(
              'These settings belong to your account. '
              'Your partner can choose different preferences.',
            ),
          ),
          const SizedBox(height: 16),
          if (widget.section == 'language') ...[
            AccountSectionTitle(tr(context, 'language')),
            Wrap(
              spacing: 9,
              runSpacing: 7,
              children: [
                for (final (code, label) in [
                  ('en', tt('English')),
                  ('ar', tt('العربية (Arabic)')),
                ])
                  ChoiceChip(
                    side: BorderSide.none,
                    backgroundColor: Colors.transparent,
                    shape: const StadiumBorder(),
                    selected: _language == code,
                    label: Text(label),
                    onSelected: (_) => setState(() => _language = code),
                  ),
              ],
            ),
            const SizedBox(height: 16),
            // R69: the currency every money field starts with.
            // 26 Nov 2026: every world currency, searchable (was 15 regional choices).
            ChoicePickerField<String>(
              key: ValueKey('currency-$_currency'),
              label: tt('Preferred currency'),
              icon: Icons.payments_outlined,
              options: PreferredCurrency.choices(OneSpacePhrases.lang),
              selected: worldCurrencies.containsKey(_currency)
                  ? _currency
                  : null,
              onSelected: (value) {
                if (value != null) setState(() => _currency = value);
              },
            ),
            Padding(
              padding: const EdgeInsets.only(top: 4, left: 12),
              child: Text(
                tt('Budgets, prices and costs start with this currency.'),
                style: Theme.of(context).textTheme.bodySmall,
              ),
            ),
            const SizedBox(height: 12),
          ],
          if (widget.section == 'labels') ...[
            TextField(
              controller: _partnerLabel,
              maxLength: 60,
              decoration: InputDecoration(
                labelText: tt('Preferred name for partner'),
                prefixIcon: const SpaceIcon(Icons.favorite_border),
              ),
            ),
            AccountSectionTitle(tt('Personal names for your partner')),
            Text(
              tt(
                'OneSpace can vary these affectionate names when greeting you.',
              ),
              style: Theme.of(context).textTheme.bodySmall,
            ),
            Wrap(
              spacing: 6,
              runSpacing: 4,
              children: [
                for (final label in _partnerLabels)
                  InputChip(
                    side: BorderSide.none,
                    backgroundColor: Theme.of(context).colorScheme.primary
                        .withValues(alpha: .08),
                    shape: const StadiumBorder(),
                    label: Text(tt(label)),
                    onDeleted: () =>
                        setState(() => _partnerLabels.remove(label)),
                  ),
              ],
            ),
            Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _labelEntry,
                    maxLength: 60,
                    decoration: InputDecoration(
                      hintText: tt('e.g. My sunshine'),
                      counterText: '',
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                IconButton.filledTonal(
                  icon: const SpaceIcon(Icons.add_rounded),
                  tooltip: tt('Add a preferred name'),
                  onPressed: () {
                    final value = _labelEntry.text.trim();
                    if (value.isEmpty || _partnerLabels.length >= 15) return;
                    if (!_partnerLabels.any(
                      (v) => v.toLowerCase() == value.toLowerCase(),
                    )) {
                      setState(() => _partnerLabels.add(value));
                    }
                    _labelEntry.clear();
                  },
                ),
              ],
            ),
            const SizedBox(height: 12),
          ],
          if (widget.section == 'schedule') ...[
            AccountSectionTitle(tt('Your daily schedule')),
            Text(
              tt('Working days'),
              style: Theme.of(context).textTheme.labelLarge,
            ),
            Wrap(
              spacing: 7,
              runSpacing: 4,
              children: [
                for (var i = 0; i < 7; i++)
                  ChoiceChip(
                    side: BorderSide.none,
                    backgroundColor: Colors.transparent,
                    shape: const StadiumBorder(),
                    label: Text(
                      tt(
                        const [
                          'Sun',
                          'Mon',
                          'Tue',
                          'Wed',
                          'Thu',
                          'Fri',
                          'Sat',
                        ][i],
                      ),
                    ),
                    selected: _workDays.contains(i == 0 ? 7 : i),
                    onSelected: (value) => setState(() {
                      final day = i == 0 ? 7 : i;
                      if (value) {
                        _workDays.add(day);
                      } else {
                        _workDays.remove(day);
                      }
                    }),
                  ),
              ],
            ),
            const SizedBox(height: 9),
            AccountPanel(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
              child: Column(
                children: [
                  _timeRow(tt('Work starts'), 'start', _workStart),
                  _timeRow(tt('Work ends'), 'end', _workEnd),
                ],
              ),
            ),
            const SizedBox(height: 10),
            AccountPanel(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
              child: Column(
                children: [
                  _timeRow(tt('Bedtime'), 'bed', _bedTime),
                  _timeRow(tt('Wake-up'), 'wake', _wakeTime),
                ],
              ),
            ),
            const SizedBox(height: 18),
          ],
          if (widget.section == 'weather') ...[
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: const AccountGlyph(Icons.schedule_outlined),
              title: Text(tt('Time zone — automatic from this phone')),
              subtitle: Text(
                tt(_timeZone ?? 'Using phone time; zone not synced yet'),
              ),
            ),
            const SizedBox(height: 8),
            AccountPanel(
              padding: const EdgeInsets.all(5),
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      tt('Weather city'),
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                    const SizedBox(height: 5),
                    Text(tt(_city == null ? 'No city selected yet' : _city!)),
                    const SizedBox(height: 8),
                    if (_shareCityWeather)
                      Text(
                        '${_temperature?.toStringAsFixed(0) ?? '—'}°C · '
                        '${_weatherCode == null ? 'Weather unavailable' : SharedWeather.condition(_weatherCode!)}'
                        '\nHigh ${_high?.toStringAsFixed(0) ?? '—'}° · '
                        'Low ${_low?.toStringAsFixed(0) ?? '—'}° · '
                        'Rain ${_rain?.toStringAsFixed(0) ?? '—'}%',
                      ),
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 8,
                      runSpacing: 6,
                      children: [
                        FilledButton.icon(
                          onPressed: _weatherBusy ? null : _chooseWeatherCity,
                          icon: const SpaceIcon(Icons.search),
                          label: Text(
                            tt(
                              _city == null
                                  ? tt('Choose a city')
                                  : tt('Change city'),
                            ),
                          ),
                        ),
                        if (_shareCityWeather)
                          OutlinedButton.icon(
                            onPressed: _weatherBusy
                                ? null
                                : _stopWeatherSharing,
                            icon: const SpaceIcon(
                              Icons.visibility_off_outlined,
                            ),
                            label: Text(tt('Stop monitoring')),
                          ),
                      ],
                    ),
                    if (_weatherBusy) const LinearProgressIndicator(),
                    const SizedBox(height: 8),
                    Text(
                      tt(
                        'Your phone\'s GPS is not used. You choose the city '
                        'to monitor and share with your partner.',
                      ),
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                  ],
                ),
              ),
            ),
          ], // end weather fields
        ], // end preferences-only fields
        if (_error != null) ...[
          const SizedBox(height: 14),
          AccountNotice(tt(_error!), error: true),
        ],
        if (_status != null) ...[
          const SizedBox(height: 14),
          AccountNotice(tt(_status!), icon: Icons.check_circle_outline),
        ],
        if (!widget.settingsOnly || widget.section != 'weather') ...[
          const SizedBox(height: 22),
          FilledButton.icon(
            style: FilledButton.styleFrom(shape: const StadiumBorder()),
            onPressed: _saving ? null : _save,
            icon: _saving
                ? const SizedBox.square(
                    dimension: 18,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const SpaceIcon(Icons.check_rounded),
            label: Text(
              widget.settingsOnly ? tt('Save') : tr(context, 'saveProfile'),
            ),
          ),
        ],
        if (!widget.settingsOnly) ...[
          const SizedBox(height: 22),
          AccountSectionTitle(tt('My account')),
          AccountPanel(
            padding: const EdgeInsets.symmetric(horizontal: 13),
            child: Column(
              children: [
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: const AccountGlyph(Icons.people_outline),
                  title: Text(tt('My Space')),
                  subtitle: Text(tt('Your partner and space membership')),
                  trailing: const SpaceIcon(Icons.chevron_right),
                  onTap: () => Navigator.of(context).push<void>(
                    MaterialPageRoute<void>(
                      builder: (_) => const MySpaceScreen(),
                    ),
                  ),
                ),
                const Divider(),
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: const AccountGlyph(Icons.lock_outline),
                  title: Text(tt('Change password')),
                  subtitle: Text(tt('Update your own sign-in password')),
                  trailing: const SpaceIcon(Icons.chevron_right),
                  onTap: _changePassword,
                ),
              ],
            ),
          ),
        ],
      ],
    );
  }
}
