import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

/// Original miniature prints for everyday and seasonal looks. All details are
/// drawn in a single pass, so a grid of swatches needs no tickers or assets.
class LookLandscape extends StatelessWidget {
  const LookLandscape({super.key, required this.id, required this.dark});
  final String id;
  final bool dark;

  @override
  Widget build(BuildContext context) => IgnorePointer(
    child: RepaintBoundary(
      child: CustomPaint(
        size: Size.infinite,
        painter: _Print(
          id,
          dark,
          Directionality.of(context) == TextDirection.rtl,
        ),
      ),
    ),
  );
}

class _Print extends CustomPainter {
  const _Print(this.id, this.dark, this.rtl);
  final String id;
  final bool dark, rtl;

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;
    canvas.save();
    canvas.clipRect(Offset.zero & size);
    if (rtl) {
      canvas.translate(size.width, 0);
      canvas.scale(-1, 1);
    }
    canvas.scale(size.width / 360, size.height / 176);
    final p = _Printmaking(canvas, dark);
    switch (id) {
      case 'daybreak':
        p.daybreak();
      case 'coast':
        p.coast();
      case 'summer':
        p.summer();
      case 'autumn':
        p.autumn();
      case 'midnight':
        p.midnight();
      case 'olive':
        p.olive();
      case 'meadow':
        p.meadow();
      case 'love':
        p.love();
      case 'aurora':
        p.aurora();
      case 'indigo':
        p.indigo();
      case 'coral':
        p.coral();
      case 'graphite':
      case 'linen':
        p.folds(id == 'linen');
      default:
        p.porcelain();
    }
    p.grain();
    canvas.restore();
  }

  @override
  bool shouldRepaint(_Print old) =>
      id != old.id || dark != old.dark || rtl != old.rtl;
}

class _Printmaking {
  _Printmaking(this.canvas, this.dark);
  final Canvas canvas;
  final bool dark;
  final random = math.Random(41);
  static const bounds = Rect.fromLTWH(0, 0, 360, 176);
  int tone(int day, int night) => dark ? night : day;
  Color ink(int rgb, [double alpha = 1]) =>
      Color(0xff000000 | rgb).withValues(alpha: alpha);
  Paint fill(int color, [double alpha = 1]) =>
      Paint()..color = ink(color, alpha);
  void sky(int a, int b, int c) {
    canvas.drawRect(
      bounds,
      Paint()
        ..shader = LinearGradient(
          begin: const Alignment(-.55, -.95),
          end: const Alignment(.83, .85),
          colors: [ink(a), ink(b), ink(c)],
        ).createShader(bounds),
    );
  }

  void glow(double x, double y, double r, int color, double alpha) {
    final area = Rect.fromCircle(center: Offset(x, y), radius: r);
    canvas.drawOval(
      area,
      Paint()
        ..shader = RadialGradient(colors: [ink(color, alpha), ink(color, 0)])
            .createShader(area),
    );
  }

  void dot(double x, double y, double r, int color, [double alpha = 1]) =>
      canvas.drawCircle(Offset(x, y), r, fill(color, alpha));
  void block(
    double x,
    double y,
    double w,
    double h,
    int color, [
    double alpha = 1,
  ]) => canvas.drawRect(Rect.fromLTWH(x, y, w, h), fill(color, alpha));
  void shape(Path path, int color, [double alpha = 1]) =>
      canvas.drawPath(path, fill(color, alpha));
  void stroke(Path path, int color, double width, [double alpha = 1]) =>
      canvas.drawPath(
        path,
        fill(color, alpha)
          ..style = PaintingStyle.stroke
          ..strokeWidth = width
          ..strokeCap = StrokeCap.round
          ..strokeJoin = StrokeJoin.round,
      );
  void at(double x, double y, double angle, double scale, VoidCallback draw) {
    canvas.save();
    canvas.translate(x, y);
    canvas.rotate(angle);
    canvas.scale(scale);
    draw();
    canvas.restore();
  }

  void grain() {
    final paint = fill(0xffffff, .13);
    for (var i = 0; i < 420; i++) {
      final x = random.nextDouble() * 360, y = random.nextDouble() * 176;
      canvas.drawRect(
        Rect.fromLTWH(x, y, .5 + random.nextDouble() * 1.2, .8),
        paint,
      );
    }
  }

  void sun(double x, double y, double r) {
    glow(x, y, r * 3.1, 0xffe298, dark ? .28 : .52);
    dot(x, y, r * 1.26, 0xfff0bc, .22);
    dot(x, y, r, 0xfff2c9);
  }

