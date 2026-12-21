import 'package:onespace/theme/space_icon.dart';

import 'package:onespace/theme/space_design.dart';

import '../plans/checklist_art.dart';
import 'today_scope.dart';
import '../../core/item_menu.dart';

import 'package:material_ui/material_ui.dart';

import 'today_attention_rules.dart';
import 'today_journal.dart';

import 'package:onespace/l10n/phrases.dart';

class TodayAttentionSection extends StatefulWidget {
  const TodayAttentionSection({
    super.key,
    required this.items,
    required this.onOpen,
    required this.onSnooze,
    this.onOpenPlans,
    this.onOpenCheckins,
    this.onOpenTask,
    this.onOpenRequest,
    this.scoped = false,
    this.taskTone = 'blue',
    this.onOpenReminder,
    this.loading = false,
    this.error,
    this.onRetry,
    this.leading = const [],
  });
  final List<TodayAttentionItem> items;

  /// Rows that come before the action queue, e.g. "3 items to sort" (R52).
  final List<Widget> leading;
  final void Function(String activityId) onOpen;
  final Future<void> Function(TodayAttentionItem item, int days) onSnooze;
  final VoidCallback? onOpenPlans;
  final VoidCallback? onOpenCheckins;
  final ValueChanged<String>? onOpenTask, onOpenRequest;
  final bool scoped;
  final String taskTone;
  final void Function(String reminderId)? onOpenReminder;
  final bool loading;
  final String? error;
  final VoidCallback? onRetry;
  @override
  State<TodayAttentionSection> createState() => _TodayAttentionSectionState();
}

class _TodayAttentionSectionState extends State<TodayAttentionSection> {
  bool showAll = false;
  @override
  Widget build(BuildContext context) {
    final items = widget.items;
    final now = DateTime.now();
    bool lateReminder(TodayAttentionItem item) =>
        (item.isReminder || item.source == 'reminder') &&
        ((item.daysUntil(now) ?? 0) < 0 || item.reason == 'Overdue reminder');
    return TodaySectionCard(
      icon: Icons.notifications_active_outlined,
      title: tt('Needs your attention'),
      count: items.isEmpty && widget.leading.isEmpty
          ? null
          : items.length + widget.leading.length,
      children: [
        if (widget.loading && items.isEmpty)
          ListTile(
            leading: SizedBox(
              width: 20,
              height: 20,
              child: CircularProgressIndicator(strokeWidth: 2),
            ),
            title: Text(tt('Checking for actions that need you…')),
          ),
        if (widget.error != null)
          ListTile(
            leading: const SpaceIcon(Icons.error_outline),
            title: Text(tt(widget.error!)),
            trailing: TextButton(
              onPressed: widget.onRetry,
              child: Text(tt('Retry')),
            ),
          ),
        if (items.isEmpty &&
            widget.leading.isEmpty &&
            !widget.loading &&
            widget.error == null)
          TodayEmptyHint(
            widget.scoped
                ? todayCopy('No matching actions.', 'لا توجد إجراءات مطابقة.')
                : tt('Nothing is waiting on you right now.'),
          ),
        if (items.isNotEmpty || widget.leading.isNotEmpty)
          _TodayGrid(
            children: [
              for (final item in (showAll ? items : items.take(3)))
                TodayActionCard(
                  art: switch (item.source) {
                    'checkin' => 'feelings',
                    'task' => ChecklistArt.forList(item.title),
                    'reminder' => 'reminders',
                    _ =>
                      item.kind == 'mention'
                          ? 'message'
                          : item.isReminder
                          ? 'reminders'
                          : 'activities',
                  },
                  tone: lateReminder(item) || item.source == 'checkin'
                      ? 'rose'
                      : item.source == 'task'
                      ? widget.taskTone
                      : 'amber',
                  title: item.title,
                  detail: tt(item.reason ?? item.relativeLabel(now)),
                  late: lateReminder(item),
                  onTap: () {
                    if (item.source == 'reminder') {
                      widget.onOpenReminder?.call(item.id);
                    } else if (item.source == 'checkin') {
                      if (widget.onOpenRequest != null) {
                        widget.onOpenRequest!(item.id);
                      } else {
                        widget.onOpenCheckins?.call();
                      }
                    } else if (item.source == 'task') {
                      if (widget.onOpenTask != null) {
                        widget.onOpenTask!(item.id);
                      } else {
                        widget.onOpenPlans?.call();
                      }
                    } else if (item.activityId.isNotEmpty) {
                      widget.onOpen(item.activityId);
                    }
                  },
                  trailing: PopupMenuButton<int>(
                    tooltip: tt('Snooze for me'),
                    icon: const SpaceIcon(Icons.more_horiz, size: 22),
                    onSelected: (days) => widget.onSnooze(item, days),
                    itemBuilder: (_) => [
                      iconMenuItem(1, Icons.snooze_outlined, 'Until tomorrow'),
                      iconMenuItem(3, Icons.snooze_outlined, 'For 3 days'),
                      iconMenuItem(7, Icons.snooze_outlined, 'For a week'),
                    ],
                  ),
                ),
              ...widget.leading,
            ],
          ),
        if (items.length > 3)
          TextButton(
            onPressed: () => setState(() => showAll = !showAll),
            child: Text(
              tt(showAll ? tt('Show fewer') : 'Show all ${items.length}'),
            ),
          ),
      ],
    );
  }
}

