import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

/// Experience pictograms all use the same 58 by 47 drawing area. Fit this
/// area directly to the card, list or header rather than nesting it in a
/// larger illustration canvas.
class ExperienceArt extends StatelessWidget {
  const ExperienceArt(this.name, {super.key});
  final String name;

  @override
  Widget build(BuildContext context) => CustomPaint(
    size: const Size(58, 47),
    painter: _ExperiencePainter(name, Theme.of(context).brightness),
  );
}

class _ExperiencePainter extends CustomPainter {
  const _ExperiencePainter(this.name, this.brightness);
  final String name;
  final Brightness brightness;
  static const blue = Color(0xff155bf5);
  static const rose = Color(0xffdb1d60);
  static const orange = Color(0xffff9b34);
  static const ink = Color(0xff111932);
  static const white = Color(0xffffffff);

  @override
  void paint(Canvas canvas, Size size) {
    final scale = math.min(size.width / 58, size.height / 47);
    canvas.save();
    canvas.translate(size.width / 2, size.height / 2);
    canvas.scale(scale);
    canvas.rotate(switch (name) {
      'tv' => .12,
      'game' => -.17,
      _ => -.1,
    });
    canvas.translate(-29, -23.5);
    final detail = brightness == Brightness.dark
        ? const Color(0xffbacbf5)
        : ink;
    final brush = Paint();
    void block(double x, double y, double w, double h, double r, Color c) {
      canvas.drawRRect(
        RRect.fromRectAndRadius(Rect.fromLTWH(x, y, w, h), Radius.circular(r)),
        brush..color = c,
      );
    }

    void disc(double x, double y, double radius, Color c) {
      canvas.drawCircle(Offset(x, y), radius, brush..color = c);
    }

    switch (name) {
      case 'tv':
        block(27, 32, 4, 10, 1, detail);
        block(14, 40, 31, 3, 1.5, detail);
        block(3, 5, 52, 32, 6, blue);
        block(6, 8, 40, 26, 4, white);
        canvas.drawPath(
          Path()
            ..moveTo(21, 13)
            ..lineTo(21, 29)
            ..lineTo(34, 21)
            ..close(),
          brush..color = rose,
        );
        disc(50.5, 14, 2.2, orange);
      case 'game':
        canvas.drawPath(
          Path()
            ..moveTo(29, 10)
            ..quadraticBezierTo(30, 4, 38, 4),
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = 2.5
            ..color = detail,
        );
        block(
          4,
          12,
          50,
          30,
          11,
          brightness == Brightness.dark ? const Color(0xff789df2) : ink,
        );
        block(4, 7, 50, 30, 11, blue);
        block(11, 20, 15, 4, .8, white);
        block(16.5, 14.5, 4, 15, .8, white);
        disc(35, 25, 4, orange);
        disc(43, 17, 4, white);
      default:
        // A collection of different shapes for experiences of any kind.
        block(6, 3, 21, 19, 5, blue);
        disc(16.5, 12.5, 4.2, white);
        canvas.drawPath(
          Path()
            ..moveTo(31, 13)
            ..quadraticBezierTo(40, 12, 42, 2)
            ..quadraticBezierTo(44, 12, 53, 13)
            ..quadraticBezierTo(44, 15, 42, 24)
            ..quadraticBezierTo(40, 15, 31, 13)
            ..close(),
          brush..color = rose,
        );
        canvas.drawPath(
          Path()
            ..moveTo(5, 42)
            ..lineTo(16, 25)
            ..lineTo(27, 42)
            ..close(),
          brush..color = orange,
        );
        block(31, 26, 21, 17, 8.5, const Color(0xff00ba88));
        block(36, 33, 11, 3, 1, white);
        block(40, 29, 3, 11, 1, white);
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(_ExperiencePainter oldDelegate) =>
      oldDelegate.name != name || oldDelegate.brightness != brightness;
}