  void stars(int n) {
    for (var i = 0; i < n; i++) {
      final x = 100 + random.nextDouble() * 250,
          y = 6 + random.nextDouble() * 90;
      if (i % 7 == 0) {
        final h = 2.4 + random.nextDouble() * 3;
        shape(
          Path()
            ..moveTo(x, y - h)
            ..lineTo(x + .9, y - 1)
            ..lineTo(x + h * .8, y)
            ..lineTo(x + .9, y + 1)
            ..lineTo(x, y + h)
            ..lineTo(x - .9, y + 1)
            ..lineTo(x - h * .8, y)
            ..lineTo(x - .9, y - 1)
            ..close(),
          0xffefba,
          .92,
        );
      } else {
        dot(x, y, .55 + random.nextDouble() * .84, 0xfff2cf, .76);
      }
    }
  }

  void birds(double x, double y, int color) {
    for (final (dx, dy, s) in [
      (0.0, 0.0, 1.0),
      (21.0, -13.0, .7),
      (-25.0, 6.0, .58),
    ]) {
      at(x + dx, y + dy, -.22, s, () {
        stroke(
          Path()
            ..moveTo(-8, -4)
            ..quadraticBezierTo(-2, -4, 0, 0)
            ..quadraticBezierTo(2, -5, 9, -5),
          color,
          1.8,
          .82,
        );
      });
    }
  }

  void daybreak() {
    sky(0x347ee9, 0x9cdbff, 0xffdea5);
    glow(259, 86, 92, 0xffedbf, .85);
    sun(259, 86, 19);
    birds(195, 48, 0x244e9d);
    shape(
      Path()
        ..moveTo(0, 84)
        ..lineTo(87, 47)
        ..lineTo(161, 96)
        ..lineTo(224, 113)
        ..lineTo(360, 69)
        ..lineTo(360, 176)
        ..lineTo(0, 176),
      0x649cdf,
      .8,
    );
    shape(
      Path()
        ..moveTo(0, 83)
        ..quadraticBezierTo(148, 105, 219, 129)
        ..lineTo(360, 93)
        ..lineTo(360, 176)
        ..lineTo(0, 176),
      0x336bc6,
    );
    block(0, 130, 360, 48, 0x569fee);
    for (var i = 0; i < 19; i++) {
      final x = 255 + random.nextDouble() * 28 - 14;
      final y = 132 + i * 2.4;
      block(x - 13, y, random.nextDouble() * 25 + 4, 1.3, 0xffedcb, .72);
    }
  }

  void coast() {
    sky(
      tone(0xe7f5ee, 0x102636),
      tone(0x96d6d8, 0x295365),
      tone(0xffdea5, 0x876d77),
    );
    sun(301, 51, 20);
    birds(189, 54, tone(0x1c5c67, 0xe2f3e6));
    shape(
      Path()
        ..moveTo(0, 106)
        ..quadraticBezierTo(65, 72, 132, 94)
        ..quadraticBezierTo(170, 106, 223, 103)
        ..lineTo(360, 112)
        ..lineTo(0, 118),
      tone(0x71adab, 0x31596a),
    );
    shape(
      Path()
        ..moveTo(360, 77)
        ..cubicTo(301, 75, 327, 101, 248, 106)
        ..lineTo(360, 117),
      tone(0x427f80, 0x183044),
    );
    block(0, 105, 360, 72, tone(0x60bec1, 0x195268));
    for (var i = 0; i < 20; i++) {
      final y = 108 + i * 2.3;
      block(
        290 + random.nextDouble() * 21 - i * .7,
        y,
        4 + random.nextDouble() * 22,
        1.55,
        0xffd998,
        .62,
      );
    }
    shape(
      Path()
        ..moveTo(0, 114)
        ..cubicTo(105, 96, 167, 157, 360, 123)
        ..lineTo(360, 180)
        ..lineTo(0, 180),
      tone(0x258c99, 0x10374d),
    );
    shape(
      Path()
        ..moveTo(0, 141)
        ..cubicTo(157, 113, 233, 185, 360, 137)
        ..lineTo(360, 180)
        ..lineTo(0, 180),
      tone(0x155e70, 0x0b2533),
    );
    for (var i = 0; i < 15; i++) {
      final x = random.nextDouble() * 330, y = 119 + random.nextDouble() * 53;
      stroke(
        Path()
          ..moveTo(x, y)
          ..quadraticBezierTo(x + 11, y - 3, x + 28, y + .9),
        0xc8fff9,
        1.1,
        .47,
      );
    }
    stroke(
      Path()
        ..moveTo(254, 54)
        ..lineTo(254, 126),
      0x2b4454,
      2,
    );
    shape(
      Path()
        ..moveTo(251, 61)
        ..lineTo(213, 117)
        ..lineTo(251, 113),
      0xfff7df,
    );
    shape(
      Path()
        ..moveTo(258, 65)
        ..quadraticBezierTo(281, 99, 278, 114)
        ..lineTo(258, 112),
      0xffb17c,
    );
    shape(
      Path()
        ..moveTo(208, 121)
        ..lineTo(285, 121)
        ..lineTo(274, 130)
        ..lineTo(223, 130),
      0x1c3648,
    );
    block(217, 121, 64, 2.7, 0xf9c486);
    stroke(
      Path()
        ..moveTo(215, 131)
        ..quadraticBezierTo(245, 128, 283, 132),
      0xfff7e6,
      2,
      .7,
    );
  }

