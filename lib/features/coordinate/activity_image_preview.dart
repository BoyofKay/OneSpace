import 'package:onespace/theme/space_icon.dart';
import 'package:material_ui/material_ui.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../core/stored_photo.dart';
import 'activity_media_scope.dart';

import 'package:onespace/l10n/phrases.dart';

/// Private Activity image preview. The first view downloads through a
/// short-lived URL under the viewer's RLS permissions, never a public URL;
/// after that the photo comes from this phone.
class ActivityImagePreview extends StatefulWidget {
  const ActivityImagePreview({
    super.key,
    required this.objectPath,
    required this.label,
    this.height = 145,
  });

  final String objectPath;
  final String label;
  final double height;

  @override
  State<ActivityImagePreview> createState() => _ActivityImagePreviewState();
}

class _ActivityImagePreviewState extends State<ActivityImagePreview> {
  Future<String> sign() async {
    final db = Supabase.instance.client;
    final activityId = ActivityMediaScope.activityIdFromPath(widget.objectPath);
    final bucket = await ActivityMediaScope.imageBucket(db, activityId);
    return db.storage.from(bucket).createSignedUrl(widget.objectPath, 120);
  }

  Widget photo({
    required BoxFit fit,
    required Widget Function(VoidCallback retry) onError,
    double? width,
    double? height,
    String? label,
  }) => StoredPhoto(
    // The path is unique; which bucket holds it is only asked on a download.
    bucket: 'activity_images',
    path: widget.objectPath,
    signedUrl: sign,
    fit: fit,
    width: width,
    height: height,
    semanticLabel: label,
    onError: onError,
  );

  Future<void> openFullSize() => showDialog<void>(
    context: context,
    builder: (ctx) => Dialog(
      insetPadding: const EdgeInsets.all(12),
      clipBehavior: Clip.antiAlias,
      child: Stack(
        children: [
          InteractiveViewer(
            minScale: 0.8,
            maxScale: 5,
            child: photo(
              fit: BoxFit.contain,
              onError: (_) => Padding(
                padding: const EdgeInsets.all(20),
                child: Text(tt('Unable to open this private image.')),
              ),
            ),
          ),
          PositionedDirectional(
            end: 6,
            top: 6,
            child: IconButton.filled(
              style: IconButton.styleFrom(
                backgroundColor: Colors.black54,
                foregroundColor: Colors.white,
              ),
              icon: const SpaceIcon(Icons.close),
              tooltip: tt('Close photo'),
              onPressed: () => Navigator.of(ctx).pop(),
            ),
          ),
        ],
      ),
    ),
  );

  @override
  Widget build(BuildContext context) => InkWell(
    onTap: openFullSize,
    child: ClipRRect(
      borderRadius: BorderRadius.circular(18),
      child: photo(
        width: double.infinity,
        height: widget.height,
        fit: BoxFit.cover,
        label: widget.label,
        onError: (retry) => TextButton.icon(
          onPressed: retry,
          icon: const SpaceIcon(Icons.refresh),
          label: Text(tt('Retry private photo')),
        ),
      ),
    ),
  );
}
