import 'package:material_ui/material_ui.dart';
import 'package:onespace/l10n/phrases.dart';

import '../../l10n/onespace_strings.dart';
import '../calendar/calendar_screen.dart';
import '../hubs/experience.dart';
import '../hubs/illustrated_hub.dart';
import '../hubs/overview.dart';
import '../occasions/occasions_screen.dart';
import '../plans/plans_screen.dart';
import '../quick_add/quick_add_sheet.dart';
import '../remember/remember_rules.dart';
import '../reminders/reminders_screen.dart';
import '../trips/trips_screen.dart';
import 'coordinate_screen.dart';

/// The Plan destination retains Coordinate's slot and state key. Calendar
/// entries and due dates remain separate, with their original typed routes.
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

class CoordinateHubState extends State<CoordinateHub> {
  bool _showDue = false;

  @override
  Widget build(BuildContext context) => HomeOverview(
    active: widget.active,
    refreshToken: widget.refreshToken,
    title: tt('Plan'),
    cover: HubCover(
      kind: CoverKind.agenda,
      eyebrow: MaterialLocalizations.of(context).formatFullDate(DateTime.now()),
      title: OneSpacePhrases.lang == 'ar' ? 'ما خطتك القادمة؟' : 'What’s next?',
      action: tt('New event'),
      onTap: () => widget.onAdd(QuickAddKind.event),
    ),
    preview: _preview,
    tools: _tools,
  );

  Widget _preview(OverviewData data) {
    final now = DateTime.now();
    final events = RememberRules.upcomingEvents(
      data['upcoming_events'] as List? ?? const [],
      now,
    );
    final due = RememberRules.upcomingDues(
      data['upcoming_dues'] as List? ?? const [],
    );
    final colors = Theme.of(context).colorScheme;
    String dateLabel(DateTime date) {
      final days = RememberRules.daysFromToday(date, now);
      return switch (days) {
        0 => tt('Today'),
        1 => tt('Tomorrow'),
        _ => MaterialLocalizations.of(context).formatMediumDate(date),
      };
    }

    return HomeSection(
      heading: tt('At a glance'),
      emphasis: colors.primary,
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: Wrap(
            spacing: 8,
            children: [
              ChoiceChip(
                label: Text(tt('Events')),
                selected: !_showDue,
                onSelected: (_) => setState(() => _showDue = false),
              ),
              ChoiceChip(
                label: Text(tt('Due dates')),
                selected: _showDue,
                onSelected: (_) => setState(() => _showDue = true),
              ),
            ],
          ),
        ),
        if (_showDue ? due.isEmpty : events.isEmpty)
          HomeCallToAction(
            icon: _showDue ? Icons.add_task : Icons.event_outlined,
            title: tr(
              context,
              _showDue ? 'rememberNoDues' : 'rememberNoEvents',
            ),
            action: _showDue ? 'New to-do' : 'New event',
            onPressed: () =>
                widget.onAdd(_showDue ? QuickAddKind.todo : QuickAddKind.event),
          )
        else if (_showDue)
          for (final item in due.take(3))
            HomeAction(
              title: item.title,
              icon: item.kind == 'todo'
                  ? Icons.checklist_outlined
                  : Icons.hub_outlined,
              color: RememberRules.daysFromToday(item.date, now) < 0
                  ? colors.error
                  : colors.primary,
              detail: [
                if (RememberRules.daysFromToday(item.date, now) < 0)
                  tt('Overdue'),
                dateLabel(item.date),
                if (item.kind == 'todo')
                  tt('To-do')
                else if (item.kind == 'reminder')
                  tt('Activity item')
                else
                  tt('Activity'),
              ].join(' · '),
              onTap: () => widget.onOpen(
                item.activityId != null
                    ? ActivityScreen(id: item.activityId!)
                    : PlansScreen(focusTaskId: item.id),
              ),
            )
        else
          for (final event in events.take(3))
            HomeAction(
              title: event.title,
              icon: Icons.event_outlined,
              detail: [
                dateLabel(event.date),
                if (event.visibility == 'shared') tt('Shared'),
                if (event.visibility == 'private') tt('Private'),
              ].join(' · '),
              onTap: () =>
                  widget.onOpen(CalendarScreen(initialEventId: event.id)),
            ),
      ],
    );
  }

  Widget _tools(OverviewData? data) {
    final colors = Theme.of(context).colorScheme;
    return DestinationGrid(
      heading: tt('Planning tools'),
      children: [
        HomeAction(
          icon: Icons.calendar_month_outlined,
          title: tt('Calendar'),
          count: (data?['event_count'] as num?)?.toInt(),
          onTap: () => widget.onOpen(const CalendarScreen()),
        ),
        HomeAction(
          icon: Icons.checklist_rounded,
          title: tt('To-do lists'),
          detail: tt('Tasks and checklists'),
          color: colors.secondary,
          onTap: () => widget.onOpen(const PlansScreen()),
        ),
        HomeAction(
          icon: Icons.alarm_outlined,
          title: tt('Reminders'),
          onTap: () => widget.onOpen(const RemindersScreen()),
        ),

        HomeAction(
          icon: Icons.hub_outlined,
          title: tt('Activities'),
          detail: tt('Compare options and make decisions'),
          color: colors.secondary,
          onTap: () => widget.onOpen(const CoordinateScreen()),
        ),
        HomeAction(
          icon: Icons.flight_takeoff_outlined,
          title: tt('Trips'),
          onTap: () => widget.onOpen(const TripsScreen()),
        ),
        HomeAction(
          icon: Icons.card_giftcard_outlined,
          title: tt('Occasions'),
          color: colors.tertiary,
          onTap: () => widget.onOpen(const OccasionsScreen()),
        ),
      ],
    );
  }
}