  /// A striped parasol on a quiet cove. At dusk the village lights and the
  /// moon take over from the sun's reflection on the water.
  void summer() {
    sky(
      tone(0xd8faf7, 0x0b193a),
      tone(0x77d7e8, 0x174477),
      tone(0xffdb9c, 0xc37b74),
    );
    if (dark) stars(21);
    sun(182, 49, dark ? 11 : 18);
    shape(
      Path()
        ..moveTo(0, 39)
        ..lineTo(36, 46)
        ..lineTo(69, 74)
        ..lineTo(115, 81)
        ..lineTo(143, 95)
        ..lineTo(0, 95),
      tone(0x589da2, 0x162f56),
    );
    for (final (x, y) in [
      (27.0, 59.0),
      (46.0, 68.0),
      (67.0, 77.0),
      (96.0, 81.0),
    ]) {
      block(x, y, 15, 14, tone(0xfff1d1, 0x112849));
      block(x - 1, y, 17, 3, tone(0xe67355, 0x512e53));
      block(x + 4, y + 6, 4, 6, tone(0x206883, 0xffd392));
      if (dark) glow(x + 6, y + 9, 12, 0xffae57, .45);
    }
    block(0, 92, 360, 86, tone(0x159fb9, 0x084668));
    shape(
      Path()
        ..moveTo(0, 124)
        ..cubicTo(98, 140, 178, 89, 360, 114)
        ..lineTo(360, 177)
        ..lineTo(0, 177),
      tone(0x50d4cd, 0x13607a),
    );
    for (int i = 0; i < 14; i++) {
      final width = 7 + random.nextDouble() * 20;
      block(
        180 - width / 2 + 11 * math.sin(i * 3.9),
        95 + i * 2.7,
        width,
        1.3,
        0xffefb9,
        .72,
      );
    }
    final beach = Path()
      ..moveTo(-1, 174)
      ..cubicTo(126, 111, 217, 163, 361, 111)
      ..lineTo(361, 178)
      ..lineTo(-1, 178);
    stroke(beach, 0xfff6da, 7, .65);
    shape(beach, tone(0xffd08a, 0x35466a));
    canvas.drawOval(
      const Rect.fromLTWH(228, 148, 101, 14),
      fill(0x381e3c, .22),
    );
    at(282, 153, -.14, 1, () {
      block(-1.6, -112, 3.2, 112, tone(0x925135, 0x141738));
      dot(0, -112, 3.3, 0xffc064);
      for (var i = 0; i < 5; i++) {
        final x = -65.0 + 26 * i;
        final color = i.isEven
            ? tone(0xe8574e, 0x9d4262)
            : tone(0xfff1d3, 0xc6bad1);
        shape(
          Path()
            ..moveTo(0, -110)
            ..quadraticBezierTo(x * .8, -104, x, -72)
            ..quadraticBezierTo(x + 13, -61, x + 26, -72)
            ..quadraticBezierTo((x + 26) * .8, -104, 0, -110),
          color,
        );
      }
    });
  }

