import 'dart:math' show min, pi;

import 'package:material_ui/material_ui.dart';
import 'package:onespace/theme/space_design.dart';

/// Original drawings on the same 128 × 104 canvas as the Connect artwork.
/// Keep the silhouette legible even in the 24px notification badge.
class GestureIllustration extends CustomPainter {
  const GestureIllustration._(this.kind);

  static const kinds = {
    'thinking',
    'smile',
    'lucky',
    'thanks',
    'support',
    'sorry',
    'celebrate',
    'date_night',
    'safe_travels',
    'miss_together',
    'miss_home',
    'miss_kids',
    'miss_pets',
  };

  static GestureIllustration? forKind(String? kind) =>
      kind != null && kinds.contains(kind) ? GestureIllustration._(kind) : null;

  final String kind;
  static const _red = Color(0xffef366d);
  static const _pink = Color(0xffff87a3);
  static const _honey = Color(0xffffc743);
  static const _ink = Color(0xff172243);
  static const _ice = Color(0xffb8e4ff);
  static const _sky = Color(0xff5497ff);
  static const _mint = Color(0xff64e3b0);
  static const _leaf = Color(0xff008763);
  static const _blue = SpaceDesign.blue;
  static const _green = SpaceDesign.jade;
  static const _orange = SpaceDesign.orange;
  static const _white = Color(0xffffffff);

  @override
  bool shouldRepaint(GestureIllustration oldDelegate) =>
      kind != oldDelegate.kind;

