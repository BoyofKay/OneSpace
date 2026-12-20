import 'package:onespace/theme/space_icon.dart';
import 'package:onespace/theme/scene.dart';
import 'package:material_ui/material_ui.dart';
import 'package:onespace/l10n/phrases.dart';

import '../plans/plan_surfaces.dart';
import 'journey_sections.dart';

String journeyCopy(String en, String ar) => OneSpacePhrases.arabic ? ar : en;
String journeyValue(Object? value) => value?.toString().trim() ?? '';

String journeyDates(BuildContext context, Map<String, dynamic> trip) {
  final loc = MaterialLocalizations.of(context);
  final from = DateTime.tryParse(journeyValue(trip['start_on']));
  final until = DateTime.tryParse(journeyValue(trip['end_on']));
  if (from == null) return tt('Departure date not set');
  final start = loc.formatShortDate(from);
  return until == null || from == until || trip['trip_type'] == 'one_way'
      ? start
      : '$start – ${loc.formatShortDate(until)}';
}

String journeyTime(BuildContext context, Object? raw) {
  final parts = journeyValue(raw).split(':');
  if (parts.length < 2) return '';
  final h = int.tryParse(parts[0]), m = int.tryParse(parts[1]);
  if (h == null || m == null || h < 0 || h >= 24 || m < 0 || m >= 60) return '';
  return MaterialLocalizations.of(context).formatTimeOfDay(
    TimeOfDay(hour: h, minute: m),
    alwaysUse24HourFormat: MediaQuery.alwaysUse24HourFormatOf(context),
  );
}

TextStyle journeyHeading(BuildContext context, double size, {Color? color}) =>
    TextStyle(
      fontFamily: OneSpacePhrases.arabic ? null : 'Editorial',
      fontWeight: FontWeight.w600,
      fontSize: size,
      height: 1.12,
      letterSpacing: OneSpacePhrases.arabic ? 0 : -.7,
      color: color ?? Theme.of(context).colorScheme.onSurface,
    );