  /// A winding path through a copper grove with a lantern at the bend.
  void autumn() {
    sky(
      tone(0xfff0d9, 0x201d43),
      tone(0xffcf94, 0x3e3964),
      tone(0xe89054, 0x8c4f58),
    );
    if (dark) stars(17);
    sun(178, 56, dark ? 12 : 23);
    for (int layer = 0; layer < 3; layer++) {
      final h = 92.0 + layer * 17;
      shape(
        Path()
          ..moveTo(-1, h)
          ..cubicTo(
            106,
            h + (layer.isEven ? -38 : 42),
            232,
            h + 14,
            362,
            h - 24,
          )
          ..lineTo(362, 178)
          ..lineTo(-1, 178),
        [
          tone(0xd9915e, 0x65415b),
          tone(0xc36a46, 0x40294b),
          tone(0x914039, 0x291f3e),
        ][layer],
      );
    }
    shape(
      Path()
        ..moveTo(186, 105)
        ..cubicTo(284, 125, 154, 145, 263, 178)
        ..lineTo(169, 178)
        ..cubicTo(125, 132, 261, 124, 186, 105),
      tone(0xffcc86, 0x735166),
    );
    final bark = tone(0x68283a, 0x1e1731);
    shape(
      Path()
        ..moveTo(338, 151)
        ..quadraticBezierTo(342, 86, 276, 26)
        ..lineTo(336, 62)
        ..lineTo(338, 4)
        ..lineTo(369, 4)
        ..lineTo(365, 152),
      bark,
    );
    for (final (x, y, r) in [
      (347.0, 53.0, 31.0),
      (297.0, 28.0, 28.0),
      (256.0, 13.0, 25.0),
      (311.0, -4.0, 40.0),
      (359.0, 5.0, 36.0),
    ]) {
      dot(x, y, r, tone(0xbc3a2b, 0x872642));
      dot(x - 7, y - 6, r * .88, tone(0xee7636, 0xc34733));
    }
    final maple = Path()
      ..moveTo(0, -11)
      ..lineTo(3, -4)
      ..lineTo(8, -7)
      ..lineTo(7, -1)
      ..lineTo(12, -2)
      ..lineTo(6, 4)
      ..lineTo(7, 7)
      ..lineTo(0, 6)
      ..lineTo(-7, 7)
      ..lineTo(-6, 4)
      ..lineTo(-12, -2)
      ..lineTo(-7, -1)
      ..lineTo(-8, -7)
      ..lineTo(-3, -4)
      ..close();
    for (final (x, y, a) in [
      (209.0, 40.0, .9),
      (245.0, 65.0, -.42),
      (320.0, 96.0, 1.4),
      (155.0, 126.0, -1.6),
    ]) {
      at(x, y, a, .88, () {
        shape(maple, a.isNegative ? 0xf29838 : 0xc83f29);
        block(-.5, -4, 1, 15, 0xffdea0);
      });
    }
    block(273, 90, 4, 55, bark);
    glow(275, 81, 47, 0xffb341, dark ? .8 : .34);
    block(262, 67, 26, 30, bark);
    block(265, 70, 20, 24, 0xffbd57);
    block(268, 71, 14, 21, 0xfff4bc);
    shape(
      Path()
        ..moveTo(256, 68)
        ..lineTo(275, 54)
        ..lineTo(294, 68),
      bark,
    );
    dot(275, 54, 3, bark);
    block(265, 142, 20, 5, bark);
    if (dark) glow(275, 82, 24, 0xffda73, .55);
  }

  void midnight() {
    sky(
      tone(0xc3d8f5, 0x09122b),
      tone(0x7597cb, 0x1c2a56),
      tone(0xf4b3a5, 0x704e78),
    );
    stars(41);
    glow(267, 51, 62, 0xffdda4, .33);
    shape(
      Path()
        ..moveTo(278, 24)
        ..cubicTo(235, 21, 235, 86, 284, 74)
        ..quadraticBezierTo(292, 72, 297, 59)
        ..cubicTo(269, 72, 254, 39, 278, 24),
      0xffefbb,
    );
    for (var layer = 0; layer < 3; layer++) {
      final color = [
        tone(0x748ac0, 0x313860),
        tone(0x495e96, 0x202747),
        tone(0x293968, 0x10182e),
      ][layer];
      double x = -6;
      while (x < 360) {
        final width = 14 + random.nextDouble() * 18;
        final y = 116 + layer * 20 - random.nextDouble() * (x > 155 ? 42 : 18);
        block(x, y, width, 182 - y, color);
        if (random.nextBool()) {
          block(x + 4, y - 5, width * .42, 7, color);
          block(x + 7, y - 14, 1.3, 10, color);
        }
        for (double row = y + 6; row < 174; row += 9) {
          for (double col = x + 4; col < x + width - 4; col += 7) {
            if (random.nextDouble() < .28) {
              block(col, row, 2.8, 4, 0xffdc96, .88);
            }
          }
        }
        x += width - .4;
      }
    }
  }

