import 'package:onespace/theme/space_icon.dart';
import 'package:onespace/theme/scene.dart';

import '../plans/plan_surfaces.dart';
import '../settings/special_dates.dart';
import '../counters/counter_sources.dart';
import '../counters/counter_source_actions.dart';
import 'holiday_sources_panel.dart';
import 'account_holiday_countries.dart';
import 'couple_day_view.dart';
import '../../core/item_menu.dart';
import '../../core/record_list_top_actions.dart';
import '../../core/editor_scaffold.dart';
import '../../core/linked_items.dart';

import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../core/current_space_cache.dart';
import '../../core/app_env.dart';
import '../../core/performance_timings.dart';
import '../../l10n/onespace_strings.dart';
import '../sharing/object_permissions.dart';
import '../sharing/private_share_button.dart';
import '../sharing/share_grant_watcher.dart';
import 'calendar_event_editor.dart';
import 'calendar_rules.dart';
import 'holiday_calendar_service.dart';
import '../occasions/occasions_screen.dart';
import '../../theme/appearance_settings_screen.dart';

import 'package:onespace/l10n/phrases.dart';

import '../reminders/reminder_repeat_rules.dart';

import 'package:onespace/core/space_members_cache.dart';
import 'package:onespace/core/storage_scopes_cache.dart';

/// Date-based calendar MVP. RLS filters all server queries; yearly events are
/// calculated locally without moving birthdays across timezones.
class CalendarScreen extends StatefulWidget {
  const CalendarScreen({
    super.key,
    this.onOpenPlans,
    this.active = true,
    this.initialEventId,
    this.initialDay,
  });
  final VoidCallback? onOpenPlans;
  final String? initialEventId;
  final DateTime? initialDay;
  final bool active;

  @override
  State<CalendarScreen> createState() => _CalendarScreenState();
}

class _CalendarScreenState extends State<CalendarScreen> {
  final _client = Supabase.instance.client;
  DateTime _month = DateTime(DateTime.now().year, DateTime.now().month);
  DateTime _selected = CalendarRules.day(DateTime.now());
  String? _spaceId;
  bool _personalReady = false;
  String? _error;
  bool _loading = true;
  bool _showArchived = false;

  /// R55 filter: who can see (all / shared / private).
  String _who = 'all';
  List<FilterGroupSpec> _filterGroups() => [
    FilterGroupSpec(
      id: 'who',
      label: tt('Who can see'),
      options: const {'all': 'All', 'shared': 'Shared', 'private': 'Only me'},
      selected: _who,
      defaultValue: 'all',
    ),
  ];
  String _view = 'month';
  Map<String, String> _people = const {};
  List<Map<String, dynamic>> _events = const [];
  List<Map<String, dynamic>> _tasks = const [];
  List<Map<String, dynamic>> _daysOff = const [];

  /// QA: both partners' working week, hours and sleep.
  List<CouplePerson> _couple = const [];
  List<Map<String, dynamic>> _occasions = const [];
  List<HolidayDay> _holidays = const [];
  final HolidayCalendarService _holidayService = HolidayCalendarService();
  String? _holidayError;
  int _extrasVersion = 0;
  int _loadVersion = 0;
  String? _watchedSpace;
  RealtimeChannel? _changes;
  StreamSubscription<List<Map<String, dynamic>>>? _shareWatcher;
  Timer? _reloadDebounce;

  @override
  void initState() {
    super.initState();
    if (widget.initialDay != null) {
      _selected = CalendarRules.day(widget.initialDay!);
      _month = DateTime(_selected.year, _selected.month);
    }
    if (widget.active) _load();
  }

