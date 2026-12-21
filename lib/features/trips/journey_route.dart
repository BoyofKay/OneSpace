import 'package:onespace/theme/space_design.dart';
import 'package:material_ui/material_ui.dart';
import 'package:onespace/l10n/phrases.dart';
import 'package:onespace/theme/space_icon.dart';

import '../../core/status_look.dart';
import '../plans/plan_surfaces.dart';
import 'airports.dart';
import 'trip_journal.dart';
import 'trip_rules.dart';

IconData tripModeIcon(String? mode) => switch (mode) {
  'road' => Icons.directions_car_outlined,
  'train' => Icons.train_outlined,
  'other' => Icons.luggage_outlined,
  _ => Icons.flight_takeoff_outlined,
};

/// One surface, including the route, opens the trip. Its overflow menu
/// handles the existing independent record actions.
class TripEntry extends StatelessWidget {
  const TripEntry({
    super.key,
    required this.trip,
    required this.status,
    required this.menu,
    required this.onOpen,
  });
  final Map<String, dynamic> trip;
  final String status;
  final Widget menu;
  final VoidCallback onOpen;

  @override
  Widget build(BuildContext context) => PlanPanel(
    color: SpaceDesign.of(context)
        .tint(trip['travel_mode'] == 'flight' ? 'blue' : 'jade'),
    child: InkWell(
      onTap: onOpen,
      child: Padding(
        padding: const EdgeInsetsDirectional.fromSTEB(18, 8, 18, 18),
        child: TripOverview(trip: trip, status: status, menu: menu),
      ),
    ),
  );
}

/// The list and trip detail use the same hierarchy. A private trip always
/// retains the lock and label, even if no route or dates have been entered.
class TripOverview extends StatelessWidget {
  const TripOverview({
    super.key,
    required this.trip,
    required this.status,
    this.menu,
  });

  final Map<String, dynamic> trip;
  final String status;
  final Widget? menu;

  static String endpoint(Object? value) {
    final raw = journeyValue(value);
    return Airports.isCode(raw) ? Airports.label(raw) : raw;
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final title = journeyValue(trip['title']);
    final origin = endpoint(trip['origin']);
    final destination = endpoint(trip['destination']);
    final hasRoute = origin.isNotEmpty || destination.isNotEmpty;
    final mode = tripModeIcon(trip['travel_mode']?.toString());
    final stage = tt(TripRules.statusLabels[status] ?? 'Planning');
    // Booked and traveling are still open. Only past and cancelled trips
    // take the app's completed/cancelled treatment in the list.
    final outcome = status == 'booked' || status == 'traveling'
        ? 'planning'
        : status;
    final heading = SpaceDesign.of(context).title(menu == null ? 27 : 21);
    Widget label(Widget icon, String text) => Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        icon,
        const SizedBox(width: 6),
        Flexible(child: Text(text)),
      ],
    );
    final private =
        trip['visibility'] == 'private' || trip['private_space_id'] != null;
    final date = Text(
      journeyDates(context, trip),
      style: theme.textTheme.bodyMedium?.copyWith(fontWeight: FontWeight.w700),
    );
    final state = label(
      StatusLook.mark(outcome) ??
          SpaceIcon(
            !hasRoute ? mode : Icons.confirmation_number_outlined,
            size: 16,
            color: colors.primary,
          ),
      stage,
    );
    final scope = label(
      SpaceIcon(
        private ? Icons.lock_outline_rounded : Icons.people_outline,
        size: 15,
        color: colors.onSurfaceVariant,
      ),
      tt(private ? 'Only me' : 'Shared'),
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(
              child: Semantics(
                header: true,
                child: Text(
                  title.isEmpty ? tt('Trip') : title,
                  style: menu == null
                      ? heading
                      : StatusLook.title(context, outcome, heading),
                ),
              ),
            ),
            ?menu,
          ],
        ),
        if (hasRoute) ...[
          const SizedBox(height: 9),
          JourneyRoute(
            origin: origin,
            destination: destination,
            mode: mode,
            oneWay: trip['trip_type'] == 'one_way',
          ),
        ],
        const SizedBox(height: 12),
        date,
        const SizedBox(height: 7),
        DefaultTextStyle(
          style: theme.textTheme.bodySmall!.copyWith(
            color: colors.onSurfaceVariant,
          ),
          child: Wrap(
            alignment: WrapAlignment.spaceBetween,
            spacing: 12,
            runSpacing: 5,
            children: [state, scope],
          ),
        ),
      ],
    );
  }
}

