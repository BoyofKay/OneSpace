import 'package:onespace/theme/space_icon.dart';
import 'package:onespace/theme/scene.dart';
import 'package:onespace/features/coordinate/plan_palette.dart';

import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:onespace/l10n/phrases.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../core/current_space_cache.dart';
import '../calendar/calendar_rules.dart';
import '../calendar/calendar_screen.dart';
import '../hubs/experience.dart';
import '../occasions/occasions_screen.dart';
import '../plans/plans_screen.dart';
import '../quick_add/quick_add_sheet.dart';
import '../reminders/reminders_screen.dart';
import '../trips/trips_screen.dart';
import 'activity_image_preview.dart';
import 'coordinate_screen.dart';

typedef _Row = Map<String, dynamic>;
String _copy(String en, String ar) => OneSpacePhrases.arabic ? ar : en;
DateTime _move(DateTime day, int delta) =>
    DateTime(day.year, day.month, day.day + delta);
DateTime _start(DateTime day) => _move(day, -(day.weekday % 7));
TextStyle _display(BuildContext context, double size) => TextStyle(
  fontFamily: OneSpacePhrases.arabic ? null : 'Editorial',
  fontSize: size,
  fontWeight: FontWeight.w700,
  letterSpacing: OneSpacePhrases.arabic ? 0 : -size * .035,
  height: 1.16,
  color: Theme.of(context).colorScheme.onSurface,
);

class CoordinateHub extends StatefulWidget {
  const CoordinateHub({
    super.key,
    required this.active,
    required this.refreshToken,
    required this.onOpen,
    required this.onAdd,
  });
  final bool active;
  final int refreshToken;
  final ValueChanged<Widget> onOpen;
  final ValueChanged<QuickAddKind> onAdd;
  @override
  State<CoordinateHub> createState() => CoordinateHubState();
}

enum _View { all, events, due }

