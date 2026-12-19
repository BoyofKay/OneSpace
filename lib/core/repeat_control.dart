import 'package:onespace/theme/space_icon.dart';
import 'package:material_ui/material_ui.dart';

import '../features/calendar/calendar_rules.dart';
import '../features/reminders/reminder_repeat_rules.dart';
import 'form_kit.dart';

import 'package:onespace/l10n/phrases.dart';

/// R66: the one Repeat control (Ahmed: "use the repeat control in the
/// reminders"). Reminders, events and to-do lists all show the same words and
/// chips; each form turns on only what makes sense for it.
class RepeatControl extends StatelessWidget {
  const RepeatControl({
    super.key,
    required this.value,
    required this.start,
    required this.onChanged,
    this.enabled = true,
    this.showTimes = false,
    this.onAddTime,
    this.footnote,
    this.forList = false,
  });

  final ReminderRepeat value;

  /// The first occurrence (its weekday is the default for "Weekly").
  final DateTime start;
  final ValueChanged<ReminderRepeat> onChanged;
  final bool enabled;

  /// Reminders only: extra alert times on the same day.
  final bool showTimes;
  final VoidCallback? onAddTime;
  final String? footnote;

  /// To-do lists: "Weekly" may be any day of the week (the list resets each
  /// week), and Monthly/Yearly have no "every N".
  final bool forList;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final c = theme.colorScheme;
    final duration =
        MediaQuery.disableAnimationsOf(context) ||
            MediaQuery.accessibleNavigationOf(context)
        ? Duration.zero
        : const Duration(milliseconds: 220);
    final repeat = value;
    final interval = repeat.interval;
    final unit = repeat.preset == 'daily'
        ? 'day'
        : repeat.preset == 'weekly'
        ? 'week'
        : repeat.preset == 'monthly'
        ? 'month'
        : 'year';
    final showInterval =
        repeat.repeats &&
        repeat.preset != 'weekdays' &&
        !(forList && (repeat.preset == 'monthly' || repeat.preset == 'yearly'));
    void set(ReminderRepeat r) {
      if (enabled) onChanged(r);
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        ChoicePickerField<String>(
          icon: Icons.repeat_rounded,
          icons: const {
            'none': Icons.event_available_outlined,
            'daily': Icons.wb_sunny_outlined,
            'weekdays': Icons.work_outline_rounded,
            'weekly': Icons.view_week_outlined,
            'monthly': Icons.calendar_month_outlined,
            'yearly': Icons.event_repeat_outlined,
          },
          enabled: enabled,
          label: tt('Repeat'),
          options: {
            for (final p in ReminderRepeat.presets)
              p: switch (p) {
                'none' => 'Once',
                'daily' => 'Daily',
                'weekdays' => 'Weekdays',
                'weekly' => 'Weekly',
                'monthly' => 'Monthly',
                _ => 'Yearly',
              },
          },
          selected: repeat.preset,
          onSelected: (v) => set(
            repeat.copyWith(
              preset: v ?? 'none',
              interval: 1,
              weekdays: v == 'weekly'
                  ? (forList ? <int>{} : {start.weekday})
                  : null,
            ),
          ),
        ),
        AnimatedSize(
          duration: duration,
          curve: Curves.easeOutCubic,
          alignment: AlignmentDirectional.topStart,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (showInterval)
                Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: Wrap(
                    crossAxisAlignment: WrapCrossAlignment.center,
                    spacing: 10,
                    runSpacing: 5,
                    children: [
                      Text(tt('Every'), style: theme.textTheme.labelLarge),
                      DecoratedBox(
                        decoration: BoxDecoration(
                          color: c.primary.withValues(alpha: .075),
                          borderRadius: BorderRadius.circular(24),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            IconButton(
                              onPressed: enabled && interval > 1
                                  ? () => set(
                                      repeat.copyWith(interval: interval - 1),
                                    )
                                  : null,
                              icon: const SpaceIcon(
                                Icons.remove_circle_outline,
                              ),
                              tooltip: tt('Less often'),
                              color: c.primary,
                            ),
                            Semantics(
                              liveRegion: true,
                              child: ConstrainedBox(
                                constraints: const BoxConstraints(minWidth: 32),
                                child: Text(
                                  '$interval',
                                  textAlign: TextAlign.center,
                                  style: theme.textTheme.titleMedium?.copyWith(
                                    fontWeight: FontWeight.w800,
                                    color: c.onSurface,
                                  ),
                                ),
                              ),
                            ),
                            IconButton(
                              onPressed: enabled && interval < 99
                                  ? () => set(
                                      repeat.copyWith(interval: interval + 1),
                                    )
                                  : null,
                              icon: const SpaceIcon(Icons.add_circle_outline),
                              tooltip: tt('More apart'),
                              color: c.primary,
                            ),
                          ],
                        ),
                      ),
                      Text(
                        tt(interval == 1 ? unit : '${unit}s'),
                        style: theme.textTheme.labelLarge,
                      ),
                    ],
                  ),
                ),
              if (repeat.preset == 'weekly')
                Wrap(
                  spacing: 6,
                  runSpacing: 4,
                  children: [
                    if (forList)
                      ChoiceChip(
                        shape: const StadiumBorder(),
                        selectedColor: c.primary,
                        checkmarkColor: c.onPrimary,
                        labelStyle: theme.textTheme.labelLarge?.copyWith(
                          color: repeat.weekdays.isEmpty
                              ? c.onPrimary
                              : c.onSurface,
                        ),
                        label: Text(tt('Any day')),
                        selected: repeat.weekdays.isEmpty,
                        onSelected: (_) =>
                            set(repeat.copyWith(weekdays: <int>{})),
                      ),
                    for (var d = 1; d <= 7; d++)
                      FilterChip(
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(16),
                          side: BorderSide.none,
                        ),
                        side: BorderSide.none,
                        backgroundColor: c.surfaceContainerLow,
                        selectedColor: c.primary,
                        checkmarkColor: c.onPrimary,
                        labelStyle: theme.textTheme.labelLarge?.copyWith(
                          color: repeat.weekdays.contains(d)
                              ? c.onPrimary
                              : c.onSurface,
                          fontWeight: repeat.weekdays.contains(d)
                              ? FontWeight.w700
                              : FontWeight.w500,
                        ),
                        label: Text(OneSpacePhrases.weekdaysShort[d - 1]),
                        selected: repeat.weekdays.contains(d),
                        onSelected: (on) {
                          final next = {...repeat.weekdays};
                          if (on) {
                            next.add(d);
                          } else if (forList || next.length > 1) {
                            next.remove(d);
                          }
                          set(repeat.copyWith(weekdays: next));
                        },
                      ),
                  ],
                ),
              if (repeat.repeats) ...[
                if (showTimes) ...[
                  const SizedBox(height: 8),
                  Text(
                    tt('Times of day'),
                    style: theme.textTheme.labelLarge?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Wrap(
                    spacing: 6,
                    runSpacing: 4,
                    children: [
                      Chip(
                        shape: const StadiumBorder(),
                        side: BorderSide.none,
                        backgroundColor: c.secondaryContainer,
                        labelStyle: theme.textTheme.labelLarge?.copyWith(
                          color: c.onSecondaryContainer,
                        ),
                        avatar: SpaceIcon(
                          Icons.schedule_rounded,
                          size: 17,
                          color: c.onSecondaryContainer,
                        ),
                        label: Text(
                          tt(
                            ReminderRepeat.clock(
                              ReminderRepeat.hhmm(start.hour, start.minute),
                            ),
                          ),
                        ),
                      ),
                      for (final t in repeat.extraTimes)
                        InputChip(
                          shape: const StadiumBorder(),
                          deleteIcon: const SpaceIcon(
                            Icons.close_rounded,
                            size: 17,
                          ),
                          label: Text(tt(ReminderRepeat.clock(t))),
                          onDeleted: () => set(
                            repeat.copyWith(
                              extraTimes: repeat.extraTimes
                                  .where((x) => x != t)
                                  .toList(),
                            ),
                          ),
                        ),
                      ActionChip(
                        shape: const StadiumBorder(),
                        avatar: SpaceIcon(
                          Icons.add,
                          size: 18,
                          color: c.primary,
                        ),
                        label: Text(tt('Add another time')),
                        onPressed: enabled ? onAddTime : null,
                      ),
                    ],
                  ),
                ],
                const SizedBox(height: 10),
                Wrap(
                  crossAxisAlignment: WrapCrossAlignment.center,
                  spacing: 8,
                  children: [
                    Text(
                      tt('Ends'),
                      style: theme.textTheme.labelLarge?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    ChoiceChip(
                      shape: const StadiumBorder(),
                      selectedColor: c.primaryContainer,
                      checkmarkColor: c.onPrimaryContainer,
                      labelStyle: theme.textTheme.labelLarge?.copyWith(
                        color: repeat.until == null
                            ? c.onPrimaryContainer
                            : c.onSurface,
                      ),
                      label: Text(tt('Never')),
                      selected: repeat.until == null,
                      onSelected: (_) => set(repeat.copyWith(clearUntil: true)),
                    ),
                    ChoiceChip(
                      shape: const StadiumBorder(),
                      selectedColor: c.primaryContainer,
                      checkmarkColor: c.onPrimaryContainer,
                      labelStyle: theme.textTheme.labelLarge?.copyWith(
                        color: repeat.until != null
                            ? c.onPrimaryContainer
                            : c.onSurface,
                      ),
                      label: Text(
                        repeat.until == null
                            ? tt('On a date')
                            : '${tt('On')} ${MaterialLocalizations.of(context).formatMediumDate(repeat.until!)}',
                      ),
                      selected: repeat.until != null,
                      onSelected: (_) async {
                        final picked = await showDatePicker(
                          context: context,
                          initialDate:
                              repeat.until ??
                              start.add(const Duration(days: 30)),
                          firstDate: CalendarRules.day(start),
                          lastDate: DateTime(2100),
                        );
                        if (picked != null) set(repeat.copyWith(until: picked));
                      },
                    ),
                  ],
                ),
                if (footnote != null)
                  Padding(
                    padding: const EdgeInsets.only(top: 4),
                    child: Text(
                      footnote!,
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                  ),
              ],
            ],
          ),
        ),
      ],
    );
  }
}

