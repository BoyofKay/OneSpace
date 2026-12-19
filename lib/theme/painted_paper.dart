import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import 'onespace_appearance.dart';

/// Drawn underneath the page. Motion settles once, and never drives the
/// screen's widget tree or the user's scroll position.
class PaintedPaper extends StatelessWidget {
  const PaintedPaper({
    super.key,
    required this.style,
    required this.paper,
    required this.ink,
  });

  final BackgroundStyle style;
  final Color paper, ink;

  @override
  Widget build(BuildContext context) {
    if (MediaQuery.highContrastOf(context) ||
        style == BackgroundStyle.plain ||
        style == BackgroundStyle.pattern ||
        style == BackgroundStyle.petals) {
      return ColoredBox(color: paper);
    }
    final rtl = Directionality.of(context) == TextDirection.rtl;
    final reduced =
        MediaQuery.disableAnimationsOf(context) ||
        MediaQuery.accessibleNavigationOf(context);
    return ExcludeSemantics(
      child: IgnorePointer(
        child: RepaintBoundary(
          child: LayoutBuilder(
            builder: (context, box) {
              // The settings gallery should show all its sample swatches at rest.
              final still = reduced || box.biggest.shortestSide < 184;
              Widget frame(double t) => CustomPaint(
                size: Size.infinite,
                painter: _PaperPainter(style, paper, ink, rtl, t),
              );
              if (still) return frame(1);
              return TweenAnimationBuilder<double>(
                key: ValueKey(style),
                duration: const Duration(milliseconds: 1080),
                tween: Tween(begin: 0, end: 1),
                curve: Curves.easeOutCubic,
                builder: (_, t, _) => frame(t),
              );
            },
          ),
        ),
      ),
    );
  }
}

class _PaperPainter extends CustomPainter {
  const _PaperPainter(this.style, this.paper, this.ink, this.rtl, this.t);
  final BackgroundStyle style;
  final Color paper, ink;
  final bool rtl;
  final double t;

  @override
  bool shouldRepaint(_PaperPainter old) =>
      old.style != style ||
      old.paper != paper ||
      old.ink != ink ||
      old.rtl != rtl ||
      old.t != t;

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;
    canvas.save();
    canvas.clipRect(Offset.zero & size);
    canvas.drawRect(Offset.zero & size, Paint()..color = paper);
    if (rtl) {
      canvas.translate(size.width, 0);
      canvas.scale(-1, 1);
    }
    final plate = _Plate(canvas, size, paper, ink, t);
    switch (style) {
      case BackgroundStyle.calm:
        plate.aurora();
      case BackgroundStyle.hearts:
        plate.blossoms();
      case BackgroundStyle.stars:
        plate.night();
      case BackgroundStyle.waves:
        plate.coast();
      case BackgroundStyle.pattern:
      case BackgroundStyle.petals:
      case BackgroundStyle.plain:
        break;
    }
    canvas.restore();
  }
}

/// Shapes live on a 400-unit square anchored to the relevant corner.
/// Long screens get an open middle. Wide screens keep the illustrations
/// in proportion rather than stretching them to the viewport.
class _Plate {
  _Plate(this.c, Size size, Color paper, this.ink, this.t)
    : dark = ThemeData.estimateBrightnessForColor(paper) == Brightness.dark,
      w = size.width,
      h = size.height,
      miniature = size.shortestSide < 184,
      unit = math.min(math.min(size.width, size.height * 1.38), 680.0) / 400;

  final Canvas c;
  final Color ink;
  final bool dark, miniature;
  final double t, w, h, unit;
  double get drift => 1 - t;

  // In a small sample there is much less area in which to identify a wash.
  Color pigment(int hex, double strength, {double tint = .12}) {
    final mono = ink.r == ink.g && ink.g == ink.b;
    final mixed = Color.lerp(Color(hex), ink, mono ? 1 : tint)!;
    final scale = miniature ? 1.85 : 1.0;
    return mixed.withValues(alpha: math.min(1.0, strength * scale));
  }

  Color get pearl => pigment(0xfffff7dc, dark ? .23 : .76, tint: 0);
  Color get gold => pigment(dark ? 0xffffce77 : 0xffb87924, .44, tint: .04);