  @override
  void didUpdateWidget(covariant CalendarScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.active == widget.active) return;
    if (widget.active) {
      // Recheck RLS on re-entry: access to a privately shared occasion may
      // have been revoked while this tab was not visible.
      _load();
    } else {
      _reloadDebounce?.cancel();
      _stopWatching();
    }
  }

  @override
  void dispose() {
    _loadVersion++;
    _extrasVersion++;
    _holidayService.close();
    _reloadDebounce?.cancel();
    _stopWatching();
    super.dispose();
  }

  void _stopWatching() {
    _watchedSpace = null;
    _shareWatcher?.cancel();
    _shareWatcher = null;
    final channel = _changes;
    _changes = null;
    if (channel != null) unawaited(_client.removeChannel(channel));
  }

  void _scheduleRefresh() {
    if (!mounted || !widget.active) return;
    _reloadDebounce?.cancel();
    // Coalesce bursts (bulk task edits and partner updates) into one fetch.
    _reloadDebounce = Timer(const Duration(milliseconds: 700), () {
      if (mounted && widget.active) _load();
    });
  }

  void _watchChanges(String? id) {
    final watchKey = OneSpaceEnv.usesLegacyBackend
        ? id
        : 'account-${_client.auth.currentUser?.id}-$id';
    if (!widget.active || _watchedSpace == watchKey) return;
    _stopWatching();
    _watchedSpace = watchKey;
    if (!OneSpaceEnv.usesLegacyBackend) {
      _changes = _client
          .channel('qa-calendar-personal-${_client.auth.currentUser?.id}')
          .onPostgresChanges(
            event: PostgresChangeEvent.all,
            schema: 'public',
            table: 'space_events',
            callback: (_) => _scheduleRefresh(),
          )
          .onPostgresChanges(
            event: PostgresChangeEvent.all,
            schema: 'public',
            table: 'tasks',
            callback: (_) => _scheduleRefresh(),
          )
          .subscribe();
      if (id != null) {
        _shareWatcher = watchObjectShares(
          client: _client,
          spaceId: id,
          objectType: 'event',
          onChanged: _scheduleRefresh,
        );
      }
      return;
    }
    if (id == null) return;
    final bySpace = PostgresChangeFilter(
      type: PostgresChangeFilterType.eq,
      column: 'space_id',
      value: id,
    );
    _changes = _client
        .channel('calendar-$id')
        .onPostgresChanges(
          event: PostgresChangeEvent.all,
          schema: 'public',
          table: 'space_events',
          filter: bySpace,
          callback: (_) => _scheduleRefresh(),
        )
        .onPostgresChanges(
          event: PostgresChangeEvent.all,
          schema: 'public',
          table: 'tasks',
          filter: bySpace,
          callback: (_) => _scheduleRefresh(),
        )
        .onPostgresChanges(
          event: PostgresChangeEvent.all,
          schema: 'public',
          table: 'occasion_plans',
          filter: bySpace,
          callback: (_) => _scheduleRefresh(),
        )
        .onPostgresChanges(
          event: PostgresChangeEvent.all,
          schema: 'public',
          table: 'space_holiday_sources',
          filter: bySpace,
          callback: (_) => _scheduleRefresh(),
        )
        .onPostgresChanges(
          event: PostgresChangeEvent.all,
          schema: 'public',
          table: 'personal_days_off',
          filter: bySpace,
          callback: (_) => _scheduleRefresh(),
        )
        .subscribe();
    _shareWatcher = watchObjectShares(
      client: _client,
      spaceId: id,
      objectType: 'event',
      onChanged: _scheduleRefresh,
    );
  }

  Future<void> _load() async {
    final version = ++_loadVersion;
    final stopwatch = Stopwatch()..start();
    if (mounted) {
      setState(() {
        _loading = !OneSpaceEnv.usesLegacyBackend || _spaceId == null;
        _error = null;
        // Do not keep former-couple data on screen during a scope refresh.
        if (!OneSpaceEnv.usesLegacyBackend) {
          _events = const [];
          _tasks = const [];
          _daysOff = const [];
          _occasions = const [];
          _holidays = const [];
        }
      });
    }
    try {
      String? id = await CurrentSpaceCache.instance.get();
      bool personalReady = false;
      if (!OneSpaceEnv.usesLegacyBackend) {
        final scopes = await StorageScopesCache.get(_client);
        if (scopes is! Map ||
            scopes['private_space_id']?.toString() !=
                _client.auth.currentUser?.id) {
          throw StateError('Personal calendar scope unavailable');
        }
        id = scopes['shared_space_id']?.toString();
        personalReady = true;
      }
      if (!mounted || version != _loadVersion) return;
      if (id == null && OneSpaceEnv.usesLegacyBackend) {
        _stopWatching();
        setState(() {
          _spaceId = null;
          _events = const [];
          _tasks = const [];
          _daysOff = const [];
          _occasions = const [];
          _holidays = const [];
          _loading = false;
        });
        return;
      }
      _spaceId = id;
      _personalReady = personalReady;
      _watchChanges(id);
      final cached = id == null
          ? null
          : CurrentSpaceCache.instance.memberNamesFor(id);
      if (cached != null) {
        _people = cached;
      } else if (id != null) {
        unawaited(_loadCalendarNames(id));
      } else {
        _people = {};
      }
      final eventScope = OneSpaceEnv.usesLegacyBackend
          ? ''
          : 'private_space_id,';
      final results = await Future.wait<List<Map<String, dynamic>>>([
        (OneSpaceEnv.usesLegacyBackend
                ? _client
                      .from('space_events')
                      .select(
                        'id,space_id,created_by,title,details,event_date,kind,recurrence,repeat_rule,location,visibility,archived_at,for_user_id,starts_at,ends_at,zone_id',
                      )
                      .eq('space_id', id!)
                : _client
                      .from('space_events')
                      .select(
                        'id,space_id,${eventScope}created_by,title,details,event_date,kind,recurrence,repeat_rule,location,visibility,archived_at,for_user_id,starts_at,ends_at,zone_id',
                      ))
            .order('event_date')
            .limit(500),
        (OneSpaceEnv.usesLegacyBackend
                ? _client
                      .from('tasks')
                      .select(
                        'id,title,target_date,status,visibility,created_by',
                      )
                      .eq('space_id', id!)
                : _client
                      .from('tasks')
                      .select(
                        'id,title,target_date,status,visibility,created_by',
                      ))
            .eq('status', 'open')
            .limit(500),
        (OneSpaceEnv.usesLegacyBackend
                ? (id == null
                      ? _client
                            .from('personal_days_off')
                            .select('id,off_date,label,user_id')
                            .eq('user_id', _client.auth.currentUser!.id)
                      : _client
                            .from('personal_days_off')
                            .select('id,off_date,label,user_id')
                            .eq('space_id', id))
                : _client
                      .from('personal_days_off')
                      .select('id,off_date,label,user_id'))
            .order('off_date')
            .limit(500),
      ]).timeout(const Duration(seconds: 15));
      if (!OneSpaceEnv.usesLegacyBackend) {
        try {
          _couple = await CouplePerson.load(id);
        } catch (_) {
          _couple = const [];
        }
      }
      if (!mounted || version != _loadVersion) return;
      setState(() {
        _events = results[0];
        _tasks = results[1];
        _daysOff = results[2];
        if (widget.initialEventId != null) {
          final event = results[0]
              .where((row) => row['id'] == widget.initialEventId)
              .firstOrNull;
          final date = DateTime.tryParse(
            event?['event_date']?.toString() ?? '',
          );
          if (date != null) {
            _selected = CalendarRules.day(date);
            _month = DateTime(date.year, date.month);
            _view = 'day';
          }
        }
        _loading = false;
      });
      PerformanceTimings.instance.record(
        'Calendar first data',
        stopwatch.elapsed,
      );
      if (id != null) unawaited(_loadExtras(id));
    } on PostgrestException catch (e) {
      if (mounted && version == _loadVersion) {
        setState(() {
          _error = e.message;
          _loading = false;
        });
      }
    } catch (_) {
      if (mounted && version == _loadVersion) {
        setState(() {
          _error = tr(context, 'loadFailed');
          _loading = false;
        });
      }
    }
  }

  /// Optional overlays never block or replace the ordinary calendar.
  Future<void> _loadExtras(String space) async {
    final request = ++_extrasVersion;
    try {
      final rows = await _client
          .from('occasion_plans')
          .select(
            'id,title,honoree_name,occasion_on,annual,kind,visibility,status,archived_at',
          )
          .eq('space_id', space)
          .limit(300);
      if (!mounted || request != _extrasVersion || _spaceId != space) return;
      // R69: saved birthdays, anniversary and special dates, every year.
      final special = <Map<String, dynamic>>[];
      try {
        for (final d in await loadSpecialDates(space)) {
          special.add({
            'id': d.id,
            'special': true,
            'kind': d.kind,
            'annual': true,
            'visibility': 'shared',
            'status': 'planning',
            'title': SpecialDateRules.label(
              d,
              (id) => ((_people[id] ?? '').split(' ').first.isEmpty
                  ? 'Partner'
                  : (_people[id] ?? '').split(' ').first),
            ),
            'year': d.year,
            'occasion_on':
                '${(d.year ?? 2000).toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}',
          });
        }
      } catch (_) {}
      if (!mounted || request != _extrasVersion || _spaceId != space) return;
      setState(
        () =>
            _occasions = [...List<Map<String, dynamic>>.from(rows), ...special],
      );
    } catch (_) {
      /* Main calendar remains usable. */
    }
    try {
      final Set<String> active;
      if (OneSpaceEnv.usesLegacyBackend) {
        await HolidayDefaults.ensure(space);
        final sources = await _client
            .from('space_holiday_sources')
            .select('country_code,enabled')
            .eq('space_id', space);
        active = sources
            .where((x) => x['enabled'] == true)
            .map((x) => x['country_code'].toString())
            .toSet();
      } else {
        // QA: my countries plus, while paired, my partner's.
        active = await AccountHolidayCountries.active();
      }
      if (!mounted || request != _extrasVersion || _spaceId != space) return;
      if (active.isEmpty) {
        setState(() {
          _holidays = [];
          _holidayError = null;
        });
        return;
      }
      final activeDate = _view == 'month' ? _month : _selected;
      final years = <int>{activeDate.year};
      if (activeDate.month == 1) years.add(activeDate.year - 1);
      if (activeDate.month == 12) years.add(activeDate.year + 1);
      final data = await Future.wait(
        years.map((y) => _holidayService.forYearDetailed(y, active)),
      );
      if (!mounted || request != _extrasVersion) return;
      final missing = data.expand((x) => x.unavailableCountries).toSet();
      setState(() {
        _holidays = data.expand((x) => x.days).toList();
        _holidayError = missing.isEmpty
            ? null
            : OneSpaceEnv.usesLegacyBackend
            ? 'Some holiday sources could not load: ' +
                  missing.map(HolidayCatalog.label).join(', ')
            : HolidayMessages.unavailable(missing);
      });
    } catch (_) {
      if (mounted && request == _extrasVersion) {
        setState(
          () => _holidayError = 'Regional holidays are unavailable. Personal events are unaffected.',
        );
      }
    }
  }

  void _refreshExtras() {
    final space = _spaceId;
    if (space != null) unawaited(_loadExtras(space));
  }

  List<HolidayDay> _holidaysOn(DateTime date) {
    final day = CalendarRules.sqlDate(date);
    return _holidays.where((item) => item.dayKey == day).toList();
  }

  List<Map<String, dynamic>> _occasionsOn(DateTime date) {
    return _occasions.where((row) {
      if (row['archived_at'] != null || row['status'] == 'cancelled') {
        return false;
      }
      final origin = DateTime.tryParse((row['occasion_on'] ?? '').toString());
      if (origin == null) return false;
      if (row['annual'] == true &&
          origin.month == 2 &&
          origin.day == 29 &&
          !CalendarRules.isValid(date.year, 2, 29)) {
        return date.month == 2 && date.day == 28;
      }
      return CalendarRules.occursOn(
        original: origin,
        recurrence: row['annual'] == true ? 'yearly' : 'none',
        selected: date,
      );
    }).toList();
  }

  Widget _holidayTile(HolidayDay day) => PlanPanel(
    child: ListTile(
      leading: SpaceIcon(
        Icons.celebration_outlined,
        color: Theme.of(context).colorScheme.tertiary,
      ),
      title: Text(tt(day.name)),
      subtitle: Text(
        tt(
          HolidayCatalog.label(day.country) +
              ' · Regional holiday · ' +
              day.source,
        ),
      ),
    ),
  );
  Widget _occasionTile(Map<String, dynamic> row) => row['special'] == true
      ? PlanPanel(
          child: ListTile(
            leading: SpaceIcon(
              row['kind'] == 'birthday'
                  ? Icons.cake_outlined
                  : row['kind'] == 'anniversary'
                  ? Icons.favorite
                  : Icons.star_outline,
              color: Theme.of(context).colorScheme.primary,
            ),
            title: Text(tt(row['title'].toString())),
            subtitle: Text(tt('Special date')),
            trailing: const SpaceIcon(Icons.chevron_right),
            onTap: () => Navigator.of(context).push<void>(
              MaterialPageRoute(builder: (_) => const SpecialDatesScreen()),
            ),
          ),
        )
      : PlanPanel(
          child: ListTile(
            leading: SpaceIcon(
              Icons.cake_outlined,
              color: Theme.of(context).colorScheme.primary,
            ),
            title: Text(tt(row['title'].toString())),
            subtitle: Text(
              tt('Personal occasion · ') +
                  ((row['honoree_name'] ?? '').toString().isEmpty
                      ? ''
                      : row['honoree_name'].toString() + ' · ') +
                  (row['visibility'] == 'private' ? 'Only me' : 'Both of us') +
                  (row['annual'] == true ? ' · Annual' : ''),
            ),
            trailing: const SpaceIcon(Icons.chevron_right),
            onTap: () async {
              await Navigator.of(context).push<void>(
                MaterialPageRoute(
                  builder: (_) => OccasionDetail(id: row['id'].toString()),
                ),
              );
              if (mounted) _refreshExtras();
            },
          ),
        );

  Future<void> _loadCalendarNames(String id) async {
    try {
      final members = await SpaceMembersCache.of(_client, id);
      final ids = members.map((entry) => entry['user_id'].toString()).toList();
      if (ids.isEmpty) return;
      final people = await _client
          .from('profiles')
          .select('id,display_name')
          .inFilter('id', ids);
      if (mounted && _spaceId == id) {
        setState(
          () => _people = {
            for (final person in people)
              person['id'].toString(): person['display_name'].toString(),
          },
        );
      }
    } catch (_) {}
  }

  DateTime? _eventDate(Map<String, dynamic> event) {
    final timed = DateTime.tryParse(event['starts_at']?.toString() ?? '')
        ?.toLocal();
    return timed ?? DateTime.tryParse(event['event_date']?.toString() ?? '');
  }

  bool _occurs(Map<String, dynamic> entry, DateTime day) {
    final date = _eventDate(entry);
    return date != null &&
        CalendarRules.occursOn(
          original: date,
          recurrence: entry['recurrence'] as String? ?? 'none',
          selected: day,
          rule: entry['repeat_rule'],
        );
  }

  List<Map<String, dynamic>> _entriesOn(DateTime day) => _events
      .where(
        (e) =>
            (_who == 'all' || e['visibility'] == _who) &&
            (_showArchived || e['archived_at'] == null) &&
            _occurs(e, day),
      )
      .toList();

  List<Map<String, dynamic>> _offOn(DateTime day) {
    final date = CalendarRules.sqlDate(day);
    return _daysOff.where((row) => row['off_date'] == date).toList();
  }

  Widget _offTile(Map<String, dynamic> item) => PlanPanel(
    child: ListTile(
      leading: const PlanSymbol(child: SpaceIcon(Icons.weekend_outlined)),
      title: Text(tt(item['label']?.toString() ?? 'Day off')),
      subtitle: Text(
        tt('Day off · ') + (_people[item['user_id']?.toString()] ?? 'Partner'),
      ),
    ),
  );

  List<Map<String, dynamic>> _tasksOn(DateTime day) {
    final date = CalendarRules.sqlDate(day);
    return _tasks.where((e) => e['target_date'] == date).toList();
  }

  Future<void> _openEditor({Map<String, dynamic>? existing}) async {
    if (_spaceId == null && !_personalReady) return;
    final changed = await Navigator.of(context).push<bool>(
      MaterialPageRoute<bool>(
        builder: (_) => CalendarEventEditor(
          spaceId: _spaceId ?? '',
          initialDate: _selected,
          existing: existing,
        ),
      ),
    );
    if (mounted && changed == true) await _load();
  }

  Widget _weekAgenda() {
    final first = CalendarRules.day(
      _selected.subtract(Duration(days: _selected.weekday % 7)),
    );
    final days = List<DateTime>.generate(
      7,
      (i) => first.add(Duration(days: i)),
    );
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.only(bottom: 12),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(20),
            child: Stack(
              alignment: Alignment.center,
              children: [
                const Positioned.fill(child: SceneArt(mode: SceneMode.plan)),
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 12),
                  child: Row(
                    children: [
                      IconButton(
                        tooltip: tt('Previous week'),
                        icon: const SpaceIcon(Icons.chevron_left),
                        onPressed: () {
                          setState(
                            () => _selected = _selected.subtract(
                              const Duration(days: 7),
                            ),
                          );
                          _refreshExtras();
                        },
                      ),
                      Expanded(
                        child: Text(
                          tt(
                            MaterialLocalizations.of(context)
                                    .formatMediumDate(days.first) +
                                ' — ' +
                                MaterialLocalizations.of(context)
                                    .formatMediumDate(days.last),
                          ),
                          textAlign: TextAlign.center,
                        ),
                      ),
                      IconButton(
                        tooltip: tt('Next week'),
                        icon: const SpaceIcon(Icons.chevron_right),
                        onPressed: () {
                          setState(
                            () => _selected = _selected.add(
                              const Duration(days: 7),
                            ),
                          );
                          _refreshExtras();
                        },
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
        for (final date in days)
          PlanPanel(
            accent: CalendarRules.day(date) == CalendarRules.day(DateTime.now())
                ? Theme.of(context).colorScheme.tertiary
                : null,
            child: Column(
              children: [
                ListTile(
                  leading: PlanSymbol(
                    child: Text(
                      MaterialLocalizations.of(context).formatDecimal(date.day),
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                  ),
                  title: Text(
                    tt(
                      MaterialLocalizations.of(context).formatMediumDate(date),
                    ),
                  ),
                  subtitle: Text(
                    tt(
                      (_entriesOn(date).length +
                                  _tasksOn(date).length +
                                  _holidaysOn(date).length +
                                  _occasionsOn(date).length)
                              .toString() +
                          ' shared calendar items and due dates',
                    ),
                  ),
                  trailing: const SpaceIcon(Icons.chevron_right),
                  onTap: () {
                    setState(() {
                      _selected = date;
                      _view = 'day';
                    });
                    _refreshExtras();
                  },
                ),
                for (final off in _offOn(date)) _offTile(off),
                for (final holiday in _holidaysOn(date)) _holidayTile(holiday),
                for (final occasion in _occasionsOn(date))
                  _occasionTile(occasion),
                for (final event in _entriesOn(date)) _eventTile(event),
                for (final task in _tasksOn(date))
                  ListTile(
                    dense: true,
                    leading: const SpaceIcon(Icons.checklist),
                    title: Text(tt(task['title']?.toString() ?? 'To-do')),
                    subtitle: Text(tt('Due date')),
                    onTap: widget.onOpenPlans,
                  ),
              ],
            ),
          ),
      ],
    );
  }

  Future<void> _remindPartner(Map<String, dynamic> event) async {
    final space = _spaceId;
    final me = _client.auth.currentUser?.id;
    if (space == null ||
        me == null ||
        (!OneSpaceEnv.usesLegacyBackend && event['private_space_id'] != null)) {
      return;
    }
    try {
      final members = await SpaceMembersCache.of(_client, space);
      final partner = members.where((row) => row['user_id'] != me).firstOrNull;
      if (partner == null) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text(tt('Connect your partner first.'))),
          );
        }
        return;
      }
      await _client.from('calendar_partner_reminders').insert({
        'event_id': event['id'].toString(),
        'space_id': space,
        'recipient_id': partner['user_id'].toString(),
      });
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(tt('Reminder sent to your partner.'))),
        );
      }
    } on PostgrestException catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            tt(
              e.code == '23505'
                  ? 'You already reminded your partner about this event today.'
                  : 'Could not send the reminder. Please try again.',
            ),
          ),
        ),
      );
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(tt('Could not send the reminder.'))),
        );
      }
    }
  }

  /// R53: the event's Linked items, in a small sheet (tap opens, long-press unlinks).
  Future<void> _showLinked(Map<String, dynamic> event) =>
      showModalBottomSheet<void>(
        context: context,
        showDragHandle: true,
        builder: (ctx) => SafeArea(
          child: SingleChildScrollView(
            child: Padding(
              padding: const EdgeInsetsDirectional.fromSTEB(16, 0, 16, 20),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  SceneHeader(
                    title: tt(event['title']?.toString() ?? 'Event'),
                    icon: Icons.link_rounded,
                    mode: SceneMode.plan,
                    detail: tt('Linked items'),
                  ),
                  const SizedBox(height: 8),
                  LinkedItemsStrip(
                    kind: LinkKind.event,
                    id: event['id'].toString(),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    tt(
                      'Nothing shows here until something is linked, for example with Create from this.',
                    ),
                    style: Theme.of(ctx).textTheme.bodySmall,
                  ),
                ],
              ),
            ),
          ),
        ),
      );

  Future<void> _emailEvent(Map<String, dynamic> event) async {
    final title = event['title']?.toString() ?? 'Calendar event';
    final date = event['event_date']?.toString() ?? '';
    final details = event['details']?.toString() ?? '';
    final begin = DateTime.tryParse(event['starts_at']?.toString() ?? '')
        ?.toLocal();
    final time = begin == null
        ? 'All day'
        : TimeOfDay.fromDateTime(begin).format(context);
    final body =
        'Event: ' +
        title +
        '\nDate: ' +
        date +
        '\nTime: ' +
        time +
        '\n' +
        details;
    final destination = Uri(
      scheme: 'mailto',
      queryParameters: {'subject': 'OneSpace: ' + title, 'body': body},
    );
    var opened = false;
    try {
      opened = await launchUrl(
        destination,
        mode: LaunchMode.externalApplication,
      );
    } catch (_) {}
    if (!opened) {
      await Clipboard.setData(ClipboardData(text: body));
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(tt('No email app available. Event copied.'))),
        );
      }
    }
  }

  Widget _monthGrid() {
    final first = DateTime(_month.year, _month.month);
    final offset = first.weekday % 7; // Sunday is the first day of the week.
    final weekdays = [
      tr(context, 'sun'),
      tr(context, 'mon'),
      tr(context, 'tue'),
      tr(context, 'wed'),
      tr(context, 'thu'),
      tr(context, 'fri'),
      tr(context, 'sat'),
    ];
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.only(bottom: 12),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(20),
            child: Stack(
              alignment: Alignment.center,
              children: [
                const Positioned.fill(child: SceneArt(mode: SceneMode.plan)),
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 12),
                  child: Row(
                    children: [
                      IconButton(
                        tooltip: tr(context, 'previousMonth'),
                        onPressed: () => setState(() {
                          _month = DateTime(_month.year, _month.month - 1);
                          _refreshExtras();
                        }),
                        icon: const SpaceIcon(Icons.chevron_left),
                      ),
                      Expanded(
                        child: Text(
                          tt(
                            MaterialLocalizations.of(context)
                                .formatMonthYear(_month),
                          ),
                          textAlign: TextAlign.center,
                          style: Theme.of(context).textTheme.titleLarge
                              ?.copyWith(fontWeight: FontWeight.w800),
                        ),
                      ),
                      IconButton(
                        tooltip: tr(context, 'nextMonth'),
                        onPressed: () => setState(() {
                          _month = DateTime(_month.year, _month.month + 1);
                          _refreshExtras();
                        }),
                        icon: const SpaceIcon(Icons.chevron_right),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
        Row(
          children: [
            for (final label in weekdays)
              Expanded(
                child: Center(
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(
                      tt(label),
                      style: Theme.of(context).textTheme.labelSmall,
                    ),
                  ),
                ),
              ),
          ],
        ),
        const SizedBox(height: 8),
        GridView.builder(
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          itemCount: 42,
          gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: 7,
            mainAxisExtent:
                MediaQuery.textScalerOf(context).scale(16) * 1.6 +
                (_couple.isEmpty ? 24 : 38),
          ),
          itemBuilder: (context, index) {
            final date = DateTime(
              _month.year,
              _month.month,
              index + 1 - offset,
            );
            final selected = CalendarRules.day(date) == _selected;
            final today =
                CalendarRules.day(date) == CalendarRules.day(DateTime.now());
            final currentMonth = date.month == _month.month;
            final hasEvent = _events.any(
              (entry) => entry['archived_at'] == null && _occurs(entry, date),
            );
            final hasTask = _tasksOn(date).isNotEmpty;
            final hasOff = _offOn(date).isNotEmpty;
            final hasHoliday = _holidaysOn(date).isNotEmpty;
            final hasOccasion = _occasionsOn(date).isNotEmpty;
            return Semantics(
              selected: selected,
              label: MaterialLocalizations.of(context).formatFullDate(date),
              child: InkWell(
                key: Key('day-${CalendarRules.sqlDate(date)}'),
                borderRadius: BorderRadius.circular(17),
                onTap: () =>
                    setState(() => _selected = CalendarRules.day(date)),
                child: AnimatedContainer(
                  curve: Curves.easeOutCubic,
                  duration: MediaQuery.disableAnimationsOf(context)
                      ? Duration.zero
                      : const Duration(milliseconds: 200),
                  margin: const EdgeInsets.all(1.5),
                  decoration: BoxDecoration(
                    color: selected
                        ? Theme.of(context).colorScheme.primary
                        : today
                        ? Theme.of(context).colorScheme.primaryContainer
                              .withValues(alpha: .3)
                        : Colors.transparent,
                    border: today && !selected
                        ? Border.all(
                            color: Theme.of(context).colorScheme.primary,
                          )
                        : null,
                    borderRadius: BorderRadius.circular(17),
                  ),
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Text(
                          MaterialLocalizations.of(context)
                              .formatDecimal(date.day),
                          style: TextStyle(
                            fontWeight: today || selected
                                ? FontWeight.bold
                                : FontWeight.normal,
                            color: selected
                                ? Theme.of(context).colorScheme.onPrimary
                                : currentMonth
                                ? null
                                : Theme.of(context).colorScheme.outline,
                          ),
                        ),
                      ),
                      if (_couple.isNotEmpty)
                        FittedBox(
                          fit: BoxFit.scaleDown,
                          child: CoupleDayMarkers(
                            people: _couple,
                            day: date,
                            daysOff: _daysOff,
                          ),
                        ),
                      if (hasEvent ||
                          hasTask ||
                          (hasOff && _couple.isEmpty) ||
                          hasHoliday ||
                          hasOccasion)
                        FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              if (hasHoliday)
                                SpaceIcon(
                                  Icons.circle,
                                  size: 7,
                                  color: selected
                                      ? Theme.of(context).colorScheme.onPrimary
                                      : Theme.of(context).colorScheme.tertiary,
                                ),
                              if (hasOccasion)
                                SpaceIcon(
                                  Icons.circle,
                                  size: 7,
                                  color: selected
                                      ? Theme.of(context).colorScheme.onPrimary
                                      : Theme.of(context).colorScheme.secondary,
                                ),
                              if (hasEvent)
                                SpaceIcon(
                                  Icons.circle,
                                  size: 7,
                                  color: selected
                                      ? Theme.of(context).colorScheme.onPrimary
                                      : Theme.of(context).colorScheme.primary,
                                ),
                              if (hasOff)
                                SpaceIcon(
                                  Icons.circle,
                                  size: 7,
                                  color: selected
                                      ? Theme.of(context).colorScheme.onPrimary
                                      : Theme.of(context).colorScheme.tertiary,
                                ),
                              if (hasTask)
                                SpaceIcon(
                                  Icons.circle,
                                  size: 7,
                                  color: selected
                                      ? Theme.of(context).colorScheme.onPrimary
                                      : Theme.of(context).colorScheme.secondary,
                                ),
                            ],
                          ),
                        ),
                    ],
                  ),
                ),
              ),
            );
          },
        ),
        if (_couple.isNotEmpty) CoupleMarkersLegend(people: _couple),
      ],
    );
  }

  Widget _eventTile(Map<String, dynamic> event, {bool upcoming = false}) {
    final id = _client.auth.currentUser?.id ?? '';
    final visibility = event['visibility'] as String? ?? 'shared';
    final creator = event['created_by'] as String? ?? '';
    final canEdit = ObjectPermissions.canEdit(
      visibility: visibility,
      createdBy: creator,
      userId: id,
    );
    final canShare =
        (OneSpaceEnv.usesLegacyBackend || event['private_space_id'] == null) &&
        ObjectPermissions.canManagePrivateShare(
          visibility: visibility,
          createdBy: creator,
          userId: id,
        );
    final sourceDate = _eventDate(event);
    final next = sourceDate == null
        ? null
        : CalendarRules.nextOccurrence(
            original: sourceDate,
            recurrence: event['recurrence'] as String? ?? 'none',
            today: DateTime.now(),
            rule: event['repeat_rule'],
          );
    final countdown = next == null
        ? ''
        : '${CalendarRules.calendarDaysUntil(DateTime.now(), next)} '
              '${tr(context, 'daysAway')}';
    return PlanPanel(
      child: Column(
        children: [
          ListTile(
            leading: PlanSymbol(
              color: event['for_user_id'] == null
                  ? Theme.of(context).colorScheme.tertiary
                  : event['for_user_id'] == id
                  ? Theme.of(context).colorScheme.primary
                  : Theme.of(context).colorScheme.secondary,
              child: SpaceIcon(
                event['kind'] == 'occasion'
                    ? Icons.celebration_outlined
                    : Icons.event_outlined,
              ),
            ),
            title: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (event['starts_at'] != null)
                  Text(
                    TimeOfDay.fromDateTime(
                      DateTime.parse(event['starts_at'].toString()).toLocal(),
                    ).format(context),
                    style: Theme.of(context).textTheme.labelLarge?.copyWith(
                      color: Theme.of(context).colorScheme.primary,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                Text(
                  tt(event['title'] as String? ?? ''),
                  style: Theme.of(context).textTheme.titleMedium
                      ?.copyWith(fontWeight: FontWeight.w700),
                ),
              ],
            ),
            subtitle: Text(
              tt(
                [
                  tr(context, event['kind'] as String? ?? 'event'),
                  if (upcoming && countdown.isNotEmpty) countdown,
                  if (!upcoming && sourceDate != null)
                    CalendarRules.sqlDate(sourceDate),
                  if (event['repeat_rule'] is Map)
                    ReminderRepeat.describe(event['repeat_rule'])
                  else if (event['recurrence'] == 'yearly')
                    tr(context, 'yearly'),
                  if ((event['location'] ?? '').toString().isNotEmpty)
                    event['location'].toString(),
                  event['private_space_id'] != null
                      ? 'Only me'
                      : event['for_user_id'] == null
                      ? 'Both'
                      : event['for_user_id'] == id
                      ? 'Me'
                      : (_people[event['for_user_id']] ?? 'Partner'),
                  if (visibility == 'private') tr(context, 'private'),
                  if (!canEdit) tr(context, 'viewOnly'),
                  if (event['archived_at'] != null) tr(context, 'archived'),
                ].join(' • '),
              ),
            ),
            trailing: ItemMenu(
              kind: 'event',
              recordId: event['id'].toString(),
              title: event['title']?.toString(),
              onOpen: () => _openEditor(existing: event),
              openLabel: canEdit ? 'Edit' : 'Open',
              moreActions: [
                if ((OneSpaceEnv.usesLegacyBackend ||
                        event['private_space_id'] == null) &&
                    event['archived_at'] == null &&
                    CounterSource.event(event) != null &&
                    _spaceId != null)
                  ItemMenuAction(
                    'Add to counters',
                    Icons.hourglass_bottom_outlined,
                    () => CounterSourceActions.open(
                      context,
                      _spaceId!,
                      CounterSource.event(event),
                    ),
                  ),
                if (event['space_id'] != null)
                  ItemMenuAction(
                    tt('Create from this'),
                    Icons.add_link,
                    () => createFromThis(
                      context,
                      kind: LinkKind.event,
                      id: event['id'].toString(),
                      spaceId: event['space_id'].toString(),
                      title: event['title']?.toString() ?? 'Event',
                      date: DateTime.tryParse(
                        event['event_date']?.toString() ?? '',
                      ),
                      shared: event['visibility'] != 'private',
                    ),
                  ),
                if (OneSpaceEnv.usesLegacyBackend ||
                    event['private_space_id'] == null)
                  ItemMenuAction(
                    tt('Linked items'),
                    Icons.link,
                    () => _showLinked(event),
                  ),
                ItemMenuAction(
                  tt('Share by email'),
                  Icons.mail_outline,
                  () => _emailEvent(event),
                ),
                if (visibility == 'shared' && event['archived_at'] == null)
                  ItemMenuAction(
                    tt('Remind partner now'),
                    Icons.notifications_active_outlined,
                    () => _remindPartner(event),
                  ),
              ],
              table: canEdit ? 'space_events' : null,
              removed: event['archived_at'] != null,
              onChanged: _load,
            ),
            onTap: () => _openEditor(existing: event),
          ),
          if (canShare)
            Align(
              alignment: AlignmentDirectional.centerEnd,
              child: PrivateShareButton(
                objectType: 'event',
                objectId: event['id'] as String,
                onChanged: _load,
              ),
            ),
        ],
      ),
    );
  }

  Widget _selectedDay() {
    final events = _entriesOn(_selected);
    final tasks = _tasksOn(_selected);
    final off = _offOn(_selected);
    final holiday = _holidaysOn(_selected);
    final occasion = _occasionsOn(_selected);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            PlanDateStamp(
              _selected,
              accent: Theme.of(context).colorScheme.primary,
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Text(
                OneSpacePhrases.weekdaysLong[_selected.weekday - 1],
                style: Theme.of(context).textTheme.titleLarge
                    ?.copyWith(fontWeight: FontWeight.w700),
              ),
            ),
            IconButton.filledTonal(
              tooltip: tt('Add event'),
              onPressed: () => _openEditor(),
              icon: const SpaceIcon(Icons.add_circle_outline),
            ),
          ],
        ),
        const SizedBox(height: 14),
        if (events.isEmpty &&
            tasks.isEmpty &&
            off.isEmpty &&
            holiday.isEmpty &&
            occasion.isEmpty)
          PlanEmpty(
            Icons.event_available_outlined,
            tr(context, 'noEventsOnDay'),
          ),
        ...off.map(_offTile),
        ...holiday.map(_holidayTile),
        ...occasion.map(_occasionTile),
        ...events.map((e) => _eventTile(e)),
        ...tasks.map(
          (task) => PlanPanel(
            child: ListTile(
              leading: const PlanSymbol(
                child: SpaceIcon(Icons.checklist_outlined),
              ),
              title: Text(tt(task['title'] as String? ?? '')),
              subtitle: Text(tr(context, 'taskDue')),
              trailing: const SpaceIcon(Icons.chevron_right),
              onTap: widget.onOpenPlans,
            ),
          ),
        ),
      ],
    );
  }

  Widget _dayTimeline() {
    final events = _entriesOn(_selected);
    final allDay = events.where((e) => e['starts_at'] == null).toList();
    final timed = events.where((e) => e['starts_at'] != null).toList()
      ..sort(
        (a, b) =>
            a['starts_at'].toString().compareTo(b['starts_at'].toString()),
      );
    final tasks = _tasksOn(_selected);
    final off = _offOn(_selected);
    final holiday = _holidaysOn(_selected);
    final occasion = _occasionsOn(_selected);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.only(bottom: 12),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(20),
            child: Stack(
              alignment: Alignment.center,
              children: [
                const Positioned.fill(child: SceneArt(mode: SceneMode.plan)),
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 12),
                  child: Row(
                    children: [
                      IconButton(
                        tooltip: tt('Previous day'),
                        icon: const SpaceIcon(Icons.chevron_left),
                        onPressed: () {
                          setState(
                            () => _selected = _selected.subtract(
                              const Duration(days: 1),
                            ),
                          );
                          _refreshExtras();
                        },
                      ),
                      Expanded(
                        child: Text(
                          tt(
                            MaterialLocalizations.of(context)
                                .formatMediumDate(_selected),
                          ),
                          textAlign: TextAlign.center,
                          style: Theme.of(context).textTheme.titleMedium,
                        ),
                      ),
                      IconButton(
                        tooltip: tt('Next day'),
                        icon: const SpaceIcon(Icons.chevron_right),
                        onPressed: () {
                          setState(
                            () => _selected = _selected.add(
                              const Duration(days: 1),
                            ),
                          );
                          _refreshExtras();
                        },
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
        if (allDay.isNotEmpty ||
            tasks.isNotEmpty ||
            off.isNotEmpty ||
            holiday.isNotEmpty ||
            occasion.isNotEmpty) ...[
          for (final d in off) _offTile(d),
          for (final d in holiday) _holidayTile(d),
          for (final d in occasion) _occasionTile(d),
          Text(
            tt('All day & deadlines'),
            style: Theme.of(context).textTheme.titleSmall,
          ),
          for (final event in allDay) _eventTile(event),
          for (final task in tasks)
            PlanPanel(
              child: ListTile(
                leading: const PlanSymbol(
                  child: SpaceIcon(Icons.checklist_outlined),
                ),
                title: Text(tt(task['title']?.toString() ?? 'To-do')),
                subtitle: Text(tt('Due date')),
                onTap: widget.onOpenPlans,
              ),
            ),
          const SizedBox(height: 12),
        ],
        if (_couple.isNotEmpty)
          CoupleDayTimeline(
            key: ValueKey('couple-${CalendarRules.sqlDate(_selected)}'),
            people: _couple,
            day: _selected,
            timed: timed,
            daysOff: _daysOff,
            myId: _client.auth.currentUser?.id ?? '',
            onOpen: (e) => _openEditor(existing: e),
          )
        else
          for (var hour = 0; hour < 24; hour++)
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SizedBox(
                  width: 54,
                  child: Padding(
                    padding: const EdgeInsets.only(top: 10),
                    child: Text(
                      tt(hour.toString().padLeft(2, '0') + ':00'),
                      style: Theme.of(context).textTheme.labelSmall,
                    ),
                  ),
                ),
                Expanded(
                  child: Container(
                    constraints: const BoxConstraints(minHeight: 38),
                    decoration: BoxDecoration(
                      border: Border(
                        top: BorderSide(
                          color: Theme.of(context).colorScheme.outlineVariant,
                        ),
                      ),
                    ),
                    child: Column(
                      children: [
                        for (final event in timed.where(
                          (e) =>
                              DateTime.tryParse(e['starts_at'].toString())
                                  ?.toLocal()
                                  .hour ==
                              hour,
                        ))
                          _eventTile(event),
                      ],
                    ),
                  ),
                ),
              ],
            ),
        if (events.isEmpty &&
            tasks.isEmpty &&
            off.isEmpty &&
            holiday.isEmpty &&
            occasion.isEmpty)
          Padding(
            padding: EdgeInsets.all(12),
            child: Text(tt('Nothing scheduled on this day.')),
          ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: Text(tt('Calendar')),
      actions: [
        RecordListTopActions(
          historyKinds: const ['event'],
          historyTitle: tt('Calendar'),
          showHistory: _showArchived,
          onToggleHistory: () => setState(() => _showArchived = !_showArchived),
          groups: _filterGroups(),
          onApply: (v) => setState(() => _who = v['who']!),
        ),
      ],
      bottom: filterShowingBar(
        _filterGroups(),
        removed: _showArchived,
        onClear: () => setState(() {
          _showArchived = false;
          _who = 'all';
        }),
      ),
    ),
    floatingActionButton: _spaceId == null && !_personalReady
        ? null
        : AddFab(label: tt('Add event'), onPressed: () => _openEditor()),
    body: RefreshIndicator(
      onRefresh: _load,
      child: ListView(
        padding: const EdgeInsetsDirectional.fromSTEB(16, 12, 16, 96),
        physics: const AlwaysScrollableScrollPhysics(),
        children: [
          const SeasonalThemePreview(compact: true),
          if (_error != null) ...[
            Text(
              tt(_error!),
              style: TextStyle(color: Theme.of(context).colorScheme.error),
            ),
            TextButton.icon(
              onPressed: _load,
              icon: const SpaceIcon(Icons.refresh),
              label: Text(tr(context, 'retry')),
            ),
          ],
          if (_loading)
            const Padding(
              padding: EdgeInsets.all(40),
              child: Center(child: CircularProgressIndicator()),
            )
          else if (_spaceId == null && !_personalReady)
            Text(tr(context, 'noSpace'))
          else ...[
            const SizedBox(height: 12),
            // Regional holidays are managed in Settings > Preferences.
            if (_holidayError != null)
              Padding(
                padding: const EdgeInsets.all(8),
                child: Text(
                  tt(_holidayError!),
                  style: Theme.of(context).textTheme.bodySmall,
                ),
              ),
            Wrap(
              alignment: WrapAlignment.spaceBetween,
              runSpacing: 4,
              children: [
                PlanTabs(
                  options: const {
                    'month': 'Month',
                    'week': 'Week',
                    'day': 'Day',
                  },
                  value: _view,
                  onChanged: (value) {
                    setState(() {
                      _view = value;
                      if (_view == 'month') {
                        _month = DateTime(_selected.year, _selected.month);
                      }
                    });
                    _refreshExtras();
                  },
                ),
                TextButton.icon(
                  icon: const SpaceIcon(Icons.today_outlined, size: 18),
                  label: Text(tt('Today')),
                  onPressed: () {
                    final current = CalendarRules.day(DateTime.now());
                    setState(() {
                      _selected = current;
                      _month = DateTime(current.year, current.month);
                    });
                    _refreshExtras();
                  },
                ),
              ],
            ),
            if (_view == 'month')
              LayoutBuilder(
                builder: (context, box) {
                  final grid = PlanPanel(
                    margin: EdgeInsets.zero,
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 12,
                      ),
                      child: _monthGrid(),
                    ),
                  );
                  if (box.maxWidth >= 680 &&
                      MediaQuery.textScalerOf(context).scale(16) <= 24) {
                    return Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(flex: 11, child: grid),
                        const SizedBox(width: 20),
                        Expanded(flex: 10, child: _selectedDay()),
                      ],
                    );
                  }
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      grid,
                      const SizedBox(height: 22),
                      _selectedDay(),
                    ],
                  );
                },
              ),
            if (_view == 'week') _weekAgenda(),
            if (_view == 'day') _dayTimeline(),
            const SizedBox(height: 24),

            if (_showArchived)
              ..._events
                  .where((e) => e['archived_at'] != null)
                  .map((e) => _eventTile(e)),
            const SizedBox(height: 12),
            Text(
              tr(context, 'calendarScopeInfo'),
              style: Theme.of(context).textTheme.bodySmall,
            ),
          ],
        ],
      ),
    ),
  );
}
