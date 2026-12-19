import 'package:onespace/theme/space_icon.dart';

import 'trip_journal.dart';

import 'package:material_ui/material_ui.dart';
import 'package:onespace/l10n/phrases.dart';

/// Display supplied route endpoints only. A trip may have no origin yet.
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
  @override
  Widget build(BuildContext context) {
    if (origin.isEmpty && destination.isEmpty) return const SizedBox.shrink();
    final theme = Theme.of(context);
    final both = origin.isNotEmpty && destination.isNotEmpty;
    Widget stop(String text, String label) => Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: theme.textTheme.labelMedium?.copyWith(
            color: const Color(0xFFE3DFFF),
          ),
        ),
        const SizedBox(height: 4),
        Text(text, style: journeyHeading(context, 23, color: Colors.white)),
      ],
    );
    final from = stop(origin, OneSpacePhrases.arabic ? 'من' : 'From');
    final to = stop(destination, OneSpacePhrases.arabic ? 'إلى' : 'To');
    return ClipRRect(
      borderRadius: BorderRadius.circular(20),
      child: JourneyBackdrop(
        destination: destination,
        child: Padding(
          padding: EdgeInsets.fromLTRB(
            18,
            destinationArt(destination) == null ? 20 : 65,
            18,
            18,
          ),
          child: LayoutBuilder(
            builder: (context, box) {
              final icon = SpaceIcon(mode, color: const Color(0xFFFFC9D8));
              final arrow = SpaceIcon(
                oneWay ? Icons.arrow_forward : Icons.swap_horiz,
                color: Colors.white,
                size: 18,
              );
              if (!both) {
                return Row(
                  children: [
                    icon,
                    const SizedBox(width: 16),
                    Expanded(child: origin.isEmpty ? to : from),
                  ],
                );
              }
              if (box.maxWidth < 270 ||
                  MediaQuery.textScalerOf(context).scale(16) > 20) {
                return Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    icon,
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          from,
                          const SizedBox(height: 12),
                          to,
                          const SizedBox(height: 8),
                          arrow,
                        ],
                      ),
                    ),
                  ],
                );
              }
              return Row(
                children: [
                  Expanded(child: from),
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 14),
                    child: Column(children: [icon, arrow]),
                  ),
                  Expanded(child: to),
                ],
              );
            },
          ),
        ),
      ),
    );
  }
}
