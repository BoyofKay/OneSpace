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
    this.landscape,
  });

  final String? landscape;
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
        MediaQuery.accessibleNavigationOf(context) ||
        !TickerMode.valuesOf(context).enabled;
    return ExcludeSemantics(
      child: IgnorePointer(
        child: RepaintBoundary(
          child: LayoutBuilder(
            builder: (context, box) {
              // The settings gallery should show all its sample swatches at rest.
              final still = reduced || box.biggest.shortestSide < 184;
              Widget frame(double t) => CustomPaint(
                size: Size.infinite,
                painter: _PaperPainter(style, paper, ink, rtl, t, landscape),
              );
              if (still) return frame(1);
              return TweenAnimationBuilder<double>(
                key: ValueKey((style, landscape)),
                duration: const Duration(milliseconds: 680),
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
  const _PaperPainter(
    this.style,
    this.paper,
    this.ink,
    this.rtl,
    this.t,
    this.landscape,
  );
  final String? landscape;
  final BackgroundStyle style;
  final Color paper, ink;
  final bool rtl;
  final double t;

  @override
  bool shouldRepaint(_PaperPainter old) =>
      old.style != style ||
      old.landscape != landscape ||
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
        plate.aurora(northern: landscape == 'aurora');
      case BackgroundStyle.hearts:
        plate.blossoms();
      case BackgroundStyle.stars:
        plate.night();
      case BackgroundStyle.waves:
        plate.water(landscape);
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
    final scale = miniature ? 1.6 : 1.0;
    return mixed.withValues(alpha: math.min(1.0, strength * scale));
  }

  Color get pearl => pigment(0xfffff7dc, dark ? .23 : .76, tint: 0);
  Color get gold => pigment(dark ? 0xffffce77 : 0xffb87924, .44, tint: .04);

  void corner(void Function() paint, {bool bottom = false}) {
    c.save();
    c.translate(bottom ? 0 : w, bottom ? h : 0);
    final u = (bottom ? -unit : unit) * (miniature ? 1 : .8);
    c.scale(u);
    c.translate(-400 + 5 * drift, -3 * drift);
    paint();
    c.restore();
  }

  void pool(Offset center, double radius, Color color) {
    final bounds = Rect.fromCircle(center: center, radius: radius);
    c.drawRect(
      bounds,
      Paint()
        ..shader = RadialGradient(
          colors: [
            color,
            color.withValues(alpha: color.a * .84),
            color.withValues(alpha: color.a * .27),
            color.withValues(alpha: color.a * .035),
            color.withValues(alpha: 0),
          ],
          stops: const [0, .22, .58, .86, 1],
        ).createShader(bounds),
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
    pool(Offset(w * (.96 + drift * .08), h * .045), 280 * unit, head);
    pool(Offset(-w * drift * .09, h * .96), 320 * unit, foot);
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

  /// A single luminous edge hints at folded silk or the northern lights.
  /// The chromatic edge and its reflection taper away independently, leaving
  /// the center of the page clear on narrow phones and tablets alike.
  void aurora({required bool northern}) {
    final dusk = pigment(
      northern ? 0xff047089 : 0xff6f56ec,
      dark ? .155 : .098,
    );
    final lift = pigment(northern ? 0xff10efb4 : 0xffea8ab7, dark ? .095 : .07);
    final far = pigment(northern ? 0xff7869f4 : 0xff353bb9, dark ? .105 : .09);
    sky(dusk, pigment(0xff95b1ff, .007), far);
    pool(Offset(-.03 * w, .14 * h), 252 * unit, lift);
    pool(Offset(.93 * w, h), 216 * unit, dusk);
    void silk(bool lower) {
      final rim = pigment(northern ? 0xff6af0ce : 0xffd8b9ff, dark ? .20 : .25);
      final glow = pigment(
        northern ? 0xff50fbce : 0xffab8eff,
        dark ? .18 : .21,
      );
      final depth = pigment(northern ? 0xff7069db : 0xffc371ee, .1);
      final pivot = (lower ? 389.0 : 347.0) + drift * 14;
      final crest = lower ? 29.0 : 54.0;
      pool(Offset(pivot, crest), 104, glow);
      // Mirrored tangents keep the fold smooth throughout the settle.
      final edge = Path()
        ..moveTo(91, -8)
        ..cubicTo(160, 42, pivot - 130, crest - 34, pivot - 74, crest - 5)
        ..cubicTo(pivot - 18, crest + 24, 387, crest - 16, 416, crest + 75);
      final fold = Path.from(edge)
        ..lineTo(435, -20)
        ..lineTo(91, -20)
        ..close();
      wash(
        fold,
        [depth.withValues(alpha: 0), depth, glow, glow.withValues(alpha: 0)],
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
      );
      final lip = Path.from(edge)
        ..cubicTo(
          387,
          crest - 16,
          pivot - 18,
          crest + 24,
          pivot - 74,
          crest - 3,
        )
        ..cubicTo(pivot - 130, crest - 30, 160, 42, 91, -8)
        ..close();
      wash(lip, [rim.withValues(alpha: 0), rim, rim.withValues(alpha: 0)]);
      if (northern) {
        // Small shafts of light lift away from the edge at uneven intervals.
        for (var j = 0; j < 19; j++) {
          final x = 279.0 + (j * 37 % 117);
          final y = crest + (x - pivot) * .15 + math.sin(j * .55) * 7;
          final f = 11.0 + (j * 47 % 51);
          final ribbon = Path()
            ..moveTo(x, y)
            ..quadraticBezierTo(x + 8, y - f * .34, x + 10, y - f)
            ..quadraticBezierTo(x + 12, y - f * .38, x, y)
            ..close();
          wash(
            ribbon,
            [rim.withValues(alpha: 0), rim.withValues(alpha: .048)],
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
          );
        }
      }
      for (var j = 0; j < 12; j++) {
        final x = 205.0 + (j * 43 % 186);
        final y = 11.0 + (j * 31 % 58) + (x - 255) * .16;
        bead(x, y, .45 + (j % 4) * .22, rim);
      }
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
    final color = pigment(tone, dark ? .135 : .146);
    wash(bloom, [pigment(tone, .04), color, pigment(0xfff4a374, .075)]);
    c.save();
    c.translate(2, -1);
    c.rotate(.074);
    fill(bloom, pigment(tone, .032));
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
    sky(pigment(pink, .067), pigment(apricot, .018), pigment(peony, .065));
    pool(Offset(w * .04, h * .62), w * .63, pigment(apricot, .11));
    pool(Offset(w, h * .43), w * .58, pigment(0xffd498e2, .08));

    void spray(bool lower) {
      final stem = pigment(0xffaf7041, .17);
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
    final dusk = pigment(twilight, dark ? .148 : .11, tint: .055);
    final starlight = pigment(dark ? 0xffffdf86 : 0xffbd8121, .4, tint: 0);
    sky(
      dusk,
      pigment(0xff6587e2, .042),
      pigment(dark ? 0xff3454bc : 0xff6587df, dark ? .14 : .10),
    );
    pool(Offset(.15 * w, .24 * h), w * .56, pigment(0xff6192d9, .10));
    pool(Offset(.83 * w, .84 * h), w * .65, pigment(0xffd683c0, .07));

    void constellation(List<Offset> points) {
      final path = Path()..addPolygon(points, false);
      line(path, pigment(dark ? 0xffd3c6ff : 0xff433e8b, .17), .86);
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
      final blue = pigment(dark ? 0xffb4edff : 0xff8070ba, .21);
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
        c.translate(345, 48);
        c.scale(.66);
        c.rotate(.14 + drift * .3);
        pool(Offset.zero, 67, pigment(0xffffd891, dark ? .13 : .37, tint: 0));
        final crescent = Path()
          ..moveTo(4, -31)
          ..cubicTo(-36, -37, -46, 26, -4, 31)
          ..cubicTo(11, 34, 26, 23, 29, 10)
          ..cubicTo(-2, 24, -24, -13, 4, -31)
          ..close();
        wash(crescent, [pearl, pigment(0xffedb752, .375, tint: .02), pearl]);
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

  /// The blue look catches morning light on a still lake. Coastline has
  /// jade tidal foam, while Coral uses a small staghorn silhouette.
  void water(String? landscape) {
    final reef = landscape == 'coral';
    final sea = landscape == 'coast';
    final (core, cool, warm) = reef
        ? (0xffed7651, 0xff83ced0, 0xffffbb75)
        : sea
        ? (0xff009d9c, 0xff58cdd6, 0xffefc47e)
        : (0xff4c86ed, 0xff6ecff2, 0xffffc97a);
    final mist = pigment(cool, dark ? .075 : .11, tint: .09);
    final dawn = pigment(warm, dark ? .085 : .176, tint: .025);
    final deep = pigment(core, dark ? .104 : .117, tint: .13);
    sky(mist, pigment(core, .006), deep);
    pool(Offset(w * .81, -4 - unit * drift * 12), 206 * unit, dawn);
    pool(Offset(-14, .28 * h), 217 * unit, pigment(core, .063));
    pool(Offset(w + .06 * w, h * .8), 229 * unit, pigment(cool, .09));
    if (!reef) {
      // The silhouettes are tapered strokes, with one wing catching light.
      corner(() {
        for (final (x, y, slope, scale) in [
          (268.0, 34.0, -.26, .84),
          (304.0, 21.0, -.06, 1.0),
          (336.0, 44.0, .20, .57),
        ]) {
          c.save();
          c.translate(x - drift * 13 * scale, y + drift * 4);
          c.rotate(slope);
          c.scale(scale);
          final wing = Path()
            ..moveTo(-14, -5)
            ..quadraticBezierTo(-6, -7, 0, -1)
            ..quadraticBezierTo(4, -8, 13, -9)
            ..quadraticBezierTo(4, -5, 0, 2)
            ..quadraticBezierTo(-6, -4, -14, -5)
            ..close();
          wash(wing, [
            pigment(core, .20),
            pigment(0xff23507b, .29),
            pigment(core, .125),
          ]);
          c.restore();
        }
      });
    }
    c.save();
    c.translate(0, h);
    c.scale(unit);
    c.translate(0, drift * 7);
    if (reef) {
      pool(const Offset(12, -17), 153, pigment(warm, .18));
      void branch(double x, double y, double len, double angle, int n) {
        final ax = math.sin(angle), ay = -math.cos(angle);
        final dx = x + ax * len, dy = y + ay * len;
        final arc = Path()
          ..moveTo(x, y)
          ..quadraticBezierTo(
            x + ax * len * .62 + ay * 3,
            y + ay * len * .62 - ax * 3,
            dx,
            dy,
          );
        line(arc, pigment(core, .094 + n * .025), 1.2 + n * 1.46);
        if (n == 0) {
          bead(dx, dy, 1.8, pigment(warm, .245));
          return;
        }
        branch(dx, dy, len * .73, angle - .38, n - 1);
        branch(dx, dy, len * .62, angle + .59, n - 1);
      }

      branch(-3, 3, 43, .32, 4);
      branch(24, 2, 32, 1.18, 3);
      branch(88, 5, 28, .78, 3);
      for (var i = 0; i < 11; i++) {
        final dx = ((i * 27) % 89).toDouble();
        final dy = -126 + .43 * dx - ((i * 41) % 69);
        final r = 1.25 + (i * 17 % 11) * .34;
        line(
          Path()..addOval(
            Rect.fromCircle(center: Offset(dx, dy + drift * 14), radius: r),
          ),
          pearl,
          .78,
        );
      }
    } else {
      pool(const Offset(12, -25), 175, sea ? dawn : mist);
      // Gently receding irregular swells. A feathered edge rather than
      // overlapping opaque bands keeps captions readable above the dock.
      for (var i = 0; i < 3; i++) {
        final spread = 1 - i * .199;
        final y = -(sea ? 138 : 104) * spread + drift * (i + 1) * 4;
        final x = (sea ? 237 : 296) * spread;
        final swell = Path()
          ..moveTo(-4, y)
          ..cubicTo(34, y * .43, x * .48, y * .81, x * .65, y * .36)
          ..cubicTo(x * .79, y * .095, x * .88, y * .26, x + 15, 6);
        final foam = Path.from(swell)
          ..cubicTo(x * .88, y * .24, x * .79, y * .04, x * .65, y * .36 + 1.65)
          ..cubicTo(x * .48, y * .79, 34, y * .43 + 2, -4, y)
          ..close();
        final air = pearl.withValues(alpha: 0);
        wash(
          foam,
          [air, pearl.withValues(alpha: dark ? .13 : .53), air],
          begin: Alignment.centerLeft,
          end: Alignment.centerRight,
        );
        wash(
          swell
            ..lineTo(-4, 8)
            ..close(),
          [
            deep.withValues(alpha: .043),
            i == 2 && sea ? dawn : mist,
            deep.withValues(alpha: 0),
          ],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        );
      }
      if (sea) {
        for (var i = 0; i < 22; i++) {
          final x = (i * 37 % 146).toDouble();
          final y = -65 + .41 * x + 12 * math.sin(x / 18) + i * 17 % 21;
          bead(x, y, .53 + (i % 4) * .25, i % 7 == 0 ? gold : pearl);
        }
      }
    }
    c.restore();
  }
}