/// Extend the theme over the top inset and fade it into the page. Never
/// infer a destination from the title or use a travel document as artwork.
class JourneyMasthead extends StatelessWidget {
  const JourneyMasthead({
    super.key,
    required this.overview,
    required this.menu,
  });
  final Widget overview, menu;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return DecoratedBox(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            colors.primaryContainer.withValues(alpha: .38),
            colors.surface.withValues(alpha: 0),
          ],
        ),
      ),
      child: Stack(
        children: [
          PositionedDirectional(
            top: 0,
            start: 0,
            end: 0,
            height: 175,
            child: ShaderMask(
              blendMode: BlendMode.dstIn,
              shaderCallback: (bounds) => const RadialGradient(
                center: AlignmentDirectional.topEnd,
                radius: .92,
                colors: [
                  Color(0x80ffffff),
                  Color(0x33ffffff),
                  Colors.transparent,
                ],
              ).createShader(bounds, textDirection: Directionality.of(context)),
              child: const SceneArt(mode: SceneMode.travel),
            ),
          ),
          SafeArea(
            bottom: false,
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 850),
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(8, 4, 8, 18),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Row(children: [const BackButton(), const Spacer(), menu]),
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 12),
                        child: overview,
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

class JourneyTabs extends StatelessWidget {
  const JourneyTabs({
    super.key,
    required this.phase,
    required this.selected,
    required this.itineraryCount,
    required this.personal,
    required this.onChanged,
  });
  final JourneyPhase phase;
  final JourneySection selected;
  final int itineraryCount;
  final bool personal;
  final ValueChanged<JourneySection> onChanged;

  String label(JourneySection section) => switch (section) {
    JourneySection.itinerary => journeyCopy('Itinerary', 'خط السير'),
    JourneySection.documents => tt('Travel documents'),
    JourneySection.plans => journeyCopy('Trip plans', 'خطط الرحلة'),
    JourneySection.bookings => journeyCopy('Bookings', 'الحجوزات'),
    JourneySection.places => journeyCopy('Places', 'الأماكن'),
    JourneySection.conversation => tt(
      personal ? 'My trip notes' : 'Conversation',
    ),
  };

  @override
  Widget build(BuildContext context) => PlanTabs(
    options: {for (final tab in phase.sections) tab.name: label(tab)},
    value: selected.name,
    counts: {JourneySection.itinerary.name: itineraryCount},
    onChanged: (value) => onChanged(JourneySection.values.byName(value)),
  );
}

class JourneyDay extends StatelessWidget {
  const JourneyDay({super.key, required this.date, required this.start});
  final DateTime? date, start;
  @override
  Widget build(BuildContext context) {
    final loc = MaterialLocalizations.of(context);
    final day = date;
    final first = start;
    int ordinal(DateTime value) => DateTime.utc(
      value.year,
      value.month,
      value.day,
    ).difference(DateTime.utc(1970)).inDays;
    final n = first == null || day == null
        ? 0
        : ordinal(day) - ordinal(first) + 1;
    final label = day == null
        ? tt('Date not set')
        : n < 1
        ? loc.formatMediumDate(day)
        : journeyCopy(
            'Day ${loc.formatDecimal(n)}',
            'اليوم ${loc.formatDecimal(n)}',
          );
    return Padding(
      padding: const EdgeInsets.only(top: 20, bottom: 12),
      child: Semantics(
        header: true,
        child: Wrap(
          alignment: WrapAlignment.spaceBetween,
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: 12,
          runSpacing: 4,
          children: [
            Text(label, style: journeyHeading(context, 30)),
            if (day != null && n > 0)
              Text(
                loc.formatMediumDate(day),
                style: Theme.of(context).textTheme.bodyLarge,
              ),
          ],
        ),
      ),
    );
  }
}

class JourneyStop extends StatelessWidget {
  const JourneyStop({
    super.key,
    required this.time,
    required this.icon,
    required this.title,
    required this.actions,
    required this.details,
    required this.last,
    this.first = false,
    this.removed = false,
  });
  final String time, title;
  final IconData icon;
  final Widget actions;
  final List<Widget> details;
  final bool first, last, removed;
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return Stack(
      children: [
        if (!last)
          PositionedDirectional(
            start: 5,
            top: 24,
            bottom: 0,
            child: Container(
              width: 1,
              color: scheme.primary.withValues(alpha: .43),
            ),
          ),
        if (!first)
          PositionedDirectional(
            start: 5,
            top: 0,
            height: 24,
            child: Container(
              width: 1,
              color: scheme.primary.withValues(alpha: .43),
            ),
          ),
        PositionedDirectional(
          start: 0,
          top: 18,
          child: Container(
            width: 11,
            height: 11,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: scheme.surface,
              border: Border.all(color: scheme.primary, width: 1.5),
            ),
          ),
        ),
        Padding(
          padding: const EdgeInsetsDirectional.only(start: 23, bottom: 10),
          child: SceneSurface(
            child: Padding(
              padding: const EdgeInsetsDirectional.fromSTEB(12, 6, 7, 7),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  LayoutBuilder(
                    builder: (context, box) {
                      final stacked =
                          box.maxWidth < 278 ||
                          MediaQuery.textScalerOf(context).scale(16) > 19;
                      final clock = Text(
                        time,
                        style: theme.textTheme.labelLarge?.copyWith(
                          fontWeight: FontWeight.w700,
                        ),
                      );
                      return Row(
                        children: [
                          if (!stacked && time.isNotEmpty)
                            SizedBox(width: 78, child: clock),
                          CircleAvatar(
                            radius: 17,
                            backgroundColor: scheme.primaryContainer,
                            child: SpaceIcon(
                              icon,
                              size: 19,
                              color: scheme.onPrimaryContainer,
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Padding(
                              padding: const EdgeInsets.symmetric(vertical: 9),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  if (stacked && time.isNotEmpty) clock,
                                  Text(
                                    title,
                                    style: theme.textTheme.bodyLarge?.copyWith(
                                      fontWeight: FontWeight.w600,
                                      decoration: removed
                                          ? TextDecoration.lineThrough
                                          : null,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                          actions,
                        ],
                      );
                    },
                  ),
                  ...details,
                  if (details.isNotEmpty) const SizedBox(height: 12),
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }
}
