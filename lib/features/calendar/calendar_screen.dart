import 'package:onespace/theme/space_design.dart';
import 'package:onespace/theme/space_icon.dart';
import 'package:onespace/theme/scene.dart';

import '../plans/plan_surfaces.dart';
import '../settings/special_dates.dart';
import '../counters/counter_sources.dart';
import '../counters/counter_source_actions.dart';
import 'holiday_sources_panel.dart';
import 'account_holiday_countries.dart';
import 'couple_day_view.dart';
import '../../core/saved_reads.dart';
import '../../core/item_menu.dart';
import '../../core/record_list_top_actions.dart';
import '../plans/plans_screen.dart';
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
import '../../theme/calendar_landscape.dart';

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

  // The visible month, the selected day, and the date of a new event must
  // stay in sync. A shorter month ends on its last valid local date.
  static DateTime adjacentMonth(DateTime day, int offset) {
    final first = DateTime(day.year, day.month + offset);
    final last = DateTime(first.year, first.month + 1, 0).day;
    return DateTime(first.year, first.month, day.day > last ? last : day.day);
  }

  @override
  State<CalendarScreen> createState() => _CalendarScreenState();
}

class _CalendarScreenState extends State<CalendarScreen>
    with PlanRecordView<CalendarScreen> {
  final _client = Supabase.instance.client;
  DateTime get _month => DateTime(_selected.year, _selected.month);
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

  /// Something is on screen; a refresh then happens behind it (D232).
  bool _shown = false;
  late bool _linkedEventOpen = widget.initialEventId != null;
  String? _watchedSpace;
  RealtimeChannel? _changes;
  StreamSubscription<List<Map<String, dynamic>>>? _shareWatcher;
  Timer? _reloadDebounce;

  @override
  void initState() {
    super.initState();
    if (widget.initialDay != null) {
      _selected = CalendarRules.day(widget.initialDay!);
    }
    if (widget.active) unawaited(SavedReads.open(_load));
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
        _loading = !_shown;
        _error = null;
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
      // Do not keep former-couple data on screen.
      if (_shown && _spaceId != id) {
        setState(() {
          _shown = false;
          _loading = true;
          _events = const [];
          _tasks = const [];
          _daysOff = const [];
          _couple = const [];
          _occasions = const [];
          _holidays = const [];
        });
      }
      _spaceId = id;
      _personalReady = personalReady;
      if (!SavedReads.showing) _watchChanges(id);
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
      // The working week travels with the events, not after them.
      final couple = OneSpaceEnv.usesLegacyBackend
          ? Future.value(const <CouplePerson>[])
          : CouplePerson.load(id)
                .catchError((Object _) => const <CouplePerson>[]);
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
      final people = await couple;
      if (!mounted || version != _loadVersion) return;
      setState(() {
        _couple = people;
        _events = results[0];
        _tasks = results[1];
        _daysOff = results[2];
        _shown = true;
        if (_linkedEventOpen) {
          final event = results[0]
              .where((row) => row['id'] == widget.initialEventId)
              .firstOrNull;
          // The copy on the phone may not have a new event yet.
          _linkedEventOpen = event == null && SavedReads.showing;
          final date = DateTime.tryParse(
            event?['event_date']?.toString() ?? '',
          );
          if (date != null) {
            _selected = CalendarRules.day(date);
            _view = 'day';
          }
        }
        _loading = false;
      });
      PerformanceTimings.instance.record(
        'Calendar first data',
        stopwatch.elapsed,
      );
      unawaited(_loadExtras(id));
    } on PostgrestException catch (e) {
      if (SavedReads.showing) return;
      if (mounted && version == _loadVersion) {
        setState(() {
          _error = e.message;
          _loading = false;
        });
      }
    } catch (_) {
      if (SavedReads.showing) return;
      if (mounted && version == _loadVersion) {
        setState(() {
          _error = tr(context, 'loadFailed');
          _loading = false;
        });
      }
    }
  }

  /// Optional overlays never block or replace the ordinary calendar.
  Future<void> _loadExtras(String? space) async {
    final request = ++_extrasVersion;
    try {
      final rows = await _client
          .from('occasion_plans')
          .select(
            'id,title,honoree_name,occasion_on,annual,kind,visibility,status,archived_at',
          )
          // On my own, the occasions I planned for myself.
          .eq(
            space == null ? 'private_space_id' : 'space_id',
            space ?? _client.auth.currentUser!.id,
          )
          .limit(300);
      if (!mounted || request != _extrasVersion || _spaceId != space) return;
      // R69: saved birthdays, anniversary and special dates, every year.
      final special = <Map<String, dynamic>>[];
      try {
        for (final d in await loadSpecialDates()) {
          special.add({
            'id': d.id,
            'special': true,
            'kind': d.kind,
            'annual': true,
            'visibility': d.spaceId != null && d.spaceId == space
                ? 'shared'
                : 'private',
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
      if (OneSpaceEnv.usesLegacyBackend && space != null) {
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
      if (SavedReads.showing) return;
      if (mounted && request == _extrasVersion) {
        setState(
          () => _holidayError = 'Regional holidays are unavailable. Personal events are unaffected.',
        );
      }
    }
  }

  void _refreshExtras() {
    unawaited(_loadExtras(_spaceId));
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
            e['archived_at'] == null &&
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
    return _tasks
        .where(
          (e) =>
              e['target_date'] == date &&
              (_who == 'all' || e['visibility'] == _who),
        )
        .toList();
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

  void _openTask(Map<String, dynamic> task) {
    final open = widget.onOpenPlans;
    if (open != null) {
      open();
      return;
    }
    Navigator.of(context).push<void>(
      MaterialPageRoute<void>(
        builder: (_) => PlansScreen(focusTaskId: task['id']?.toString()),
      ),
    );
  }

  void _selectDate(DateTime date) {
    final changed =
        date.year != _selected.year || date.month != _selected.month;
    setState(() => _selected = CalendarRules.day(date));
    if (changed) _refreshExtras();
  }

  DateTime _offsetDays(int offset) =>
      DateTime(_selected.year, _selected.month, _selected.day + offset);

  Widget _periodHeading({
    required String label,
    required String previous,
    required String next,
    required DateTime Function(int delta) move,
  }) {
    final d = SpaceDesign.of(context);
    Widget arrow(int delta) => IconButton(
      style: IconButton.styleFrom(foregroundColor: d.link),
      tooltip: delta < 0 ? previous : next,
      onPressed: () => _selectDate(move(delta)),
      icon: SpaceIcon(delta < 0 ? Icons.chevron_left : Icons.chevron_right),
    );
    return Stack(
      children: [
        Positioned.fill(
          child: IgnorePointer(
            child: ExcludeSemantics(
              child: CalendarLandscape(month: _selected.month),
            ),
          ),
        ),
        Row(
          children: [
            const SizedBox(width: 5),
            Expanded(
              child: Semantics(
                header: true,
                child: Text(label, style: d.title(21)),
              ),
            ),
            arrow(-1),
            arrow(1),
          ],
        ),
      ],
    );
  }

  String _daySummary(DateTime date) {
    final count =
        _entriesOn(date).length +
        _tasksOn(date).length +
        _offOn(date).length +
        _holidaysOn(date).length +
        _occasionsOn(date).length;
    if (count == 0) return tt('Nothing scheduled on this day.');
    final n = MaterialLocalizations.of(context).formatDecimal(count);
    if (OneSpacePhrases.arabic) return 'عناصر اليوم · $n';
    return count == 1 ? '1 item' : '$n items';
  }

  Widget _weekAgenda() {
    final days = List<DateTime>.generate(
      7,
      (i) => _offsetDays(i - _selected.weekday % 7),
    );
    final loc = MaterialLocalizations.of(context);
    return Column(
      children: [
        _periodHeading(
          label:
              '${loc.formatShortMonthDay(days.first)} – ${loc.formatShortMonthDay(days.last)}',
          previous: tt('Previous week'),
          next: tt('Next week'),
          move: (delta) => _offsetDays(delta * 7),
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
                  subtitle: Text(_daySummary(date)),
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
                for (final event in _entriesOn(date))
                  _eventTile(event, occurrence: date),
                for (final task in _tasksOn(date))
                  ListTile(
                    dense: true,
                    leading: const SpaceIcon(Icons.checklist),
                    title: Text(tt(task['title']?.toString() ?? 'To-do')),
                    subtitle: Text(tt('Due date')),
                    onTap: () => _openTask(task),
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
    final d = SpaceDesign.of(context);
    final first = _month;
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
    final legend = <Color, String>{
      d.link: tt('Only me'),
      if (_spaceId != null) SpaceDesign.jade: tt('Shared'),
      SpaceDesign.orange: tt('Day off'),
      d.pink: tt('Occasion'),
    };
    Widget dot(Color color, double size) => Container(
      width: size,
      height: size,
      decoration: BoxDecoration(color: color, shape: BoxShape.circle),
    );
    return PlanPanel(
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(10, 6, 10, 12),
        child: Column(
          children: [
            _periodHeading(
              label: MaterialLocalizations.of(context).formatMonthYear(first),
              previous: tr(context, 'previousMonth'),
              next: tr(context, 'nextMonth'),
              move: (delta) => CalendarScreen.adjacentMonth(_selected, delta),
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
              itemCount:
                  ((offset +
                          DateUtils.getDaysInMonth(first.year, first.month) +
                          6) ~/
                      7) *
                  7,
              gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                crossAxisCount: 7,
                mainAxisExtent:
                    MediaQuery.textScalerOf(context).scale(16) * 1.7 + 18,
              ),
              itemBuilder: (context, index) {
                final date = DateTime(
                  first.year,
                  first.month,
                  index + 1 - offset,
                );
                final selected = CalendarRules.day(date) == _selected;
                final today =
                    CalendarRules.day(date) ==
                    CalendarRules.day(DateTime.now());
                final currentMonth = date.month == first.month;
                final entries = [..._entriesOn(date), ..._tasksOn(date)];
                final marks = <Color>{
                  for (final item in entries)
                    if (item['private_space_id'] != null ||
                        item['visibility'] == 'private' ||
                        _spaceId == null)
                      d.link
                    else
                      SpaceDesign.jade,
                  if (_offOn(date).isNotEmpty || _holidaysOn(date).isNotEmpty)
                    SpaceDesign.orange,
                  if (_occasionsOn(date).isNotEmpty) d.pink,
                };
                return Semantics(
                  selected: selected,
                  label: MaterialLocalizations.of(context).formatFullDate(date),
                  value: [
                    for (final mark in marks)
                      if (legend.containsKey(mark)) legend[mark],
                  ].join(' · '),
                  child: InkWell(
                    key: Key('day-${CalendarRules.sqlDate(date)}'),
                    borderRadius: BorderRadius.circular(17),
                    onTap: () => _selectDate(date),
                    child: AnimatedContainer(
                      curve: Curves.easeOutCubic,
                      duration: MediaQuery.disableAnimationsOf(context)
                          ? Duration.zero
                          : const Duration(milliseconds: 200),
                      margin: const EdgeInsets.all(1.5),
                      decoration: BoxDecoration(
                        color: selected
                            ? SpaceDesign.blue
                            : today
                            ? d.tint('blue')
                            : Colors.transparent,
                        borderRadius: BorderRadius.circular(15),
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
                                fontSize: 14,
                                fontWeight: today || selected
                                    ? FontWeight.bold
                                    : FontWeight.normal,
                                color: selected
                                    ? Colors.white
                                    : today
                                    ? d.link
                                    : currentMonth
                                    ? null
                                    : Theme.of(context).colorScheme.outline,
                              ),
                            ),
                          ),
                          const SizedBox(height: 2),
                          SizedBox(
                            height: 5,
                            child: FittedBox(
                              fit: BoxFit.scaleDown,
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                spacing: 2,
                                children: [
                                  for (final mark in marks)
                                    dot(selected ? Colors.white : mark, 5),
                                ],
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                );
              },
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 12,
              runSpacing: 6,
              alignment: WrapAlignment.center,
              children: [
                for (final entry in legend.entries)
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      dot(entry.key, 6),
                      const SizedBox(width: 5),
                      Flexible(
                        child: Text(
                          entry.value,
                          style: TextStyle(fontSize: 12, color: d.sub),
                        ),
                      ),
                    ],
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  DateTime? _occurrence;
  Widget _eventTile(
    Map<String, dynamic> event, {
    bool upcoming = false,
    DateTime? occurrence,
    bool full = false,
  }) {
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
    final d = SpaceDesign.of(context);
    final starts = DateTime.tryParse(event['starts_at']?.toString() ?? '')
        ?.toLocal();
    final stamp = starts == null
        ? tt('All day')
        : TimeOfDay.fromDateTime(starts).format(context);
    final tone = event['kind'] == 'occasion'
        ? d.pink
        : visibility == 'private'
        ? d.link
        : SpaceDesign.jade;
    final date = _occurrence ?? sourceDate;
    final ends = DateTime.tryParse(event['ends_at']?.toString() ?? '')
        ?.toLocal();
    final shared = event['private_space_id'] == null && visibility == 'shared';
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (full)
          PlanPanel(
            color: d.tint('blue'),
            child: Padding(
              padding: const EdgeInsets.all(18),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      SpaceIcon(
                        shared ? Icons.people_outline : Icons.lock_outline,
                        size: 17,
                      ),
                      const SizedBox(width: 6),
                      Expanded(
                        child: Text(
                          tt(shared ? 'Shared' : 'Only me'),
                          style: Theme.of(context).textTheme.bodySmall,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  Text(
                    event['title']?.toString() ?? tt('Event'),
                    style: d.title(24),
                  ),
                  if (date != null) ...[
                    const SizedBox(height: 8),
                    Text(
                      MaterialLocalizations.of(context).formatFullDate(date),
                    ),
                  ],
                  Text(
                    [
                      stamp,
                      if (ends != null)
                        TimeOfDay.fromDateTime(ends).format(context),
                    ].join(' – '),
                  ),
                ],
              ),
            ),
          ),
        ListTile(
          contentPadding: EdgeInsets.zero,
          leading: full
              ? const SpaceIcon(Icons.event_outlined)
              : SizedBox(
                  width: 76,
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(
                          stamp,
                          style: TextStyle(
                            color: d.ink,
                            fontSize: 14,
                            fontWeight: FontWeight.w700,
                          ),
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      const SizedBox(width: 6),
                      Container(
                        width: 9,
                        height: 9,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: tone,
                        ),
                      ),
                    ],
                  ),
                ),
          title: full
              ? null
              : Text(
                  tt(event['title'] as String? ?? ''),
                  style: TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w700,
                    color: d.ink,
                  ),
                ),
          subtitle: Text(
            tt(
              [
                tr(context, event['kind'] as String? ?? 'event'),
                if (upcoming && countdown.isNotEmpty) countdown,
                // Other rows are already grouped by the occurrence date.
                // Showing the original date again can be misleading for
                // recurring events as well as redundant for one-offs.
                if (_showArchived && sourceDate != null)
                  MaterialLocalizations.of(context).formatShortDate(sourceDate),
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
          onTap: full
              ? null
              : () {
                  _occurrence = _showArchived
                      ? sourceDate
                      : occurrence ?? _selected;
                  showRecord(event['id'].toString());
                },
        ),
        if (full) ...[
          if ((event['details'] ?? '').toString().isNotEmpty) ...[
            const SizedBox(height: 12),
            Text(tt('Notes'), style: d.title(20)),
            const SizedBox(height: 8),
            Text(event['details'].toString()),
          ],
          if (OneSpaceEnv.usesLegacyBackend ||
              event['private_space_id'] == null)
            LinkedItemsStrip(kind: LinkKind.event, id: event['id'].toString()),
          if (canEdit && event['archived_at'] == null)
            Align(
              alignment: AlignmentDirectional.centerStart,
              child: TextButton.icon(
                icon: const SpaceIcon(Icons.edit_outlined, size: 18),
                label: Text(tt('Edit event')),
                onPressed: () => _openEditor(existing: event),
              ),
            ),
        ],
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
            Expanded(
              child: Text(
                MaterialLocalizations.of(context).formatMediumDate(_selected),
                style: SpaceDesign.of(context).title(21),
              ),
            ),
            TextButton(
              onPressed: () {
                if (CalendarRules.day(DateTime.now()) == _selected) {
                  setState(() => _view = 'day');
                  _refreshExtras();
                } else {
                  _selectDate(DateTime.now());
                }
              },
              child: Text(
                tt(
                  CalendarRules.day(DateTime.now()) == _selected
                      ? 'Day'
                      : 'Today',
                ),
              ),
            ),
          ],
        ),
        if (_couple.isNotEmpty)
          Wrap(
            spacing: 15,
            runSpacing: 4,
            children: [
              for (final person in _couple)
                if (person.statusOn(_selected, _daysOff)
                    case final String status)
                  Text(
                    [
                      person.first,
                      tt(status == 'off' ? 'Day off' : 'Working day'),
                    ].join(' · '),
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
            ],
          ),
        const SizedBox(height: 6),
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
              onTap: () => _openTask(task),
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
        _periodHeading(
          label: MaterialLocalizations.of(context).formatMediumDate(_selected),
          previous: tt('Previous day'),
          next: tt('Next day'),
          move: _offsetDays,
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
                onTap: () => _openTask(task),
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

  // Removed records belong in the recovery list once, independent of the
  // current display date, rather than being repeated against a live day.
  Widget _removedEvents() {
    final removed = _events.where(
      (e) =>
          e['archived_at'] != null &&
          (_who == 'all' || e['visibility'] == _who),
    );
    if (removed.isEmpty) {
      return PlanEmpty(
        Icons.history_rounded,
        OneSpacePhrases.arabic
            ? 'لا توجد أحداث محذوفة في هذا العرض.'
            : 'No removed events in this view.',
      );
    }
    return Column(children: removed.map((e) => _eventTile(e)).toList());
  }

  @override
  Widget build(BuildContext context) => SpacePaper(
    'plan',
    child: Scaffold(
      backgroundColor: Colors.transparent,
      appBar: planBar(
        context,
        art: 'event',
        title: recordId == null
            ? tt('Calendar')
            : OneSpacePhrases.arabic
            ? 'تفاصيل الحدث'
            : 'Event details',
        actions: [
          if (recordId == null)
            RecordListTopActions(
              historyKinds: const ['event'],
              historyTitle: tt('Calendar'),
              showHistory: _showArchived,
              onToggleHistory: () =>
                  setState(() => _showArchived = !_showArchived),
              groups: _filterGroups(),
              onApply: (v) => setState(() => _who = v['who']!),
            ),
        ],
        bottom: recordId != null
            ? null
            : filterShowingBar(
                _filterGroups(),
                removed: _showArchived,
                onClear: () => setState(() {
                  _showArchived = false;
                  _who = 'all';
                }),
              ),
      ),
      floatingActionButton:
          recordId == null &&
              (_spaceId != null || _personalReady) &&
              !_showArchived
          ? PlanAddAction(
              label: tt('Add event'),
              onPressed: () => _openEditor(),
            )
          : null,
      body: RefreshIndicator(
        onRefresh: _load,
        child: ListView(
          key: ValueKey(recordId),
          padding: EdgeInsetsDirectional.fromSTEB(
            16,
            4,
            16,
            100 + MediaQuery.paddingOf(context).bottom,
          ),
          physics: const AlwaysScrollableScrollPhysics(),
          children: [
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
            else if (recordId != null)
              if (_events.where((e) => e['id'] == recordId).firstOrNull
                  case final event?)
                _eventTile(event, full: true)
              else
                PlanEmpty(Icons.event_outlined, tt('Not available'))
            else if (_showArchived)
              _removedEvents()
            else ...[
              // Regional holidays are managed in Settings > Preferences.
              if (_holidayError != null)
                Padding(
                  padding: const EdgeInsets.all(8),
                  child: Text(
                    tt(_holidayError!),
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                ),
              PlanTabs(
                segmented: true,
                options: const {'month': 'Month', 'week': 'Week', 'day': 'Day'},
                value: _view,
                onChanged: (value) {
                  setState(() => _view = value);
                  _refreshExtras();
                },
              ),
              if (_view != 'month')
                Align(
                  alignment: AlignmentDirectional.centerEnd,
                  child: TextButton.icon(
                    icon: const SpaceIcon(Icons.today_outlined, size: 18),
                    label: Text(tt('Today')),
                    onPressed: () => _selectDate(DateTime.now()),
                  ),
                ),
              if (_view == 'month')
                LayoutBuilder(
                  builder: (context, box) {
                    final grid = _monthGrid();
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
                        const SizedBox(height: 12),
                        _selectedDay(),
                      ],
                    );
                  },
                ),
              if (_view == 'week') _weekAgenda(),
              if (_view == 'day') _dayTimeline(),
              const SizedBox(height: 24),
            ],
          ],
        ),
      ),
    ),
  );
}