  void olive() {
    sky(
      tone(0xeaf4db, 0x172c26),
      tone(0xe4e5c0, 0x495549),
      tone(0xf0bd76, 0x936e52),
    );
    sun(214, 68, 23);
    for (int i = 0; i < 4; i++) {
      final h = 89 + i * 19.0;
      shape(
        Path()
          ..moveTo(-1, h)
          ..cubicTo(127, h + (i.isEven ? 49 : -42), 202, h - 39, 361, h - 3)
          ..lineTo(361, 178)
          ..lineTo(-1, 178),
        [
          tone(0xb7c08a, 0x60603c),
          tone(0x859961, 0x435030),
          tone(0x526e48, 0x2d422c),
          tone(0x284a38, 0x162d23),
        ][i],
      );
    }
    for (int i = 0; i < 6; i++) {
      stroke(
        Path()
          ..moveTo(-3, 164.0 + i * 4)
          ..quadraticBezierTo(148, 94.0 + i * 12, 375, 147.0 + i * 11),
        0xe2dc93,
        1,
        .32,
      );
    }
    final bark = tone(0x593b31, 0x201e20);
    shape(
      Path()
        ..moveTo(265, 128)
        ..quadraticBezierTo(274, 104, 247, 65)
        ..lineTo(274, 94)
        ..lineTo(295, 61)
        ..quadraticBezierTo(271, 117, 279, 128),
      bark,
    );
    for (final (x, y, r) in [
      (245.0, 69.0, 26.0),
      (292.0, 61.0, 30.0),
      (270.0, 45.0, 25.0),
      (317.0, 71.0, 15.0),
      (279.0, 76.0, 20.0),
    ]) {
      dot(x, y, r, tone(0x334f35, 0x162f26));
      dot(x - 5, y - 4, r * .88, tone(0x648049, 0x365436));
      for (int i = 0; i < 22; i++) {
        final a = random.nextDouble() * 6.28, d = random.nextDouble() * r;
        at(
          x + math.cos(a) * d - 5,
          y + math.sin(a) * d - 4,
          random.nextDouble() * 2,
          1,
          () {
            canvas.drawOval(
              const Rect.fromLTWH(-2, -1, 6, 2.4),
              fill(i.isEven ? 0xefd584 : 0x203a24, .54),
            );
          },
        );
      }
    }
  }

  void meadow() {
    sky(
      tone(0xfff3d9, 0x202534),
      tone(0xffcc87, 0x684454),
      tone(0xe78160, 0xb86b48),
    );
    if (dark) stars(23);
    sun(244, 71, 28);
    birds(185, 47, tone(0x8a5033, 0xffe2ac));
    // Thin horizontal wisps pick up the last light above the hill.
    for (final (x, y, w) in [
      (38.0, 67.0, 105.0),
      (151.0, 77.0, 93.0),
      (262.0, 39.0, 80.0),
    ]) {
      shape(
        Path()
          ..moveTo(x, y)
          ..quadraticBezierTo(x + w * .7, y - 6, x + w, y + 1)
          ..close(),
        0xffeed0,
        .58,
      );
    }
    shape(
      Path()
        ..moveTo(-1, 103)
        ..cubicTo(84, 89, 128, 78, 196, 93)
        ..cubicTo(292, 116, 289, 85, 362, 83)
        ..lineTo(362, 177)
        ..lineTo(-1, 177),
      tone(0xd58752, 0x764349),
    );
    shape(
      Path()
        ..moveTo(-1, 97)
        ..cubicTo(119, 112, 183, 124, 280, 98)
        ..quadraticBezierTo(329, 85, 361, 98)
        ..lineTo(361, 177)
        ..lineTo(-1, 177),
      tone(0xe2a43c, 0x925e3e),
    );
    for (var i = 0; i < 88; i++) {
      final x = random.nextDouble() * 360;
      final y = 115 + 4 * math.sin(x / 70) + random.nextDouble() * 35;
      dot(x, y, .6 + random.nextDouble() * 1.4, 0xffedbe, .80);
    }
    final green = tone(0x526039, 0x1b2c2c);
    final willow = tone(0x939138, 0x49402d);
    shape(
      Path()
        ..moveTo(-1, 122)
        ..cubicTo(136, 128, 157, 163, 360, 110)
        ..lineTo(361, 177)
        ..lineTo(-1, 177),
      willow,
    );
    shape(
      Path()
        ..moveTo(-1, 156)
        ..quadraticBezierTo(220, 181, 361, 124)
        ..lineTo(361, 177)
        ..lineTo(-1, 177),
      green,
    );
    // A curved stem and alternating oat grains, moving as a group in the wind.
    void oat(double x, double y, double angle, double s, int pigment) {
      at(x, y, angle, s, () {
        stroke(
          Path()
            ..moveTo(0, 0)
            ..quadraticBezierTo(25, 37, 19, 164),
          pigment,
          1.8,
        );
        for (var i = 0; i < 8; i++) {
          final t = i / 8;
          at(16 * t, 31 * t, i.isEven ? -.39 : .83, 1, () {
            canvas.drawOval(
              const Rect.fromLTWH(-2.35, -11, 4.7, 13),
              fill(pigment),
            );
          });
        }
      });
    }

    for (var i = 0; i < 22; i++) {
      final x = random.nextDouble() * 360;
      oat(
        x,
        115 + random.nextDouble() * 49,
        random.nextDouble() * .48 - .35,
        .42 + random.nextDouble() * .37,
        i.isEven ? 0xeebb52 : green,
      );
    }
    oat(285, 70, -.14, .92, green);
    oat(321, 33, .24, 1.14, green);
    oat(334, 87, .44, 1, 0xffdf84);
    oat(218, 108, .12, .83, 0xffd681);
    for (final (x, y, radius) in [
      (153.0, 124.0, 7.0),
      (218.0, 148.0, 8.0),
      (258.0, 110.0, 13.0),
      (281.0, 138.0, 8.0),
      (335.0, 131.0, 13.0),
      (113.0, 154.0, 6.0),
      (37.0, 138.0, 11.0),
    ]) {
      stroke(
        Path()
          ..moveTo(x, y)
          ..quadraticBezierTo(x + radius, y + 23, x + 16, 178),
        green,
        2,
      );
      leaf(x + 10, y + 23, -.74, radius * 1.6, green);
      at(x, y, x * .021, radius / 13, () {
        for (var petal = 0; petal < 8; petal++) {
          canvas.drawOval(
            const Rect.fromLTWH(-3.15, -13, 6.3, 11),
            fill(petal.isEven ? 0xfff8dc : 0xffe9b5),
          );
          canvas.rotate(math.pi / 4);
        }
        dot(0, 0, 4, 0xa45528);
        dot(-1, -1, 2.4, 0xffbc30);
      });
    }
  }

