import 'package:material_ui/material_ui.dart';

/// A small physical paper scene, mirrored with the reading direction. The
/// illustration never measures text or reads the user's photo or letter data.
class PaperSky extends StatelessWidget {
  const PaperSky({
    super.key,
    required this.child,
    this.tint,
    this.post = false,
    this.still = false,
    this.radius = 28,
    this.photo = false,
  });
  final Widget child;
  final Color? tint;
  final bool post, still, photo;
  final double radius;
  @override
  Widget build(BuildContext context) {
    final c = Theme.of(context).colorScheme;
    final ink = tint ?? c.primary;
    final rtl = Directionality.of(context) == TextDirection.rtl;
    final quiet =
        still ||
        MediaQuery.disableAnimationsOf(context) ||
        MediaQuery.accessibleNavigationOf(context) ||
        post && MediaQuery.highContrastOf(context);
    return ClipRRect(
      borderRadius: BorderRadius.circular(radius),
      child: DecoratedBox(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: AlignmentDirectional.topStart,
            end: AlignmentDirectional.bottomEnd,
            colors: [
              c.surface,
              Color.alphaBlend(ink.withValues(alpha: .12), c.surface),
              Color.alphaBlend(c.tertiary.withValues(alpha: .22), c.surface),
            ],
          ),
        ),
        child: Stack(
          children: [
            Positioned.fill(
              child: IgnorePointer(
                child: RepaintBoundary(
                  child: TweenAnimationBuilder<double>(
                    key: ValueKey((post, photo, quiet)),
                    tween: Tween(begin: quiet ? 1.0 : 0.0, end: 1.0),
                    duration: quiet
                        ? Duration.zero
                        : const Duration(milliseconds: 820),
                    curve: Curves.easeOutCubic,
                    builder: (context, t, _) => CustomPaint(
                      painter: _PaperScene(
                        ink,
                        c.primary,
                        c.tertiary,
                        c.onSurface,
                        rtl,
                        t,
                        post,
                        photo,
                      ),
                    ),
                  ),
                ),
              ),
            ),
            child,
          ],
        ),
      ),
    );
  }
}