class TodayCalendarSection extends StatefulWidget {
  const TodayCalendarSection({
    super.key,
    required this.entries,
    this.times = const {},
    this.locations = const {},
    this.scopes = const {},
    required this.onOpen,
    this.onOpenActivity,
    this.onOpenTask,
    this.onOpenEvent,
    this.scoped = false,
    this.onOpenExperience,
    this.onOpenTrip,
    this.onOpenOccasion,
    this.onOpenPlans,
    this.onOpenReminder,
    this.leading = const [],
  });

  /// Shown at the top of the Today block, e.g. "On this day" (spec 3.5).
  final List<Widget> leading;
  final List<TodayCalendarEntry> entries;
  final Map<String, DateTime> times;
  final Map<String, String> locations;
  final Map<TodayRef, TodayScope> scopes;
  final VoidCallback onOpen;
  final void Function(String id)? onOpenActivity;
  final ValueChanged<String>? onOpenTask, onOpenEvent;
  final bool scoped;
  final void Function(String id)? onOpenExperience;
  final void Function(String id)? onOpenTrip;
  final void Function(String id)? onOpenOccasion;
  final VoidCallback? onOpenPlans;
  final void Function(String id)? onOpenReminder;
  @override
  State<TodayCalendarSection> createState() => _TodayCalendarSectionState();
}

class _TodayCalendarSectionState extends State<TodayCalendarSection> {
  bool expanded = false;
  static final _airportPair = RegExp(r'^[A-Z]{3}\s*[→↔]\s*[A-Z]{3}$');

  // Keep the travel direction and arrow glyph when an Arabic device displays
  // Latin airport codes or the system font lacks mathematical symbols.
  Widget _title(String value, TextStyle? style) {
    final route = _airportPair.hasMatch(value.trim());
    return Text(
      value,
      textDirection: route ? TextDirection.ltr : null,
      maxLines: 2,
      overflow: TextOverflow.ellipsis,
      style: route
          ? (style ?? const TextStyle()).copyWith(
              fontFamilyFallback: [...?style?.fontFamilyFallback, 'Editorial'],
            )
          : style,
    );
  }

  DateTime? _start(TodayCalendarEntry entry) {
    final t = entry.source == 'calendar' ? widget.times[entry.id] : null;
    return t != null && DateUtils.isSameDay(t, entry.date) ? t : null;
  }