  void corner(void Function() paint, {bool bottom = false}) {
    c.save();
    c.translate(bottom ? 0 : w, bottom ? h : 0);
    c.scale(bottom ? -unit : unit, bottom ? -unit : unit);
    c.translate(-400 + 9 * drift, -5 * drift);
    paint();
    c.restore();
  }

  void pool(Offset center, double radius, Color color) {
    final bounds = Rect.fromCircle(center: center, radius: radius);
    c.drawRect(
      bounds,
      Paint()
        ..shader = RadialGradient(colors: [color, color.withValues(alpha: 0)])
            .createShader(bounds),
    );
  }

  void sky(Color head, Color heart, Color foot) {
    final bounds = Rect.fromLTWH(0, 0, w, h);
    c.drawRect(
      bounds,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topRight,
          end: Alignment.bottomLeft,
          colors: [head, heart, foot],
        ).createShader(bounds),
    );
    pool(Offset(w * (.96 + drift * .14), h * .06), w * .76, head);
    pool(Offset(-w * drift * .14, h * .93), w * .81, foot);
  }

  void wash(
    Path path,
    List<Color> colors, {
    Alignment begin = Alignment.topLeft,
    Alignment end = Alignment.bottomRight,
  }) {
    c.drawPath(
      path,
      Paint()
        ..shader = LinearGradient(
          colors: colors,
          begin: begin,
          end: end,
        ).createShader(path.getBounds()),
    );
  }

  void fill(Path path, Color color) => c.drawPath(path, Paint()..color = color);

  void line(Path path, Color color, [double width = 1]) => c.drawPath(
    path,
    Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round
      ..strokeWidth = miniature ? width * 1.55 : width,
  );

  void bead(double x, double y, double r, Color color) =>
      c.drawCircle(Offset(x, y), r, Paint()..color = color);

  void glint(double x, double y, double r, Color color) {
    final a = r * .68;
    fill(
      Path()
        ..moveTo(x, y - r)
        ..quadraticBezierTo(x + r * .08, y - r * .06, x + a, y)
        ..quadraticBezierTo(x + r * .08, y + r * .06, x, y + r)
        ..quadraticBezierTo(x - r * .08, y + r * .06, x - a, y)
        ..quadraticBezierTo(x - r * .08, y - r * .06, x, y - r)
        ..close(),
      color,
    );
  }

  void aurora() {
    final ice = pigment(0xff44c1c5, dark ? .10 : .105);
    final iris = pigment(0xff907aea, dark ? .145 : .115);
    final rose = pigment(0xfff59fb6, .11);
    sky(iris, pigment(0xff95b1ff, .024), ice);
    pool(Offset(w * .01, h * .30), w * .74, rose);
    pool(Offset(w * .86, h * .77), w * .63, pigment(0xffffc57d, .115));

    void silk(bool lower) {
      final light = pigment(0xfffbffff, dark ? .055 : .46, tint: 0);
      final a = lower ? ice : iris;
      final b = lower ? iris : ice;
      for (var i = 0; i < 3; i++) {
        c.save();
        c.translate(0, i * 19.0 + drift * (i * 9 - 16));
        final ribbon = Path()
          ..moveTo(-30, 74)
          ..cubicTo(54, 53, 86, 137, 199, 58)
          ..cubicTo(293, -8, 273, 173, 441, 174)
          ..lineTo(450, 6)
          ..cubicTo(329, 112, 321, -54, 195, 17)
          ..cubicTo(117, 61, 63, 2, -30, 74)
          ..close();
        wash(
          ribbon,
          [
            a.withValues(alpha: 0),
            [a, b, rose][i],
            light,
            b,
          ],
          begin: Alignment.centerLeft,
          end: Alignment.bottomRight,
        );
        c.restore();
      }
      final center = Offset(381, -6 - drift * 14);
      for (final radius in [96.0, 102.0, 135.0, 181.0]) {
        final ring = Rect.fromCircle(center: center, radius: radius);
        final arc = Path()..addArc(ring, .9, 2.48);
        line(arc, radius == 102 ? a : pearl, radius == 135 ? 1.35 : .8);
      }
      final point = center + Offset.fromDirection(2.01 + drift * .37, 135);
      pool(point, 23, light);
      bead(point.dx, point.dy, 5.5, pearl);
      bead(237, 102, 2.4, gold);
      glint(342, 75, 7, pearl);
      glint(361, 169, 5, gold);
    }

    corner(() => silk(false));
    corner(() => silk(true), bottom: true);
  }

  // Two translucent lobes share a fold. An offset second wash softens the
  // edges, like colour spreading through wet paper.
  void petal(double x, double y, double radius, double angle, int tone) {
    c.save();
    c.translate(x, y + radius * drift * .24);
    c.rotate(angle - drift * .14);
    c.scale(radius / 40);
    final bloom = Path()
      ..moveTo(0, 38)
      ..cubicTo(-12, 16, -47, 4, -39, -19)
      ..cubicTo(-35, -36, -12, -41, 1, -20)
      ..cubicTo(19, -44, 43, -33, 39, -9)
      ..cubicTo(36, 12, 7, 21, 0, 38)
      ..close();
    final color = pigment(tone, dark ? .19 : .23);
    wash(bloom, [pigment(tone, .04), color, pigment(0xfff4a374, .075)]);
    c.save();
    c.translate(2, -1);
    c.rotate(.074);
    fill(bloom, pigment(tone, .052));
    c.restore();
    wash(
      Path()
        ..moveTo(0, 38)
        ..cubicTo(-5, 8, 16, -1, 1, -20)
        ..cubicTo(19, -44, 43, -33, 39, -9)
        ..cubicTo(36, 12, 7, 21, 0, 38),
      [color, pigment(tone, 0)],
    );
    line(
      Path()
        ..moveTo(0, 36)
        ..cubicTo(-5, 7, 14, 0, 1, -19),
      pearl,
      .85,
    );
    line(
      Path()
        ..moveTo(-30, -25)
        ..quadraticBezierTo(-20, -33, -12, -26),
      pearl,
      1.25,
    );
    c.restore();
  }

  void blossoms() {
    const pink = 0xffd84776, apricot = 0xfffa916c, peony = 0xffb75185;
    sky(pigment(pink, .09), pigment(apricot, .025), pigment(peony, .10));
    pool(Offset(w * .04, h * .62), w * .63, pigment(apricot, .11));
    pool(Offset(w, h * .43), w * .58, pigment(0xffd498e2, .08));

    void spray(bool lower) {
      final stem = pigment(0xffaf7041, .26);
      line(
        Path()
          ..moveTo(424, 173)
          ..cubicTo(345, 169, 407, 56, 301, 54)
          ..cubicTo(257, 52, 240, 26, 235, -10),
        stem,
        .95,
      );
      line(
        Path()
          ..moveTo(398, 153)
          ..quadraticBezierTo(346, 140, 343, 102)
          ..quadraticBezierTo(341, 76, 318, 68),
        stem,
        .8,
      );
      if (lower) {
        // The stem turns with the corner, the hanging hearts stay upright.
        petal(361, 38, 34, math.pi - .3, apricot);
        petal(302, 35, 22, math.pi + .5, pink);
        petal(390, 116, 45, math.pi - .52, peony);
        petal(333, 101, 16, math.pi + .16, apricot);
        petal(235, 55, 12, math.pi - .44, pink);
        petal(365, 187, 8, math.pi + .37, pink);
      } else {
        petal(360, 24, 56, .23, pink);
        petal(303, 36, 24, -.64, apricot);
        petal(400, 113, 30, .78, peony);
        petal(335, 101, 16, -.65, pink);
        petal(247, 64, 10, -.28, apricot);
        petal(378, 204, 9, .4, pink);
      }
      for (var i = 0; i < 22; i++) {
        final x = 235.0 + (i * 37 % 168);
        final y = (i * 7 % 37) + (x - 228) * .84;
        bead(x, y, .64 + (i % 4) * .37, i.isEven ? gold : pigment(pink, .21));
      }
      glint(281, 78, 6, gold);
      glint(365, 143, 8, pearl);
    }

    corner(() => spray(false));
    corner(() => spray(true), bottom: true);
  }

  void night() {
    final twilight = dark ? 0xff7b69d9 : 0xff6555a4;
    final dusk = pigment(twilight, dark ? .18 : .135, tint: .055);
    final starlight = pigment(dark ? 0xffffdf86 : 0xffbd8121, .59, tint: 0);
    sky(
      dusk,
      pigment(0xff6587e2, .042),
      pigment(dark ? 0xff3454bc : 0xff6587df, dark ? .19 : .13),
    );
    pool(Offset(.15 * w, .24 * h), w * .56, pigment(0xff6192d9, .10));
    pool(Offset(.83 * w, .84 * h), w * .65, pigment(0xffd683c0, .12));

    void constellation(List<Offset> points) {
      final path = Path()..addPolygon(points, false);
      line(path, pigment(dark ? 0xffd3c6ff : 0xff433e8b, .25), .86);
      for (var i = 0; i < points.length; i++) {
        final p = points[i];
        if (i.isEven) {
          pool(p, 13, pigment(0xffffd68d, dark ? .14 : .44, tint: 0));
          glint(p.dx, p.dy, (i % 3 + 5.0) * (.5 + .5 * t), starlight);
        } else {
          bead(p.dx, p.dy, 2, starlight);
          bead(p.dx, p.dy, .88, pearl);
        }
      }
    }

    void nebula(bool lower) {
      c.save();
      c.translate(5 * drift, -12 * drift);
      final blue = pigment(dark ? 0xffb4edff : 0xff8070ba, .32);
      // The background points are deterministic, including during animation.
      for (var i = 0; i < 59; i++) {
        final x = (i * 137 + i * i * 5 + 18) % 403;
        final y = (i * 47 + 7 * i * i + 3) % 97;
        final yp = y + 133 * math.pow(x / 400, 3).toDouble();
        bead(x.toDouble(), yp, .43 + (i % 5) * .18, i % 3 == 0 ? gold : blue);
      }
      if (lower) {
        constellation(const [
          Offset(150, 24),
          Offset(189, 40),
          Offset(211, 24),
          Offset(264, 68),
          Offset(306, 51),
          Offset(351, 108),
          Offset(320, 136),
          Offset(264, 68),
        ]);
        for (final dy in [0.0, 9.0]) {
          line(
            Path()
              ..moveTo(176, 0)
              ..quadraticBezierTo(367 + dy, 15, 417, 252 - dy),
            dy == 0 ? pearl : pigment(twilight, .16),
            .74,
          );
        }
        glint(358, 54, 10, starlight);
      } else {
        constellation(const [
          Offset(176, 37),
          Offset(229, 20),
          Offset(247, 79),
          Offset(263, 62),
          Offset(308, 109),
        ]);
        constellation(const [
          Offset(357, 141),
          Offset(391, 118),
          Offset(366, 196),
          Offset(400, 210),
        ]);
        c.save();
        c.translate(338, 56);
        c.rotate(.14 + drift * .3);
        pool(Offset.zero, 67, pigment(0xffffd891, dark ? .13 : .37, tint: 0));
        final crescent = Path()
          ..moveTo(4, -31)
          ..cubicTo(-36, -37, -46, 26, -4, 31)
          ..cubicTo(11, 34, 26, 23, 29, 10)
          ..cubicTo(-2, 24, -24, -13, 4, -31)
          ..close();
        wash(crescent, [pearl, pigment(0xffedb752, .54, tint: .02), pearl]);
        line(crescent, pearl, .8);
        glint(13, -10, 11, starlight);
        glint(25, -21, 4, pearl);
        c.restore();
        glint(277, 27, 7, starlight);
      }
      c.restore();
    }

    corner(() => nebula(false));
    corner(() => nebula(true), bottom: true);
  }

  void coast() {
    const spray = 0xff59c6bb, deep = 0xff176f82, sand = 0xffeca55b;
    final sun = pigment(sand, dark ? .16 : .25, tint: .04);
    final shallows = pigment(spray, .15, tint: .065);
    final rock = pigment(dark ? 0xff70bbc2 : 0xff254d63, .15);
    sky(
      pigment(0xff6ebebe, .11),
      pigment(0xff9bd6d4, .025),
      pigment(spray, .11),
    );
    pool(Offset(w, .16 * h), w * .66, pigment(sand, .12));
    corner(() {
      final y = 57 + drift * 21;
      pool(Offset(325, y), 85, sun);
      bead(325, y, 31, sun);
      bead(325, y, 27, pigment(0xffffe499, .44, tint: 0));
      final cloud = Path()
        ..moveTo(198, 67)
        ..quadraticBezierTo(216, 62, 235, 63)
        ..cubicTo(251, 46, 271, 54, 275, 61)
        ..quadraticBezierTo(299, 59, 321, 67)
        ..close();
      wash(
        cloud,
        [pearl.withValues(alpha: 0), pearl, pearl.withValues(alpha: 0)],
        begin: Alignment.centerLeft,
        end: Alignment.centerRight,
      );
      // Gull silhouettes are open strokes, as light as a pen drawing.
      for (var i = 0; i < 3; i++) {
        final x = [242.0, 271.0, 287.0][i] - drift * (13 + i * 3);
        final y = [34.0, 23.0, 39.0][i];
        line(
          Path()
            ..moveTo(x - 9 + i, y - 3)
            ..quadraticBezierTo(x - 2, y - 3, x, y + 2)
            ..quadraticBezierTo(x + 2, y - 5, x + 10 - i, y - 6),
          pigment(deep, .34),
          1.3,
        );
      }
      wash(
        Path()
          ..moveTo(274, 99)
          ..lineTo(313, 90)
          ..lineTo(327, 85)
          ..lineTo(337, 85)
          ..lineTo(341, 77)
          ..lineTo(352, 76)
          ..lineTo(383, 56)
          ..lineTo(406, 55)
          ..lineTo(408, 119)
          ..close(),
        [rock, shallows],
      );
      wash(
        Path()
          ..moveTo(329, 109)
          ..lineTo(345, 101)
          ..lineTo(352, 91)
          ..lineTo(376, 88)
          ..lineTo(380, 79)
          ..lineTo(396, 72)
          ..lineTo(411, 70)
          ..lineTo(411, 185)
          ..quadraticBezierTo(377, 110, 329, 109),
        [rock, pigment(deep, .015)],
      );
      line(
        Path()
          ..moveTo(238, 98)
          ..lineTo(401, 98),
        pearl,
      );
      for (var i = 0; i < 8; i++) {
        final x = 302.0 + (i * 13 % 31);
        final y = 100 + i * 3.6;
        line(
          Path()
            ..moveTo(x, y)
            ..relativeLineTo(21 - i * 1.9, 0),
          i.isOdd ? pearl : sun,
          1.28,
        );
      }
    });

    // A broad curved shore meets the bottom left corner. Successive foam
    // lines curl away from one another as the water settles.
    c.save();
    c.translate(0, h);
    c.scale(unit);
    c.translate(0, drift * 12);
    wash(
      Path()
        ..moveTo(-4, -209)
        ..cubicTo(102, -69, 172, -130, 428, -49)
        ..quadraticBezierTo(494, -26, 550, 10)
        ..lineTo(-4, 10)
        ..close(),
      [pigment(spray, 0), shallows, pigment(deep, .085)],
      begin: Alignment.topCenter,
      end: Alignment.bottomCenter,
    );
    Path breaker(double depth) => Path()
      ..moveTo(-18, -169 + depth)
      ..cubicTo(30, -158 + depth, 39, -91 + depth, 106, -92 + depth)
      ..cubicTo(187, -95 + depth, 174, -37 + depth, 264, -42 + depth)
      ..cubicTo(331, -52 + depth, 367, -10 + depth, 418, 9 + depth);
    for (var i = 0; i < 3; i++) {
      final distance = i * (15.0 + 5 * drift);
      wash(
        breaker(distance)
          ..lineTo(418, 28)
          ..lineTo(-18, 28)
          ..close(),
        [pigment(deep, .09), shallows, pigment(0xff89dacc, 0)],
      );
      line(breaker(distance), pearl, i == 2 ? 2.2 : 1.05);
    }
    final beach = Path()
      ..moveTo(-8, -114)
      ..cubicTo(43, -90, 26, -57, 103, -53)
      ..cubicTo(191, -48, 141, -11, 257, 3)
      ..lineTo(274, 19)
      ..lineTo(-8, 19)
      ..close();
    wash(beach, [sun, pigment(0xffffdc9a, dark ? .13 : .49, tint: 0), sun]);
    line(beach, pearl, 2.0);
    for (var i = 0; i < 37; i++) {
      final x = (i * 53 % 215).toDouble();
      final y = -101 + .47 * x + (i * 17 % 31);
      bead(x, y, .55 + (i % 4) * .29, i % 4 == 0 ? gold : pearl);
    }
    c.restore();
  }
}
