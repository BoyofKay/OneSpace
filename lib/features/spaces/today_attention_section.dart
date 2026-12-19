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
            leading: const Icon(Icons.error_outline),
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
                  : item.isReminder
                  ? Icons.alarm_outlined
                  : item.daysUntil(now) != null && item.daysUntil(now)! < 0
                  ? Icons.error_outline
                  : Icons.flag_outlined,
              tone: Theme.of(context).colorScheme.tertiary,
            ),
            title: Text(tt(item.title), maxLines: 2),
            subtitle: Text(tt(item.reason ?? item.relativeLabel(now))),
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
              icon: const Icon(Icons.snooze_outlined, size: 20),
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
  @override
  Widget build(BuildContext context) {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final entries = [...widget.entries]
      ..sort((x, y) => x.date.compareTo(y.date));
    final todays = entries.where((e) => !e.date.isAfter(today)).toList();
    final later = entries
        .where(
          (e) => e.date.isAfter(today) && e.date.difference(today).inDays <= 7,
        )
        .toList();
    final days = <DateTime, List<TodayCalendarEntry>>{};
    for (final e in later) {
      days
          .putIfAbsent(
            DateTime(e.date.year, e.date.month, e.date.day),
            () => [],
          )
          .add(e);
    }
    final theme = Theme.of(context);
    return TodaySectionCard(
      icon: Icons.calendar_month_outlined,
      title: tt('Coming up'),
      trailing: IconButton(
        tooltip: tt('Open shared calendar'),
        onPressed: widget.onOpen,
        icon: const Icon(Icons.calendar_month_outlined, size: 22),
      ),
      children: [
        ...widget.leading,
        if (entries.isEmpty) ...[
          TodayEmptyHint(
            widget.scoped
                ? todayCopy(
                    'No matching plans for the next seven days.',
                    'لا توجد خطط مطابقة للأيام السبعة المقبلة.',
                  )
                : tt('A free day. Nothing planned for the next 7 days.'),
          ),
          Align(
            alignment: AlignmentDirectional.centerStart,
            child: TextButton.icon(
              onPressed: widget.onOpen,
              icon: const Icon(Icons.add),
              label: Text(tt('Add to the calendar')),
            ),
          ),
        ] else ...[
          Padding(
            padding: const EdgeInsetsDirectional.fromSTEB(4, 4, 4, 0),
            child: Text(tt('Today'), style: theme.textTheme.labelLarge),
          ),
          if (todays.isEmpty)
            TodayEmptyHint(
              widget.scoped
                  ? todayCopy(
                      'No matching plans today.',
                      'لا توجد خطط مطابقة اليوم.',
                    )
                  : tt('Nothing planned for today.'),
            ),
          for (final entry in (showAllToday ? todays : todays.take(3)))
            _row(entry),
          if (todays.length > 3)
            TextButton(
              onPressed: () => setState(() => showAllToday = !showAllToday),
              child: Text(
                tt(
                  showAllToday
                      ? tt('Show fewer')
                      : 'Show all ${todays.length} for today',
                ),
              ),
            ),
          for (final day in (showWeek ? days.keys : days.keys.take(2))) ...[
            Padding(
              padding: const EdgeInsetsDirectional.fromSTEB(4, 10, 4, 0),
              child: Text(
                tt(_dayLabel(day, today)),
                style: theme.textTheme.labelLarge,
              ),
            ),
            for (final entry in days[day]!) _row(entry),
          ],
          if (days.length > 2)
            TextButton(
              onPressed: () => setState(() => showWeek = !showWeek),
              child: Text(
                showWeek ? tt('Show fewer') : tt('Show the full week'),
              ),
            ),
        ],
      ],
    );
  }

  bool showAllToday = false;
  bool showWeek = false;

  static String _dayLabel(DateTime day, DateTime today) {
    final names = OneSpacePhrases.weekdaysLong;
    final months = OneSpacePhrases.monthsShort;
    if (day.difference(today).inDays == 1) return 'Tomorrow';
    return '${names[day.weekday - 1]}, ${day.day} ${months[day.month - 1]}';
  }

  Widget _row(TodayCalendarEntry entry) {
    final overdue = entry.date.isBefore(
      DateTime(DateTime.now().year, DateTime.now().month, DateTime.now().day),
    );
    return ListTile(
      contentPadding: const EdgeInsets.symmetric(horizontal: 4),
      leading: _TileIcon(
        entry.kind == 'occasion'
            ? Icons.celebration_outlined
            : entry.source == 'activity'
            ? Icons.hub_outlined
            : entry.source.startsWith('occasion')
            ? Icons.card_giftcard_outlined
            : entry.source == 'trip' || entry.source == 'trip_item'
            ? Icons.flight_outlined
            : entry.source == 'experience'
            ? Icons.movie_outlined
            : entry.source == 'todo'
            ? Icons.checklist_outlined
            : entry.source == 'component' || entry.source == 'reminder'
            ? Icons.alarm_outlined
            : Icons.event_outlined,
        tone: overdue
            ? Theme.of(context).colorScheme.error
            : Theme.of(context).colorScheme.secondary,
      ),
      trailing: const Icon(Icons.chevron_right_rounded, size: 20),
      title: Text(
        tt(entry.title),
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
      ),
      subtitle: Text(
        tt(
          (overdue ? tt('Overdue · ') : '') +
              (entry.source.startsWith('occasion')
                  ? 'Occasion'
                  : entry.source == 'trip'
                  ? 'Trip'
                  : entry.source == 'trip_item'
                  ? 'Trip item'
                  : entry.source == 'experience'
                  ? 'Together time'
                  : entry.source == 'todo'
                  ? 'To-do'
                  : entry.source == 'activity'
                  ? 'Activity'
                  : entry.source == 'component'
                  ? 'Activity item'
                  : entry.source == 'reminder'
                  ? (entry.kind == 'repeating_reminder'
                        ? 'Repeating reminder'
                        : 'Reminder')
                  : 'Calendar'),
        ),
        style: overdue
            ? TextStyle(color: Theme.of(context).colorScheme.error)
            : null,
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
                        fontWeight: FontWeight.w700,
                        fontSize: 20,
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
                  Icon(icon, size: 21, color: palette.primary),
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
  const _TileIcon(this.icon, {required this.tone});
  final IconData icon;
  final Color tone;

  @override
  Widget build(BuildContext context) => Container(
    decoration: BoxDecoration(
      shape: BoxShape.circle,
      color: tone.withValues(alpha: .12),
    ),
    padding: const EdgeInsets.all(9),
    child: Icon(icon, size: 21, color: tone),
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