class _PaperScene extends CustomPainter {
  const _PaperScene(
    this.ink,
    this.accent,
    this.sun,
    this.text,
    this.rtl,
    this.t,
    this.post,
    this.photo,
  );
  final Color ink, accent, sun, text;
  final bool rtl, post, photo;
  final double t;
  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width, h = size.height;
    if (w <= 0 || h <= 0) return;
    canvas.save();
    if (rtl) {
      canvas.translate(w, 0);
      canvas.scale(-1, 1);
    }
    if (post && !photo) {
      _flight(canvas, w, h);
      canvas.restore();
      return;
    }
    final paint = Paint();
    for (var i = 0; i < 3; i++) {
      final lift = (.13 + i * .05) * h;
      final path = Path()
        ..moveTo(0, h - lift * .14)
        ..cubicTo(
          w * .34,
          h + lift * .34,
          w * .65,
          h - lift * (1 + t * .25),
          w,
          h - lift * .62,
        )
        ..lineTo(w, h)
        ..lineTo(0, h)
        ..close();
      paint.color = [sun, ink, accent][i].withValues(alpha: .065);
      canvas.drawPath(path, paint);
    }
    final s = (photo ? (w / 285).clamp(.46, 1.36) : (w / 285).clamp(.26, .85))
        .toDouble();
    canvas.translate(w - (photo ? 74 : 38) * s, photo ? h * .5 : 30 * s);
    canvas.scale(s);
    final line = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1
      ..color = accent.withValues(alpha: .2);
    for (final r in [34.0, 48.0, 70.0, 98.0]) {
      canvas.drawCircle(Offset.zero, r * (.92 + .08 * t), line);
    }
    if (!photo) {
      canvas.restore();
      return;
    }
    canvas.drawCircle(
      const Offset(10, -8),
      44,
      paint..color = sun.withValues(alpha: .22),
    );
    final trail = Path()
      ..moveTo(-120, 56)
      ..cubicTo(-24, 52, -86, -20, -75, 29)
      ..quadraticBezierTo(-67, 55, -6, 8);
    final metric = trail.computeMetrics().first;
    line
      ..color = text.withValues(alpha: .38)
      ..strokeWidth = 1.3
      ..strokeCap = StrokeCap.round;
    for (double i = 0; i < metric.length * t; i += 7) {
      canvas.drawPath(metric.extractPath(i, i + 2.4), line);
    }
    canvas.translate(-18 * (1 - t), 15 * (1 - t));
    canvas.rotate(-.16 * t);
    if (photo) {
      final frame = RRect.fromRectAndRadius(
        const Rect.fromLTWH(-33, -38, 66, 78),
        const Radius.circular(5),
      );
      canvas.drawShadow(Path()..addRRect(frame), Colors.black54, 5, false);
      canvas.drawRRect(frame, paint..color = const Color(0xfffffbf8));
      canvas.drawRect(
        const Rect.fromLTWH(-28, -33, 56, 55),
        paint..color = Color.lerp(sun, Colors.white, .59)!,
      );
      canvas.drawCircle(const Offset(12, -16), 9, paint..color = Colors.white);
      canvas.drawPath(
        Path()
          ..moveTo(-28, 4)
          ..quadraticBezierTo(-13, -18, 28, 11)
          ..lineTo(28, 22)
          ..lineTo(-28, 22)
          ..close(),
        paint..color = accent,
      );
      canvas.drawPath(
        Path()
          ..moveTo(-28, 19)
          ..quadraticBezierTo(-6, 15, 28, -3)
          ..lineTo(28, 22)
          ..lineTo(-28, 22)
          ..close(),
        paint..color = Color.lerp(ink, Colors.white, .36)!,
      );
    }
    canvas.restore();
  }

  /// Use the same trailing region in the full-width letter preview and the
  /// narrower inbox empty state. The leading text area stays clear.
  void _flight(Canvas canvas, double w, double h) {
    final scale = (w / 310).clamp(.42, 1.03).clamp(0.0, h / 113);
    canvas.translate(w - 64 * scale, h * .5);
    canvas.scale(scale);
    final dark = text.computeLuminance() > .5;
    final mono = ink.r == ink.g && ink.g == ink.b;
    final lotus = mono ? accent : const Color(0xfff45c70);
    final pearl = Color.lerp(ink, Colors.white, dark ? .72 : .91)!;
    final violet = Color.lerp(ink, const Color(0xff140f3f), .49)!;
    final tint = Color.lerp(ink, pearl, .47)!;
    final halo = Rect.fromCircle(center: Offset.zero, radius: 70);
    canvas.drawOval(
      halo,
      Paint()
        ..shader = RadialGradient(
          colors: [ink.withValues(alpha: .25), ink.withValues(alpha: 0)],
        ).createShader(halo),
    );
    final path = Path()
      ..moveTo(-103, 30)
      ..cubicTo(-62, 32, -47, 8, -64, 11)
      ..cubicTo(-80, 14, -67, 42, -28, 15)
      ..quadraticBezierTo(-20, 9, -14, 8);
    final metric = path.computeMetrics().first;
    final line = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.45
      ..strokeCap = StrokeCap.round
      ..shader = LinearGradient(
        colors: [ink.withValues(alpha: 0), ink.withValues(alpha: .76)],
      ).createShader(const Rect.fromLTWH(-103, 0, 81, 36));
    for (double d = 0; d < metric.length * t; d += 6.5) {
      canvas.drawPath(metric.extractPath(d, d + 2.3), line);
    }
    canvas.translate(-13 * (1 - t), 10 * (1 - t));
    canvas.rotate(-.12 * t);
    final body = Path()
      ..moveTo(-46, -14)
      ..lineTo(47, -33)
      ..lineTo(16, 33)
      ..lineTo(-7, 15)
      ..lineTo(-27, 25)
      ..lineTo(-23, 4)
      ..close();
    canvas.drawShadow(body, Colors.black54, 5, false);
    void facet(Path piece, Color start, Color end, Alignment from) {
      canvas.drawPath(
        piece,
        Paint()
          ..shader = LinearGradient(
            begin: from,
            end: -from,
            colors: [start, end],
          ).createShader(piece.getBounds()),
      );
    }

    facet(body, ink, violet, Alignment.topCenter);
    facet(
      Path()
        ..moveTo(-46, -14)
        ..lineTo(47, -33)
        ..lineTo(-23, 4)
        ..close(),
      pearl,
      tint,
      Alignment.topCenter,
    );
    facet(
      Path()
        ..moveTo(-23, 4)
        ..lineTo(47, -33)
        ..lineTo(-11, 10)
        ..lineTo(-27, 25)
        ..close(),
      ink,
      violet,
      Alignment.topLeft,
    );
    facet(
      Path()
        ..moveTo(-27, 25)
        ..lineTo(-11, 10)
        ..lineTo(-6, 15)
        ..close(),
      tint,
      ink,
      Alignment.bottomLeft,
    );
    facet(
      Path()
        ..moveTo(-11, 10)
        ..lineTo(47, -33)
        ..lineTo(16, 33)
        ..close(),
      Colors.white,
      tint,
      Alignment.topLeft,
    );
    final edge = Paint()
      ..color = pearl
      ..strokeWidth = 1.2
      ..strokeCap = StrokeCap.round;
    canvas.drawLine(const Offset(-11, 10), const Offset(47, -33), edge);
    canvas.drawLine(const Offset(-46, -14), const Offset(47, -33), edge);
    final seal = Path()
      ..moveTo(11, 5)
      ..cubicTo(6, -.5, 1, 7, 10, 13)
      ..cubicTo(22, 9, 18, 1, 11, 5)
      ..close();
    facet(seal, lotus, Color.lerp(lotus, violet, .4)!, Alignment.topLeft);
  }

  @override
  bool shouldRepaint(_PaperScene old) =>
      ink != old.ink ||
      accent != old.accent ||
      sun != old.sun ||
      text != old.text ||
      rtl != old.rtl ||
      t != old.t ||
      post != old.post ||
      photo != old.photo;
}