  @override
  Widget build(BuildContext context) {
    final today = DateUtils.dateOnly(DateTime.now());
    final agenda =
        widget.entries
            .where((e) => e.date.isBefore(DateUtils.addDaysToDate(today, 8)))
            .toList()
          ..sort(
            (a, b) => (_start(a) ?? a.date).compareTo(_start(b) ?? b.date),
          );
    // A trip and its first itinerary item can arrive in either order. They
    // share one destination. Match only visible rows by trip and local day,
    // never by title, and leave other days and unlinked events independent.
    final starts = <(String, DateTime), TodayCalendarEntry>{
      if (widget.onOpenTrip != null)
        for (final row in agenda)
          if (row.source == 'trip' && row.tripId?.isNotEmpty == true)
            (row.tripId!, DateUtils.dateOnly(row.date)): row,
    };
    final details = <TodayCalendarEntry, List<String>>{};
    final entries = <TodayCalendarEntry>[];
    for (final row in agenda) {
      final parent = row.source == 'trip_item' && row.tripId != null
          ? starts[(row.tripId!, DateUtils.dateOnly(row.date))]
          : null;
      if (parent == null) {
        entries.add(row);
      } else {
        (details[parent] ??= []).add(row.title);
      }
    }
    final visible = expanded ? entries : entries.take(2).toList();
    final design = SpaceDesign.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsetsDirectional.fromSTEB(4, 2, 4, 7),
          child: Row(
            children: [
              Expanded(
                child: Semantics(
                  header: true,
                  child: Text(
                    todayCopy('Up next', 'القادم'),
                    style: design.title(25),
                  ),
                ),
              ),
              if (entries.isNotEmpty)
                Flexible(
                  child: Align(
                    alignment: AlignmentDirectional.centerEnd,
                    child: TextButton(
                      style: TextButton.styleFrom(
                        foregroundColor: design.link,
                        padding: EdgeInsets.zero,
                        minimumSize: const Size(48, 40),
                        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      ),
                      onPressed: widget.onOpen,
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Flexible(
                            child: Text(
                              tt('Calendar'),
                              style: const TextStyle(
                                fontSize: 14,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                          const SizedBox(width: 5),
                          const SpaceIcon(Icons.north_east, size: 17),
                        ],
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
        ...widget.leading,
        if (entries.isEmpty)
          TextButton(
            onPressed: widget.onOpen,
            child: Text(
              todayCopy(
                'Nothing planned this week · Open calendar',
                'لا خطط هذا الأسبوع · افتح التقويم',
              ),
            ),
          )
        else
          _TodayGrid(
            children: [
              for (final row in visible)
                _row(row, today, details[row] ?? const []),
            ],
          ),
        if (entries.length > 2)
          TextButton(
            onPressed: () => setState(() => expanded = !expanded),
            child: Text(
              expanded
                  ? todayCopy('Show less', 'عرض أقل')
                  : todayCopy(
                      'Show all (${entries.length})',
                      'عرض الكل (${entries.length})',
                    ),
            ),
          ),
      ],
    );
  }

  Widget _row(
    TodayCalendarEntry entry,
    DateTime today,
    List<String> itinerary,
  ) {
    final t = _start(entry);
    final localizations = MaterialLocalizations.of(context);
    final overdue = entry.date.isBefore(today);
    final label = overdue
        ? todayCopy('Overdue', 'متأخر')
        : !DateUtils.isSameDay(today, entry.date)
        ? localizations.formatShortMonthDay(entry.date)
        : t == null
        ? tt('Today')
        : localizations.formatTimeOfDay(
            TimeOfDay.fromDateTime(t),
            alwaysUse24HourFormat: MediaQuery.alwaysUse24HourFormatOf(context),
          );
    final design = SpaceDesign.of(context);
    final narrow = MediaQuery.sizeOf(context).width < 370;
    final info = _agendaArt(entry);
    final scope = widget.scopes[calendarRef(entry)];
    final place = entry.source == 'calendar'
        ? widget.locations[entry.id]
        : null;
    final detail =
        place ??
        switch (scope) {
          TodayScope.mine => tt('Only me'),
          TodayScope.together => tt('Shared'),
          _ => info.label,
        };
    return _TodayTile(
      art: info.art,
      tone: overdue ? 'rose' : info.tone,
      title: _title(entry.title, _titleStyle(context)),
      trailing: Padding(
        padding: EdgeInsetsDirectional.fromSTEB(1, 13, narrow ? 8 : 12, 0),
        child: Text(
          label,
          textAlign: TextAlign.end,
          style: TextStyle(
            color: overdue ? Theme.of(context).colorScheme.error : design.ink,
            fontSize: narrow ? 12.4 : 14.2,
            fontWeight: FontWeight.w700,
            letterSpacing: OneSpacePhrases.arabic ? 0 : -.4,
          ),
        ),
      ),
      detail: itinerary.isNotEmpty
          ? Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                for (final stop in itinerary)
                  _title(stop, _detailStyle(context)),
              ],
            )
          : Row(
              children: [
                if (scope != null) ...[
                  SpaceIcon(
                    scope == TodayScope.mine
                        ? Icons.lock_outline
                        : Icons.people_alt_outlined,
                    size: 15,
                    color: design.sub,
                    semanticLabel: scope == TodayScope.mine
                        ? tt('Only me')
                        : tt('Shared'),
                  ),
                  const SizedBox(width: 5),
                ],
                Expanded(
                  child: Text(
                    detail,
                    style: _detailStyle(context),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ],
            ),
      onTap: () {
        if (entry.reminderId != null && widget.onOpenReminder != null) {
          widget.onOpenReminder!(entry.reminderId!);
        } else if (entry.activityId != null && widget.onOpenActivity != null) {
          widget.onOpenActivity!(entry.activityId!);
        } else if (entry.occasionId != null && widget.onOpenOccasion != null) {
          widget.onOpenOccasion!(entry.occasionId!);
        } else if (entry.tripId != null && widget.onOpenTrip != null) {
          widget.onOpenTrip!(entry.tripId!);
        } else if (entry.source == 'experience' &&
            entry.experienceId != null &&
            widget.onOpenExperience != null) {
          widget.onOpenExperience!(entry.experienceId!);
        } else if (entry.source == 'todo' &&
            entry.id != null &&
            widget.onOpenTask != null) {
          widget.onOpenTask!(entry.id!);
        } else if (entry.source == 'calendar' &&
            entry.id != null &&
            widget.onOpenEvent != null) {
          widget.onOpenEvent!(entry.id!);
        } else if (entry.source == 'todo' && widget.onOpenPlans != null) {
          widget.onOpenPlans!();
        } else {
          widget.onOpen();
        }
      },
    );
  }
}

// Preserve source-specific art for linked records. Standalone calendar
// entries can have a more specific illustration without changing their type,
// network payload or navigation. Unknown labels fall back to a calendar.
({String art, String tone, String label}) _agendaArt(TodayCalendarEntry event) {
  final (art, tone, caption) = switch (event.source) {
    'todo' => (ChecklistArt.forList(event.title), 'jade', 'To-do'),
    'activity' || 'component' => ('activities', 'blue', 'Activities'),
    'trip' || 'trip_item' => ('trips', 'jade', 'Trips'),
    'experience' => ('experiences', 'amber', 'Shared experiences'),
    'reminder' => ('reminders', 'amber', 'Reminder'),
    final source when source.startsWith('occasion') => (
      'occasions',
      'rose',
      'Occasions',
    ),
    _ => ('event', 'blue', 'Event'),
  };
  if (event.source == 'calendar') {
    final label = '${event.kind} ${event.title}'.toLowerCase();
    for (final (pattern, artwork, tint) in _calendarPictures) {
      if (pattern.hasMatch(label)) {
        return (art: artwork, tone: tint, label: tt(caption));
      }
    }
  }
  return (art: art, tone: tone, label: tt(caption));
}

final _calendarPictures = [
  (RegExp(r'pottery|ceramic|clay|فخار|خزف'), 'clay', 'amber'),
  (RegExp(r'concert|jazz|music|موسيقى|جاز'), 'jazz', 'blue'),
  (RegExp(r'grocer|shopping|market|تسوق|بقالة|سوق'), 'market', 'jade'),
  (
    RegExp(r'dinner|lunch|restaurant|breakfast|عشاء|مطعم|غداء|فطور'),
    'dinner',
    'amber',
  ),
  (RegExp(r'photo|selfie|portrait|تصوير|سيلفي'), 'selfie', 'blue'),
  (RegExp(r'movie|cinema|فيلم|سينما'), 'experiences', 'amber'),
  (RegExp(r'birthday|anniversary|عيد ميلاد|ذكرى'), 'occasions', 'rose'),
  (RegExp(r'flight|airport|مطار|طيران'), 'flight', 'jade'),
];

TextStyle _titleStyle(BuildContext context) => TextStyle(
  color: SpaceDesign.of(context).ink,
  fontWeight: FontWeight.w700,
  fontSize: 16.4,
  height: 1.25,
  letterSpacing: OneSpacePhrases.arabic ? 0 : -.48,
);
TextStyle _detailStyle(BuildContext context) => TextStyle(
  color: SpaceDesign.of(context).sub,
  fontWeight: FontWeight.w400,
  fontSize: 13.3,
  height: 1.3,
  letterSpacing: OneSpacePhrases.arabic ? 0 : -.22,
);

class _TodayGrid extends StatelessWidget {
  const _TodayGrid({required this.children});
  final List<Widget> children;
  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, box) {
      final single =
          box.maxWidth < 286 || MediaQuery.textScalerOf(context).scale(16) > 20;
      final columns = single ? 1 : 2;
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (int i = 0; i < children.length; i += columns) ...[
            if (i > 0) const SizedBox(height: 10),
            if (single || i + 1 == children.length)
              children[i]
            else
              IntrinsicHeight(
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Expanded(child: children[i]),
                    const SizedBox(width: 10),
                    Expanded(child: children[i + 1]),
                  ],
                ),
              ),
          ],
        ],
      );
    },
  );
}