class CoordinateHubState extends State<CoordinateHub>
    with WidgetsBindingObserver {
  DateTime selected = CalendarRules.day(DateTime.now());
  _View _view = _View.all;
  int _request = 0;
  _PlanAgendaData? _data;
  bool _failed = false;
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    CurrentSpaceCache.paired.addListener(_reset);
    if (widget.active) unawaited(_load());
  }

  @override
  void didUpdateWidget(covariant CoordinateHub oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!widget.active) {
      _data = null;
      _request++;
      _failed = false;
    } else if (!oldWidget.active ||
        oldWidget.refreshToken != widget.refreshToken) {
      _reset();
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _reset();
  }

  @override
  void dispose() {
    _request++;
    CurrentSpaceCache.paired.removeListener(_reset);
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  void _reset() {
    if (!mounted || !widget.active) return;
    setState(() {
      _data = null;
      _failed = false;
    });
    unawaited(_load());
  }

  Future<void> _load() async {
    if (!widget.active) return;
    final n = ++_request;
    final client = Supabase.instance.client;
    final user = client.auth.currentUser?.id;
    bool valid() =>
        mounted &&
        widget.active &&
        n == _request &&
        user != null &&
        user == client.auth.currentUser?.id;
    try {
      final space = await CurrentSpaceCache.instance.get();
      if (!valid()) return;

      final data = await _PlanAgendaData.read(client, _start(selected), space);
      if (valid()) {
        setState(() {
          _data = data;
          _failed = false;
        });
      }
    } catch (_) {
      if (valid()) {
        setState(() {
          _failed = true;
          _data = null;
        });
      }
    }
  }

  void _select(DateTime date) {
    if (date.year < 2001 || date.year > 2100) return;
    final reload = _start(date) != _start(selected);
    setState(() => selected = CalendarRules.day(date));
    if (reload) _reset();
  }

  Future<void> _chooseDate() async {
    final day = await showDatePicker(
      context: context,
      initialDate: selected,
      firstDate: DateTime(2001),
      lastDate: DateTime(2100, 12, 31),
    );
    if (day != null && mounted) _select(day);
  }

  String _label(_View item) => switch (item) {
    _View.all => tt('All'),
    _View.events => tt('Events'),
    _View.due => tt('Due dates'),
  };
  void _open(_Row row) {
    final id = row['id']?.toString();
    if (row['activity_id'] != null) {
      widget.onOpen(ActivityScreen(id: row['activity_id'].toString()));
    } else if (row['type'] == 'todo') {
      widget.onOpen(PlansScreen(focusTaskId: id));
    } else {
      widget.onOpen(CalendarScreen(initialEventId: id));
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final today = CalendarRules.day(DateTime.now());
    final loc = MaterialLocalizations.of(context);
    final view = _data ?? const _PlanAgendaData();
    final weekStart = _start(selected);
    final next = _move(selected, 1);
    final rows = view.forDay(
      selected,
      events: _view != _View.due,
      dues: _view != _View.events,
    );
    final later = view.forDay(
      next,
      events: _view != _View.due,
      dues: _view != _View.events,
    );
    final overdue = selected == today && _view != _View.events
        ? view.overdue(today)
        : const <_Row>[];
    String heading(DateTime d) {
      final name = OneSpacePhrases.arabic
          ? [
              'الأحد',
              'الاثنين',
              'الثلاثاء',
              'الأربعاء',
              'الخميس',
              'الجمعة',
              'السبت',
            ][d.weekday % 7]
          : [
              'Sunday',
              'Monday',
              'Tuesday',
              'Wednesday',
              'Thursday',
              'Friday',
              'Saturday',
            ][d.weekday % 7];
      return '$name${OneSpacePhrases.arabic ? '،' : ','} ${loc.formatDecimal(d.day)}';
    }

    final lead = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SceneHeader(
          title: tt('Plan'),
          icon: Icons.auto_stories_outlined,
          mode: SceneMode.plan,
          detail: loc.formatFullDate(selected),
          trailing: Wrap(
            children: [
              IconButton.outlined(
                tooltip: _copy('Open calendar', 'فتح التقويم'),
                icon: const SpaceIcon(Icons.calendar_today_outlined, size: 21),
                onPressed: () =>
                    widget.onOpen(CalendarScreen(initialDay: selected)),
              ),
              const SizedBox(width: 10),
              PopupMenuButton<_View>(
                tooltip: tt('Filter'),
                initialValue: _view,
                onSelected: (v) => setState(() => _view = v),
                itemBuilder: (_) => [
                  for (final mode in _View.values)
                    CheckedPopupMenuItem(
                      value: mode,
                      checked: _view == mode,
                      child: Text(_label(mode)),
                    ),
                ],
                child: Container(
                  height: 44,
                  width: 44,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,

                    color: _view == _View.all
                        ? colors.primary.withValues(alpha: .09)
                        : colors.primaryContainer,
                  ),
                  child: const SpaceIcon(Icons.tune_rounded, size: 23),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        SceneSurface(
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Column(
              children: [
                Row(
                  children: [
                    Expanded(
                      child: InkWell(
                        onTap: _chooseDate,
                        child: Padding(
                          padding: const EdgeInsets.symmetric(vertical: 8),
                          child: Text(
                            loc.formatMonthYear(selected),
                            style: _display(context, 25),
                          ),
                        ),
                      ),
                    ),
                    IconButton(
                      tooltip: _copy('Previous week', 'الأسبوع السابق'),
                      onPressed: selected.isAfter(DateTime(2001, 1, 7))
                          ? () => _select(_move(selected, -7))
                          : null,
                      icon: const SpaceIcon(Icons.chevron_left),
                    ),
                    IconButton(
                      tooltip: _copy('Next week', 'الأسبوع المقبل'),
                      onPressed: selected.isBefore(DateTime(2100, 12, 25))
                          ? () => _select(_move(selected, 7))
                          : null,
                      icon: const SpaceIcon(Icons.chevron_right),
                    ),
                  ],
                ),
                const SizedBox(height: 5),
                Row(
                  children: [
                    for (var i = 0; i < 7; i++)
                      Expanded(
                        child: Builder(
                          builder: (context) {
                            final d = _move(weekStart, i);
                            final chosen = d == selected;
                            final has = view
                                .forDay(
                                  d,
                                  events: _view != _View.due,
                                  dues: _view != _View.events,
                                )
                                .isNotEmpty;
                            return Semantics(
                              label: loc.formatFullDate(d),
                              button: true,
                              selected: chosen,
                              child: InkWell(
                                onTap: () => _select(d),
                                borderRadius: BorderRadius.circular(23),
                                child: ExcludeSemantics(
                                  child: Column(
                                    children: [
                                      Text(
                                        loc.narrowWeekdays[i],
                                        style: theme.textTheme.labelMedium,
                                      ),
                                      const SizedBox(height: 4),
                                      AnimatedContainer(
                                        duration:
                                            MediaQuery.disableAnimationsOf(
                                              context,
                                            )
                                            ? Duration.zero
                                            : const Duration(milliseconds: 180),
                                        alignment: Alignment.center,
                                        width: 38,
                                        height: 38,
                                        decoration: BoxDecoration(
                                          shape: BoxShape.circle,
                                          color: chosen ? colors.primary : null,
                                          border: d == today && !chosen
                                              ? Border.all(
                                                  color: colors.primary,
                                                )
                                              : null,
                                        ),
                                        child: Padding(
                                          padding: const EdgeInsets.all(4),
                                          child: FittedBox(
                                            fit: BoxFit.scaleDown,
                                            child: Text(
                                              loc.formatDecimal(d.day),
                                              style: TextStyle(
                                                fontSize: 17,
                                                color: chosen
                                                    ? colors.onPrimary
                                                    : colors.onSurface,
                                                fontWeight: chosen
                                                    ? FontWeight.w700
                                                    : FontWeight.w400,
                                              ),
                                            ),
                                          ),
                                        ),
                                      ),
                                      const SizedBox(height: 3),
                                      Container(
                                        width: 4,
                                        height: 4,
                                        decoration: BoxDecoration(
                                          shape: BoxShape.circle,
                                          color: has
                                              ? colors.primary
                                              : Colors.transparent,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            );
                          },
                        ),
                      ),
                  ],
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 18),
        Wrap(
          alignment: WrapAlignment.spaceBetween,
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: 10,
          children: [
            Semantics(
              header: true,
              child: AnimatedSwitcher(
                duration: MediaQuery.disableAnimationsOf(context)
                    ? Duration.zero
                    : const Duration(milliseconds: 180),
                child: Text(
                  heading(selected),
                  key: ValueKey(selected),
                  style: _display(context, 28),
                ),
              ),
            ),
            if (selected != today)
              TextButton(
                onPressed: () => _select(today),
                child: Text(tt('Today')),
              ),
            if (_view != _View.all)
              InputChip(
                label: Text(_label(_view)),
                onDeleted: () => setState(() => _view = _View.all),
              ),
          ],
        ),
        const SizedBox(height: 10),
        if (_failed)
          HomeAction(
            icon: Icons.refresh,
            title: tt('Retry'),
            detail: tt('Could not load the preview.'),
            onTap: _reset,
          )
        else if (_data == null && widget.active)
          const LinearProgressIndicator()
        else ...[
          if (rows.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 10),
              child: Material(
                clipBehavior: Clip.antiAlias,
                borderRadius: BorderRadius.circular(22),
                child: Ink(
                  decoration: const BoxDecoration(
                    color: Color(0xff492437),
                    image: DecorationImage(
                      image: AssetImage('assets/editorial/coffee.jpg'),
                      fit: BoxFit.cover,
                      colorFilter: ColorFilter.mode(
                        Color(0x880e0409),
                        BlendMode.srcOver,
                      ),
                    ),
                  ),
                  child: InkWell(
                    onTap: () =>
                        widget.onOpen(CalendarScreen(initialDay: selected)),
                    child: Padding(
                      padding: const EdgeInsets.all(20),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const SizedBox(height: 20),
                          Text(
                            _view == _View.all
                                ? _copy(
                                    'A little room to breathe',
                                    'وقت للراحة',
                                  )
                                : _copy(
                                    'Nothing in this view',
                                    'لا توجد عناصر في هذا العرض',
                                  ),
                            style: _display(
                              context,
                              24,
                            ).copyWith(color: Colors.white),
                          ),
                          const SizedBox(height: 10),
                          Row(
                            children: [
                              const SpaceIcon(
                                Icons.calendar_today_outlined,
                                color: Colors.white,
                                size: 18,
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: Text(
                                  _copy('View in calendar', 'عرض في التقويم'),
                                  style: const TextStyle(
                                    color: Colors.white,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ),
                              const SpaceIcon(
                                Icons.arrow_forward,
                                color: Colors.white,
                                size: 18,
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
          if (rows.isNotEmpty)
            SceneSurface(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(13, 10, 13, 5),
                child: _PlanTimeline(items: rows, onOpen: _open),
              ),
            ),
          if (later.isNotEmpty) ...[
            const SizedBox(height: 10),
            const Divider(),
            const SizedBox(height: 14),
            Text(
              selected == today ? tt('Tomorrow') : heading(next),
              style: _display(context, 27),
            ),
            const SizedBox(height: 12),
            SceneSurface(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(13, 10, 13, 5),
                child: _PlanTimeline(items: later, onOpen: _open),
              ),
            ),
          ],
          if (overdue.isNotEmpty)
            ExpansionTile(
              tilePadding: EdgeInsets.zero,
              title: Text(
                '${tt("Overdue")} · ${loc.formatDecimal(overdue.length)}',
                style: theme.textTheme.titleMedium?.copyWith(
                  color: colors.error,
                ),
              ),
              children: [
                for (final row in overdue)
                  ListTile(
                    title: Text(row['title'].toString()),
                    subtitle: Text(
                      loc.formatMediumDate(
                        DateTime.parse(row['due_on'].toString()),
                      ),
                    ),
                    onTap: () => _open(row),
                  ),
              ],
            ),
          if (view.partial)
            Text(
              _copy(
                'Limited preview. Open a planning tool for the full list.',
                'معاينة محدودة. افتح إحدى أدوات التخطيط لعرض القائمة كاملة.',
              ),
              style: theme.textTheme.bodySmall,
            ),
        ],
      ],
    );
    return RefreshIndicator(
      onRefresh: _load,
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsetsDirectional.fromSTEB(16, 12, 16, 116),
        children: [HomePanes(lead: lead, support: _tools(context))],
      ),
    );
  }

  Widget _tools(BuildContext context) {
    final list = <(IconData, String, Widget Function())>[
      (
        Icons.calendar_month_outlined,
        'Calendar',
        () => CalendarScreen(initialDay: selected),
      ),
      (Icons.checklist_rounded, 'To-do lists', () => const PlansScreen()),
      (Icons.alarm_outlined, 'Reminders', () => const RemindersScreen()),
      (Icons.hub_outlined, 'Activities', () => const CoordinateScreen()),
      (Icons.flight_takeoff_outlined, 'Trips', () => const TripsScreen()),
      (
        Icons.card_giftcard_outlined,
        'Occasions',
        () => const OccasionsScreen(),
      ),
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SizedBox(height: 8),
        Text(tt('Planning tools'), style: _display(context, 26)),
        const SizedBox(height: 8),
        PlanPalette(
          children: [
            for (final (index, tool) in list.indexed)
              PaletteTile(
                icon: tool.$1,
                label: tt(tool.$2),
                tone: index,
                onTap: () => widget.onOpen(tool.$3()),
              ),
          ],
        ),
        const SizedBox(height: 12),
        Wrap(
          spacing: 10,
          runSpacing: 6,
          children: [
            FilledButton.tonalIcon(
              icon: const SpaceIcon(Icons.add),
              label: Text(tt('New event')),
              onPressed: () => widget.onAdd(QuickAddKind.event),
            ),
            FilledButton.tonalIcon(
              icon: const SpaceIcon(Icons.add),
              label: Text(tt('New to-do')),
              onPressed: () => widget.onAdd(QuickAddKind.todo),
            ),
          ],
        ),
      ],
    );
  }
}

/// The existing overview decides which ids are visible. Additional reads only
/// enrich those ids through authenticated RLS, including in a personal space.
class _PlanAgendaData {
  const _PlanAgendaData({
    this.events = const [],
    this.dues = const [],
    this.partial = false,
  });
  final List<_Row> events, dues;
  final bool partial;

  static Future<_PlanAgendaData> read(
    SupabaseClient client,
    DateTime week,
    String? space,
  ) async {
    final raw = await client
        .rpc(
          'get_remember_overview',
          params: {'p_today': CalendarRules.sqlDate(_move(week, -1))},
        )
        .timeout(const Duration(seconds: 15));
    if (raw is! Map) throw StateError('Invalid overview');
    List<_Row> rows(Object? data) => data is List
        ? data.whereType<Map>().map((r) => _Row.from(r)).toList()
        : [];
    final events = rows(raw['upcoming_events']);
    final dues = rows(raw['upcoming_dues']);
    var partial = events.length >= 250 || dues.length >= 20;
    bool near(Object? value) {
      final d = DateTime.tryParse('$value');
      return d != null &&
          !d.isBefore(_move(week, -1)) &&
          d.isBefore(_move(week, 9));
    }

    final names = space == null
        ? null
        : CurrentSpaceCache.instance.memberNamesFor(space);
    Future<void> enrich(
      String table,
      String columns,
      List<_Row> records,
    ) async {
      try {
        for (var i = 0; i < records.length; i += 50) {
          final group = records.skip(i).take(50);
          final ids = group.map((r) => r['id'].toString()).toList();
          final query = client
              .from(table)
              .select('id,$columns')
              .inFilter('id', ids);
          final details =
              await (table == 'tasks'
                      ? query.eq('status', 'open')
                      : query.isFilter('archived_at', null))
                  .timeout(const Duration(seconds: 10));
          final indexed = {for (final r in details) r['id']: r};
          for (final r in group) {
            final detail = indexed[r['id']];
            if (detail == null) {
              r['_removed'] = true;
              continue;
            }
            r.addAll(detail);
            if (table == 'space_events' &&
                r['visibility'] == 'shared' &&
                r['for_user_id'] == null &&
                names != null &&
                names.length == 2) {
              r['_people'] = names.values
                  .where((name) => name.trim().isNotEmpty)
                  .toList();
            }
          }
        }
      } catch (_) {
        partial = true;
      }
    }

    final activities = dues
        .where((r) => r['type'] == 'activity' && near(r['due_on']))
        .toList();
    Future<void> options() async {
      if (activities.isEmpty) return;
      try {
        final rows = await client
            .from('activity_components')
            .select('id,activity_id,parent_component_id,label,kind,payload')
            .inFilter(
              'activity_id',
              activities.map((r) => r['id'].toString()).toList(),
            )
            .inFilter('kind', ['option', 'image'])
            .isFilter('archived_at', null)
            .order('created_at')
            .limit(150)
            .timeout(const Duration(seconds: 10));
        if (rows.length == 150) partial = true;
        for (final activity in activities) {
          final parts = rows.where((r) => r['activity_id'] == activity['id']);
          final options = parts
              .where(
                (r) =>
                    r['kind'] == 'option' &&
                    r['parent_component_id'] == null &&
                    (r['label'] ?? '').toString().trim().isNotEmpty,
              )
              .toList();
          if (options.length < 2) continue;
          for (final option in options.take(2)) {
            for (final image in parts.where(
              (r) =>
                  r['kind'] == 'image' &&
                  r['parent_component_id'] == option['id'],
            )) {
              final p = image['payload'];
              if (p is! Map) continue;
              final path = p['object_path']?.toString();
              if (path != null &&
                  path.startsWith("${activity['id']}/") &&
                  !path.contains('..')) {
                option['_photo'] = path;
                break;
              }
            }
          }
          activity['_options'] = options;
        }
      } catch (_) {
        partial = true;
      }
    }

    await Future.wait([
      enrich(
        'space_events',
        'starts_at,details,location,visibility,for_user_id',
        events
            .where(
              (r) =>
                  near(r['event_date']) ||
                  r['recurrence'] == 'yearly' ||
                  r['repeat_rule'] is Map,
            )
            .toList(),
      ),
      enrich(
        'tasks',
        'visibility,deadline_at',
        dues.where((r) => r['type'] == 'todo' && near(r['due_on'])).toList(),
      ),
      enrich('activities', 'body,visibility', activities),
      options(),
    ]);
    events.removeWhere((r) => r['_removed'] == true);
    dues.removeWhere((r) => r['_removed'] == true);
    return _PlanAgendaData(events: events, dues: dues, partial: partial);
  }

  List<_Row> overdue(DateTime today) => dues
      .where(
        (r) => DateTime.tryParse("${r['due_on']}")?.isBefore(today) ?? false,
      )
      .toList();
  List<_Row> forDay(DateTime d, {required bool events, required bool dues}) {
    final list = <_Row>[];
    if (events) {
      for (final r in this.events) {
        final start = CalendarRules.eventLocalStart(r['starts_at']);
        final date = start ?? DateTime.tryParse("${r['event_date']}");
        if (date != null &&
            CalendarRules.occursOn(
              original: CalendarRules.day(date),
              recurrence: r['recurrence']?.toString() ?? 'none',
              selected: d,
              rule: r['repeat_rule'],
            )) {
          list.add({...r, '_time': start});
        }
      }
    }
    if (dues) {
      for (final r in this.dues) {
        if (r['due_on'] != CalendarRules.sqlDate(d)) continue;
        final due = CalendarRules.eventLocalStart(r['deadline_at']);
        list.add({
          ...r,
          if (due != null && CalendarRules.day(due) == d) '_time': due,
        });
      }
    }
    int order(_Row r) {
      final time = r['_time'] as DateTime?;
      return time == null ? 1440 : time.hour * 60 + time.minute;
    }

    list.sort(
      (a, b) => order(a) == order(b)
          ? a['title'].toString().compareTo(b['title'].toString())
          : order(a).compareTo(order(b)),
    );
    return list;
  }
}

class _PlanTimeline extends StatelessWidget {
  const _PlanTimeline({required this.items, required this.onOpen});
  final List<_Row> items;
  final ValueChanged<_Row> onOpen;
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final c = theme.colorScheme;
    final loc = MaterialLocalizations.of(context);
    Widget entry(_Row item, bool first, bool last) {
      final t = item['_time'] as DateTime?;
      final when = t == null
          ? switch (item['type']) {
              'todo' => tt('To-do'),
              'activity' => tt('Activity'),
              'reminder' => tt('Reminder'),
              _ => tt('All day'),
            }
          : loc.formatTimeOfDay(
              TimeOfDay.fromDateTime(t),
              alwaysUse24HourFormat: MediaQuery.alwaysUse24HourFormatOf(
                context,
              ),
            );
      final details = [
        item['location'],
        item['details'],
        item['body'],
      ].whereType<String>().where((s) => s.trim().isNotEmpty).join(' · ');
      final choices = item['_options'] as List<_Row>? ?? [];
      final people = item['_people'] as List<String>? ?? [];
      final time = Text(
        when,
        style: theme.textTheme.bodyMedium?.copyWith(
          fontWeight: FontWeight.w500,
        ),
      );
      return InkWell(
        onTap: () => onOpen(item),
        child: LayoutBuilder(
          builder: (context, box) {
            final compact =
                box.maxWidth < 300 ||
                MediaQuery.textScalerOf(context).scale(16) > 22;
            return Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (!compact)
                  SizedBox(
                    width: 75,
                    child: Padding(
                      padding: const EdgeInsets.only(top: 9),
                      child: time,
                    ),
                  ),
                Expanded(
                  child: Stack(
                    children: [
                      if (!first || !last)
                        PositionedDirectional(
                          start: 6,
                          top: first ? 18 : 0,
                          bottom: last ? null : 0,
                          height: last ? 18 : null,
                          child: Container(
                            width: 1,
                            color: c.primary.withValues(alpha: .28),
                          ),
                        ),
                      PositionedDirectional(
                        start: 1,
                        top: 13,
                        child: Container(
                          width: 11,
                          height: 11,
                          decoration: BoxDecoration(
                            color: item['visibility'] == 'private'
                                ? c.onSurfaceVariant
                                : c.primary,
                            shape: BoxShape.circle,
                          ),
                        ),
                      ),
                      Padding(
                        padding: const EdgeInsetsDirectional.fromSTEB(
                          27,
                          6,
                          0,
                          18,
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            if (compact) time,
                            Wrap(
                              spacing: 7,
                              runSpacing: 4,
                              crossAxisAlignment: WrapCrossAlignment.center,
                              children: [
                                Text(
                                  item['title'].toString(),
                                  style: theme.textTheme.titleMedium?.copyWith(
                                    fontSize: 18,
                                    fontWeight: FontWeight.w700,
                                    height: 1.3,
                                  ),
                                ),
                                if (item['visibility'] == 'private')
                                  Tooltip(
                                    message: tt('Only me'),
                                    child: SpaceIcon(
                                      Icons.lock_outline_rounded,
                                      size: 17,
                                      color: c.onSurfaceVariant,
                                    ),
                                  ),
                                if (people.isNotEmpty)
                                  Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      for (final name in people)
                                        Tooltip(
                                          message: name,
                                          child: CircleAvatar(
                                            radius: 12,
                                            backgroundColor:
                                                name == people.first
                                                ? c.primaryContainer
                                                : c.tertiaryContainer,
                                            child: Text(
                                              name
                                                  .trim()
                                                  .characters
                                                  .first
                                                  .toUpperCase(),
                                              style: theme.textTheme.labelSmall,
                                            ),
                                          ),
                                        ),
                                    ],
                                  ),
                              ],
                            ),
                            if (details.isNotEmpty)
                              Padding(
                                padding: const EdgeInsets.only(top: 4),
                                child: Text(
                                  details,
                                  maxLines: 2,
                                  overflow: TextOverflow.ellipsis,
                                  style: theme.textTheme.bodyMedium?.copyWith(
                                    color: c.onSurfaceVariant,
                                  ),
                                ),
                              ),
                            if (choices.isNotEmpty) ...[
                              const SizedBox(height: 11),
                              Flex(
                                direction: compact
                                    ? Axis.vertical
                                    : Axis.horizontal,
                                crossAxisAlignment: CrossAxisAlignment.start,
                                spacing: 10,
                                children: [
                                  for (final opt in choices.take(2))
                                    Flexible(
                                      flex: compact ? 0 : 1,
                                      fit: FlexFit.tight,
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.stretch,
                                        children: [
                                          if (opt['_photo'] != null)
                                            ClipRRect(
                                              borderRadius:
                                                  BorderRadius.circular(12),
                                              child: ActivityImagePreview(
                                                key: ValueKey(opt['_photo']),
                                                objectPath: opt['_photo'],
                                                label: opt['label'],
                                                height: 86,
                                              ),
                                            )
                                          else
                                            const Divider(height: 1),
                                          const SizedBox(height: 6),
                                          Text(
                                            opt['label'],
                                            maxLines: 3,
                                            overflow: TextOverflow.ellipsis,
                                            style: theme.textTheme.titleSmall,
                                          ),
                                        ],
                                      ),
                                    ),
                                ],
                              ),
                              if (choices.length > 2)
                                Text(
                                  '+ ${loc.formatDecimal(choices.length - 2)}',
                                  style: theme.textTheme.labelSmall,
                                ),
                            ],
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            );
          },
        ),
      );
    }

    return Column(
      children: [
        for (var i = 0; i < items.length; i++)
          entry(items[i], i == 0, i == items.length - 1),
      ],
    );
  }
}
