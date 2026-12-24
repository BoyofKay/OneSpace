import 'dart:typed_data';

import 'package:material_ui/material_ui.dart';

import 'media_cache.dart';

/// A photo from the app's storage, downloaded once and then shown from the
/// phone (D232, through [MediaCache]). [signedUrl] is only asked for when the
/// phone does not have the photo.
class StoredPhoto extends StatefulWidget {
  const StoredPhoto({
    super.key,
    required this.bucket,
    required this.path,
    required this.signedUrl,
    required this.onError,
    this.fit = BoxFit.cover,
    this.width,
    this.height,
    this.cacheWidth,
    this.semanticLabel,
    this.excludeFromSemantics = false,
    this.waiting = const Center(child: CircularProgressIndicator()),
  });

  final String bucket, path;
  final Future<String> Function() signedUrl;

  /// Shown when the photo cannot be loaded; the function tries again.
  final Widget Function(VoidCallback retry) onError;
  final BoxFit fit;
  final double? width, height;
  final int? cacheWidth;
  final String? semanticLabel;
  final bool excludeFromSemantics;
  final Widget waiting;

  @override
  State<StoredPhoto> createState() => _StoredPhotoState();
}

class _StoredPhotoState extends State<StoredPhoto> {
  late Future<Uint8List> _bytes = _load();
  Future<Uint8List> _load() =>
      MediaCache.instance.bytes(widget.bucket, widget.path, widget.signedUrl);

  @override
  void didUpdateWidget(covariant StoredPhoto old) {
    super.didUpdateWidget(old);
    if (old.bucket != widget.bucket || old.path != widget.path) {
      _bytes = _load();
    }
  }

  Future<void> _retry() async {
    await MediaCache.instance.forget(widget.bucket, widget.path);
    if (mounted) setState(() => _bytes = _load());
  }

  @override
  Widget build(BuildContext context) => FutureBuilder<Uint8List>(
    future: _bytes,
    builder: (context, photo) {
      if (photo.connectionState != ConnectionState.done) {
        return SizedBox(
          width: widget.width,
          height: widget.height,
          child: widget.waiting,
        );
      }
      if (photo.hasError) return widget.onError(_retry);
      return Image.memory(
        photo.data!,
        fit: widget.fit,
        width: widget.width,
        height: widget.height,
        cacheWidth: widget.cacheWidth,
        gaplessPlayback: true,
        semanticLabel: widget.semanticLabel,
        excludeFromSemantics: widget.excludeFromSemantics,
        errorBuilder: (_, _, _) => widget.onError(_retry),
      );
    },
  );
}
