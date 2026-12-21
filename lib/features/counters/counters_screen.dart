import '../../core/record_list_top_actions.dart';

import 'package:onespace/theme/space_design.dart';
import 'package:onespace/theme/space_icon.dart';

import '../remember/folio.dart';
import 'counter_dial.dart';
import '../notes/library_surfaces.dart';

import 'package:material_ui/material_ui.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'package:onespace/l10n/phrases.dart';

import '../../core/account_content_scope.dart';
import '../../core/app_env.dart';
import '../../core/current_space_cache.dart';
import '../../core/editor_scaffold.dart';
import '../../core/form_kit.dart';
import '../../core/item_menu.dart';
import '../calendar/calendar_rules.dart';
import '../memories/memories_screen.dart';
import '../memories/memory_view_screen.dart';
import 'counter_sources.dart';
import 'smart_duration.dart';
import 'counter_chains.dart';
import 'counter_timelines.dart';
import 'connected_counters_screen.dart';

/// R77 (Ahmed's friend's idea): our counters — moments in the past ("since")
/// and the future ("to go"), counted in the units that matter, with photos,
/// place, who was there and links between two points. Only consciously saved
/// counters appear here; other dates stay in their original feature.
class CounterCategories {
  const CounterCategories._();
  static const labels = {
    'love': 'Us',
    'family': 'Family',
    'home': 'Home',
    'travel': 'Travel',
    'work': 'Work',
    'study': 'Study',
    'health': 'Health',
    'life': 'Life',
    'other': 'Other',
  };
  static const emoji = {
    'love': '❤️',
    'family': '👨‍👩‍👦',
    'home': '🏡',
    'travel': '✈️',
    'work': '💼',
    'study': '🎓',
    'health': '🌿',
    'life': '⭐',
    'other': '📌',
  };
  static const suggestions = [
    '❤️',
    '💍',
    '🥂',
    '🏡',
    '✈️',
    '🎂',
    '👶',
    '🐶',
    '🎓',
    '💼',
    '🌍',
    '⭐',
    '🎉',
    '🌙',
    '☕',
    '🚗',
  ];
}

/// One point on the screen: a saved counter or one that comes from elsewhere.
///
/// R78 (Ahmed): a date that repeats every year shows as TWO points — the day
/// itself (in the past: "5 years 6 months ago") and its next anniversary
/// (coming up: "6th anniversary · in 5 months") — so they never get mixed up.
class CounterPoint {
  CounterPoint({
    required this.id,
    required this.title,
    required this.date,
    this.emoji = '',
    this.row,
    this.source,
    this.yearly = false,
    this.pinned = false,
    this.start,
    this.yearKnown = true,
    this.birthday = false,
    this.original,
  });
  final String id, title, emoji;

  /// The day itself (for an anniversary point: the original date).
  final DateTime date;
  final Map<String, dynamic>? row;

  /// "Anniversary", "Birthday", "Trip"… for points that come from elsewhere.
  final String? source;

  /// This point is the yearly return of [date].
  final bool yearly, pinned;

  /// When the wait began, for the progress bar of an upcoming point.
  final DateTime? start;

  /// False when only day and month are known (a birthday without the year).
  final bool yearKnown;
  final bool birthday;

  /// For the "day itself" point of a yearly counter: its anniversary twin id.
  final String? original;
  bool get saved => row != null;

  /// Yearly points count to their next time round.
  DateTime target(DateTime today) {
    if (!yearly) return date;
    final t = DateTime(today.year, today.month, today.day);
    // A yearly date that hasn't happened yet counts to the first time.
    return date.isAfter(t) ? date : CounterMilestone.nextYearly(date, today);
  }

  /// "6th anniversary" / "turns 31" for a yearly point; null otherwise.
  String? occasionLabel(DateTime today) {
    if (!yearly || !yearKnown) return null;
    final n = target(today).year - date.year;
    if (n <= 0) return null;
    if (birthday) return tt('turns {}').replaceFirst('{}', '$n');
    return OneSpacePhrases.arabic
        ? 'الذكرى رقم $n'
        : '${CountersRules.ordinal(n)} anniversary';
  }

  /// Progress of the wait from [start] (or the previous time round) to the target.
  double? progress(DateTime today) {
    final t = DateTime(today.year, today.month, today.day);
    final end = target(t);
    if (end.isBefore(t)) return null;
    final from = yearly ? DateTime(end.year - 1, end.month, end.day) : start;
    if (from == null || !from.isBefore(end)) return null;
    final total = end.difference(from).inDays;
    if (total <= 0) return null;
    return (t.difference(from).inDays / total).clamp(0.0, 1.0);
  }
}

class CountersRules {
  const CountersRules._();
  static List<CounterPoint> sortForList(
    List<CounterPoint> all,
    DateTime today,
  ) {
    final t = DateTime(today.year, today.month, today.day);
    final upcoming = all.where((p) => !p.target(t).isBefore(t)).toList()
      ..sort((a, b) => a.target(t).compareTo(b.target(t)));
    final past = all.where((p) => p.target(t).isBefore(t)).toList()
      ..sort((a, b) => b.date.compareTo(a.date));
    return [...upcoming, ...past];
  }

  static String ordinal(int n) {
    final mod100 = n % 100;
    final suffix = mod100 >= 11 && mod100 <= 13
        ? 'th'
        : switch (n % 10) {
            1 => 'st',
            2 => 'nd',
            3 => 'rd',
            _ => 'th',
          };
    return '$n$suffix';
  }

  /// How far back a past point is, relative to the oldest one (0…1).
  static double ageShare(DateTime date, DateTime oldest, DateTime today) {
    final total = today.difference(oldest).inDays;
    if (total <= 0) return 0;
    return (today.difference(date).inDays / total).clamp(0.0, 1.0);
  }

  /// A saved counter → its point(s): yearly counters give the day itself and
  /// the next anniversary.
  static List<CounterPoint> fromRow(Map<String, dynamic> r) {
    final id = r['id'].toString();
    final date = DateTime.parse(r['on_date'].toString());
    final created = DateTime.tryParse((r['created_at'] ?? '').toString())
        ?.toLocal();
    CounterPoint base(String pid, bool yearly) => CounterPoint(
      id: pid,
      title: (r['title'] ?? '').toString(),
      date: date,
      emoji: (r['emoji'] ?? '').toString(),
      row: r,
      yearly: yearly,
      pinned: r['pinned'] == true,
      start: created,
      original: yearly ? null : (r['yearly'] == true ? 'yearly:$id' : null),
    );
    if (r['yearly'] != true) return [base(id, false)];
    final today = DateTime.now();
    final pastDay = !DateTime(
      date.year,
      date.month,
      date.day,
    ).isAfter(DateTime(today.year, today.month, today.day));
    return [if (pastDay) base(id, false), base('yearly:$id', true)];
  }
}

/// Named timelines have their own page. Switching the current view only
/// rearranges these counters and keeps the same filter.
class CounterViewActions extends StatelessWidget {
  const CounterViewActions({
    super.key,
    required this.timeline,
    required this.onOpenTimelines,
    required this.onSwitch,
    this.fullWidth = false,
  });

  final bool timeline;
  final bool fullWidth;
  final VoidCallback? onOpenTimelines;
  final VoidCallback onSwitch;