/// R66: to-do lists keep their stored format (tasks.recurrence + rule.mode);
/// this maps the shared Repeat control to and from it.
class ListRepeat {
  const ListRepeat._();

  /// The list's (recurrence, rule fields) for a Repeat value.
  static (String, Map<String, dynamic>) toList(ReminderRepeat r) {
    final until = r.until == null ? null : CalendarRules.sqlDate(r.until!);
    Map<String, dynamic> m(
      String mode, [
      Map<String, dynamic> extra = const {},
    ]) => {
      'mode': mode,
      'interval': 1,
      'weekdays': <int>[],
      ...extra,
      'until': until,
    };
    final days = r.weekdays.toList()..sort();
    switch (r.preset) {
      case 'daily':
        return r.interval <= 1
            ? ('daily', m('daily'))
            : ('daily', m('every_n_days', {'interval': r.interval}));
      case 'weekdays':
        return ('daily', m('weekdays'));
      case 'weekly':
        if (days.isEmpty) {
          return r.interval <= 1
              ? ('weekly', m('weekly'))
              : ('weekly', m('every_n_weeks', {'interval': r.interval}));
        }
        return r.interval <= 1
            ? ('daily', m('selected_weekdays', {'weekdays': days}))
            : (
                'weekly',
                m('every_n_weeks', {'interval': r.interval, 'weekdays': days}),
              );
      case 'monthly':
        return ('monthly', m('monthly'));
      case 'yearly':
        return ('yearly', m('yearly'));
      default:
        return ('none', {'mode': 'none', 'until': null});
    }
  }

