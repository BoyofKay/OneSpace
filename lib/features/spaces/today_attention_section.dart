import 'package:onespace/theme/space_icon.dart';

import '../../theme/scene.dart';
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
    final colors = Theme.of(context).colorScheme;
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
        ...widget.leading,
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
        for (final item in (showAll ? items : items.take(3)))
          ListTile(
            contentPadding: const EdgeInsets.symmetric(horizontal: 4),
            leading: _TileIcon(
              item.source == 'checkin'
                  ? Icons.mark_chat_unread_outlined
                  : item.source == 'task'
                  ? Icons.checklist_outlined
                  : item.kind == 'mention'
                  ? Icons.alternate_email
                  : item.isReminder || item.source == 'reminder'
                  ? Icons.alarm_outlined
                  : item.daysUntil(now) != null && item.daysUntil(now)! < 0
                  ? Icons.error_outline
                  : Icons.flag_outlined,
              tone: lateReminder(item) ? colors.error : colors.tertiary,
              foreground: lateReminder(item) ? colors.onError : null,
            ),
            title: Text(tt(item.title), maxLines: 2),
            subtitle: Text(
              tt(item.reason ?? item.relativeLabel(now)),
              style: lateReminder(item)
                  ? TextStyle(color: colors.error, fontWeight: FontWeight.w800)
                  : null,
            ),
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
              icon: const SpaceIcon(Icons.snooze_outlined, size: 20),
              onSelected: (days) => widget.onSnooze(item, days),
              itemBuilder: (_) => [
                iconMenuItem(1, Icons.snooze_outlined, 'Until tomorrow'),
                iconMenuItem(3, Icons.snooze_outlined, 'For 3 days'),
                iconMenuItem(7, Icons.snooze_outlined, 'For a week'),
              ],
            ),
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
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: SceneSurface(
        child: Padding(
          padding: const EdgeInsetsDirectional.fromSTEB(15, 8, 9, 0),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Flexible(
                    flex: 0,
                    child: Semantics(
                      header: true,
                      child: Text(
                        todayCopy('Up next', 'القادم'),
                        style: TextStyle(
                          fontSize: 23,
                          fontFamily: OneSpacePhrases.arabic
                              ? null
                              : 'Editorial',
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 14),
                  const Spacer(),
                  if (entries.isNotEmpty)
                    IconButton(
                      tooltip: tt('Open shared calendar'),
                      onPressed: widget.onOpen,
                      icon: const SpaceIcon(
                        Icons.calendar_month_outlined,
                        size: 22,
                      ),
                    ),
                ],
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
                ),
              for (var i = 0; i < visible.length; i++)
                _row(
                  visible[i],
                  i == 0,
                  i == visible.length - 1,
                  today,
                  details[visible[i]] ?? const [],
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
              const SizedBox(height: 12),
            ],
          ),
        ),
      ),
    );
  }

  Widget _row(
    TodayCalendarEntry entry,
    bool first,
    bool last,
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
    final colors = Theme.of(context).colorScheme;
    final tone = overdue ? colors.error : colors.tertiary;
    return InkWell(
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 46),
        child: Stack(
          alignment: AlignmentDirectional.centerStart,
          children: [
            PositionedDirectional(
              start: 5,
              top: 0,
              bottom: 0,
              child: Column(
                children: [
                  for (final hide in [first, last])
                    Expanded(
                      child: Container(
                        width: 1,
                        color: hide ? null : colors.outlineVariant,
                      ),
                    ),
                ],
              ),
            ),
            Row(
              children: [
                Container(
                  width: 11,
                  height: 11,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: first || overdue ? tone : colors.surface,
                    border: Border.all(color: tone, width: 1.5),
                  ),
                ),
                const SizedBox(width: 13),
                Expanded(
                  flex: 3,
                  child: Text(
                    label,
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: overdue ? FontWeight.w800 : FontWeight.w500,
                      color: overdue ? tone : null,
                    ),
                  ),
                ),
                const SizedBox(width: 6),
                Expanded(
                  flex: 7,
                  child: Padding(
                    padding: EdgeInsets.symmetric(
                      vertical: itinerary.isEmpty ? 0 : 7,
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        _title(
                          entry.title,
                          const TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                        for (final stop in itinerary)
                          _title(
                            stop,
                            Theme.of(context).textTheme.bodySmall
                                ?.copyWith(color: colors.onSurfaceVariant),
                          ),
                      ],
                    ),
                  ),
                ),
                SpaceIcon(
                  Icons.chevron_right_rounded,
                  size: 18,
                  color: colors.onSurfaceVariant,
                ),
              ],
            ),
          ],
        ),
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

/// R49: every Today section is a card that is always present (spec 3.1).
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
    final theme = Theme.of(context);
    final palette = theme.colorScheme;
    return Padding(
      padding: const EdgeInsets.only(bottom: 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsetsDirectional.fromSTEB(3, 3, 2, 9),
            child: Row(
              children: [
                Expanded(
                  child: Semantics(
                    header: true,
                    child: Text(
                      title,
                      style: theme.textTheme.titleLarge?.copyWith(
                        fontFamily: OneSpacePhrases.arabic ? null : 'Editorial',
                        fontWeight: FontWeight.w500,
                        fontSize: 25,
                        letterSpacing: OneSpacePhrases.arabic ? 0 : -.45,
                      ),
                    ),
                  ),
                ),
                if (count != null)
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 11,
                      vertical: 4,
                    ),
                    decoration: BoxDecoration(
                      color: palette.tertiaryContainer,
                      borderRadius: BorderRadius.circular(20),
                    ),
                    child: Text(
                      MaterialLocalizations.of(context).formatDecimal(count!),
                      style: theme.textTheme.labelLarge?.copyWith(
                        color: palette.onTertiaryContainer,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                if (trailing != null)
                  trailing!
                else if (count == null)
                  SpaceIcon(icon, size: 21, color: palette.primary),
              ],
            ),
          ),
          Card(
            margin: EdgeInsets.zero,
            elevation: 0,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(22),
              side: BorderSide(
                color: palette.outlineVariant.withValues(alpha: .55),
              ),
            ),
            clipBehavior: Clip.antiAlias,
            child: Padding(
              padding: const EdgeInsetsDirectional.fromSTEB(11, 9, 11, 9),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  for (var i = 0; i < children.length; i++) ...[
                    if (i > 0 &&
                        children[i] is ListTile &&
                        children[i - 1] is ListTile)
                      Divider(
                        height: 1,
                        indent: 4,
                        endIndent: 4,
                        color: palette.outlineVariant.withValues(alpha: .6),
                      ),
                    children[i],
                  ],
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _TileIcon extends StatelessWidget {
  const _TileIcon(this.icon, {required this.tone, this.foreground});
  final IconData icon;
  final Color tone;
  final Color? foreground;

  @override
  Widget build(BuildContext context) => Container(
    decoration: BoxDecoration(
      shape: BoxShape.circle,
      color: foreground == null ? tone.withValues(alpha: .12) : tone,
    ),
    padding: const EdgeInsets.all(9),
    child: SpaceIcon(icon, size: 21, color: foreground ?? tone),
  );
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