  void leaf(double x, double y, double angle, double length, int color) {
    at(x, y, angle, length / 40, () {
      shape(
        Path()
          ..moveTo(0, 0)
          ..quadraticBezierTo(10, -21, 40, 0)
          ..quadraticBezierTo(17, 14, 0, 0),
        color,
        .9,
      );
      stroke(
        Path()
          ..moveTo(2, 0)
          ..quadraticBezierTo(16, -3, 36, 0),
        0xfff8da,
        1,
        .51,
      );
    });
  }

  void porcelain() {
    sky(
      tone(0xfff9eb, 0x261e27),
      tone(0xf6e5d9, 0x462535),
      tone(0xe4afb1, 0x8d4a60),
    );
    glow(255, 80, 100, 0xffdab0, .43);
    final twig = tone(0x683446, 0xe2b88c);
    stroke(
      Path()
        ..moveTo(370, 179)
        ..quadraticBezierTo(280, 96, 177, 69)
        ..moveTo(320, 138)
        ..quadraticBezierTo(286, 104, 289, 21)
        ..moveTo(260, 103)
        ..quadraticBezierTo(223, 74, 238, 24)
        ..moveTo(334, 151)
        ..quadraticBezierTo(274, 119, 181, 157),
      twig,
      2.4,
    );
    for (final (x, y, a, r) in [
      (207.0, 80.0, -2.32, 32.0),
      (225.0, 86.0, 2.66, 41.0),
      (239.0, 70.0, -.75, 32.0),
      (294.0, 94.0, -.56, 48.0),
      (300.0, 114.0, -2.15, 34.0),
      (289.0, 44.0, -2.09, 33.0),
      (230.0, 141.0, 2.91, 40.0),
      (267.0, 136.0, .58, 34.0),
    ]) {
      leaf(x, y, a, r, tone(0x688279, 0x97b9a2));
    }
    for (final (x, y, s) in [
      (175.0, 67.0, .61),
      (237.0, 38.0, .89),
      (259.0, 102.0, 1.12),
      (300.0, 47.0, .75),
      (213.0, 139.0, .53),
      (326.0, 126.0, .94),
    ]) {
      at(x, y, x, s, () {
        for (var j = 0; j < 5; j++) {
          canvas.rotate(math.pi * 2 / 5);
          shape(
            Path()
              ..moveTo(0, 0)
              ..cubicTo(-22, -15, -13, -33, 0, -26)
              ..cubicTo(13, -33, 21, -11, 0, 0),
            j.isEven ? tone(0xaf4864, 0xe2889a) : tone(0x882c4f, 0xc6547b),
            .88,
          );
          stroke(
            Path()
              ..moveTo(0, -2)
              ..quadraticBezierTo(-5, -12, 0, -22),
            0xffd8cb,
            .9,
            .57,
          );
        }
        dot(0, 0, 5, 0xffd393);
        for (var j = 0; j < 8; j++) {
          canvas.rotate(math.pi / 4);
          dot(0, -8, 1.25, 0xffe8b3);
        }
      });
    }
  }

