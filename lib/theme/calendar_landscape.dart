import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import 'motion.dart';
import 'space_design.dart';

/// A miniature continuation of the planning grid. The twelve stops are
/// months, not calendar events. Only changing the month advances the mark.
class CalendarLandscape extends StatelessWidget {
  const CalendarLandscape({super.key, required this.month})
    : assert(month >= 1 && month <= 12);
  final int month;

  @override
  Widget build(BuildContext context) {
    final still = SpaceMotion.still(context);
    final design = SpaceDesign.of(context);
    final rtl = Directionality.of(context) == TextDirection.rtl;
    final key = ValueKey(('month-art', month));
    final quiet =
        MediaQuery.highContrastOf(context) ||
        MediaQuery.textScalerOf(context).scale(16) > 21;
    Widget scene(double t) => CustomPaint(
      painter: _MonthTrack(month, design.dark, rtl, quiet, t),
      size: Size.infinite,
    );
    return IgnorePointer(
      child: ExcludeSemantics(
        child: RepaintBoundary(
          child: still
              ? KeyedSubtree(key: key, child: scene(1))
              : AnimatedSwitcher(
                  duration: SpaceMotion.tap,
                  switchInCurve: Curves.easeOut,
                  layoutBuilder: (child, previous) => Stack(
                    fit: StackFit.expand,
                    children: [if (previous.isNotEmpty) previous.last, ?child],
                  ),
                  child: TweenAnimationBuilder<double>(
                    key: key,
                    tween: Tween(begin: 0, end: 1),
                    duration: SpaceMotion.illustrate,
                    builder: (_, t, _) => scene(t),
                  ),
                ),
        ),
      ),
    );
  }
}

class _MonthTrack extends CustomPainter {
  const _MonthTrack(this.month, this.dark, this.rtl, this.quiet, this.t);
  final int month;
  final bool dark, rtl, quiet;
  final double t;

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;
    final scale = math.min(size.height / 56, size.width / 295);
    canvas.save();
    if (rtl) {
      canvas.translate(size.width, 0);
      canvas.scale(-1, 1);
    }
    canvas.translate(size.width * .69, size.height * .5);
    canvas.scale(scale);
    final jade = dark ? const Color(0xff67e6c2) : SpaceDesign.jade;
    final blue = dark ? const Color(0xff9ebaff) : SpaceDesign.blue;
    final strength = quiet ? .42 : 1.0;
    final stroke = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.45
      ..strokeCap = StrokeCap.round
      ..color = jade.withValues(alpha: .135 * strength);
    final path = Path()
      ..moveTo(-72, 18)
      ..lineTo(-18, 18)
      ..quadraticBezierTo(-7, 18, -7, 7)
      ..lineTo(-7, -5)
      ..quadraticBezierTo(-7, -17, 5, -17)
      ..lineTo(77, -17);
    canvas.drawPath(path, stroke);
    final line = path.computeMetrics().first;
    Offset stop(int index) =>
        line.getTangentForOffset(line.length * index / 11)!.position;
    for (int i = 0; i < 12; i++) {
      final pt = stop(i);
      final radius = i == month - 1 ? 4.0 : 1.8;
      canvas.drawCircle(pt, radius, stroke);
    }
    final position = stop(month - 1);
    canvas.drawCircle(
      position.translate(0, (t - 1) * 6),
      2.7 + (1 - t) * 2,
      Paint()..color = blue.withValues(alpha: (.13 + t * .2) * strength),
    );
    canvas.restore();
  }

  @override
  bool shouldRepaint(_MonthTrack old) =>
      month != old.month ||
      dark != old.dark ||
      rtl != old.rtl ||
      quiet != old.quiet ||
      t != old.t;
}
