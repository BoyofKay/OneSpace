import 'package:material_ui/material_ui.dart';

import 'space_design.dart';

/// The circular O frames the numeral 1. The small amber
/// stroke finishes the opening. Keep the entire name left to right in Arabic.
class SpaceWordmark extends StatelessWidget {
  const SpaceWordmark({super.key, this.size = 24});
  final double size;

  @override
  Widget build(BuildContext context) {
    final d = SpaceDesign.of(context);
    return FittedBox(
      fit: BoxFit.scaleDown,
      alignment: AlignmentDirectional.centerStart,
      child: Row(
        textDirection: TextDirection.ltr,
        mainAxisSize: MainAxisSize.min,
        children: [
          ExcludeSemantics(
            child: CustomPaint(
              size: Size.square(size * 1.45),
              painter: OneSpaceMarkPainter(d.link),
            ),
          ),
          SizedBox(width: size * .29),
          Text(
            'OneSpace',
            textDirection: TextDirection.ltr,
            maxLines: 1,
            style: TextStyle(
              fontFamily: 'Inter',
              fontWeight: FontWeight.w700,
              fontSize: size,
              height: 1.15,
              letterSpacing: -size * .06,
              color: d.ink,
            ),
          ),
        ],
      ),
    );
  }
}

class OneSpaceMarkPainter extends CustomPainter {
  const OneSpaceMarkPainter(this.blue, {this.accent = SpaceDesign.orange});
  final Color blue, accent;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.scale(size.width / 48);
    final line = Paint()
      ..style = PaintingStyle.stroke
      ..strokeJoin = StrokeJoin.round
      ..strokeCap = StrokeCap.round
      ..strokeWidth = 6.4
      ..color = blue;
    canvas.drawPath(
      Path()
        ..moveTo(23, 4)
        ..cubicTo(12, 4, 4, 13, 4, 24)
        ..cubicTo(4, 35, 13, 44, 24, 44)
        ..cubicTo(35, 44, 44, 35, 44, 24)
        ..moveTo(18, 22)
        ..lineTo(26, 16)
        ..lineTo(26, 32),
      line,
    );
    canvas.drawPath(
      Path()
        ..moveTo(34, 6.7)
        ..quadraticBezierTo(38.5, 9, 41.2, 13.8),
      line..color = accent,
    );
  }

  @override
  bool shouldRepaint(OneSpaceMarkPainter oldDelegate) =>
      blue != oldDelegate.blue || accent != oldDelegate.accent;
}