  @override
  Widget build(BuildContext context) {
    final label = tt('Timelines');
    final roomy =
        MediaQuery.sizeOf(context).width >=
        360 * (MediaQuery.textScalerOf(context).scale(14) / 14).clamp(1, 2);
    const book = SpaceIcon(Icons.auto_stories_outlined);
    if (fullWidth) {
      final switcher = LibrarySegment(
        options: {
          'cards': OneSpacePhrases.arabic ? 'بطاقات' : 'Cards',
          'timeline': tt('Timeline'),
        },
        value: timeline ? 'timeline' : 'cards',
        onChanged: (_) => onSwitch(),
      );
      return Row(
        children: [
          Expanded(child: switcher),
          const SizedBox(width: 8),
          if (roomy)
            TextButton.icon(
              icon: const SpaceIcon(Icons.auto_stories_outlined, size: 19),
              label: Text(label),
              onPressed: onOpenTimelines,
            )
          else
            IconButton(icon: book, tooltip: label, onPressed: onOpenTimelines),
        ],
      );
    }
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (roomy)
          TextButton.icon(
            icon: book,
            label: Text(label),
            onPressed: onOpenTimelines,
          )
        else
          IconButton(icon: book, tooltip: label, onPressed: onOpenTimelines),
        IconButton(
          tooltip: tt(timeline ? 'Show as cards' : 'Show as a timeline'),
          icon: SpaceIcon(
            timeline ? Icons.view_agenda_outlined : Icons.timeline,
          ),
          onPressed: onSwitch,
        ),
      ],
    );
  }
}

class CountersScreen extends StatefulWidget {
  const CountersScreen({super.key, this.initialId});
  final String? initialId;
  @override
  State<CountersScreen> createState() => _CountersScreenState();
}

class _CountersScreenState extends State<CountersScreen> {
  final db = Supabase.instance.client;
  String? space;
  AccountContentScope? scope;
  SpacePeople? people;
  List<CounterPoint> points = [];
  bool loading = true, timeline = false;
  String filter = 'all', category = 'all';
  final search = TextEditingController();
  @override
  void dispose() {
    search.dispose();
    super.dispose();
  }

  String? error;

  @override
  void initState() {
    super.initState();
    _load(openInitial: true);
  }