/// Display only supplied endpoints. Split the bundled airport label into
/// code and city so a long city never competes with its code for one line.
class JourneyRoute extends StatelessWidget {
  const JourneyRoute({
    super.key,
    required this.origin,
    required this.destination,
    required this.mode,
    required this.oneWay,
  });
  final String origin, destination;
  final IconData mode;
  final bool oneWay;

  static ({String main, String city}) _split(String value) {
    final parts = value.split(' · ');
    return parts.length == 2 && Airports.isCode(parts.first)
        ? (main: parts.first, city: parts.last)
        : (main: value, city: '');
  }

  @override
  Widget build(BuildContext context) {
    if (origin.isEmpty && destination.isEmpty) return const SizedBox.shrink();
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final from = _split(origin), to = _split(destination);
    final both = origin.isNotEmpty && destination.isNotEmpty;
    final code = theme.textTheme.titleLarge!.copyWith(
      letterSpacing: .6,
      fontWeight: FontWeight.w800,
      color: colors.onSurface,
    );
    final place = theme.textTheme.titleMedium!.copyWith(
      fontWeight: FontWeight.w700,
      color: colors.onSurface,
    );
    final secondary = theme.textTheme.bodyMedium!.copyWith(
      color: colors.onSurfaceVariant,
    );
    final label = theme.textTheme.labelMedium!.copyWith(color: colors.primary);
    final outbound = journeyCopy('From', 'من'),
        inbound = journeyCopy('To', 'إلى');
    final direction = Directionality.of(context);
    final scale = MediaQuery.textScalerOf(context);

    bool fits(String value, TextStyle style, double width) =>
        value.isEmpty ||
        TextPainter.computeWidth(
                  text: TextSpan(text: value, style: style),
                  textDirection: direction,
                  textScaler: scale,
                  maxLines: 1,
                ) +
                2 <=
            width;

    Widget stop(
      ({String main, String city}) point,
      String caption, {
      bool end = false,
    }) => Column(
      crossAxisAlignment: end
          ? CrossAxisAlignment.end
          : CrossAxisAlignment.start,
      children: [
        Text(caption, style: label),
        const SizedBox(height: 1),
        Text(point.main, style: point.city.isEmpty ? place : code),
        if (point.city.isNotEmpty) Text(point.city, style: secondary),
      ],
    );

    final transit = Semantics(
      label: tt(oneWay ? 'One way' : 'Round trip'),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          SpaceIcon(mode, color: colors.primary, size: 25),
          SpaceIcon(
            oneWay ? Icons.arrow_forward : Icons.swap_horiz,
            color: colors.primary,
            size: 17,
          ),
        ],
      ),
    );

    return LayoutBuilder(
      builder: (context, box) {
        const axisWidth = 68.0;
        final room = (box.maxWidth - axisWidth) / 2;
        final across =
            both &&
            room > 0 &&
            scale.scale(16) <= 22 &&
            fits(outbound, label, room) &&
            fits(inbound, label, room) &&
            [from, to].every(
              (p) =>
                  fits(p.main, p.city.isEmpty ? place : code, room) &&
                  fits(p.city, secondary, room),
            );
        if (!across) {
          return Row(
            children: [
              transit,
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (origin.isNotEmpty) stop(from, outbound),
                    if (both) const SizedBox(height: 10),
                    if (destination.isNotEmpty) stop(to, inbound),
                  ],
                ),
              ),
            ],
          );
        }
        return Row(
          children: [
            Expanded(child: stop(from, outbound)),
            SizedBox(
              width: axisWidth,
              child: Row(
                children: [
                  Expanded(
                    child: Divider(
                      color: colors.primary.withValues(alpha: .32),
                      endIndent: 5,
                    ),
                  ),
                  transit,
                  Expanded(
                    child: Divider(
                      color: colors.primary.withValues(alpha: .32),
                      indent: 5,
                    ),
                  ),
                ],
              ),
            ),
            Expanded(child: stop(to, inbound, end: true)),
          ],
        );
      },
    );
  }
}
