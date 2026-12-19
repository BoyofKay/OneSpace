import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

/// Original miniature prints for the everyday collection. All details are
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
      case 'coast':
        p.coast();
      case 'midnight':
        p.midnight();
      case 'olive':
        p.olive();
      case 'cairo':
        p.cairo();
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

  void cairo() {
    sky(
      tone(0xffedce, 0x31202b),
      tone(0xf4bd73, 0x73464b),
      tone(0xcb684a, 0xa25b3b),
    );
    sun(247, 57, 29);
    birds(173, 56, tone(0x904021, 0xf5d58c));
    for (var i = 0; i < 25; i++) {
      block(
        i * 15.0,
        88 + random.nextDouble() * 34,
        16,
        90,
        tone(0xc77945, 0x654047),
      );
    }
    final bronze = tone(0x9e522e, 0x44232e);
    final shade = tone(0x63352b, 0x251823);
    void dome(double x, double y, double r, int color) {
      block(x - r, y, r * 2, 177 - y, color);
      shape(
        Path()
          ..moveTo(x - r, y)
          ..cubicTo(x - r, y - r * .75, x - 7, y - r * .82, x, y - r * 1.33)
          ..cubicTo(x + 7, y - r * .82, x + r, y - r * .75, x + r, y)
          ..close(),
        color,
      );
      block(x - 1, y - r * 1.33 - 9, 2, 14, color);
      dot(x, y - r * 1.33 - 9, 2.6, color);
      block(x - r, y + 1, r * 2, 2, 0xffd897, .52);
      for (var i = -1; i <= 1; i++) {
        final cx = x + i * r * .5;
        block(cx - 2.5, y + 11, 5, 9, 0xffca73, .85);
        dot(cx, y + 11, 2.5, 0xffca73, .85);
      }
    }

    void tower(double x, double y, double s, int color) {
      at(x, y, 0, s, () {
        block(-5, 24, 10, 130, color);
        block(-8, 32, 16, 5, color);
        block(-7, 54, 14, 5, color);
        block(-4, 16, 8, 9, color);
        shape(
          Path()
            ..moveTo(-5, 17)
            ..lineTo(0, -5)
            ..lineTo(5, 17),
          color,
        );
        block(-1.5, 21, 3, 6, 0xffd885);
      });
    }

    tower(192, 56, .88, bronze);
    dome(218, 126, 22, bronze);
    tower(305, 24, 1.06, shade);
    dome(260, 116, 36, shade);
    dome(332, 133, 20, shade);
    shape(
      Path()
        ..moveTo(-1, 115)
        ..quadraticBezierTo(133, 147, 360, 155)
        ..lineTo(360, 178)
        ..lineTo(-1, 178),
      shade,
    );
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
