import 'package:onespace/theme/space_design.dart';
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

/// One unboxed, responsive route header. Artwork is chosen from the travel
/// mode, never from a trip name or private documents.
class JourneyMasthead extends StatelessWidget {
  const JourneyMasthead({
    super.key,
    required this.overview,
    this.art = 'trips',
    required this.menu,
  });
  final Widget overview, menu;
  final String art;

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      bottom: false,
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 850),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(8, 6, 8, 12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    const BackButton(),
                    const Spacer(),
                    SpaceArt(art, width: 76),
                    menu,
                  ],
                ),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 10),
                  child: overview,
                ),
              ],
            ),
          ),
        ),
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
    required this.onChanged,
  });
  final JourneyPhase phase;
  final JourneySection selected;
  final int itineraryCount;
  final ValueChanged<JourneySection> onChanged;

  String label(JourneySection section) => switch (section) {
    JourneySection.itinerary => journeyCopy('Itinerary', 'خط السير'),
    JourneySection.documents => tt('Travel documents'),
    JourneySection.plans => journeyCopy('Trip plans', 'خطط الرحلة'),
    JourneySection.bookings => journeyCopy('Bookings', 'الحجوزات'),
    JourneySection.places => journeyCopy('Places', 'الأماكن'),
  };

  @override
  Widget build(BuildContext context) => PlanTabs(
    options: {for (final tab in phase.sections) tab.name: label(tab)},
    value: selected.name,
    counts: {JourneySection.itinerary.name: itineraryCount},
    onChanged: (value) => onChanged(JourneySection.values.byName(value)),
  );
}

class JourneyThreadHeading extends StatelessWidget {
  const JourneyThreadHeading({super.key, required this.personal});
  final bool personal;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: 16, bottom: 10),
    child: Text(
      tt(personal ? 'My trip notes' : 'Conversation'),
      style: SpaceDesign.of(context).title(21),
    ),
  );
}

/// Quick access to a confirmation. The itinerary remains the single source
/// of the entry, including its dates, destinations, cost and attachments.
class JourneyReservation extends StatelessWidget {
  const JourneyReservation({
    super.key,
    required this.entry,
    required this.onOpen,
    required this.onCopy,
    required this.onLink,
  });
  final Map<String, dynamic> entry;
  final VoidCallback onOpen, onCopy, onLink;

  @override
  Widget build(BuildContext context) {
    final d = SpaceDesign.of(context);
    final provider = journeyValue(entry['provider']);
    final reference = journeyValue(entry['booking_reference']);
    final title = journeyValue(entry['title']);
    final hasLink = journeyValue(entry['source_url']).isNotEmpty;
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Material(
        color: d.soft,
        borderRadius: BorderRadius.circular(18),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onOpen,
          child: Padding(
            padding: const EdgeInsetsDirectional.fromSTEB(16, 12, 8, 12),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        title,
                        style: Theme.of(context).textTheme.titleMedium,
                      ),
                      if (provider.isNotEmpty && provider != title)
                        Text(provider, style: TextStyle(color: d.sub)),
                      if (reference.isNotEmpty)
                        Text(
                          reference,
                          style: TextStyle(
                            fontWeight: FontWeight.w700,
                            color: d.link,
                          ),
                        ),
                    ],
                  ),
                ),
                if (reference.isNotEmpty)
                  IconButton(
                    tooltip: tt('Copy booking reference'),
                    onPressed: onCopy,
                    icon: const SpaceIcon(Icons.copy_outlined, size: 19),
                  ),
                if (hasLink)
                  IconButton(
                    tooltip: tt('Open booking link'),
                    onPressed: onLink,
                    icon: const SpaceIcon(Icons.open_in_new, size: 20),
                  ),
                if (reference.isEmpty && !hasLink)
                  const Padding(
                    padding: EdgeInsets.all(10),
                    child: SpaceIcon(Icons.edit_outlined, size: 18),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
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
            Text(label, style: journeyHeading(context, 22)),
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
