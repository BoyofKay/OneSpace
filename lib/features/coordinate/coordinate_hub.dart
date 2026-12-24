import 'package:onespace/theme/space_design.dart';
import 'package:onespace/theme/space_icon.dart';
import 'package:onespace/theme/motion.dart';
import 'package:onespace/theme/calendar_landscape.dart';

import '../hubs/feature_tiles.dart';

import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:onespace/l10n/phrases.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../core/saved_reads.dart';
import '../../core/current_space_cache.dart';
import '../calendar/calendar_rules.dart';
import '../calendar/calendar_screen.dart';
import '../hubs/experience.dart';
import '../occasions/occasions_screen.dart';
import '../plans/plans_screen.dart';
import '../reminders/reminders_screen.dart';
import '../trips/trips_screen.dart';
import 'activity_image_preview.dart';
import 'coordinate_screen.dart';

typedef _Row = Map<String, dynamic>;
String _copy(String en, String ar) => OneSpacePhrases.arabic ? ar : en;
DateTime _move(DateTime day, int delta) =>
    DateTime(day.year, day.month, day.day + delta);
DateTime _start(DateTime day) => _move(day, -(day.weekday % 7));

class CoordinateHub extends StatefulWidget {
  const CoordinateHub({
    super.key,
    required this.active,
    required this.refreshToken,
    required this.onOpen,
  });
  final bool active;
  final int refreshToken;
  final ValueChanged<Widget> onOpen;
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
    _pairing = PairingWatch(_startOver);
    if (widget.active) unawaited(SavedReads.open(_load));
  }

  @override
  void didUpdateWidget(covariant CoordinateHub oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!widget.active) {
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
    _pairing.dispose();
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  void _reset() {
    if (!mounted || !widget.active) return;
    setState(() => _failed = false);
    unawaited(_load());
  }

  late final PairingWatch _pairing;

  /// A partner joined or left, or another week: start empty.
  void _startOver() {
    _data = null;
    _request++;
    if (!mounted || !widget.active) return;
    setState(() => _failed = false);
    unawaited(SavedReads.open(_load));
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
      if (SavedReads.showing) return;
      if (valid()) {
        setState(() {
          _failed = _data == null;
        });
      }
    }
  }

  void _select(DateTime date) {
    if (date.year < 2001 || date.year > 2100) return;
    final reload = _start(date) != _start(selected);
    setState(() => selected = CalendarRules.day(date));
    if (reload) _startOver();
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
      final name = OneSpacePhrases.weekdaysLong[d.weekday - 1];
      return '$name${OneSpacePhrases.arabic ? '،' : ','} ${loc.formatDecimal(d.day)}';
    }

    final design = SpaceDesign.of(context);
    final lead = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Stack(
          children: [
            Positioned.fill(child: CalendarLandscape(month: selected.month)),
            Row(
              children: [
                Expanded(
                  child: Semantics(
                    button: true,
                    child: InkWell(
                      key: const Key('plan-choose-date'),
                      borderRadius: BorderRadius.circular(12),
                      onTap: _chooseDate,
                      child: Container(
                        constraints: const BoxConstraints(minHeight: 48),
                        alignment: AlignmentDirectional.centerStart,
                        child: HubHeading(loc.formatMonthYear(selected)),
                      ),
                    ),
                  ),
                ),
                for (final delta in [-7, 7])
                  IconButton(
                    tooltip: delta < 0 ? tt('Previous week') : tt('Next week'),
                    onPressed:
                        _move(selected, delta).year < 2001 ||
                            _move(selected, delta).year > 2100
                        ? null
                        : () => _select(_move(selected, delta)),
                    icon: SpaceIcon(
                      delta < 0 ? Icons.chevron_left : Icons.chevron_right,
                      color: design.sub,
                    ),
                  ),
              ],
            ),
          ],
        ),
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
                        borderRadius: BorderRadius.circular(22),
                        child: ExcludeSemantics(
                          child: Column(
                            children: [
                              Text(
                                loc.narrowWeekdays[i],
                                style: TextStyle(
                                  fontSize: 13,
                                  fontWeight: chosen
                                      ? FontWeight.w700
                                      : FontWeight.w400,
                                  color: chosen ? design.link : design.sub,
                                ),
                              ),
                              const SizedBox(height: 4),
                              AnimatedContainer(
                                duration: SpaceMotion.still(context)
                                    ? Duration.zero
                                    : SpaceMotion.tap,
                                alignment: Alignment.center,
                                width: 35,
                                height: 35,
                                decoration: BoxDecoration(
                                  shape: BoxShape.circle,
                                  color: chosen ? colors.primary : null,
                                  border: d == today && !chosen
                                      ? Border.all(color: colors.primary)
                                      : null,
                                ),
                                child: Padding(
                                  padding: const EdgeInsets.all(4),
                                  child: FittedBox(
                                    fit: BoxFit.scaleDown,
                                    child: Text(
                                      loc.formatDecimal(d.day),
                                      style: TextStyle(
                                        fontSize: 16.5,
                                        color: chosen
                                            ? colors.onPrimary
                                            : design.ink,
                                        fontWeight: chosen
                                            ? FontWeight.w700
                                            : FontWeight.w400,
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                              const SizedBox(height: 4),
                              Container(
                                width: 5,
                                height: 5,
                                decoration: BoxDecoration(
                                  shape: BoxShape.circle,
                                  color: has
                                      ? SpaceDesign.jade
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
        const SizedBox(height: 11),
        Wrap(
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: 12,
          children: [
            AnimatedSwitcher(
              duration: SpaceMotion.still(context)
                  ? Duration.zero
                  : SpaceMotion.tap,
              child: HubHeading(
                selected == today ? tt('Today') : heading(selected),
                key: ValueKey(selected),
              ),
            ),
            if (selected == today)
              Text(
                loc.formatShortMonthDay(today),
                style: TextStyle(color: design.sub, fontSize: 14),
              )
            else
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
        const SizedBox(height: 8),
        if (_failed)
          HomeAction(
            icon: Icons.refresh,
            title: tt('Retry'),
            detail: tt('Could not load the preview.'),
            onTap: _reset,
          )
        else if (_data == null && widget.active)
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 8),
            child: Align(
              alignment: AlignmentDirectional.centerStart,
              child: SizedBox.square(
                dimension: 20,
                child: CircularProgressIndicator(strokeWidth: 2),
              ),
            ),
          )
        else ...[
          if (rows.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 8),
              child: Row(
                children: [
                  SpaceIcon(
                    Icons.event_available_outlined,
                    color: colors.primary,
                    size: 21,
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      _view == _View.all
                          ? _copy(
                              'No events or due dates this day.',
                              'لا توجد أحداث أو استحقاقات لهذا اليوم.',
                            )
                          : _view == _View.due
                          ? _copy(
                              'Nothing due this day.',
                              'لا توجد استحقاقات لهذا اليوم.',
                            )
                          : _copy(
                              'No events this day.',
                              'لا توجد أحداث لهذا اليوم.',
                            ),
                      style: theme.textTheme.bodyMedium?.copyWith(
                        color: colors.onSurfaceVariant,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          if (rows.isNotEmpty) _PlanTimeline(items: rows, onOpen: _open),
          if (later.isNotEmpty)
            ExpansionTile(
              tilePadding: const EdgeInsetsDirectional.only(start: 4),
              shape: const Border(),
              collapsedShape: const Border(),
              title: Text(
                selected == today ? tt('Tomorrow') : heading(next),
                style: design.title(20),
              ),
              leading: Text(
                loc.formatDecimal(later.length),
                style: TextStyle(
                  color: design.link,
                  fontWeight: FontWeight.w700,
                ),
              ),
              children: [_PlanTimeline(items: later, onOpen: _open)],
            ),
          if (overdue.isNotEmpty)
            ExpansionTile(
              tilePadding: const EdgeInsets.symmetric(horizontal: 12),
              collapsedBackgroundColor: colors.errorContainer.withValues(
                alpha: .52,
              ),
              backgroundColor: colors.errorContainer.withValues(alpha: .52),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(18),
              ),
              collapsedShape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(18),
              ),
              leading: CircleAvatar(
                radius: 16,
                backgroundColor: colors.error,
                child: SpaceIcon(
                  Icons.alarm_rounded,
                  color: colors.onError,
                  size: 20,
                ),
              ),
              collapsedIconColor: colors.error,
              iconColor: colors.error,
              title: Text(
                '${tt("Overdue")} · ${loc.formatDecimal(overdue.length)}',
                style: theme.textTheme.titleMedium?.copyWith(
                  color: colors.error,
                  fontWeight: FontWeight.w800,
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
    return SpacePaper(
      'plan',
      child: RefreshIndicator(
        onRefresh: _load,
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsetsDirectional.fromSTEB(18, 8, 18, 22),
          children: [
            HubHeader(
              tt('Plan'),
              onOpen: widget.onOpen,
              choices: [
                for (final mode in _View.values)
                  (
                    title: _label(mode),
                    selected: _view == mode,
                    select: () => setState(() => _view = mode),
                  ),
              ],
            ),
            HomePanes(lead: lead, support: _tools()),
          ],
        ),
      ),
    );
  }

  Widget _tools() {
    final list = <(String, String, String, Widget Function())>[
      ('event', 'blue', 'Calendar', () => CalendarScreen(initialDay: selected)),
      ('tasks', 'jade', 'To-do lists', () => const PlansScreen()),
      ('reminders', 'amber', 'Reminders', () => const RemindersScreen()),
      ('activities', 'blue', 'Activities', () => const CoordinateScreen()),
      ('trips', 'jade', 'Trips', () => const TripsScreen()),
      ('occasions', 'rose', 'Occasions', () => const OccasionsScreen()),
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        HubHeading(tt('Planning tools')),
        const SizedBox(height: 11),
        HubTiles(
          layout: HubLayout.plan,
          items: [
            for (final (art, tone, title, page) in list)
              (
                title: tt(title),
                art: art,
                tone: tone,
                open: () => widget.onOpen(page()),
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
    final design = SpaceDesign.of(context);
    final loc = MaterialLocalizations.of(context);
    final use24 = MediaQuery.alwaysUse24HourFormatOf(context);
    Widget entry(_Row item, bool first, bool last) {
      final t = item['_time'] as DateTime?;
      final time = t == null ? null : TimeOfDay.fromDateTime(t);
      final when = time == null
          ? switch (item['type']) {
              'todo' => tt('To-do'),
              'activity' => tt('Activity'),
              'reminder' => tt('Reminder'),
              _ => tt('All day'),
            }
          : loc.formatTimeOfDay(time, alwaysUse24HourFormat: use24);
      final period = time == null || use24
          ? ''
          : time.period == DayPeriod.am
          ? loc.anteMeridiemAbbreviation
          : loc.postMeridiemAbbreviation;
      final split = period.isNotEmpty && when.contains(period);
      final details = [
        item['location'],
        item['details'],
        item['body'],
      ].whereType<String>().where((s) => s.trim().isNotEmpty).join(' · ');
      final choices = item['_options'] as List<_Row>? ?? [];
      final people = item['_people'] as List<String>? ?? [];
      final private = item['visibility'] == 'private';
      final shared = item['visibility'] == 'shared';
      final scope = private
          ? tt('Only me')
          : people.isNotEmpty
          ? people.join(' · ')
          : tt('Shared');
      final timeStyle = TextStyle(
        fontWeight: FontWeight.w700,
        fontSize: 16,
        height: 1.22,
        color: design.ink,
      );
      final detailStyle = TextStyle(
        fontSize: 13.5,
        height: 1.32,
        color: design.sub,
      );
      return InkWell(
        onTap: () => onOpen(item),
        borderRadius: BorderRadius.circular(12),
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 48),
          child: LayoutBuilder(
            builder: (context, box) {
              final compact =
                  box.maxWidth < 282 ||
                  MediaQuery.textScalerOf(context).scale(16) > 22;
              return Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (!compact)
                    SizedBox(
                      width: box.maxWidth < 320 ? 65 : 75,
                      child: Padding(
                        padding: const EdgeInsetsDirectional.only(
                          start: 4,
                          top: 6,
                        ),
                        child: Semantics(
                          label: when,
                          excludeSemantics: true,
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                split
                                    ? when.replaceFirst(period, '').trim()
                                    : when,
                                style: timeStyle,
                              ),
                              if (split) Text(period, style: detailStyle),
                            ],
                          ),
                        ),
                      ),
                    ),
                  Expanded(
                    child: Stack(
                      children: [
                        if (!first || !last)
                          PositionedDirectional(
                            start: 5.5,
                            top: first ? 16 : 0,
                            bottom: last ? null : 0,
                            height: last ? 16 : null,
                            child: Container(
                              width: 1.5,
                              color: design.ink.withValues(alpha: .2),
                            ),
                          ),
                        PositionedDirectional(
                          start: 1,
                          top: 11,
                          child: Container(
                            width: 10,
                            height: 10,
                            decoration: const BoxDecoration(
                              color: SpaceDesign.jade,
                              shape: BoxShape.circle,
                            ),
                          ),
                        ),
                        Padding(
                          padding: const EdgeInsetsDirectional.fromSTEB(
                            26,
                            5,
                            20,
                            8,
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              if (compact) Text(when, style: timeStyle),
                              Text(
                                item['title'].toString(),
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  color: design.ink,
                                  fontSize: 17,
                                  fontWeight: FontWeight.w700,
                                  height: 1.24,
                                  letterSpacing: OneSpacePhrases.arabic
                                      ? 0
                                      : -.35,
                                ),
                              ),
                              if (private || shared || details.isNotEmpty)
                                Padding(
                                  padding: const EdgeInsets.only(top: 2),
                                  child: Row(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      if (private || shared) ...[
                                        Tooltip(
                                          message: scope,
                                          child: SpaceIcon(
                                            private
                                                ? Icons.lock_outline_rounded
                                                : Icons.people_outline,
                                            size: 15,
                                            color: design.sub,
                                            semanticLabel: scope,
                                          ),
                                        ),
                                        const SizedBox(width: 5),
                                      ],
                                      Flexible(
                                        child: Text(
                                          details.isNotEmpty ? details : scope,
                                          maxLines: 2,
                                          overflow: TextOverflow.ellipsis,
                                          style: detailStyle,
                                        ),
                                      ),
                                    ],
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
                        PositionedDirectional(
                          top: 12,
                          end: 0,
                          child: SpaceIcon(
                            Icons.chevron_right,
                            size: 18,
                            color: design.sub,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              );
            },
          ),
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