  void love() {
    sky(
      tone(0xfff1e8, 0x331c2d),
      tone(0xf9c6cb, 0x64334c),
      tone(0xcf748d, 0x9e4960),
    );
    glow(252, 86, 94, 0xffdec2, .65);
    at(250, 97, -.18, 1, () {
      final area = RRect.fromRectAndRadius(
        const Rect.fromLTWH(-64, -40, 128, 85),
        const Radius.circular(5),
      );
      canvas.drawRRect(area.shift(const Offset(6, 9)), fill(0x6a152e, .22));
      canvas.drawRRect(area, fill(0xeab3a6));
      shape(
        Path()
          ..moveTo(-63, 43)
          ..lineTo(0, -4)
          ..lineTo(63, 43),
        0xffdfcc,
      );
      shape(
        Path()
          ..moveTo(-63, -38)
          ..lineTo(0, 18)
          ..lineTo(63, -38),
        0xb56465,
        .42,
      );
      shape(
        Path()
          ..moveTo(-63, -39)
          ..lineTo(0, 12)
          ..lineTo(63, -39),
        0xfff7e7,
      );
      dot(0, 9, 14, 0x843047);
      dot(0, 7, 13, 0xae3f5d);
      shape(
        Path()
          ..moveTo(0, 13)
          ..cubicTo(-15, 3, -3, -1, 0, 4)
          ..cubicTo(3, -1, 15, 3, 0, 13),
        0xffdc9b,
      );
    });
    for (final (x, y, a) in [
      (178.0, 58.0, -.44),
      (224.0, 29.0, .21),
      (329.0, 95.0, .32),
    ]) {
      at(x, y, a, 1, () {
        shape(
          Path()
            ..moveTo(0, 10)
            ..cubicTo(-22, -5, -5, -13, 0, -5)
            ..cubicTo(5, -13, 22, -5, 0, 10),
          tone(0xb34164, 0xff9ea8),
        );
      });
    }
  }

  void aurora() {
    sky(
      tone(0xe9e5fa, 0x171630),
      tone(0x967bd1, 0x343464),
      tone(0x588eba, 0x34416c),
    );
    for (var i = 0; i < 26; i++) {
      final d = i * 2.0;
      stroke(
        Path()
          ..moveTo(42, 120 - d * .7)
          ..cubicTo(230, 99 - d * 1.8, 192, 1 + d * 1.6, 362, -17 + d),
        i < 15 ? 0x85ffdf : 0xe4c4ff,
        4,
        .12 + i * .007,
      );
    }
    stars(34);
    shape(
      Path()
        ..moveTo(0, 139)
        ..lineTo(116, 94)
        ..lineTo(171, 119)
        ..lineTo(250, 55)
        ..lineTo(291, 95)
        ..lineTo(324, 76)
        ..lineTo(361, 108)
        ..lineTo(361, 178)
        ..lineTo(0, 178),
      tone(0x666896, 0x302c55),
    );
    shape(
      Path()
        ..moveTo(171, 119)
        ..lineTo(250, 55)
        ..lineTo(230, 91)
        ..lineTo(224, 83)
        ..lineTo(218, 102),
      0xe6dffb,
      .77,
    );
    shape(
      Path()
        ..moveTo(0, 123)
        ..quadraticBezierTo(196, 173, 360, 104)
        ..lineTo(360, 178)
        ..lineTo(0, 178),
      tone(0x3a406e, 0x101b36),
    );
    for (var i = 0; i < 32; i++) {
      final x = random.nextDouble() * 344, y = 145 + random.nextDouble() * 32;
      final h = random.nextDouble() * 31 + 19;
      shape(
        Path()
          ..moveTo(x, y - h)
          ..lineTo(x - 8, y)
          ..lineTo(x + 9, y),
        tone(0x34305c, 0x10172f),
      );
    }
  }

  void indigo() {
    sky(
      tone(0xf4f3fe, 0x131935),
      tone(0xc4caf5, 0x2c3468),
      tone(0x859ae9, 0x615a9f),
    );
    glow(252, 95, 86, 0xf0d4ff, .56);
    for (var i = 0; i < 11; i++) {
      at(259, 101, i * math.pi * 2 / 11, .74 + (i % 4) * .1, () {
        shape(
          Path()
            ..moveTo(0, 0)
            ..cubicTo(-24, -45, -17, -64, 0, -90)
            ..cubicTo(37, -71, 36, -32, 0, 0),
          [0x424197, 0x8676d2, 0x586edf][i % 3],
          .83,
        );
        for (var k = 0; k < 4; k++) {
          stroke(
            Path()
              ..moveTo(0, 0)
              ..quadraticBezierTo(12.0 + k * 4, -48, 0, -87),
            0xfff5fa,
            1,
            .31,
          );
        }
      });
    }
    dot(259, 101, 15, 0xffcc84);
    for (var i = 0; i < 14; i++) {
      dot(
        259 + 19 * math.cos(i * .449),
        101 + 19 * math.sin(i * .449),
        2,
        0xffeabf,
      );
    }
  }