/// Group related editor controls on a single sheet. The fields keep their
/// controllers, validation, focus, counters, and enabled state.
class WritingSheet extends StatelessWidget {
  const WritingSheet({super.key, required this.children, this.tint});
  final List<Widget> children;
  final Color? tint;
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final c = theme.colorScheme;
    final tone = tint ?? c.primary;
    return Container(
      margin: const EdgeInsets.only(bottom: 14),
      padding: const EdgeInsetsDirectional.fromSTEB(14, 18, 14, 14),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(24),
        color: Color.alphaBlend(tone.withValues(alpha: .045), c.surface),
        border: Border.all(color: c.onSurface.withValues(alpha: .1)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: children,
      ),
    );
  }
}

/// An instant-print cover for the journal and the two photo studios.
class PhotoCaption extends StatelessWidget {
  const PhotoCaption({
    super.key,
    required this.title,
    this.detail,
    this.still = false,
  });
  final String title;
  final String? detail;
  final bool still;
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: LayoutBuilder(
        builder: (context, box) => PaperSky(
          photo: true,
          tint: theme.colorScheme.tertiary,
          still: still,
          child: Container(
            constraints: const BoxConstraints(minHeight: 126),
            alignment: AlignmentDirectional.centerStart,
            padding: EdgeInsetsDirectional.fromSTEB(
              18,
              16,
              (box.maxWidth * .41).clamp(64.0, 170.0),
              16,
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (detail != null) ...[
                  Text(detail!, style: theme.textTheme.labelLarge),
                  const SizedBox(height: 8),
                ],
                Text(
                  title,
                  style: theme.textTheme.headlineSmall?.copyWith(
                    fontWeight: FontWeight.w600,
                    height: 1.15,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Depth belongs to the workspace, so exports keep the original page pixels.
class AlbumMat extends StatelessWidget {
  const AlbumMat({super.key, required this.child});
  final Widget child;
  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: scheme.surface,
        borderRadius: BorderRadius.circular(12),
        boxShadow: [
          BoxShadow(
            color: scheme.shadow.withValues(alpha: .12),
            offset: const Offset(0, 7),
            blurRadius: 15,
          ),
          BoxShadow(
            color: scheme.surfaceContainerHighest,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Padding(padding: const EdgeInsets.all(6), child: child),
    );
  }
}
