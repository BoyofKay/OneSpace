import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../remember/folio.dart';

/// A measured arc is only painted for a counter with a known progress value.
class CounterDial extends StatelessWidget {
  const CounterDial({
    super.key,
    required this.child,
    required this.progress,
    this.size = 86,
  });
  final Widget child;
  final double? progress;
  final double size;
  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return RepaintBoundary(
      child: SizedBox.square(
        dimension: size,
        child: TweenAnimationBuilder<double>(
          duration: folioMotion(context, 640),
          curve: Curves.easeOutCubic,
          tween: Tween(begin: 0, end: progress ?? 0),
          builder: (context, v, child) => CustomPaint(
            painter: _Dial(colors, progress == null ? null : v),
            child: child,
          ),
          child: Padding(
            padding: EdgeInsets.all(size * .22),
            child: FittedBox(fit: BoxFit.scaleDown, child: child),
          ),
        ),
      ),
    );
  }
}

class _Dial extends CustomPainter {
  const _Dial(this.colors, this.progress);
  final ColorScheme colors;
  final double? progress;
  @override
  void paint(Canvas canvas, Size size) {
    const theta = math.pi * 2;
    final center = size.center(Offset.zero);
    final radius = size.width * .46;
    final paint = Paint()..color = colors.surface;
    canvas.drawCircle(center, radius, paint);
    paint
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeWidth = radius * .1
      ..color = colors.primary.withValues(alpha: .18);
    canvas.drawCircle(center, radius, paint);
    Offset point(double angle, double r) =>
        center + Offset(math.sin(angle) * r, -math.cos(angle) * r);
    for (int i = 0; i < 36; i++) {
      final a = theta * i / 36;
      final major = i % 3 == 0;
      paint
        ..strokeWidth = major ? 1.7 : 1
        ..color = colors.primary.withValues(alpha: major ? .63 : .25);
      canvas.drawLine(
        point(a, radius * (major ? .7 : .78)),
        point(a, radius * .82),
        paint,
      );
    }
    if (progress != null) {
      paint
        ..color = colors.primary
        ..strokeWidth = radius * .1;
      canvas.drawArc(
        Rect.fromCircle(center: center, radius: radius),
        -math.pi / 2,
        theta * progress!,
        false,
        paint,
      );
      paint
        ..style = PaintingStyle.fill
        ..color = colors.tertiary;
      canvas.drawCircle(point(theta * progress!, radius), radius * .076, paint);
    }
  }

  @override
  bool shouldRepaint(_Dial old) =>
      old.progress != progress || old.colors != colors;
}