class TodayActionCard extends StatelessWidget {
  const TodayActionCard({
    super.key,
    required this.art,
    required this.tone,
    required this.title,
    required this.detail,
    required this.onTap,
    this.trailing,
    this.late = false,
  });
  final String art, tone, title, detail;
  final Widget? trailing;
  final bool late;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => _TodayTile(
    art: art,
    tone: tone,
    title: Text(
      title,
      style: _titleStyle(context),
      maxLines: 2,
      overflow: TextOverflow.ellipsis,
    ),
    detail: Text(
      detail,
      style: late
          ? _detailStyle(context).copyWith(
              color: Theme.of(context).colorScheme.error,
              fontWeight: FontWeight.w800,
            )
          : _detailStyle(context),
      maxLines: 3,
      overflow: TextOverflow.ellipsis,
    ),
    trailing:
        trailing ??
        const Padding(
          padding: EdgeInsetsDirectional.only(top: 10, end: 12),
          child: SpaceIcon(Icons.arrow_forward_rounded, size: 21),
        ),
    onTap: onTap,
  );
}

class _TodayTile extends StatelessWidget {
  const _TodayTile({
    required this.art,
    required this.tone,
    required this.title,
    required this.detail,
    required this.trailing,
    required this.onTap,
  });
  final String art, tone;
  final Widget title, detail, trailing;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final radius = BorderRadius.circular(21);
    final narrow = MediaQuery.sizeOf(context).width < 370;
    return Material(
      color: todayCardColor(context, tone),
      borderRadius: radius,
      child: InkWell(
        onTap: onTap,
        borderRadius: radius,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 132),
          child: Padding(
            padding: const EdgeInsetsDirectional.only(top: 7, bottom: 11),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              mainAxisSize: MainAxisSize.min,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const SizedBox(width: 7),
                    SpaceArt(art, width: narrow ? 57 : 75),
                    Expanded(
                      child: Align(
                        alignment: AlignmentDirectional.topEnd,
                        child: trailing,
                      ),
                    ),
                  ],
                ),
                Padding(
                  padding: const EdgeInsetsDirectional.fromSTEB(15, 4, 11, 0),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [title, const SizedBox(height: 5), detail],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class TodaySectionCard extends StatelessWidget {
  const TodaySectionCard({
    super.key,
    required this.icon,
    required this.title,
    required this.children,
    this.count,
    this.trailing,
  });
  final IconData icon;
  final String title;
  final int? count;
  final Widget? trailing;
  final List<Widget> children;
  @override
  Widget build(BuildContext context) {
    final design = SpaceDesign.of(context);
    return Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsetsDirectional.fromSTEB(4, 3, 2, 12),
            child: Row(
              children: [
                Flexible(
                  fit: trailing == null ? FlexFit.loose : FlexFit.tight,
                  child: Semantics(
                    header: true,
                    child: Text(title, style: design.title(24)),
                  ),
                ),
                if (count != null) ...[
                  const SizedBox(width: 16),
                  Container(
                    constraints: const BoxConstraints(
                      minWidth: 22,
                      minHeight: 22,
                    ),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 6,
                      vertical: 2,
                    ),
                    decoration: BoxDecoration(
                      color: design.ink.withValues(alpha: .075),
                      borderRadius: BorderRadius.circular(15),
                    ),
                    child: Text(
                      MaterialLocalizations.of(context).formatDecimal(count!),
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w700,
                        color: design.ink,
                      ),
                    ),
                  ),
                ],
                ?trailing,
              ],
            ),
          ),
          ...children,
        ],
      ),
    );
  }
}

/// A short, kind line that keeps an empty section in place.
class TodayEmptyHint extends StatelessWidget {
  const TodayEmptyHint(this.text, {super.key});
  final String text;
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsetsDirectional.fromSTEB(4, 6, 4, 6),
    child: Text(
      tt(text),
      style: Theme.of(context).textTheme.bodyMedium
          ?.copyWith(color: Theme.of(context).colorScheme.onSurfaceVariant),
    ),
  );
}
