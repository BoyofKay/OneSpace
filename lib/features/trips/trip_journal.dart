import 'package:onespace/theme/space_icon.dart';
import 'package:onespace/theme/scene.dart';
import 'package:material_ui/material_ui.dart';
import 'package:onespace/l10n/phrases.dart';

String journeyCopy(String en, String ar) => OneSpacePhrases.arabic ? ar : en;
String journeyValue(Object? value) => value?.toString().trim() ?? '';

/// Decorative covers are bundled locally. Never show a guessed landmark for an
/// unknown destination, or use a private ticket or scan as decoration.
String? destinationArt(String raw) {
  final destination = raw
      .toLowerCase()
      .trim()
      .split(RegExp('[,،·]'))
      .first
      .trim();
  if (const {
    'lhr',
    'lgw',
    'lcy',
    'stn',
    'ltn',
    'lon',
    'sen',
    'london',
    'لندن',
  }.contains(destination)) {
    if (RegExp(r'ontario|canada|كندا').hasMatch(raw.toLowerCase())) return null;
    return 'assets/editorial/london.jpg';
  }
  if (const {'cai', 'cairo', 'القاهرة', 'القاهره'}.contains(destination)) {
    return 'assets/editorial/cairo.jpg';
  }
  return null;
}

String journeyDates(BuildContext context, Map<String, dynamic> trip) {
  final loc = MaterialLocalizations.of(context);
  final from = DateTime.tryParse(journeyValue(trip['start_on']));
  final until = DateTime.tryParse(journeyValue(trip['end_on']));
  if (from == null) return tt('Departure date not set');
  final start = loc.formatShortMonthDay(from);
  return until == null || from == until || trip['trip_type'] == 'one_way'
      ? start
      : '$start – ${loc.formatShortMonthDay(until)}';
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

class JourneyBackdrop extends StatelessWidget {
  const JourneyBackdrop({
    super.key,
    required this.destination,
    required this.child,
  });
  final String destination;
  final Widget child;
  @override
  Widget build(BuildContext context) {
    final art = destinationArt(destination);
    return Stack(
      fit: StackFit.passthrough,
      children: [
        const Positioned.fill(
          child: DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [Color(0xff755a6b), Color(0xff3d2435)],
              ),
            ),
          ),
        ),
        if (art == null)
          const Positioned.fill(child: SceneArt(mode: SceneMode.travel)),
        if (art != null)
          Positioned.fill(
            child: Image.asset(
              art,
              fit: BoxFit.cover,
              excludeFromSemantics: true,
              errorBuilder: (context, error, stack) => const SizedBox.shrink(),
            ),
          ),
        if (art == null)
          const Positioned.fill(
            child: DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: AlignmentDirectional.bottomStart,
                  end: AlignmentDirectional.topEnd,
                  colors: [
                    Color(0xff072c42),
                    Color(0xe2154a5a),
                    Color(0x8c115868),
                    Color(0x67207881),
                  ],
                  stops: [0, .46, .83, 1],
                ),
              ),
            ),
          )
        else
          const Positioned.fill(
            child: DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  stops: [0, .35, 1],
                  colors: [
                    Color(0xad051421),
                    Color(0x95051421),
                    Color(0xe7051421),
                  ],
                ),
              ),
            ),
          ),
        child,
      ],
    );
  }
}

class JourneyMasthead extends StatelessWidget {
  const JourneyMasthead({super.key, required this.trip, required this.menu});
  final Map<String, dynamic> trip;
  final Widget menu;
  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final destination = journeyValue(trip['destination']);
    final title = journeyValue(trip['title']);
    Widget control(Widget child) => Material(
      color: const Color(0x5c241923),
      shape: const CircleBorder(),
      child: IconTheme(
        data: const IconThemeData(color: Colors.white),
        child: IconButtonTheme(
          data: IconButtonThemeData(
            style: IconButton.styleFrom(foregroundColor: Colors.white),
          ),
          child: child,
        ),
      ),
    );
    return JourneyBackdrop(
      destination: destination.isEmpty ? title : destination,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SafeArea(
            bottom: false,
            child: Padding(
              padding: const EdgeInsetsDirectional.fromSTEB(19, 12, 19, 0),
              child: Row(
                children: [
                  control(const BackButton(color: Colors.white)),
                  const Spacer(),
                  control(menu),
                ],
              ),
            ),
          ),
          SizedBox(
            height: (MediaQuery.sizeOf(context).height * .105).clamp(
              42.0,
              115.0,
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 24),
            child: Text(
              title.isEmpty ? destination : title,
              style: journeyHeading(context, 46, color: Colors.white),
            ),
          ),
          const SizedBox(height: 6),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 24),
            child: Wrap(
              spacing: 7,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                if (trip['visibility'] == 'private')
                  SpaceIcon(
                    Icons.lock_outline_rounded,
                    color: Colors.white,
                    size: 17,
                    semanticLabel: tt('Only me'),
                  ),
                Text(
                  journeyDates(context, trip),
                  style: const TextStyle(
                    fontSize: 17,
                    color: Colors.white,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 22),
          Container(
            height: 24,
            decoration: BoxDecoration(
              color: scheme.surface,
              borderRadius: const BorderRadius.vertical(
                top: Radius.circular(28),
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
    required this.selected,
    required this.onChanged,
  });
  final int selected;
  final ValueChanged<int> onChanged;
  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final labels = [
      journeyCopy('Itinerary', 'خطة الرحلة'),
      journeyCopy('Bookings', 'الحجوزات'),
      journeyCopy('Places', 'الأماكن'),
    ];
    return DecoratedBox(
      decoration: BoxDecoration(
        border: Border(bottom: BorderSide(color: scheme.outlineVariant)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          for (int i = 0; i < labels.length; i++)
            Expanded(
              child: Semantics(
                selected: selected == i,
                button: true,
                child: InkWell(
                  onTap: () => onChanged(i),
                  child: AnimatedContainer(
                    duration: MediaQuery.disableAnimationsOf(context)
                        ? Duration.zero
                        : const Duration(milliseconds: 180),
                    constraints: const BoxConstraints(minHeight: 52),
                    alignment: Alignment.center,
                    padding: const EdgeInsets.symmetric(
                      vertical: 9,
                      horizontal: 3,
                    ),
                    decoration: BoxDecoration(
                      color: selected == i
                          ? scheme.primaryContainer
                          : Colors.transparent,
                      borderRadius: BorderRadius.circular(20),
                    ),
                    child: Text(
                      labels[i],
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: selected == i
                            ? FontWeight.w700
                            : FontWeight.w400,
                        color: selected == i
                            ? scheme.onPrimaryContainer
                            : scheme.onSurface,
                      ),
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