  Future<void> _load({bool openInitial = false}) async {
    try {
      var s = await CurrentSpaceCache.instance.get();
      AccountContentScope? sc;
      if (!OneSpaceEnv.usesLegacyBackend) {
        // QA: own private counters plus the current couple's shared ones.
        sc = await AccountContentScope.load(db, legacySpaceId: s);
        s = sc.sharedSpaceId ?? '';
      }
      if (s == null) {
        if (mounted) setState(() => loading = false);
        return;
      }
      final p = await SpacePeople.load();
      final me = db.auth.currentUser?.id;
      var query = db.from('space_counters').select();
      query = sc == null
          ? query.eq('space_id', s)
          : query.or(
              sc.sharedSpaceId == null
                  ? 'private_space_id.eq.$me'
                  : 'private_space_id.eq.$me,space_id.eq.${sc.sharedSpaceId}',
            );
      final rows = await query.isFilter('archived_at', null).order('on_date');
      scope = sc;
      final out = <CounterPoint>[
        for (final r in rows)
          ...CountersRules.fromRow(Map<String, dynamic>.from(r)),
      ];
      if (!mounted) return;
      setState(() {
        space = s;
        people = p;
        points = out;
        loading = false;
        error = null;
      });
      if (openInitial && widget.initialId != null) {
        final hit = out
            .where(
              (x) =>
                  x.id == widget.initialId ||
                  x.id == 'yearly:${widget.initialId}',
            )
            .firstOrNull;
        if (hit != null) _open(hit);
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          loading = false;
          error = 'Could not load counters.';
        });
      }
    }
  }

  Future<void> _edit([Map<String, dynamic>? row, DateTime? date]) async {
    final s = space;
    if (s == null) return;
    final changed = await Navigator.of(context).push<bool>(
      MaterialPageRoute(
        builder: (_) => CounterEditor(
          spaceId: s,
          scope: scope,
          existing: row,
          initialDate: date,
          others: [
            for (final p in points)
              if (p.saved && !p.yearly && p.row?['id'] != row?['id']) p,
          ],
        ),
      ),
    );
    if (changed == true) await _load();
  }

  Future<void> _open(CounterPoint p) async {
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => CounterDetail(
          point: p,
          all: points,
          spaceId: space ?? '',
          onEdit: (r) => _edit(r),
        ),
      ),
    );
    await _load();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final loc = MaterialLocalizations.of(context);
    final today = DateTime.now();
    final t = DateTime(today.year, today.month, today.day);
    final needle = search.text.trim().toLowerCase();
    final groups = [
      FilterGroupSpec(
        id: 'when',
        label: tt('When'),
        options: const {
          'all': 'All',
          'future': 'Coming up',
          'past': 'Looking back',
        },
        selected: filter,
        defaultValue: 'all',
      ),
      FilterGroupSpec(
        id: 'category',
        label: OneSpacePhrases.arabic ? 'الفئة' : 'Category',
        options: const {'all': 'All', ...CounterCategories.labels},
        selected: category,
        defaultValue: 'all',
      ),
    ];
    final shown = CountersRules.sortForList(
      points
          .where(
            (p) => needle.isEmpty || p.title.toLowerCase().contains(needle),
          )
          .where(
            (p) =>
                category == 'all' ||
                (p.row?['category'] ?? 'other') == category,
          )
          .where(
            (p) => switch (filter) {
              'future' => !p.target(t).isBefore(t),
              'past' => p.target(t).isBefore(t),
              _ => true,
            },
          )
          .toList(),
      today,
    );
    final pinned = shown.where((p) => p.pinned).toList();
    final rest = shown.where((p) => !pinned.contains(p)).toList();
    final upcoming = rest.where((p) => !p.target(t).isBefore(t)).toList();
    final past = rest.where((p) => p.target(t).isBefore(t)).toList();
    final oldest = past.isEmpty
        ? t
        : past.map((p) => p.date).reduce((a, b) => a.isBefore(b) ? a : b);
    Widget todayLine() => Padding(
      padding: const EdgeInsets.symmetric(vertical: 10),
      child: Row(
        children: [
          SpaceIcon(
            Icons.radio_button_checked,
            size: 16,
            color: theme.colorScheme.primary,
          ),
          const SizedBox(width: 6),
          Flexible(
            flex: 5,
            child: Text(
              '${tt('Today')} · ${loc.formatMediumDate(today)}',
              style: theme.textTheme.labelLarge?.copyWith(
                color: theme.colorScheme.primary,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Divider(color: theme.colorScheme.primary, thickness: 2),
          ),
        ],
      ),
    );
    return folioPage(
      appBar: folioBar(
        context,
        art: 'counters',
        title: Text(tt('Counters')),
        actions: [
          RecordListTopActions(
            showHistory: false,
            allowRemoved: false,
            onToggleHistory: () {},
            historyKinds: const ['counter'],
            historyTitle: tt('Counters'),
            groups: groups,
            onApply: (v) => setState(() {
              filter = v['when']!;
              category = v['category']!;
            }),
          ),
        ],
      ),
      floatingActionButton: space == null
          ? null
          : AddFab(label: tt('Add a counter'), onPressed: () => _edit()),
      body: loading
          ? const Center(child: CircularProgressIndicator())
          : RefreshIndicator(
              onRefresh: _load,
              child: ListView(
                padding: const EdgeInsets.fromLTRB(18, 4, 18, 96),
                children: [
                  CounterViewActions(
                    fullWidth: true,
                    timeline: timeline,
                    onSwitch: () => setState(() => timeline = !timeline),
                    onOpenTimelines: space == null && scope == null
                        ? null
                        : () async {
                            await Navigator.of(context).push(
                              MaterialPageRoute<void>(
                                builder: (_) => TimelinesListScreen(
                                  counters: {
                                    for (final p in points)
                                      if (p.saved)
                                        p.row!['id'].toString(): p.row!,
                                  }.values.toList(),
                                  sharedSpaceId: scope == null
                                      ? space
                                      : scope!.sharedSpaceId,
                                  privateSpaceId: scope?.privateSpaceId,
                                ),
                              ),
                            );
                            await _load();
                          },
                  ),
                  const SizedBox(height: 14),
                  LibrarySearch(
                    controller: search,
                    label: OneSpacePhrases.arabic
                        ? 'ابحث في العدادات'
                        : 'Search counters',
                    onChanged: (_) => setState(() {}),
                  ),
                  if (groups.any((g) => g.isActive))
                    FilterShowingLine(
                      labels: FilterGroupSpec.showing(groups),
                      onClear: () => setState(() {
                        filter = 'all';
                        category = 'all';
                      }),
                    ),
                  if (error != null)
                    Padding(
                      padding: const EdgeInsets.all(12),
                      child: Text(tt(error!)),
                    ),
                  if (shown.isEmpty)
                    Padding(
                      padding: const EdgeInsets.all(32),
                      child: Column(
                        children: [
                          const FolioMark(FolioKind.time, size: 112),
                          const SizedBox(height: 8),
                          Text(
                            points.isEmpty
                                ? (OneSpacePhrases.arabic
                                      ? 'أضف تاريخًا مهمًا لتتبع الأيام منذ بدايته أو حتى موعده.'
                                      : 'Add a date to count the days since it happened or until it arrives.')
                                : (OneSpacePhrases.arabic
                                      ? 'لا توجد عدادات مطابقة.'
                                      : 'No matching counters.'),
                            textAlign: TextAlign.center,
                          ),
                        ],
                      ),
                    )
                  else if (timeline)
                    CounterTimeline(points: shown, onTap: _open)
                  else ...[
                    if (pinned.isNotEmpty)
                      LibraryShelf(
                        minWidth: 350,
                        children: [
                          for (final p in pinned)
                            CounterHeroCard(point: p, onTap: () => _open(p)),
                        ],
                      ),
                    if (upcoming.isNotEmpty)
                      Padding(
                        padding: const EdgeInsets.only(top: 8, bottom: 2),
                        child: Text(
                          tt('Coming up'),
                          style: theme.textTheme.titleLarge?.copyWith(
                            fontFamily: 'Editorial',
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                    if (upcoming.isNotEmpty)
                      LibraryShelf(
                        minWidth: 350,
                        children: [
                          for (final p in upcoming)
                            CounterCard(point: p, onTap: () => _open(p)),
                        ],
                      ),
                    // R78: the line between what is coming and what is behind us.
                    if (filter == 'all' &&
                        (upcoming.isNotEmpty || pinned.isNotEmpty) &&
                        past.isNotEmpty)
                      todayLine(),
                    if (past.isNotEmpty)
                      Padding(
                        padding: const EdgeInsets.only(top: 8, bottom: 2),
                        child: Text(
                          tt('Looking back'),
                          style: theme.textTheme.titleLarge?.copyWith(
                            fontFamily: 'Editorial',
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                    if (past.isNotEmpty)
                      LibraryShelf(
                        minWidth: 350,
                        children: [
                          for (final p in past)
                            CounterCard(
                              point: p,
                              onTap: () => _open(p),
                              ageShare: CountersRules.ageShare(
                                p.date,
                                oldest,
                                t,
                              ),
                            ),
                        ],
                      ),
                  ],
                ],
              ),
            ),
    );
  }
}

Widget _emoji(CounterPoint p, {double size = 22}) => p.emoji.isEmpty
    ? SpaceIcon(Icons.hourglass_bottom_outlined, size: size)
    : Text(p.emoji, style: TextStyle(fontSize: size));

/// Preserve personalized emoji and use the feature illustrations for defaults.
Widget _counterArt(CounterPoint point, double width) {
  final category = point.row?['category']?.toString();
  if (point.emoji.isNotEmpty &&
      point.emoji != CounterCategories.emoji[category]) {
    return SizedBox(
      width: width,
      child: FittedBox(
        fit: BoxFit.scaleDown,
        child: _emoji(point, size: width * .55),
      ),
    );
  }
  final art = switch (category) {
    'family' || 'home' => 'together',
    'travel' => 'trips',
    'study' => 'book',
    'work' => 'tasks',
    'love' => 'heart',
    'health' => 'feelings',
    'life' => 'occasions',
    _ => 'counters',
  };
  return SpaceArt(art, width: width);
}

/// The small line under a title: which date it is and where it comes from.
String _subtitle(BuildContext context, CounterPoint point) {
  final loc = MaterialLocalizations.of(context);
  final now = DateTime.now();
  final occasion = point.occasionLabel(now);
  if (point.yearly) {
    return [
      loc.formatMediumDate(point.target(now)),
      ?occasion,
      if (point.yearKnown)
        tt('first on {}').replaceFirst('{}', loc.formatMediumDate(point.date))
      else
        tt('every year'),
    ].join(' · ');
  }
  return [
    loc.formatMediumDate(point.date),
    if (point.original != null) tt('the day itself'),
    if (point.source != null) tt(point.source!),
  ].join(' · ');
}

class CounterCard extends StatelessWidget {
  const CounterCard({
    super.key,
    required this.point,
    required this.onTap,
    this.ageShare,
  });
  final CounterPoint point;
  final VoidCallback onTap;

  /// Past points: how far back, relative to the oldest (drawn as a soft bar).
  final double? ageShare;
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final now = DateTime.now();
    final span = SmartSpan.between(now, point.target(now));
    final (major, minor) = span.parts();
    final color = SpaceDesign.of(context).link;
    final progress = point.progress(now);
    return FolioSheet(
      kind: FolioKind.time,
      tone: 'clear',
      padding: EdgeInsets.zero,
      onTap: onTap,
      child: Stack(
        children: [
          if (ageShare != null && ageShare! > 0)
            Positioned.fill(
              child: Align(
                alignment: AlignmentDirectional.bottomStart,
                child: FractionallySizedBox(
                  widthFactor: ageShare,
                  heightFactor: .05,
                  child: ColoredBox(
                    color: theme.colorScheme.tertiary.withValues(alpha: .13),
                  ),
                ),
              ),
            ),
          Padding(
            padding: const EdgeInsets.all(14),
            child: Column(
              children: [
                Row(
                  children: [
                    _counterArt(point, 44),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            point.title,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: theme.textTheme.titleMedium?.copyWith(
                              fontFamily: 'Editorial',
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            _subtitle(context, point),
                            style: theme.textTheme.bodySmall,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 8),
                    Flexible(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.end,
                        children: [
                          Text(
                            major,
                            style: theme.textTheme.titleMedium?.copyWith(
                              color: color,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          if (minor.isNotEmpty)
                            Text(
                              minor,
                              style: theme.textTheme.bodySmall?.copyWith(
                                color: color,
                              ),
                            ),
                          if (span.caption.isNotEmpty)
                            Text(
                              span.caption,
                              style: theme.textTheme.labelSmall,
                            ),
                        ],
                      ),
                    ),
                  ],
                ),
                // R78: how much of the wait is already behind us.
                if (progress != null)
                  Padding(
                    padding: const EdgeInsets.only(top: 10),
                    child: Row(
                      children: [
                        Expanded(
                          child: ClipRRect(
                            borderRadius: BorderRadius.circular(6),
                            child: LinearProgressIndicator(
                              value: progress,
                              minHeight: 7,
                              color: color,
                              backgroundColor: color.withValues(alpha: .15),
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Text(
                          '${(progress * 100).round()}%',
                          style: theme.textTheme.labelSmall,
                        ),
                      ],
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

class CounterHeroCard extends StatelessWidget {
  const CounterHeroCard({super.key, required this.point, required this.onTap});
  final CounterPoint point;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final now = DateTime.now();
    final span = SmartSpan.between(now, point.target(now));
    final (major, minor) = span.parts();
    final progress = point.progress(now);
    final d = SpaceDesign.of(context);
    final shared = point.row?['visibility'] == 'shared';
    return FolioSheet(
      kind: FolioKind.time,
      emphasis: true,
      onTap: onTap,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              if (point.pinned) ...[
                SpaceIcon(
                  Icons.push_pin_outlined,
                  size: 15,
                  color: d.sub,
                  semanticLabel: tt('Pinned'),
                ),
                const SizedBox(width: 6),
              ],
              Expanded(
                child: Text(
                  _subtitle(context, point),
                  style: TextStyle(fontSize: 12.5, color: d.sub),
                ),
              ),
              if (point.row != null) ...[
                const SizedBox(width: 8),
                SpaceIcon(
                  shared ? Icons.people_outline : Icons.lock_outline,
                  size: 16,
                  color: d.sub,
                ),
                const SizedBox(width: 4),
                Flexible(
                  child: Text(
                    tt(shared ? 'Shared' : 'Only me'),
                    style: TextStyle(fontSize: 12.5, color: d.sub),
                  ),
                ),
              ],
            ],
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      [major, minor].where((e) => e.isNotEmpty).join(' '),
                      style: d.title(28),
                    ),
                    if (span.caption.isNotEmpty)
                      Text(span.caption, style: theme.textTheme.bodySmall),
                    Text(
                      point.title,
                      style: theme.textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              _counterArt(point, 70),
            ],
          ),
          if (progress != null || span.totalDays > 13) ...[
            const SizedBox(height: 10),
            Text(
              [
                if (span.totalDays > 13)
                  SmartUnits.format(span.totalDays, 'day'),
                if (progress != null)
                  tt('{}% of the wait is behind us')
                      .replaceFirst('{}', '${(progress * 100).round()}'),
              ].join(' · '),
              style: theme.textTheme.bodySmall,
            ),
          ],
        ],
      ),
    );
  }
}

/// A vertical line with today in the middle: what's coming above, what's
/// behind us below.
class CounterTimeline extends StatelessWidget {
  const CounterTimeline({super.key, required this.points, required this.onTap});
  final List<CounterPoint> points;
  final ValueChanged<CounterPoint> onTap;
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final loc = MaterialLocalizations.of(context);
    final now = DateTime.now();
    final t = DateTime(now.year, now.month, now.day);
    final future = points.where((p) => !p.target(t).isBefore(t)).toList()
      ..sort((a, b) => b.target(t).compareTo(a.target(t)));
    final past = points.where((p) => p.target(t).isBefore(t)).toList()
      ..sort((a, b) => b.date.compareTo(a.date));
    Widget row(CounterPoint p) {
      final span = SmartSpan.between(now, p.target(now));
      return MergeSemantics(
        child: InkWell(
          onTap: () => onTap(p),
          child: IntrinsicHeight(
            child: Row(
              children: [
                SizedBox(
                  width: 44,
                  child: Stack(
                    alignment: Alignment.center,
                    children: [
                      VerticalDivider(
                        width: 2,
                        thickness: 2,
                        color: theme.colorScheme.outlineVariant,
                      ),
                      CircleAvatar(
                        radius: 16,
                        backgroundColor: theme.colorScheme.surface,
                        child: _emoji(p, size: 16),
                      ),
                    ],
                  ),
                ),
                Expanded(
                  child: FolioSheet(
                    kind: span.future || span.isToday
                        ? FolioKind.time
                        : FolioKind.page,
                    margin: const EdgeInsets.symmetric(vertical: 5),
                    onTap: () => onTap(p),
                    padding: const EdgeInsets.all(14),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          p.title,
                          style: theme.textTheme.titleLarge?.copyWith(
                            fontFamily: 'Editorial',
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        Text(
                          '${loc.formatMediumDate(p.target(now))} · ${span.sentence}',
                          style: theme.textTheme.bodySmall,
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    }

    return Column(
      children: [
        for (final p in future) row(p),
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 6),
          child: Row(
            children: [
              Expanded(
                child: Divider(color: theme.colorScheme.primary, thickness: 2),
              ),
              Flexible(
                flex: 5,
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 8),
                  child: Text(
                    '${tt('Today')} · ${loc.formatMediumDate(now)}',
                    style: theme.textTheme.labelLarge?.copyWith(
                      color: theme.colorScheme.primary,
                    ),
                  ),
                ),
              ),
              Expanded(
                child: Divider(color: theme.colorScheme.primary, thickness: 2),
              ),
            ],
          ),
        ),
        for (final p in past) row(p),
      ],
    );
  }
}

/// R78: two linked dates (and today) on one line, with the time between them.
class LinkedDatesLine extends StatelessWidget {
  const LinkedDatesLine({
    super.key,
    required this.a,
    required this.b,
    required this.aLabel,
    required this.bLabel,
  });
  final DateTime a, b;
  final String aLabel, bLabel;
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final loc = MaterialLocalizations.of(context);
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final first = a.isBefore(b) ? a : b, last = a.isBefore(b) ? b : a;
    final firstLabel = a.isBefore(b) ? aLabel : bLabel,
        lastLabel = a.isBefore(b) ? bLabel : aLabel;
    // 26 Nov 2026: the line covers only the two dates; Today shows only between them.
    final from = first, to = last;
    final withToday = CounterChains.showToday([first, last], today);
    final total = to.difference(from).inDays.clamp(1, 1 << 30);
    double at(DateTime d) => d.difference(from).inDays / total;
    final between = SmartSpan.between(first, last);
    final primary = theme.colorScheme.primary;
    return LayoutBuilder(
      builder: (context, box) {
        final w = box.maxWidth - 24;
        double x(DateTime d) => 12 + w * at(d);
        Widget dot(DateTime d, Color c, double r) => Positioned(
          left: x(d) - r,
          top: 40 - r,
          child: Container(
            width: r * 2,
            height: r * 2,
            decoration: BoxDecoration(
              color: c,
              shape: BoxShape.circle,
              border: Border.all(color: theme.colorScheme.surface, width: 2),
            ),
          ),
        );
        Widget label(
          DateTime d,
          String text, {
          bool below = false,
          TextAlign align = TextAlign.center,
        }) {
          const width = 110.0;
          final left = (x(d) - width / 2).clamp(0.0, box.maxWidth - width);
          return Positioned(
            left: left,
            top: below ? 52 : 0,
            width: width,
            child: Text(
              text,
              textAlign: align,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: theme.textTheme.labelSmall,
            ),
          );
        }

        return SizedBox(
          height: 92,
          child: Stack(
            clipBehavior: Clip.none,
            children: [
              Positioned(
                left: 12,
                right: 12,
                top: 38,
                child: Container(
                  height: 4,
                  decoration: BoxDecoration(
                    color: theme.colorScheme.outlineVariant,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
              Positioned(
                left: x(first),
                width: (x(last) - x(first)).clamp(2.0, double.infinity),
                top: 36,
                child: Container(
                  height: 8,
                  decoration: BoxDecoration(
                    color: primary,
                    borderRadius: BorderRadius.circular(4),
                  ),
                ),
              ),
              dot(first, primary, 8),
              dot(last, primary, 8),
              if (withToday) dot(today, theme.colorScheme.tertiary, 6),
              label(first, '$firstLabel\n${loc.formatShortDate(first)}'),
              label(last, '$lastLabel\n${loc.formatShortDate(last)}'),
              if (withToday) label(today, tt('Today'), below: true),
              Positioned(
                left: x(first),
                width: (x(last) - x(first)).clamp(60.0, double.infinity),
                top: 70,
                child: Text(
                  between.label,
                  textAlign: TextAlign.center,
                  style: theme.textTheme.labelLarge?.copyWith(
                    color: primary,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

class CounterDetail extends StatefulWidget {
  const CounterDetail({
    super.key,
    required this.point,
    required this.all,
    required this.spaceId,
    this.onEdit,
  });
  final CounterPoint point;
  final List<CounterPoint> all;
  final String spaceId;
  final Future<void> Function(Map<String, dynamic> row)? onEdit;
  @override
  State<CounterDetail> createState() => _CounterDetailState();
}

class _CounterDetailState extends State<CounterDetail> {
  final db = Supabase.instance.client;
  late CounterPoint point = widget.point;
  late List<CounterPoint> all = widget.all;

  /// Named timelines (D100); null until loaded or when the backend has none yet.
  List<NamedTimeline>? timelines;
  List<Map<String, dynamic>> get _counterRows => {
    for (final p in all)
      if (p.saved) p.row!['id'].toString(): p.row!,
  }.values.toList();
  Future<void> _loadTimelines() async {
    try {
      final t = await CounterTimelinesStore(db).load();
      if (mounted) setState(() => timelines = t);
    } catch (_) {
      /* timelines not available on this backend yet */
    }
  }

  String? placeName;

  @override
  void initState() {
    super.initState();
    _loadPlace();
    _loadTimelines();
  }

  Future<void> _loadPlace() async {
    final id = point.row?['place_id']?.toString();
    if (id == null) return;
    try {
      final r = await db
          .from('places')
          .select('name')
          .eq('id', id)
          .maybeSingle();
      if (mounted) setState(() => placeName = r?['name']?.toString());
    } catch (_) {}
  }

  Future<void> _reload() async {
    final id = point.row?['id'];
    if (id == null) return;
    final r = await db
        .from('space_counters')
        .select()
        .eq('id', id)
        .maybeSingle();
    if (r == null) {
      if (mounted) Navigator.of(context).pop();
      return;
    }
    if (mounted) {
      final fresh = CountersRules.fromRow(Map<String, dynamic>.from(r));
      setState(
        () => point =
            fresh.where((x) => x.yearly == point.yearly).firstOrNull ??
            fresh.last,
      );
    }
  }

  Future<void> _photos() async {
    final r = point.row;
    if (r == null) return;
    final memory = r['memory_id']?.toString();
    if (memory != null) {
      await Navigator.of(context).push(
        MaterialPageRoute<void>(
          builder: (_) =>
              MemoryViewScreen(memoryId: memory, spaceId: widget.spaceId),
        ),
      );
      return;
    }
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => MemoryEditorScreen(
          spaceId: widget.spaceId,
          prefill: {
            'title': point.title,
            'memory_date': CalendarRules.sqlDate(point.date),
            'place': placeName ?? (r['place_text'] ?? '').toString(),
          },
          onSaved: (id) async {
            try {
              await db
                  .from('space_counters')
                  .update({'memory_id': id})
                  .eq('id', r['id']);
            } catch (_) {}
          },
        ),
      ),
    );
    await _reload();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final loc = MaterialLocalizations.of(context);
    final now = DateTime.now();
    final target = point.target(now);
    final span = SmartSpan.between(now, target);
    final (major, minor) = span.parts();
    final milestone = CounterMilestone.next(point.date, now);
    final r = point.row;
    final people = r == null
        ? const <String>[]
        : List<String>.from(r['people'] as List? ?? const []);
    final at = (r?['at_time'] ?? '').toString();
    Widget fact(IconData icon, String text) =>
        ListTile(dense: true, leading: SpaceIcon(icon), title: Text(text));
    return folioPage(
      appBar: folioBar(
        context,
        art: 'counters',
        title: Text(tt('Counter')),
        actions: [
          if (r != null)
            ItemMenu(
              kind: 'counter',
              recordId: r['id'].toString(),
              title: point.title,
              table: 'space_counters',
              onChanged: () {
                if (mounted) Navigator.of(context).pop();
              },
              onOpen: widget.onEdit == null
                  ? null
                  : () async {
                      await widget.onEdit!(r);
                      await _reload();
                    },
              moreActions: [
                ItemMenuAction(
                  r['pinned'] == true ? 'Unpin' : 'Pin to the top',
                  Icons.push_pin_outlined,
                  () async {
                    await db
                        .from('space_counters')
                        .update({'pinned': r['pinned'] != true})
                        .eq('id', r['id']);
                    await _reload();
                  },
                ),
              ],
            ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          FolioSpread(
            main: [
              FolioSection(
                kind: FolioKind.time,
                children: [
                  Center(child: _counterArt(point, 88)),
                  const SizedBox(height: 12),
                  Text(
                    point.title,
                    textAlign: TextAlign.center,
                    style: theme.textTheme.headlineMedium?.copyWith(
                      fontFamily: 'Editorial',
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 5),
                  Text(
                    [
                      loc.formatFullDate(point.yearly ? target : point.date),
                      if (point.occasionLabel(now) != null)
                        point.occasionLabel(now)!,
                      if (at.length >= 5) at.substring(0, 5),
                    ].join(' · '),
                    textAlign: TextAlign.center,
                    style: theme.textTheme.bodyMedium,
                  ),
                  // R78: the day itself and its anniversary, side by side and clearly named.
                  if (point.yearly && point.yearKnown || point.original != null)
                    Padding(
                      padding: const EdgeInsets.only(top: 12),
                      child: Row(
                        children: [
                          Expanded(
                            child: _dayCard(
                              theme,
                              loc,
                              tt('The day itself'),
                              point.date,
                              SmartSpan.between(now, point.date),
                              highlighted: !point.yearly,
                            ),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: _dayCard(
                              theme,
                              loc,
                              point.occasionLabel(now) ??
                                  tt('Next anniversary'),
                              CounterPoint(
                                id: '',
                                title: '',
                                date: point.date,
                                yearly: true,
                              ).target(now),
                              SmartSpan.between(
                                now,
                                CounterPoint(
                                  id: '',
                                  title: '',
                                  date: point.date,
                                  yearly: true,
                                ).target(now),
                              ),
                              highlighted: point.yearly,
                            ),
                          ),
                        ],
                      ),
                    ),
                  const SizedBox(height: 16),
                  Padding(
                    padding: const EdgeInsets.all(4),
                    child: Column(
                      children: [
                        if (point.yearly)
                          Text(
                            tt(
                              'Next time: {}',
                            ).replaceFirst('{}', loc.formatMediumDate(target)),
                            style: theme.textTheme.labelLarge,
                          ),
                        Text(
                          major,
                          style: theme.textTheme.displaySmall?.copyWith(
                            fontFamily: 'Editorial',
                            fontSize: 42,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        if (minor.isNotEmpty)
                          Text(minor, style: theme.textTheme.titleMedium),
                        if (span.caption.isNotEmpty) Text(span.caption),
                        const Divider(height: 24),
                        Wrap(
                          alignment: WrapAlignment.center,
                          spacing: 16,
                          runSpacing: 4,
                          children: [
                            if (span.years > 0)
                              Text(
                                SmartUnits.format(
                                  span.years * 12 + span.months,
                                  'month',
                                ),
                              ),
                            if (span.totalDays >= 7)
                              Text(SmartUnits.format(span.weeks, 'week')),
                            Text(SmartUnits.format(span.totalDays, 'day')),
                            if (span.totalDays < 60)
                              Text(
                                SmartUnits.format(span.totalDays * 24, 'hour'),
                              ),
                          ],
                        ),
                      ],
                    ),
                  ),
                  if (point.progress(now) != null)
                    Padding(
                      padding: const EdgeInsets.only(top: 10),
                      child: Column(
                        children: [
                          ClipRRect(
                            borderRadius: BorderRadius.circular(6),
                            child: LinearProgressIndicator(
                              value: point.progress(now),
                              minHeight: 10,
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            tt('{}% of the wait is behind us').replaceFirst(
                              '{}',
                              '${(point.progress(now)! * 100).round()}',
                            ),
                            style: theme.textTheme.bodySmall,
                          ),
                        ],
                      ),
                    ),
                ],
              ),
            ],
            side: [
              if (milestone != null)
                FolioSheet(
                  kind: FolioKind.page,
                  padding: const EdgeInsets.symmetric(vertical: 6),
                  child: ListTile(
                    leading: const Text('🎉', style: TextStyle(fontSize: 24)),
                    title: Text(
                      tt('Next milestone: {}')
                          .replaceFirst('{}', milestone.label),
                    ),
                    subtitle: Text(
                      '${loc.formatMediumDate(milestone.on)} · '
                      '${SmartSpan.between(now, milestone.on).sentence}',
                    ),
                  ),
                ),
              if ((r?['description'] ?? '').toString().trim().isNotEmpty)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 8),
                  child: Text(
                    r!['description'].toString(),
                    style: theme.textTheme.bodyLarge,
                  ),
                ),
              if (placeName != null ||
                  (r?['place_text'] ?? '').toString().isNotEmpty)
                fact(
                  Icons.place_outlined,
                  placeName ?? r!['place_text'].toString(),
                ),
              if (people.isNotEmpty)
                fact(Icons.people_outline, people.join(', ')),
              if (r?['category'] != null)
                fact(
                  Icons.label_outline,
                  tt(CounterCategories.labels[r!['category']] ?? 'Other'),
                ),
              if (point.source != null)
                fact(
                  Icons.info_outline,
                  tt('From {}. Change it there.')
                      .replaceFirst('{}', tt(point.source!)),
                ),
              const SizedBox(height: 8),
              if (r != null)
                OutlinedButton.icon(
                  onPressed: _photos,
                  icon: SpaceIcon(
                    r['memory_id'] == null
                        ? Icons.add_a_photo_outlined
                        : Icons.photo_library_outlined,
                  ),
                  label: Text(
                    tt(
                      r['memory_id'] == null
                          ? 'Add photos and the story'
                          : 'Open the photos and story',
                    ),
                  ),
                ),
              const SizedBox(height: 8),
              // 26 Nov 2026 (D100): named timelines; this counter can be on several.
              if (r != null && timelines != null)
                FolioSheet(
                  kind: FolioKind.time,
                  padding: EdgeInsets.zero,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      ListTile(
                        leading: const SpaceIcon(Icons.timeline),
                        title: Text(tt('Timelines')),
                        subtitle: Text(
                          tt(
                            'See the time between this and other counters on a named timeline.',
                          ),
                        ),
                      ),
                      for (final t in timelines!.where(
                        (t) => t.counterIds.contains(r['id'].toString()),
                      ))
                        ListTile(
                          dense: true,
                          contentPadding: const EdgeInsetsDirectional.only(
                            start: 56,
                            end: 16,
                          ),
                          title: Text(t.title),
                          trailing: const SpaceIcon(Icons.chevron_right),
                          onTap: () async {
                            await Navigator.of(context).push(
                              MaterialPageRoute<void>(
                                builder: (_) => TimelineScreen(
                                  timeline: t,
                                  counters: _counterRows,
                                ),
                              ),
                            );
                            await _loadTimelines();
                          },
                        ),
                      Padding(
                        padding: const EdgeInsets.fromLTRB(12, 0, 12, 8),
                        child: Align(
                          alignment: AlignmentDirectional.centerStart,
                          child: TextButton.icon(
                            icon: const SpaceIcon(Icons.add_link),
                            label: Text(tt('Add to a timeline')),
                            onPressed: () async {
                              if (await addCounterToTimeline(
                                context,
                                r,
                                timelines!,
                              )) {
                                await _loadTimelines();
                              }
                            },
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }
}

Widget _dayCard(
  ThemeData theme,
  MaterialLocalizations loc,
  String title,
  DateTime date,
  SmartSpan span, {
  bool highlighted = false,
}) => Card(
  elevation: 0,
  color: highlighted
      ? theme.colorScheme.secondaryContainer
      : theme.colorScheme.surfaceContainerHighest,
  child: Padding(
    padding: const EdgeInsets.all(12),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(title, style: theme.textTheme.labelLarge),
        Text(loc.formatMediumDate(date), style: theme.textTheme.bodySmall),
        const SizedBox(height: 4),
        Text(
          span.isToday ? tt('Today') : span.sentence,
          style: theme.textTheme.titleSmall?.copyWith(
            fontWeight: FontWeight.w700,
          ),
        ),
      ],
    ),
  ),
);

/// The editable date doubles as the preview. Recurring counters count down
/// to their next occurrence while keeping the original year visible.
class CounterDatePreview extends StatelessWidget {
  const CounterDatePreview({
    super.key,
    required this.date,
    required this.yearly,
    required this.emoji,
    required this.onEmoji,
    required this.onPickDate,
  });

  final DateTime? date;
  final bool yearly;
  final String emoji;
  final ValueChanged<String> onEmoji;
  final VoidCallback onPickDate;

  Future<void> _chooseIcon(BuildContext context, String label) async {
    FocusManager.instance.primaryFocus?.unfocus();
    final selected = await showModalBottomSheet<String>(
      context: context,
      showDragHandle: true,
      useSafeArea: true,
      isScrollControlled: true,
      builder: (sheet) => SafeArea(
        top: false,
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(label, style: Theme.of(sheet).textTheme.titleLarge),
              const SizedBox(height: 12),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                alignment: WrapAlignment.center,
                children: [
                  for (final icon in {
                    ...CounterCategories.suggestions,
                    if (emoji.isNotEmpty) emoji,
                  })
                    IconButton.filledTonal(
                      style: IconButton.styleFrom(
                        minimumSize: const Size(52, 52),
                      ),
                      isSelected: emoji == icon,
                      icon: Text(icon, style: const TextStyle(fontSize: 24)),
                      onPressed: () =>
                          Navigator.pop(sheet, emoji == icon ? '' : icon),
                    ),
                ],
              ),
              if (emoji.isNotEmpty)
                TextButton(
                  onPressed: () => Navigator.pop(sheet, ''),
                  child: Text(tt('Clear')),
                ),
            ],
          ),
        ),
      ),
    );
    if (selected != null && context.mounted) onEmoji(selected);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final today = DateTime.now();
    final point = date == null
        ? null
        : CounterPoint(id: 'preview', title: '', date: date!, yearly: yearly);
    final target = point?.target(today);
    final span = target == null ? null : SmartSpan.between(today, target);
    final label = OneSpacePhrases.arabic
        ? 'اختر رمز العدّاد'
        : 'Choose counter icon';
    final loc = MaterialLocalizations.of(context);
    final large = MediaQuery.textScalerOf(context).scale(16) > 22;
    return FolioSheet(
      kind: span != null && !span.future && !span.isToday
          ? FolioKind.page
          : FolioKind.time,
      tone: 'jade',
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      child: Flex(
        direction: large ? Axis.vertical : Axis.horizontal,
        crossAxisAlignment: large
            ? CrossAxisAlignment.start
            : CrossAxisAlignment.center,
        children: [
          Tooltip(
            message: label,
            child: InkResponse(
              onTap: () => _chooseIcon(context, label),
              child: Stack(
                children: [
                  CounterDial(
                    progress: point?.progress(today),
                    size: 68,
                    child: AnimatedSwitcher(
                      duration: folioMotion(context),
                      child: emoji.isEmpty
                          ? const SpaceIcon(Icons.hourglass_bottom_outlined)
                          : Text(
                              emoji,
                              key: ValueKey(emoji),
                              style: const TextStyle(fontSize: 28),
                            ),
                    ),
                  ),
                  PositionedDirectional(
                    end: 0,
                    bottom: 0,
                    child: CircleAvatar(
                      radius: 11,
                      backgroundColor: colors.primary,
                      child: SpaceIcon(
                        Icons.edit_outlined,
                        color: colors.onPrimary,
                        size: 14,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(width: 12, height: 8),
          Flexible(
            flex: large ? 0 : 1,
            child: Semantics(
              button: true,
              child: InkWell(
                borderRadius: BorderRadius.circular(12),
                onTap: onPickDate,
                child: ConstrainedBox(
                  constraints: const BoxConstraints(minHeight: 52),
                  child: Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            if (date != null)
                              Text(
                                loc.formatShortDate(date!),
                                style: theme.textTheme.labelLarge?.copyWith(
                                  color: colors.onSurfaceVariant,
                                ),
                              ),
                            Text(
                              span?.sentence ??
                                  tt(requiredLabel('Choose a date')),
                              style: theme.textTheme.titleLarge?.copyWith(
                                fontFamily: 'Editorial',
                                color: colors.primary,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            if (date != null &&
                                yearly &&
                                !DateUtils.isSameDay(target, date))
                              Text(
                                tt('Next time: {}').replaceFirst(
                                  '{}',
                                  loc.formatShortDate(target!),
                                ),
                                style: theme.textTheme.bodySmall,
                              ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 8),
                      SpaceIcon(
                        Icons.edit_calendar_outlined,
                        color: colors.primary,
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class CounterEditor extends StatefulWidget {
  const CounterEditor({
    super.key,
    required this.spaceId,
    this.scope,
    this.existing,
    this.initialDate,
    this.source,
    this.others = const [],
  });
  final String spaceId;

  /// QA account-owned scope; null on Production.
  final AccountContentScope? scope;
  final Map<String, dynamic>? existing;
  final DateTime? initialDate;
  final CounterSource? source;
  final List<CounterPoint> others;
  @override
  State<CounterEditor> createState() => _CounterEditorState();
}

class _CounterEditorState extends State<CounterEditor>
    with FormChangeTracker<CounterEditor> {
  final db = Supabase.instance.client;
  late final TextEditingController title, description, placeText, personName;
  late String emoji, category;
  DateTime? date;
  TimeOfDay? time;
  String? placeId;
  late bool yearly, pinned, shared;
  late List<String> people;
  List<Map<String, dynamic>> places = [];
  SpacePeople? who;
  bool saving = false, choosingSource = false;
  String? error;

  @override
  String get signature => [
    title.text,
    description.text,
    placeText.text,
    emoji,
    category,
    date,
    time,
    placeId,
    yearly,
    pinned,
    shared,
    people.join(','),
  ].join('|');

  @override
  void initState() {
    super.initState();
    final e =
        widget.existing ?? widget.source?.prefill ?? const <String, dynamic>{};
    title = TextEditingController(text: (e['title'] ?? '').toString());
    description = TextEditingController(
      text: (e['description'] ?? '').toString(),
    );
    placeText = TextEditingController(text: (e['place_text'] ?? '').toString());
    personName = TextEditingController();
    emoji = (e['emoji'] ?? '').toString();
    category = (e['category'] ?? 'love').toString();
    date =
        DateTime.tryParse((e['on_date'] ?? '').toString()) ??
        widget.initialDate;
    final t = (e['at_time'] ?? '').toString();
    if (t.length >= 5) {
      time = TimeOfDay(
        hour: int.parse(t.substring(0, 2)),
        minute: int.parse(t.substring(3, 5)),
      );
    }
    placeId = e['place_id']?.toString();
    yearly = e['yearly'] == true;
    pinned = e['pinned'] == true;
    shared =
        (e['visibility'] ?? 'shared') == 'shared' &&
        (widget.existing != null || widget.scope?.canCreateShared != false);
    people = List<String>.from(e['people'] as List? ?? const []);
    SpacePeople.load().then((p) {
      if (mounted) setState(() => who = p);
    });
    final sc = widget.scope;
    final me = sc?.privateSpaceId ?? db.auth.currentUser?.id;
    var placeQuery = db.from('places').select('id,name,visibility');
    placeQuery = sc == null
        ? placeQuery.eq('space_id', widget.spaceId)
        : placeQuery.or(
            sc.sharedSpaceId == null
                ? 'private_space_id.eq.$me'
                : 'private_space_id.eq.$me,space_id.eq.${sc.sharedSpaceId}',
          );
    placeQuery.isFilter('archived_at', null).order('name').then((rows) {
      if (mounted) {
        setState(() => places = List<Map<String, dynamic>>.from(rows));
      }
    }, onError: (_) {});
  }

  @override
  void dispose() {
    title.dispose();
    description.dispose();
    placeText.dispose();
    personName.dispose();
    super.dispose();
  }

  /// QA: a private counter links only private places, a shared one shared places.
  List<Map<String, dynamic>> get _places => widget.scope == null
      ? places
      : [
          for (final p in places)
            if ((p['visibility'] == 'shared') == shared) p,
        ];

  Future<void> _chooseSource() async {
    if (choosingSource || saving) return;
    FocusManager.instance.primaryFocus?.unfocus();
    setState(() => choosingSource = true);
    CounterSource? result;
    try {
      result = await pickCounterSource(
        context,
        widget.spaceId,
        scope: widget.scope,
      );
    } finally {
      if (mounted) setState(() => choosingSource = false);
    }
    final source = result;
    if (!mounted || source == null) return;
    setState(() {
      title.text = source.title;
      date = source.date;
      time = null;
      emoji = source.emoji;
      category = source.category;
      yearly = source.yearly;
      // Never expand a private draft's audience when copying a date.
      if (widget.scope != null && shared && !source.shared) placeId = null;
      shared = shared && source.shared;
    });
  }

  Future<void> _pickDate() async {
    FocusManager.instance.primaryFocus?.unfocus();
    final first = DateTime(1900);
    final last = DateTime(2100);
    final day = date ?? DateTime.now();
    final d = await showDatePicker(
      context: context,
      initialDate: day.isBefore(first)
          ? first
          : day.isAfter(last)
          ? last
          : day,
      firstDate: first,
      lastDate: last,
    );
    if (mounted && d != null) setState(() => date = d);
  }

  Future<void> _pickTime() async {
    FocusManager.instance.primaryFocus?.unfocus();
    final picked = await showTimePicker(
      context: context,
      initialTime: time ?? const TimeOfDay(hour: 19, minute: 0),
    );
    if (mounted && picked != null) setState(() => time = picked);
  }

  void _addPerson() {
    final name = personName.text.trim();
    if (name.isEmpty || people.contains(name) || people.length >= 20) return;
    setState(() {
      people.add(name);
      personName.clear();
    });
  }

  Future<void> _save() async {
    if (saving || choosingSource || date == null || title.text.trim().isEmpty) {
      return;
    }
    setState(() {
      saving = true;
      error = null;
    });
    final values = <String, dynamic>{
      'title': title.text.trim(),
      'description': description.text.trim(),
      'emoji': emoji,
      'category': category,
      'on_date': CalendarRules.sqlDate(date!),
      'at_time': time == null
          ? null
          : '${time!.hour.toString().padLeft(2, '0')}:${time!.minute.toString().padLeft(2, '0')}',
      'place_id': placeId,
      'place_text': placeId == null ? placeText.text.trim() : '',
      'people': people,
      'yearly': yearly,
      'pinned': pinned,
      'visibility': shared ? 'shared' : 'private',
    };
    final sc = widget.scope;
    try {
      if (widget.existing == null) {
        await db
            .from('space_counters')
            .insert(
              sc == null
                  ? {...values, 'space_id': widget.spaceId}
                  : {...values, ...sc.fieldsForNew(shared: shared)},
            );
      } else {
        // QA: an existing counter keeps its owner and scope.
        if (sc != null) values.remove('visibility');
        await db
            .from('space_counters')
            .update(values)
            .eq('id', widget.existing!['id']);
      }
      markClean();
      if (mounted) Navigator.of(context).pop(true);
    } on PostgrestException catch (e) {
      if (mounted) setState(() => error = e.message);
    } catch (_) {
      if (mounted) {
        setState(
          () => error = 'Could not save. Check your connection and try again.',
        );
      }
    } finally {
      if (mounted) setState(() => saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final me = who?.me;
    final partnerName = who?.paired == true ? who!.partnerName : null;
    final hasStory =
        description.text.trim().isNotEmpty ||
        placeText.text.trim().isNotEmpty ||
        placeId != null ||
        people.isNotEmpty;
    return EditorScaffold(
      illustration: Icons.hourglass_bottom_outlined,
      title: widget.existing == null ? 'New counter' : 'Edit counter',
      isNew: widget.existing == null,
      saving: saving,
      listenTo: [title, description, placeText],
      // A prefilled source is an intentional new item even without further edits.
      isChanged: () =>
          widget.existing == null && widget.source != null ? true : changed,
      isComplete: () =>
          !choosingSource && title.text.trim().isNotEmpty && date != null,
      onSave: _save,
      meta: MetaStrip(
        personal: widget.spaceId.isEmpty,
        enabled: widget.existing == null || widget.scope == null,
        value: MetaValues(shared: shared),
        people: who,
        showBelongs: false,
        showDate: false,
        onChanged: (v) => setState(() {
          if (widget.scope != null && v.shared != shared) placeId = null;
          shared = v.shared;
        }),
      ),
      body: ListView(
        keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
        padding: const EdgeInsets.fromLTRB(18, 8, 18, 24),
        children: [
          FolioSpread(
            main: [
              TextField(
                controller: title,
                style: theme.textTheme.titleLarge?.copyWith(
                  fontFamily: 'Editorial',
                  fontWeight: FontWeight.w700,
                ),
                minLines: 1,
                maxLines: 3,
                textInputAction: TextInputAction.done,
                maxLength: 120,
                textCapitalization: TextCapitalization.sentences,
                decoration: InputDecoration(
                  labelText: tt(requiredLabel('Title')),
                  floatingLabelBehavior: FloatingLabelBehavior.always,
                  hintText: OneSpacePhrases.arabic
                      ? 'يوم التخرّج…'
                      : 'Graduation day…',
                  hintStyle: theme.textTheme.titleMedium?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                  filled: true,
                  fillColor: SpaceDesign.of(context).tint('blue'),
                ),
              ),
              const SizedBox(height: 6),
              CounterDatePreview(
                date: date,
                yearly: yearly,
                emoji: emoji,
                onEmoji: (value) => setState(() => emoji = value),
                onPickDate: _pickDate,
              ),
              Wrap(
                alignment: WrapAlignment.spaceBetween,
                children: [
                  if (widget.existing == null)
                    Tooltip(
                      message: tt(
                        'Choose from calendar, dates, occasions, flights or trips',
                      ),
                      child: TextButton.icon(
                        onPressed: choosingSource || saving
                            ? null
                            : _chooseSource,
                        icon: SpaceIcon(
                          choosingSource
                              ? Icons.hourglass_bottom_outlined
                              : Icons.auto_stories_outlined,
                          size: 19,
                        ),
                        label: Text(
                          choosingSource
                              ? (OneSpacePhrases.arabic
                                    ? 'جارٍ تحميل التواريخ…'
                                    : 'Loading dates…')
                              : (OneSpacePhrases.arabic
                                    ? 'من تاريخ محفوظ'
                                    : 'Use a saved date'),
                        ),
                      ),
                    ),
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Flexible(
                        child: TextButton.icon(
                          icon: const SpaceIcon(Icons.schedule, size: 19),
                          label: Text(
                            time?.format(context) ??
                                (OneSpacePhrases.arabic
                                    ? 'أضف وقتًا'
                                    : 'Add time'),
                          ),
                          onPressed: _pickTime,
                        ),
                      ),
                      if (time != null)
                        IconButton(
                          tooltip: tt('Clear'),
                          icon: const SpaceIcon(Icons.close),
                          onPressed: () => setState(() => time = null),
                        ),
                    ],
                  ),
                ],
              ),
              const SizedBox(height: 12),
              ChoicePickerField<String>(
                label: 'Kind',
                selected: category,
                options: CounterCategories.labels,
                icons: const {
                  'love': Icons.favorite_border,
                  'family': Icons.people_outline,
                  'home': Icons.home_outlined,
                  'travel': Icons.luggage_outlined,
                  'work': Icons.work_outline,
                  'study': Icons.auto_stories_outlined,
                  'health': Icons.eco_outlined,
                  'life': Icons.star_outline,
                  'other': Icons.push_pin_outlined,
                },
                onSelected: (v) {
                  if (v == null) return;
                  setState(() {
                    category = v;
                    if (emoji.isEmpty) emoji = CounterCategories.emoji[v] ?? '';
                  });
                },
              ),
              Wrap(
                spacing: 10,
                runSpacing: 6,
                children: [
                  OptionChip(
                    label: 'Every year',
                    help: tt('Count down to the next time it comes round'),
                    icon: Icons.repeat_rounded,
                    value: yearly,
                    onChanged: (v) => setState(() => yearly = v),
                  ),
                  OptionChip(
                    label: 'Pin to the top',
                    help: tt('Shown big at the top of Counters'),
                    icon: Icons.push_pin_outlined,
                    value: pinned,
                    onChanged: (v) => setState(() => pinned = v),
                  ),
                ],
              ),
              const SizedBox(height: 14),
            ],
            side: [
              ExpansionTile(
                initiallyExpanded: hasStory,
                onExpansionChanged: (_) =>
                    FocusManager.instance.primaryFocus?.unfocus(),
                maintainState: true,
                tilePadding: EdgeInsets.zero,
                childrenPadding: const EdgeInsets.only(top: 12, bottom: 16),
                shape: const Border(),
                collapsedShape: const Border(),
                leading: SpaceIcon(
                  Icons.sticky_note_2_outlined,
                  color: theme.colorScheme.primary,
                ),
                title: Text(
                  tt('More details'),
                  style: theme.textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
                subtitle: Text(
                  [
                    tt('The story'),
                    tt('Place'),
                    tt('Who was there'),
                  ].join(' · '),
                ),
                expandedCrossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  TextField(
                    controller: description,
                    minLines: 2,
                    maxLines: 6,
                    maxLength: 4000,
                    textCapitalization: TextCapitalization.sentences,
                    decoration: InputDecoration(labelText: tt('Description')),
                  ),
                  if (_places.isNotEmpty)
                    ChoicePickerField<String>(
                      label: 'One of our places',
                      icon: Icons.map_outlined,
                      selected: _places.any((p) => p['id'] == placeId)
                          ? placeId
                          : null,
                      noneLabel: 'None',
                      options: {
                        for (final place in _places)
                          place['id'].toString(): place['name'].toString(),
                      },
                      onSelected: (v) => setState(() => placeId = v),
                    ),
                  if (placeId == null)
                    TextField(
                      controller: placeText,
                      maxLength: 200,
                      decoration: InputDecoration(
                        labelText: tt('Place'),
                        prefixIcon: const SpaceIcon(Icons.place_outlined),
                      ),
                    ),
                  const FormSection('Who was there'),
                  Wrap(
                    spacing: 6,
                    runSpacing: 4,
                    children: [
                      for (final name in {
                        if (me != null) tt('Me'),
                        ?partnerName,
                        ...people,
                      })
                        FilterChip(
                          label: Text(name),
                          selected: people.contains(name),
                          onSelected: (on) => setState(
                            () => on ? people.add(name) : people.remove(name),
                          ),
                        ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: personName,
                    decoration: InputDecoration(
                      hintText: tt('Add someone else'),
                      suffixIcon: IconButton(
                        tooltip: tt('Add someone else'),
                        icon: const SpaceIcon(Icons.person_add_alt_outlined),
                        onPressed: _addPerson,
                      ),
                    ),
                    onSubmitted: (_) => _addPerson(),
                  ),
                ],
              ),
            ],
          ),
          if (error != null)
            Padding(
              padding: const EdgeInsets.only(top: 12),
              child: Text(
                tt(error!),
                style: TextStyle(color: Theme.of(context).colorScheme.error),
              ),
            ),
          const SizedBox(height: 24),
        ],
      ),
    );
  }
}
