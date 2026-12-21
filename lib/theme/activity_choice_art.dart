import 'package:material_ui/material_ui.dart';

/// Matching illustrations for comparing alternatives and recording a decision.
/// Both use the same 128 × 104 drawing area as the other OneSpace illustrations.
class ActivityChoiceArt extends StatelessWidget {
  const ActivityChoiceArt({
    super.key,
    required this.decision,
    required this.width,
    this.height,
    this.label,
  });

  final bool decision;
  final double width;
  final double? height;
  final String? label;

  @override
  Widget build(BuildContext context) => Semantics(
    label: label,
    image: label != null,
    child: SizedBox(
      width: width,
      height: height ?? width * 104 / 128,
      child: FittedBox(
        fit: BoxFit.contain,
        child: CustomPaint(
          size: const Size(128, 104),
          painter: _ChoicePainter(decision),
        ),
      ),
    ),
  );
}

class _ChoicePainter extends CustomPainter {
  const _ChoicePainter(this.decision);
  final bool decision;

  static const _blue = Color(0xff155bf5);
  static const _ink = Color(0xff1036a6);
  static const _jade = Color(0xff00ba88);
  static const _amber = Color(0xffffce3f);
  static const _orange = Color(0xffff9b34);

  Paint _fill(Color color) => Paint()..color = color;

  Paint _line(Color color, double width) => Paint()
    ..style = PaintingStyle.stroke
    ..color = color
    ..strokeWidth = width
    ..strokeCap = StrokeCap.round
    ..strokeJoin = StrokeJoin.round;

  void _sheet(Canvas canvas, Rect rect, Color color, double radius) {
    canvas.drawRRect(
      RRect.fromRectAndRadius(rect, Radius.circular(radius)),
      _fill(color),
    );
  }

  void _spark(Canvas canvas, Offset center, double radius, Color color) {
    canvas.save();
    canvas.translate(center.dx, center.dy);
    canvas.scale(radius);
    canvas.drawPath(
      Path()
        ..moveTo(0, -1)
        ..quadraticBezierTo(.2, -.2, 1, 0)
        ..quadraticBezierTo(.2, .2, 0, 1)
        ..quadraticBezierTo(-.2, .2, -1, 0)
        ..quadraticBezierTo(-.2, -.2, 0, -1),
      _fill(color),
    );
    canvas.restore();
  }

  @override
  void paint(Canvas canvas, Size size) {
    if (decision) {
      // Signed-off clipboard, with a seal that remains legible at 40 px.
      canvas.save();
      canvas.translate(54, 54);
      canvas.rotate(-.14);
      _sheet(canvas, const Rect.fromLTWH(-34, -41, 68, 86), _ink, 11);
      _sheet(canvas, const Rect.fromLTWH(-34, -44, 68, 85), _blue, 11);
      _sheet(canvas, const Rect.fromLTWH(-26, -34, 52, 67), Colors.white, 5);
      _sheet(canvas, const Rect.fromLTWH(-16, -44, 32, 16), _orange, 5);
      _sheet(canvas, const Rect.fromLTWH(-16, -46, 32, 15), _amber, 5);
      canvas.drawCircle(const Offset(0, -44), 7, _fill(_amber));
      canvas.drawCircle(const Offset(0, -44), 3, _fill(_ink));
      for (final y in [-15.0, -3.0, 9.0]) {
        canvas.drawLine(
          Offset(-15, y),
          Offset(y > 0 ? 0 : 13, y),
          _line(_blue, 5),
        );
      }
      canvas.restore();
      const stamp = Offset(91, 70);
      canvas.drawCircle(
        stamp.translate(0, 4),
        26,
        _fill(const Color(0xff007e61)),
      );
      canvas.drawCircle(stamp, 26, _fill(_jade));
      canvas.drawPath(
        Path()
          ..moveTo(79, 70)
          ..lineTo(87, 78)
          ..lineTo(104, 60),
        _line(Colors.white, 7),
      );
      _spark(canvas, const Offset(102, 22), 12, _orange);
      _spark(canvas, const Offset(116, 35), 6, _blue);
    } else {
      // Two alternatives, each with its own radio marker and information.
      void choice(Offset center, double tilt, bool active) {
        canvas.save();
        canvas.translate(center.dx, center.dy);
        canvas.rotate(tilt);
        _sheet(
          canvas,
          const Rect.fromLTWH(-24, -34, 48, 73),
          active ? _ink : _orange,
          9,
        );
        _sheet(
          canvas,
          const Rect.fromLTWH(-24, -37, 48, 72),
          active ? _blue : _amber,
          9,
        );
        final mark = active ? Colors.white : _ink;
        canvas.drawCircle(const Offset(0, -15), 10, _line(mark, 4));
        if (active) canvas.drawCircle(const Offset(0, -15), 5, _fill(mark));
        canvas.drawLine(
          const Offset(-13, 8),
          const Offset(13, 8),
          _line(mark, 4),
        );
        canvas.drawLine(
          const Offset(-13, 19),
          const Offset(5, 19),
          _line(mark, 4),
        );
        canvas.restore();
      }

      choice(const Offset(39, 56), -.17, false);
      choice(const Offset(90, 48), .14, true);
      _spark(canvas, const Offset(14, 10), 9, _jade);
      _spark(canvas, const Offset(115, 92), 8, _orange);
    }
  }

  @override
  bool shouldRepaint(_ChoicePainter oldDelegate) =>
      oldDelegate.decision != decision;
}