  @override
  void paint(Canvas canvas, Size size) {
    final scale = min(size.width / 128, size.height / 104);
    canvas.save();
    canvas.translate(
      (size.width - 128 * scale) / 2,
      (size.height - 104 * scale) / 2,
    );
    canvas.scale(scale);
    final a = _Drawing(canvas);
    switch (kind) {
      case 'thinking':
        a.dot(20, 92, 4, _sky);
        a.dot(34, 82, 7, _sky);
        a.dot(41, 46, 26, _blue);
        a.dot(66, 34, 29, _blue);
        a.dot(91, 46, 24, _blue);
        a.dot(65, 53, 28, _blue);
        a.heart(65, 44, 47, _white);
        a.spark(106, 14, 11, _honey);
      case 'smile':
        a.dot(62, 54, 43, _orange);
        a.dot(62, 50, 42, _honey);
        for (final x in [46.0, 78.0]) {
          a.stroke(
            Path()
              ..moveTo(x - 7, 46)
              ..quadraticBezierTo(x, 33, x + 7, 46),
            _ink,
            5.4,
          );
        }
        a.oval(34, 56, 7, 4.2, _pink);
        a.oval(90, 56, 7, 4.2, _pink);
        a.stroke(
          Path()
            ..moveTo(45, 62)
            ..cubicTo(51, 79, 73, 79, 79, 62),
          _ink,
          5.6,
        );
        a.turn(99, 23, .22, () => a.heart(99, 23, 33, _red));
      case 'lucky':
        a.stroke(
          Path()
            ..moveTo(62, 47)
            ..quadraticBezierTo(63, 80, 39, 97),
          _leaf,
          6,
        );
        for (var i = 0; i < 4; i++) {
          a.turn(63, 48, i * pi / 2 + .25, () {
            a.heart(63, 29, 49, i.isEven ? _green : _leaf);
          });
        }
        a.dot(63, 48, 6, _honey);
        a.spark(106, 24, 12, _honey);
        a.spark(17, 63, 8, _mint);
      case 'thanks':
        // A small hand-tied bouquet.
        for (final offset in [-28.0, 0.0, 28.0]) {
          a.line(64 + offset, 33, 64 - offset * .28, 94, _leaf, 5);
        }
        a.fill(
          Path()
            ..moveTo(64, 69)
            ..quadraticBezierTo(28, 74, 16, 49)
            ..quadraticBezierTo(47, 47, 64, 69),
          _green,
        );
        a.fill(
          Path()
            ..moveTo(64, 69)
            ..quadraticBezierTo(100, 74, 112, 49)
            ..quadraticBezierTo(81, 47, 64, 69),
          _mint,
        );
        a.flower(35, 34, 20, _orange);
        a.flower(94, 34, 20, _blue);
        a.flower(64, 23, 23, _red);
        a.fill(
          Path()
            ..moveTo(64, 71)
            ..cubicTo(30, 47, 27, 94, 64, 75)
            ..cubicTo(101, 94, 98, 47, 64, 71),
          _red,
        );
        a.dot(64, 72, 6, _pink);
      case 'support':
        // The flag is already at the summit.
        a.line(63, 10, 63, 49, _blue, 5);
        a.fill(
          Path()
            ..moveTo(64, 7)
            ..lineTo(101, 16)
            ..lineTo(64, 31),
          _red,
        );
        a.fill(
          Path()
            ..moveTo(7, 89)
            ..lineTo(37, 44)
            ..lineTo(67, 89),
          _mint,
        );
        a.fill(
          Path()
            ..moveTo(66, 89)
            ..lineTo(95, 47)
            ..lineTo(123, 89),
          _green,
        );
        a.fill(
          Path()
            ..moveTo(18, 92)
            ..lineTo(63, 30)
            ..lineTo(108, 92),
          _blue,
        );
        a.fill(
          Path()
            ..moveTo(63, 30)
            ..lineTo(108, 92)
            ..lineTo(71, 92),
          _sky,
        );
        a.fill(
          Path()
            ..moveTo(44, 56)
            ..lineTo(63, 30)
            ..lineTo(82, 56)
            ..lineTo(69, 53)
            ..lineTo(61, 64)
            ..lineTo(55, 53),
          _ice,
        );
        a.spark(27, 23, 13, _honey);
      case 'sorry':
        a.heart(63, 54, 100, _red);
        a.turn(65, 51, -.55, () {
          a.rect(32, 39, 66, 24, 11, _honey);
          a.rect(54, 40, 22, 22, 5, _white);
          for (final x in [44.0, 86.0]) {
            for (final y in [47.0, 55.0]) {
              a.dot(x, y, 2, _orange);
            }
          }
        });
        a.spark(104, 18, 11, _ice);
      case 'celebrate':
        a.fill(
          Path()
            ..moveTo(15, 97)
            ..lineTo(36, 29)
            ..lineTo(82, 75),
          _orange,
        );
        a.fill(
          Path()
            ..moveTo(31, 45)
            ..lineTo(59, 82)
            ..lineTo(45, 87)
            ..lineTo(27, 59),
          _red,
        );
        a.fill(
          Path()
            ..moveTo(22, 74)
            ..lineTo(34, 91)
            ..lineTo(15, 97),
          _blue,
        );
        a.turn(59, 52, .78, () => a.oval(59, 52, 33, 10, _blue));
        a.stroke(
          Path()
            ..moveTo(53, 46)
            ..quadraticBezierTo(29, 9, 57, 8),
          _red,
          6,
        );
        a.stroke(
          Path()
            ..moveTo(65, 57)
            ..cubicTo(85, 31, 86, 55, 107, 37),
          _green,
          6,
        );
        a.line(62, 38, 75, 18, _orange, 6);
        a.spark(98, 17, 14, _honey);
        a.dot(107, 62, 6, _red);
        a.dot(21, 22, 5, _green);
      case 'date_night':
        a.turn(64, 52, -.13, () {
          a.rect(18, 17, 91, 77, 14, _blue);
          a.rect(23, 22, 81, 66, 10, _ice);
          a.rect(18, 16, 91, 23, 8, _blue);
          for (final x in [41.0, 85.0]) {
            a.line(x, 10, x, 26, _honey, 8);
          }
          a.heart(64, 64, 42, _red);
        });
        a.spark(109, 67, 13, _honey);
      case 'safe_travels':
        // A checked luggage tag on a suitcase.
        a.turn(61, 54, -.09, () {
          a.rect(41, 6, 36, 31, 9, _blue);
          a.rect(48, 13, 22, 21, 4, _ice);
          for (final x in [33.0, 86.0]) {
            a.line(x, 86, x, 94, _blue, 9);
          }
          a.rect(12, 24, 96, 64, 13, _blue);
          a.rect(12, 24, 96, 54, 13, _sky);
          for (final x in [32.0, 53.0]) {
            a.line(x, 26, x, 85, _ice, 8);
          }
        });
        a.fill(
          Path()
            ..moveTo(93, 37)
            ..lineTo(119, 47)
            ..quadraticBezierTo(120, 82, 93, 94)
            ..quadraticBezierTo(66, 82, 67, 47),
          _green,
        );
        a.stroke(
          Path()
            ..moveTo(81, 63)
            ..lineTo(91, 73)
            ..lineTo(106, 55),
          _white,
          6,
        );
      case 'miss_together':
        // Two matching cups, one heart.
        a.heart(64, 23, 39, _red);
        for (final right in [false, true]) {
          canvas.save();
          if (right) {
            canvas.translate(128, 0);
            canvas.scale(-1, 1);
          }
          final color = right ? _green : _blue;
          a.turn(43, 64, .11, () {
            a.stroke(
              Path()
                ..moveTo(27, 50)
                ..cubicTo(0, 42, 3, 74, 28, 75),
              color,
              7,
            );
            a.rect(21, 43, 40, 46, 10, color);
            a.oval(41, 46, 20, 6, _white);
            a.oval(41, 46, 15, 3.8, _ink);
            a.heart(41, 68, 18, _white);
          });
          canvas.restore();
        }
      case 'miss_home':
        a.rect(83, 13, 14, 32, 4, _orange);
        a.rect(23, 39, 81, 53, 8, _sky);
        a.fill(
          Path()
            ..moveTo(23, 49)
            ..lineTo(64, 15)
            ..lineTo(104, 49)
            ..lineTo(104, 62)
            ..lineTo(64, 40)
            ..lineTo(23, 62),
          _blue,
        );
        a.stroke(
          Path()
            ..moveTo(12, 50)
            ..lineTo(64, 10)
            ..lineTo(116, 50),
          _blue,
          11,
        );
        a.heart(64, 61, 42, _white);
        a.dot(19, 83, 11, _green);
        a.dot(31, 87, 8, _mint);
      case 'miss_kids':
        // Teddy with a stitched heart.
        for (final x in [35.0, 93.0]) {
          a.dot(x, 27, 20, _orange);
          a.dot(x, 27, 11, _pink);
        }
        a.oval(64, 55, 42, 39, _honey);
        a.oval(64, 67, 22, 19, const Color(0xfffff0c7));
        for (final x in [46.0, 82.0]) {
          a.dot(x, 48, 4, _ink);
        }
        a.heart(64, 62, 19, _red);
        a.stroke(
          Path()
            ..moveTo(54, 72)
            ..quadraticBezierTo(59, 78, 64, 72)
            ..quadraticBezierTo(69, 78, 74, 72),
          _ink,
          3,
        );
      case 'miss_pets':
        for (final (x, y, angle) in [
          (22.0, 42.0, -.36),
          (48.0, 23.0, -.12),
          (80.0, 23.0, .12),
          (106.0, 42.0, .36),
        ]) {
          a.turn(x, y, angle, () => a.oval(x, y, 11, 15, _blue));
        }
        a.fill(
          Path()
            ..moveTo(64, 43)
            ..cubicTo(48, 43, 20, 71, 32, 88)
            ..cubicTo(40, 100, 51, 91, 64, 91)
            ..cubicTo(77, 91, 88, 100, 96, 88)
            ..cubicTo(108, 71, 80, 43, 64, 43),
          _blue,
        );
        a.heart(64, 70, 32, _white);
    }
    canvas.restore();
  }
}