  void coral() {
    sky(
      tone(0xfff5de, 0x321f31),
      tone(0xffbb92, 0x81454b),
      tone(0xe26b54, 0xb2473d),
    );
    glow(268, 46, 87, 0xffe7b2, .49);
    void reef(double h, double w, int c, int depth) {
      stroke(
        Path()
          ..moveTo(0, 0)
          ..quadraticBezierTo(h * .09, -h * .65, 0, -h),
        c,
        w,
      );
      if (depth == 0) return;
      at(0, -h * .74, -.58, 1, () => reef(h * .64, w * .68, c, depth - 1));
      at(0, -h, .38, 1, () => reef(h * .72, w * .69, c, depth - 1));
    }

    at(264, 186, -.25, 1, () => reef(55, 15, tone(0xa63d47, 0xff8a77), 4));
    at(324, 183, .18, 1, () => reef(36, 11, tone(0xca4b39, 0xebb585), 3));
    at(155, 185, -.24, 1, () => reef(33, 9, tone(0xd66448, 0xa94c53), 3));
    for (final (x, y, s) in [
      (316.0, 44.0, 1.0),
      (279.0, 66.0, .68),
      (181.0, 40.0, .65),
    ]) {
      at(x, y, -.14, s, () {
        shape(
          Path()
            ..moveTo(-21, 0)
            ..quadraticBezierTo(-2, -16, 13, 0)
            ..quadraticBezierTo(-2, 17, -21, 0),
          tone(0x226866, 0x88d9ce),
        );
        shape(
          Path()
            ..moveTo(11, 0)
            ..lineTo(24, -8)
            ..lineTo(24, 8),
          tone(0x226866, 0x88d9ce),
        );
        dot(-12, -1.5, 1.45, 0xfff9ce);
      });
    }
  }

  void folds(bool linen) {
    final a = linen ? tone(0xf9f8f4, 0x131e30) : tone(0xf5f5f5, 0x16171a);
    final b = linen ? tone(0xb0c3d5, 0x41526f) : tone(0x77787a, 0x454549);
    final c = linen ? tone(0x52759e, 0x879db9) : tone(0x343437, 0x98999d);
    sky(a, a, b);
    for (var i = 0; i < 5; i++) {
      final d = i * 21.0;
      final path = Path()
        ..moveTo(18 + d, 181)
        ..cubicTo(252 + d, 126, 144 + d, 33 + d * .45, 364, -20 + d)
        ..lineTo(364, 181)
        ..close();
      canvas.drawPath(
        path,
        Paint()
          ..shader = LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomRight,
            colors: [ink(i.isEven ? b : c, .91), ink(a, .88)],
          ).createShader(bounds),
      );
      stroke(path, 0xffffff, 1.2, .47);
    }
  }
}

/// Dissolve only the artwork into the surrounding surface. A short clear
/// gutter at every exposed edge also guards against fractional-pixel seams.
class LandscapeWash extends StatelessWidget {
  const LandscapeWash({super.key, required this.child, this.ambient = false});
  final Widget child;
  final bool ambient;

  @override
  Widget build(BuildContext context) {
    final rtl = Directionality.of(context) == TextDirection.rtl;
    final start = rtl ? Alignment.centerRight : Alignment.centerLeft;
    const clear = Color(0x00ffffff);
    const solid = Color(0xffffffff);
    return ShaderMask(
      blendMode: BlendMode.dstIn,
      shaderCallback: (bounds) => LinearGradient(
        begin: start,
        end: -start,
        colors: ambient
            ? const [clear, clear, solid]
            : const [
                clear,
                clear,
                Color(0x30ffffff),
                solid,
                solid,
                clear,
                clear,
              ],
        stops: ambient
            ? const [0, .025, .63]
            : const [0, .32, .56, .73, .86, .984, 1],
      ).createShader(bounds),
      child: ShaderMask(
        blendMode: BlendMode.dstIn,
        shaderCallback: (bounds) => LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: ambient
              ? const [Color(0x26ffffff), Color(0x42ffffff), clear, clear]
              : const [clear, clear, solid, solid, clear, clear],
          stops: ambient
              ? const [0, .44, .98, 1]
              : const [0, .02, .23, .73, .98, 1],
        ).createShader(bounds),
        // A 390-wide viewport gives this wash a fractional height of 184.17.
        // Keep the painted area inside the compositing layer so a rounded
        // mask edge cannot leave a row of unattenuated ink on the page.
        child: Padding(
          padding: ambient
              ? const EdgeInsets.only(bottom: 1.5)
              : const EdgeInsets.all(1.5),
          child: ClipRect(child: child),
        ),
      ),
    );
  }
}
