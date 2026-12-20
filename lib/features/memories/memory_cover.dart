import 'package:material_ui/material_ui.dart';
import 'package:onespace/theme/space_icon.dart';

import 'memory_view_screen.dart';

/// Covers only receive the visible rows for a single memory. Dates are
/// deliberately not a grouping key: a private selfie and a shared one can
/// have the same date, and must never be combined.
typedef MemoryCover = ({String path, String? otherPath});

MemoryCover? memoryCover({
  required Map<String, dynamic> memory,
  required Iterable<Map<String, dynamic>> photos,
  required String viewer,
}) {
  Map<String, dynamic>? first, mine, theirs;
  bool before(Map<String, dynamic> p, Map<String, dynamic>? best) =>
      best == null ||
      ((p['display_order'] as num?) ?? 0) <
          ((best['display_order'] as num?) ?? 0);
  for (final photo in photos) {
    if (photo['memory_id'] != memory['id'] ||
        photo['archived_at'] != null ||
        (photo['object_path']?.toString() ?? '').isEmpty) {
      continue;
    }
    if (before(photo, first)) first = photo;
    final author = photo['created_by']?.toString() ?? '';
    if (author == viewer) {
      if (before(photo, mine)) mine = photo;
    } else if (author.isNotEmpty && before(photo, theirs)) {
      theirs = photo;
    }
  }
  if (first == null || memory['archived_at'] != null) return null;
  if (memory['memory_type'] == 'daily_selfie' &&
      memory['visibility'] == 'shared' &&
      viewer.isNotEmpty &&
      mine != null &&
      theirs != null &&
      mine['object_path'] != theirs['object_path']) {
    return (
      path: mine['object_path'].toString(),
      otherPath: theirs['object_path'].toString(),
    );
  }
  return (path: first['object_path'].toString(), otherPath: null);
}

/// A diptych with two equally sized portraits. In Memories each opens at
/// full resolution. In the calendar and Library the parent opens the day.
class MemoryCoverPhoto extends StatelessWidget {
  const MemoryCoverPhoto({
    super.key,
    required this.path,
    required this.height,
    this.otherPath,
    this.thumbnail = false,
  });

  final String path;
  final String? otherPath;
  final double height;
  final bool thumbnail;

  @override
  Widget build(BuildContext context) {
    Widget portrait(String source) =>
        SignedMemoryPhoto(key: ValueKey(source), path: source, height: height);
    if (otherPath == null) return portrait(path);
    final c = Theme.of(context).colorScheme;
    return SizedBox(
      height: height,
      child: Stack(
        fit: StackFit.expand,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Expanded(child: portrait(path)),
              SizedBox(width: thumbnail ? 1 : 3),
              Expanded(child: portrait(otherPath!)),
            ],
          ),
          if (!thumbnail)
            Align(
              alignment: Alignment.topCenter,
              child: IgnorePointer(
                child: Container(
                  margin: const EdgeInsets.only(top: 9),
                  decoration: BoxDecoration(
                    color: c.surface,
                    shape: BoxShape.circle,
                    boxShadow: const [
                      BoxShadow(color: Colors.black26, blurRadius: 5),
                    ],
                  ),
                  padding: const EdgeInsets.all(5),
                  child: SpaceIcon(
                    Icons.favorite_rounded,
                    size: 15,
                    color: c.primary,
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}