class _Drawing {
  _Drawing(this.canvas);
  final Canvas canvas;
  void dot(double x, double y, double r, Color c) =>
      canvas.drawCircle(Offset(x, y), r, Paint()..color = c);
  void rect(double x, double y, double w, double h, double r, Color c) =>
      canvas.drawRRect(
        RRect.fromRectAndRadius(Rect.fromLTWH(x, y, w, h), Radius.circular(r)),
        Paint()..color = c,
      );
  void oval(double x, double y, double rx, double ry, Color c) =>
      canvas.drawOval(
        Rect.fromCenter(center: Offset(x, y), width: rx * 2, height: ry * 2),
        Paint()..color = c,
      );
  void turn(double x, double y, double radians, VoidCallback draw) {
    canvas.save();
    canvas.translate(x, y);
    canvas.rotate(radians);
    canvas.translate(-x, -y);
    draw();
    canvas.restore();
  }

  void fill(Path path, Color c) =>
      canvas.drawPath(path..close(), Paint()..color = c);
  void stroke(Path path, Color c, double width) => canvas.drawPath(
    path,
    Paint()
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round
      ..strokeWidth = width
      ..color = c,
  );
  void line(double x, double y, double x2, double y2, Color c, double width) =>
      stroke(
        Path()
          ..moveTo(x, y)
          ..lineTo(x2, y2),
        c,
        width,
      );
  void spark(double x, double y, double r, Color c) => fill(
    Path()
      ..moveTo(x, y - r)
      ..lineTo(x + .3 * r, y - .3 * r)
      ..lineTo(x + r, y)
      ..lineTo(x + .3 * r, y + .3 * r)
      ..lineTo(x, y + r)
      ..lineTo(x - .3 * r, y + .3 * r)
      ..lineTo(x - r, y)
      ..lineTo(x - .3 * r, y - .3 * r),
    c,
  );
  void heart(double x, double y, double width, Color c) {
    canvas.save();
    canvas.translate(x, y);
    canvas.scale(width / 100);
    fill(
      Path()
        ..moveTo(0, 43)
        ..cubicTo(-17, 31, -50, 10, -50, -15)
        ..cubicTo(-50, -44, -16, -51, 0, -29)
        ..cubicTo(16, -51, 50, -44, 50, -15)
        ..cubicTo(50, 10, 17, 31, 0, 43),
      c,
    );
    canvas.restore();
  }

  void flower(double x, double y, double r, Color c) {
    for (var i = 0; i < 5; i++) {
      turn(x, y, i * 2 * pi / 5, () => dot(x, y - r * .55, r * .45, c));
    }
    dot(x, y, r * .34, GestureIllustration._honey);
  }
}