  /// The Repeat value for a stored list, or null for an older custom schedule
  /// (weekends, working days, days of the month) that the control can't show.
  static ReminderRepeat? fromList(
    String recurrence,
    Map<String, dynamic> rule,
  ) {
    final mode = (rule['mode'] ?? recurrence).toString();
    final n = ((rule['interval'] as num?)?.toInt() ?? 1).clamp(1, 99);
    final days = {
      for (final d in (rule['weekdays'] as List? ?? const []))
        if (d is num) d.toInt(),
    };
    final until = DateTime.tryParse(rule['until']?.toString() ?? '');
    ReminderRepeat r(
      String preset, {
      int interval = 1,
      Set<int> weekdays = const {},
    }) => ReminderRepeat(
      preset: preset,
      interval: interval,
      weekdays: weekdays,
      until: until,
    );
    return switch (mode) {
      'none' => const ReminderRepeat(),
      'daily' => r('daily'),
      'every_n_days' => r('daily', interval: n),
      'weekdays' => r('weekdays'),
      'weekly' => r('weekly'),
      'selected_weekdays' => r('weekly', weekdays: days),
      'every_n_weeks' => r('weekly', interval: n, weekdays: days),
      'monthly' => r('monthly'),
      'yearly' => r('yearly'),
      _ => null,
    };
  }
}
