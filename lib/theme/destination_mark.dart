import 'space_design.dart';

import 'package:material_ui/material_ui.dart';

import 'space_icon.dart';

/// Small paper objects for the two destination shelves. Each retains its
/// original monochrome symbol for people using high contrast.
enum DestinationArt {
  calendar(Icons.calendar_month_outlined),
  lists(Icons.checklist_rounded),
  reminders(Icons.alarm_outlined),
  activities(Icons.hub_outlined),
  trips(Icons.flight_takeoff_outlined),
  occasions(Icons.card_giftcard_outlined),
  experiences(Icons.theaters_outlined),
  checkIns(Icons.history_rounded),
  scrapbook(Icons.auto_stories_outlined),
  selfie(Icons.photo_camera_front_outlined);

  const DestinationArt(this.symbol);
  final IconData symbol;
}

class DestinationMark extends StatelessWidget {
  const DestinationMark(this.art, {super.key, this.size = 48});
  final DestinationArt art;
  final double size;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final name = switch (art) {
      DestinationArt.calendar => 'event',
      DestinationArt.lists => 'tasks',
      DestinationArt.checkIns => 'checkin',
      _ => art.name,
    };
    return ExcludeSemantics(
      child: SizedBox.square(
        dimension: size,
        child: MediaQuery.highContrastOf(context)
            ? Center(
                child: SpaceIcon(art.symbol, size: 25, color: scheme.onSurface),
              )
            : SpaceArt(name, width: size, height: size),
      ),
    );
  }
}
