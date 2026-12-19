import 'package:onespace/theme/space_icon.dart';
import 'package:material_ui/material_ui.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'activity_media_scope.dart';

import 'package:onespace/l10n/phrases.dart';

/// Private Activity image preview. Each access obtains a short-lived URL
/// through the viewer's authenticated RLS permissions, never a public URL.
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
  late Future<String> signedUrl;

  Future<String> sign() async {
    final db = Supabase.instance.client;
    final activityId = ActivityMediaScope.activityIdFromPath(widget.objectPath);
    final bucket = await ActivityMediaScope.imageBucket(db, activityId);
    return db.storage.from(bucket).createSignedUrl(widget.objectPath, 120);
  }

  @override
  void initState() {
    super.initState();
    signedUrl = sign();
  }

  @override
  void didUpdateWidget(covariant ActivityImagePreview oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.objectPath != widget.objectPath) {
      signedUrl = sign();
    }
  }

  Future<void> openFullSize() async {
    try {
      final freshUrl = await sign();
      if (!mounted) return;
      await showDialog<void>(
        context: context,
        builder: (ctx) => Dialog(
          insetPadding: const EdgeInsets.all(12),
          clipBehavior: Clip.antiAlias,
          child: Stack(
            children: [
              InteractiveViewer(
                minScale: 0.8,
                maxScale: 5,
                child: Image.network(
                  freshUrl,
                  fit: BoxFit.contain,
                  errorBuilder: (ctx, error, stack) => Padding(
                    padding: EdgeInsets.all(20),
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
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            tt('Unable to open the photo. Check your connection or access.'),
          ),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) => FutureBuilder<String>(
    future: signedUrl,
    builder: (context, snapshot) {
      if (snapshot.hasError) {
        return TextButton.icon(
          onPressed: () => setState(() => signedUrl = sign()),
          icon: const SpaceIcon(Icons.refresh),
          label: Text(tt('Retry private photo')),
        );
      }
      if (!snapshot.hasData) {
        return SizedBox(
          height: widget.height,
          child: const Center(child: CircularProgressIndicator()),
        );
      }
      return InkWell(
        onTap: openFullSize,
        child: ClipRRect(
          borderRadius: BorderRadius.circular(18),
          child: Image.network(
            snapshot.data!,
            width: double.infinity,
            height: widget.height,
            fit: BoxFit.cover,
            semanticLabel: widget.label,
            errorBuilder: (ctx, error, stack) => SizedBox(
              height: widget.height,
              child: Center(
                child: Text(tt('Photo unavailable. Tap to retry.')),
              ),
            ),
          ),
        ),
      );
    },
  );
}
