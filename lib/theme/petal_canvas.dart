import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

/// Replay on destination changes without replacing the page or losing drafts.
class PageArrival extends StatefulWidget {
  const PageArrival({super.key, this.destination, required this.child});
  final Object? destination;
  final Widget child;
  @override
  State<PageArrival> createState() => _PageArrivalState();
}

class _PageArrivalState extends State<PageArrival>
    with SingleTickerProviderStateMixin {
  late final _motion = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 340),
    value: 1,
  );
  bool? reduced;
  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final first = reduced == null;
    reduced =
        MediaQuery.disableAnimationsOf(context) ||
        MediaQuery.accessibleNavigationOf(context);
    if (reduced!) {
      _motion.value = 1;
    } else if (first) {
      _motion.forward(from: 0);
    }
  }

  @override
  void didUpdateWidget(PageArrival oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.destination != widget.destination && reduced == false) {
      _motion.forward(from: 0);
    }
  }

  @override
  void dispose() {
    _motion.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: _motion,
    child: widget.child,
    builder: (context, child) {
      final t = Curves.easeOutCubic.transform(_motion.value);
      return Transform.translate(
        offset: Offset(
          (Directionality.of(context) == TextDirection.rtl ? -1 : 1) *
              12 *
              (1 - t),
          12 * (1 - t),
        ),
        child: Opacity(opacity: .72 + .28 * t, child: child),
      );
    },
  );
}

/// Two translucent botanical sprays grow in from opposite page margins.
class PetalCanvas extends StatelessWidget {
  const PetalCanvas({super.key, required this.paper, required this.ink});
  final Color paper, ink;
  @override
  Widget build(BuildContext context) {
    final still =
        MediaQuery.disableAnimationsOf(context) ||
        MediaQuery.highContrastOf(context) ||
        MediaQuery.accessibleNavigationOf(context);
    if (MediaQuery.highContrastOf(context)) return ColoredBox(color: paper);
    return RepaintBoundary(
      child: TweenAnimationBuilder<double>(
        tween: Tween(begin: still ? 1.0 : 0.0, end: 1.0),
        duration: still ? Duration.zero : const Duration(milliseconds: 950),
        curve: Curves.easeOutCubic,
        builder: (context, t, _) => CustomPaint(
          painter: _Petals(
            paper,
            ink,
            t,
            Directionality.of(context) == TextDirection.rtl,
          ),
        ),
      ),
    );
  }
}

class _Petals extends CustomPainter {
  const _Petals(this.paper, this.ink, this.t, this.rtl);
  final Color paper, ink;
  final double t;
  final bool rtl;
  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawColor(paper, BlendMode.srcOver);
    if (rtl) {
      canvas.translate(size.width, 0);
      canvas.scale(-1, 1);
    }
    // Three pools of color follow a shallow, asymmetrical silk ribbon.
    final dark = ThemeData.estimateBrightnessForColor(paper) == Brightness.dark;
    final sweep = 1 - t;
    final w = size.width, h = size.height;
    for (final mark in [
      (.27, .13, .66, ink),
      (.94, .38, .73, Color.lerp(ink, const Color(0xff9785fd), .6)!),
      (.09, .87, .77, const Color(0xffffaf69)),
    ]) {
      final pivot = Offset(
        (mark.$1 - sweep * .1) * w,
        (mark.$2 + sweep * .08) * h,
      );
      final radius = mark.$3 * size.shortestSide;
      canvas.drawCircle(
        pivot,
        radius,
        Paint()
          ..shader = RadialGradient(
            colors: [
              mark.$4.withValues(alpha: dark ? .176 : .107),
              mark.$4.withValues(alpha: 0),
            ],
          ).createShader(Rect.fromCircle(center: pivot, radius: radius)),
      );
    }
    for (var i = 0; i < 7; i++) {
      final y = (.24 + .01 * i) * h + 22 * sweep;
      canvas.drawPath(
        Path()
          ..moveTo(w * 1.1, y - h * .25)
          ..cubicTo(
            w * .6,
            y - h * .12,
            w * 1.1,
            y + h * .19,
            -20,
            y + h * .16,
          ),
        Paint()
          ..color = ink.withValues(alpha: .044)
          ..style = PaintingStyle.stroke
          ..strokeWidth = .9,
      );
    }
    final unit = math.min(480.0, size.shortestSide) / 390;
    for (final lower in [false, true]) {
      canvas.save();
      if (lower) {
        canvas.translate(0, size.height);
        canvas.rotate(math.pi);
      } else {
        canvas.translate(size.width, 0);
      }
      canvas.scale(unit);
      final shade = lower ? const Color(0xffda9250) : ink;
      final wash = Paint()
        ..shader =
            RadialGradient(
              colors: [
                shade.withValues(alpha: .10),
                shade.withValues(alpha: 0),
              ],
            ).createShader(
              Rect.fromCircle(center: Offset(-24, 103 + 22 * t), radius: 280),
            );
      canvas.drawRect(const Rect.fromLTWH(-320, -200, 640, 640), wash);
      canvas.translate(36, 177);
      canvas.rotate(.1 * (1 - t));
      final stem = Paint()
        ..color = shade.withValues(alpha: .10)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.1;
      canvas.drawPath(
        Path()
          ..moveTo(0, 0)
          ..cubicTo(-54, -50, -22, -103, -136, -177),
        stem,
      );
      for (final leaf in [
        (-18.0, -30.0, -.21),
        (-31.0, -69.0, 1.05),
        (-48.0, -97.0, .13),
        (-80.0, -135.0, 1.28),
        (-112.0, -160.0, .35),
      ]) {
        canvas.save();
        canvas.translate(leaf.$1, leaf.$2);
        canvas.rotate(leaf.$3);
        final blade = Path()
          ..moveTo(0, 0)
          ..cubicTo(-24, -28, -53, -14, -86, -35)
          ..cubicTo(-66, 1, -29, 14, 0, 0);
        canvas.drawPath(
          blade,
          Paint()
            ..shader = LinearGradient(
              colors: [
                shade.withValues(alpha: .015),
                shade.withValues(alpha: .09),
              ],
            ).createShader(blade.getBounds()),
        );
        canvas.drawPath(
          Path()
            ..moveTo(0, 0)
            ..quadraticBezierTo(-32, -4, -72, -27),
          stem,
        );
        canvas.restore();
      }
      canvas.restore();
    }
  }

  @override
  bool shouldRepaint(_Petals old) =>
      old.t != t || old.paper != paper || old.ink != ink || old.rtl != rtl;
}
