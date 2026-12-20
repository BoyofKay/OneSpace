import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import 'onespace_appearance.dart';

/// A pair of illustrated margins on a quiet page. The caller resolves Automatic
/// (including private occasions) so a tile and its applied setting always agree.
class SeasonWorld extends StatelessWidget {
  const SeasonWorld({
    super.key,
    required this.season,
    required this.paper,
    required this.ink,
  });
  final SeasonChoice season;
  final Color paper;
  final Color ink;

  @override
  Widget build(BuildContext context) {
    if (season == SeasonChoice.off ||
        season == SeasonChoice.automatic ||
        MediaQuery.highContrastOf(context)) {
      return ColoredBox(color: paper);
    }
    final rtl = Directionality.of(context) == TextDirection.rtl;
    final still =
        MediaQuery.disableAnimationsOf(context) ||
        MediaQuery.accessibleNavigationOf(context) ||
        !TickerMode.valuesOf(context).enabled;
    Widget picture(double t) => CustomPaint(
      size: Size.infinite,
      painter: _SeasonPainter(season, paper, ink, rtl, t),
    );
    return IgnorePointer(
      child: RepaintBoundary(
        child: LayoutBuilder(
          builder: (context, box) {
            // A grid of miniature swatches doesn't need running tickers.
            if (still || box.maxWidth < 210 || box.maxHeight < 160) {
              return picture(1);
            }
            return TweenAnimationBuilder<double>(
              key: ValueKey(season),
              duration: const Duration(milliseconds: 780),
              tween: Tween(begin: 0.0, end: 1.0),
              builder: (context, t, _) => picture(t),
            );
          },
        ),
      ),
    );
  }
}

class _SeasonPainter extends CustomPainter {
  const _SeasonPainter(this.season, this.paper, this.ink, this.rtl, this.t);
  final SeasonChoice season;
  final Color paper, ink;
  final bool rtl;
  final double t;

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;
    final w = size.width, h = size.height, bounds = Offset.zero & size;
    final dark = ThemeData.estimateBrightnessForColor(paper) == Brightness.dark;
    // The two 184-unit vignettes scale uniformly, even in landscape tiles.
    final preview = w < 235 || h < 190;
    final s = preview
        ? math.min(w / 348, h / 314)
        : math.min(1.25, math.min(w / 435, h / 524));
    final plate = _Plate(canvas, season, paper, ink, dark, t);
    canvas.save();
    canvas.clipRect(bounds);
    if (rtl) {
      canvas.translate(w, 0);
      canvas.scale(-1, 1);
    }
    plate.wash(size, s);
    canvas.save();
    canvas.translate(w - 184 * s, 0);
    canvas.scale(s);
    plate.corner(true);
    canvas.restore();
    canvas.save();
    canvas.translate(0, h - 184 * s);
    canvas.scale(s);
    plate.corner(false);
    canvas.restore();

    // Keep the margins distinct and fade the middle to the base paper.
    // Both ends feather away before reaching larger titles and dock labels.
    final outer = preview
        ? .025
        : dark
        ? .60
        : .575;
    final middle = preview ? .42 : .95;
    canvas.drawRect(
      bounds,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          stops: const [0, .05, .145, .32, .65, .82, .94, 1],
          colors: [
            paper.withValues(alpha: outer),
            paper.withValues(alpha: outer),
            paper.withValues(alpha: preview ? .15 : .82),
            paper.withValues(alpha: middle),
            paper.withValues(alpha: middle),
            paper.withValues(alpha: preview ? .12 : .895),
            paper.withValues(alpha: preview ? outer : .815),
            paper.withValues(alpha: preview ? outer : .71),
          ],
        ).createShader(bounds),
    );
    if (!preview) {
      // Keep the title legible even when it stretches into a vignette.
      final clear = paper.withValues(alpha: 0);
      final veil = paper.withValues(alpha: .65);
      canvas.drawRect(
        bounds,
        Paint()
          ..shader = LinearGradient(
            begin: Alignment.centerLeft,
            end: Alignment.centerRight,
            stops: const [0, .07, .32, .68, .93, 1],
            colors: [clear, clear, veil, veil, clear, clear],
          ).createShader(bounds),
      );
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(_SeasonPainter old) =>
      old.t != t ||
      old.season != season ||
      paper != old.paper ||
      ink != old.ink ||
      rtl != old.rtl;
}

const _ivory = Color(0xfffff9e9);
const _gold = Color(0xffffc361);
const _night = Color(0xff302244);
const _white = Color(0xfff7fcff);

/// A fresh set of brushes for one paint pass. Local coordinates are independent
/// of the phone's aspect ratio. Opaque details are concentrated at the edges.
class _Plate {
  _Plate(this.c, this.season, this.paper, this.ink, this.dark, this.t) {
    final (a, b, d) = switch (season) {
      SeasonChoice.winter => (0xff6aadd7, 0xff685da5, 0xff173c6a),
      SeasonChoice.summer => (0xff12cccf, 0xffffbe41, 0xff064778),
      SeasonChoice.autumn => (0xffd64320, 0xfffda736, 0xff7b2338),
      SeasonChoice.spring => (0xffff8298, 0xff6fc394, 0xff1f6b5c),
      SeasonChoice.valentines => (0xffef4765, 0xfffb9989, 0xff923461),
      SeasonChoice.halloween => (0xff8765b2, 0xfff89740, 0xff382857),
      SeasonChoice.birthday => (0xffed6083, 0xff67c1ca, 0xff71408b),
      SeasonChoice.christmas => (0xff58af94, 0xffe64b51, 0xff164b50),
      SeasonChoice.anniversary => (0xffdda467, 0xffcd7195, 0xff793f69),
      SeasonChoice.thanksgiving => (0xffdc5830, 0xffecac35, 0xff8f3641),
      SeasonChoice.newYear => (0xff7361c1, 0xffef8198, 0xff29437e),
      _ => (0xff989898, 0xff767676, 0xff404040),
    };
    main = mix(Color(a), ink, .08);
    second = mix(Color(b), ink, .055);
    deep = dark ? mix(Color(d), Color(a), .3) : Color(d);
    light = dark ? mix(_ivory, main, .15) : _ivory;
  }

  final Canvas c;
  final SeasonChoice season;
  final Color paper, ink;
  final bool dark;
  final double t;
  late final Color main, second, deep, light;
  double get drift => (1 - t) * (1 - t);
  double get rise => 1 - Curves.easeOutCubic.transform(math.min(1.0, t * 1.75));
  Color mix(Color a, Color b, double f) => Color.lerp(a, b, f)!;
  Color washOf(Color color, double alpha) => color.withValues(alpha: alpha);
  Paint paint(Color color) => Paint()..color = color;
  Paint pen(Color color, double width) => paint(color)
    ..style = PaintingStyle.stroke
    ..strokeWidth = width
    ..strokeJoin = StrokeJoin.round
    ..strokeCap = StrokeCap.round;
  void line(Path p, Color color, [double width = 1]) =>
      c.drawPath(p, pen(color, width));
  void fill(Path p, Color color) => c.drawPath(p, paint(color));
  void dot(double x, double y, double r, Color color) =>
      c.drawCircle(Offset(x, y), r, paint(color));
  void oval(double x, double y, double w, double h, Color color) => c.drawOval(
    Rect.fromCenter(center: Offset(x, y), width: w, height: h),
    paint(color),
  );
  void box(
    double x,
    double y,
    double w,
    double h,
    Color color, [
    double r = 1,
  ]) => c.drawRRect(
    RRect.fromRectAndRadius(Rect.fromLTWH(x, y, w, h), Radius.circular(r)),
    paint(color),
  );
  void at(double x, double y, double s, double angle, VoidCallback draw) {
    c.save();
    c.translate(x, y);
    c.scale(s);
    c.rotate(angle);
    draw();
    c.restore();
  }

  void glow(double x, double y, double r, Color color, double opacity) {
    final surface = Rect.fromCircle(center: Offset(x, y), radius: r);
    c.drawOval(
      surface,
      Paint()
        ..shader = RadialGradient(
          colors: [
            washOf(color, opacity),
            washOf(color, opacity * .80),
            washOf(color, opacity * .29),
            washOf(color, opacity * .04),
            washOf(color, 0),
          ],
          stops: const [0, .24, .59, .86, 1],
        ).createShader(surface),
    );
  }

  void shade(Path p, Color a, Color b) {
    c.drawPath(
      p,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [a, b],
        ).createShader(p.getBounds()),
    );
  }

  void spark(double x, double y, double r, Color color) {
    fill(
      Path()
        ..moveTo(x, y - r)
        ..quadraticBezierTo(x + .1 * r, y - .14 * r, x + .76 * r, y)
        ..quadraticBezierTo(x + .1 * r, y + .14 * r, x, y + r)
        ..quadraticBezierTo(x - .1 * r, y + .14 * r, x - .76 * r, y)
        ..quadraticBezierTo(x - .1 * r, y - .14 * r, x, y - r),
      color,
    );
  }

  void wash(Size size, double s) {
    final w = size.width, h = size.height;
    c.drawRect(Offset.zero & size, paint(paper));
    glow(w - 58 * s, 42 * s, 292 * s, main, dark ? .55 : .40);
    glow(43 * s, h - 81 * s, 240 * s, second, dark ? .41 : .34);
    glow(w * .82, h * .78, 230 * s, main, .09);
    glow(w * .06, h * .25, 182 * s, ink, .09);
    // Distant, fine-grained starlight. Local deterministic placements keep
    // redraws on resize and navigation stable.
    if (dark) {
      for (int i = 0; i < 47; i++) {
        final x = w * ((i * 37 + 7) % 103) / 103;
        final y = h * ((i * 13 + 17) % 59) / 59;
        dot(x, y, (.42 + (i % 4) * .21) * s, washOf(light, .45));
      }
    }
  }

  void corner(bool top) {
    final x = top ? 136.0 : 40.0;
    final y = top ? 58.0 : 102.0;
    if (top) glow(x, y, 107, main, dark ? .53 : .32);
    if (!top) glow(x, y, 112, second, dark ? .36 : .26);
    c.save();
    c.translate((top ? 6 : -7) * rise, (top ? -8 : 11) * rise);
    switch (season) {
      case SeasonChoice.winter:
        winter(top);
      case SeasonChoice.christmas:
        christmas(top);
      case SeasonChoice.spring:
        spring(top);
      case SeasonChoice.summer:
        summer(top);
      case SeasonChoice.autumn:
        woodland(top);
      case SeasonChoice.thanksgiving:
        autumn(top);
      case SeasonChoice.valentines:
        valentine(top);
      case SeasonChoice.halloween:
        halloween(top);
      case SeasonChoice.birthday:
        birthday(top);
      case SeasonChoice.anniversary:
        anniversary(top);
      case SeasonChoice.newYear:
        newYear(top);
      case SeasonChoice.off:
      case SeasonChoice.automatic:
        break;
    }
    c.restore();
    for (int i = 0; i < 17; i++) {
      final px = (i * 37 % 153) + math.sin(i + drift * 2) * 5;
      final py = ((i * 53 + 19) % 145) - drift * (11 + i % 7 * 3);
      final a = top ? 184 - px : px, b = top ? py : 184 - py;
      final color = i % 3 == 0
          ? light
          : i.isEven
          ? main
          : second;
      if (season == SeasonChoice.winter || season == SeasonChoice.christmas) {
        if (i % 5 == 1) {
          at(a, b, .75 + i % 4 * .16, drift + i.toDouble(), () {
            for (int k = 0; k < 3; k++) {
              line(
                Path()
                  ..moveTo(0, -3.5)
                  ..lineTo(0, 3.5),
                _white,
                .95,
              );
              c.rotate(math.pi / 3);
            }
          });
        } else {
          dot(a, b, .8 + i % 4 * .35, washOf(_white, .82));
        }
      } else if (i % 4 == 0) {
        spark(
          a,
          b,
          3.1 + i % 3 + math.sin(t * 5 + i),
          washOf(dark ? _gold : light, .94),
        );
      } else if (season == SeasonChoice.birthday ||
          season == SeasonChoice.newYear) {
        at(
          a,
          b,
          1,
          i + drift * 1.7,
          () => box(-1, -2.5, 2, 5, washOf(color, .82)),
        );
      } else {
        dot(a, b, .8 + i % 3 * .44, washOf(color, .65));
      }
    }
  }

  void moon(double x, double y, double r) {
    glow(x, y, r * 2.1, _gold, dark ? .42 : .26);
    dot(x, y, r * 1.32, washOf(light, .2));
    dot(x, y, r, light);
    if (dark) {
      dot(x + r * .4, y - r * .36, r * .14, washOf(main, .19));
      dot(x - r * .4, y + r * .28, r * .23, washOf(main, .14));
    }
  }

  void fir(
    double x,
    double ground,
    double height,
    Color tint, {
    bool dressed = false,
  }) {
    at(x, ground, height / 80, 0, () {
      box(-2, -14, 4, 14, deep);
      for (int i = 3; i >= 0; i--) {
        final width = 10 + i * 4.5, tip = -80 + i * 14.0;
        final slope = Path()
          ..moveTo(0, tip)
          ..quadraticBezierTo(width * .31, tip + 18, width, tip + 27)
          ..quadraticBezierTo(0, tip + 32, -width, tip + 27)
          ..quadraticBezierTo(-width * .26, tip + 17, 0, tip);
        shade(slope, mix(tint, main, .38), tint);
        line(
          Path()
            ..moveTo(-width * .9, tip + 26)
            ..quadraticBezierTo(-width * .21, tip + 18, 0, tip),
          washOf(_white, .80),
          2.5,
        );
        if (dressed) {
          line(
            Path()
              ..moveTo(-width * .69, tip + 22)
              ..quadraticBezierTo(0, tip + 27, width * .6, tip + 18),
            _gold,
            .8,
          );
          dot(-width * .41, tip + 23, 2.2, second);
          dot(width * .36, tip + 20, 1.65, light);
        }
      }
      if (dressed) {
        glow(0, -79, 16, _gold, .8);
        spark(0, -80, 10, _gold);
        spark(0, -80, 6, _ivory);
      }
    });
  }

  void cabin(double x, double y, double scale, Color siding) {
    at(x, y, scale, 0, () {
      line(
        Path()
          ..moveTo(12, -39)
          ..cubicTo(23, -46, 4, -48, 17, -56)
          ..quadraticBezierTo(24, -61, 20, -67 - 3 * drift),
        washOf(_white, .55),
        2.2,
      );
      box(9, -40, 5, 18, siding);
      box(-18, -24, 37, 24, siding, 0);
      fill(
        Path()
          ..moveTo(-18, 0)
          ..lineTo(-18, -24)
          ..lineTo(-4, -40)
          ..lineTo(9, -24)
          ..lineTo(9, 0)
          ..close(),
        mix(siding, _white, .16),
      );
      fill(
        Path()
          ..moveTo(-5, -40)
          ..lineTo(11, -40)
          ..lineTo(24, -22)
          ..lineTo(8, -22)
          ..close(),
        deep,
      );
      line(
        Path()
          ..moveTo(-22, -22)
          ..lineTo(-5, -41)
          ..lineTo(11, -41)
          ..lineTo(24, -22)
          ..lineTo(8, -22)
          ..lineTo(-5, -41),
        _white,
        3.5,
      );
      box(-9, -15, 8, 15, deep);
      for (final window in [(-5.0, -24.0), (14.0, -13.0), (-14.0, -12.0)]) {
        glow(window.$1, window.$2, 8, _gold, .58);
        box(window.$1 - 2, window.$2 - 3, 4, 6, _gold);
        line(
          Path()
            ..moveTo(window.$1 - 2, window.$2)
            ..relativeLineTo(4, 0),
          light,
          .7,
        );
      }
      oval(-2, 0, 51, 4, _white);
    });
  }

  void winter(bool top) {
    if (top) {
      // Etched snow crystals catch the light as they drift into the margin.
      // The solid cabin stays low, clear of the header's photographed hills.
      for (final (x, y, scale, angle) in [
        (72.0, 23.0, .48, -.14),
        (136.0, 44.0, 1.03, .20),
        (171.0, 93.0, .63, -.42),
      ]) {
        at(x + drift * 7, y - drift * 14, scale, angle + drift * .16, () {
          glow(0, 0, 55, main, .25);
          final frost = dark ? mix(main, _white, .62) : mix(main, deep, .28);
          final arm = Path()
            ..moveTo(0, 0)
            ..lineTo(0, -34)
            ..moveTo(-9, -29)
            ..lineTo(0, -21)
            ..lineTo(9, -29)
            ..moveTo(-5, -20)
            ..lineTo(0, -15)
            ..lineTo(5, -20);
          final facet = Path()
            ..moveTo(0, -17)
            ..lineTo(5, -9)
            ..lineTo(0, 0)
            ..lineTo(-5, -9)
            ..close();
          for (var i = 0; i < 6; i++) {
            shade(facet, washOf(frost, .57), _white);
            line(arm, frost, 1.45);
            dot(0, -35, 1.95, frost);
            c.rotate(math.pi / 3);
          }
          dot(0, 0, 4, _white);
        });
      }
    } else {
      fill(
        Path()
          ..moveTo(-4, 52)
          ..cubicTo(46, 103, 62, 80, 167, 169)
          ..lineTo(188, 188)
          ..lineTo(-4, 188)
          ..close(),
        washOf(main, .46),
      );
      for (final tree in [
        (14.0, 128.0, 97.0),
        (43.0, 121.0, 57.0),
        (97.0, 155.0, 48.0),
      ]) {
        fir(tree.$1, tree.$2, tree.$3, deep);
      }
      cabin(63, 140, 1.33, second);
      shade(
        Path()
          ..moveTo(-7, 118)
          ..cubicTo(59, 154, 98, 129, 179, 188)
          ..lineTo(-7, 188)
          ..close(),
        _white,
        mix(main, _white, .45),
      );
      fir(12, 173, 84, deep);
      fir(36, 170, 45, second);
    }
  }

  void present(double x, double y, double s, Color wrap) {
    at(x, y, s, 0, () {
      box(-16, -24, 32, 24, wrap, 2);
      box(-18, -27, 36, 7, mix(wrap, light, .20), 2);
      box(-2, -27, 4, 27, _gold);
      line(
        Path()
          ..moveTo(0, -27)
          ..cubicTo(-26, -33, -9, -45, 0, -27)
          ..cubicTo(9, -45, 26, -33, 0, -27),
        _gold,
        2,
      );
    });
  }

  void christmas(bool top) {
    if (top) {
      moon(134, 55, 36);
      for (int i = 0; i < 6; i++) {
        fir(
          72 + i * 23.0,
          124 + 6.0 * (i % 3),
          40 + 17.0 * (i % 4),
          mix(deep, light, .34),
        );
      }
      fir(104, 140, 85, deep);
      fir(154, 146, 121, deep, dressed: true);
      fill(
        Path()
          ..moveTo(48, 116)
          ..cubicTo(70, 138, 136, 127, 191, 143)
          ..lineTo(191, 184)
          ..close(),
        washOf(_white, .8),
      );
      present(133, 148, .66, second);
      present(161, 151, .49, main);
    } else {
      for (int i = 0; i < 4; i++) {
        fir(14 + i * 22.0, 158, 119.0 - i * 18, mix(main, deep, i * .21));
      }
      shade(
        Path()
          ..moveTo(-4, 127)
          ..quadraticBezierTo(84, 133, 134, 187)
          ..lineTo(-4, 187)
          ..close(),
        _white,
        mix(main, _white, .7),
      );
      present(28, 120, 1.55, second);
      present(66, 144, 1.22, deep);
      present(22, 152, .85, main);
      spark(66, 63, 9, _gold);
    }
  }

  void halloween(bool top) {
    final fur = dark ? const Color(0xff1c1632) : _night;
    if (top) {
      glow(119, 64, 81, second, .66);
      dot(119, 64, 47, mix(_gold, light, .34));
      dot(101, 39, 7, washOf(second, .24));
      dot(91, 48, 3, washOf(second, .26));
      for (final bat in [
        (49.0, 52.0, 1.0),
        (83.0, 26.0, .64),
        (156.0, 17.0, .55),
      ]) {
        at(bat.$1, bat.$2 + drift * 4, bat.$3, -.26, () {
          fill(
            Path()
              ..moveTo(-19, -6)
              ..quadraticBezierTo(-7, -10, -2, -1)
              ..lineTo(-2, -5)
              ..lineTo(0, -3)
              ..lineTo(3, -5)
              ..lineTo(2, -1)
              ..quadraticBezierTo(7, -10, 19, -6)
              ..quadraticBezierTo(12, -6, 13, 0)
              ..quadraticBezierTo(6, -3, 0, 6)
              ..quadraticBezierTo(-6, -3, -13, 0)
              ..quadraticBezierTo(-12, -6, -19, -6),
            fur,
          );
        });
      }
      fill(
        Path()
          ..moveTo(12, 114)
          ..cubicTo(79, 109, 130, 130, 190, 94)
          ..lineTo(190, 126)
          ..cubicTo(131, 133, 93, 129, 12, 114),
        fur,
      );
      // Cat, tapering tail and cut-paper eyes.
      line(
        Path()
          ..moveTo(138, 113)
          ..cubicTo(162, 103, 157, 140, 170, 142)
          ..cubicTo(196, 144, 174, 158, 168, 154),
        fur,
        6,
      );
      oval(126, 97, 33, 45, fur);
      oval(121, 70, 35, 29, fur);
      fill(
        Path()
          ..moveTo(105, 68)
          ..lineTo(105, 46)
          ..lineTo(118, 60)
          ..lineTo(125, 59)
          ..lineTo(138, 45)
          ..lineTo(138, 71)
          ..close(),
        fur,
      );
      for (final x in [114.0, 128.0]) {
        oval(x, 69, 6, 4, _gold);
        oval(x, 69, 1.6, 4, fur);
      }
      line(
        Path()
          ..moveTo(112, 83)
          ..quadraticBezierTo(123, 87, 135, 81),
        second,
        2,
      );
      dot(120, 86, 2, _gold);
    } else {
      glow(43, 113, 91, second, .54);
      for (final shape in [(75.0, 137.0, .69), (32.0, 110.0, 1.1)]) {
        at(shape.$1, shape.$2, shape.$3, -.1, () {
          line(
            Path()
              ..moveTo(0, -21)
              ..quadraticBezierTo(-6, -40, 8, -40),
            deep,
            6,
          );
          for (final x in [-15.0, 15.0, 0.0]) {
            oval(x, 0, 35, 53, x == 0 ? second : mix(second, deep, .18));
          }
          for (final x in [-12.0, 12.0]) {
            fill(
              Path()
                ..moveTo(x, -14)
                ..relativeLineTo(-6, 11)
                ..relativeLineTo(12, 0)
                ..close(),
              fur,
            );
          }
          fill(
            Path()
              ..moveTo(-21, 4)
              ..lineTo(-11, 8)
              ..lineTo(-6, 5)
              ..lineTo(0, 10)
              ..lineTo(8, 6)
              ..lineTo(14, 9)
              ..lineTo(21, 4)
              ..quadraticBezierTo(0, 30, -21, 4),
            fur,
          );
        });
      }
      for (int i = 0; i < 3; i++) {
        line(
          Path()
            ..moveTo(-6, 149 + i * 12.0)
            ..quadraticBezierTo(46, 137 + i * 16.0, 124, 168 + i * 12.0),
          washOf(deep, .58 - i * .12),
          5,
        );
      }
    }
  }

  void leaf(double x, double y, double length, double angle, Color color) {
    at(x, y, length / 30, angle, () {
      shade(
        Path()
          ..moveTo(0, 0)
          ..quadraticBezierTo(-19, -14, 0, -30)
          ..quadraticBezierTo(14, -13, 0, 0),
        mix(color, light, .31),
        color,
      );
      line(
        Path()
          ..moveTo(0, 0)
          ..quadraticBezierTo(-2, -15, 0, -26),
        washOf(light, .7),
        .8,
      );
    });
  }

  void flower(
    double x,
    double y,
    double radius,
    Color color, {
    int petals = 5,
  }) {
    at(x, y, radius / 24, drift * .18, () {
      for (int i = 0; i < petals; i++) {
        final edge = i.isEven ? color : mix(color, light, .17);
        shade(
          Path()
            ..moveTo(0, 1)
            ..cubicTo(-19, -18, -8, -29, 0, -22)
            ..cubicTo(10, -29, 18, -9, 0, 1),
          mix(edge, _white, .25),
          edge,
        );
        line(
          Path()
            ..moveTo(0, -4)
            ..quadraticBezierTo(-2, -9, 0, -16),
          washOf(light, .52),
          .9,
        );
        c.rotate(math.pi * 2 / petals);
      }
      dot(0, 0, 6.2, _gold);
      for (int i = 0; i < 6; i++) {
        dot(0, 4, .95, deep);
        c.rotate(math.pi / 3);
      }
    });
  }

  void spring(bool top) {
    if (top) {
      // Suspended branch of cherry blossoms and a small butterfly.
      line(
        Path()
          ..moveTo(195, -8)
          ..cubicTo(173, 56, 92, 17, 43, 83),
        deep,
        2.6,
      );
      line(
        Path()
          ..moveTo(183, 8)
          ..quadraticBezierTo(146, 35, 162, 115),
        deep,
        2,
      );
      line(
        Path()
          ..moveTo(127, 37)
          ..quadraticBezierTo(87, 34, 84, 7),
        deep,
        1.5,
      );
      leaf(88, 43, 34, -.91, second);
      leaf(73, 55, 26, -1.72, deep);
      leaf(109, 41, 39, 2.85, deep);
      leaf(142, 31, 31, -.4, second);
      leaf(159, 77, 27, 1.08, deep);
      leaf(159, 88, 32, -2.18, second);
      flower(70, 59, 18, mix(main, light, .25));
      flower(93, 19, 12, light);
      flower(127, 40, 28, main);
      flower(164, 65, 19, light);
      flower(164, 108, 12, main);
      at(89, 106 + drift * 8, .74, -.64, () {
        for (int i = 0; i < 2; i++) {
          oval(10, -6, 19, 22, _gold);
          oval(7, 7, 13, 14, mix(_gold, main, .42));
          dot(14, -8, 3, light);
          c.scale(-1, 1);
        }
        line(
          Path()
            ..moveTo(0, -9)
            ..lineTo(0, 12),
          deep,
          2.3,
        );
      });
    } else {
      for (int i = 0; i < 9; i++) {
        final x = 10 + i * 14.0,
            height = 78 + 56 * math.sin(i * .74 + .5).abs() - i * 6;
        final bend = math.sin(i * 1.5) * 13 + drift * 6;
        line(
          Path()
            ..moveTo(x - 3, 191)
            ..quadraticBezierTo(
              x - 18,
              184 - height * .43,
              x + bend,
              184 - height,
            ),
          i.isEven ? deep : second,
          1.8,
        );
        leaf(
          x - 9,
          184 - height * .32,
          25 + i % 3 * 4.0,
          i.isEven ? .8 : -.8,
          i.isEven ? second : deep,
        );
        flower(
          x + bend,
          184 - height,
          i % 3 == 0 ? 18 : 12,
          [light, main, _gold][i % 3],
          petals: i.isEven ? 7 : 5,
        );
      }
      flower(19, 113, 26, main);
      flower(47, 142, 17, light, petals: 7);
      for (int i = 0; i < 7; i++) {
        leaf(i * 19.0, 188, 29 + i % 3 * 9.0, .68, i.isEven ? second : deep);
      }
    }
  }

  void maple(double x, double y, double scale, double angle, Color color) {
    at(x, y, scale, angle + .16 * drift, () {
      final p = Path()
        ..moveTo(0, -37)
        ..lineTo(7, -24)
        ..lineTo(14, -28)
        ..lineTo(11, -8)
        ..lineTo(22, -20)
        ..lineTo(24, -13)
        ..lineTo(34, -15)
        ..lineTo(29, -3)
        ..lineTo(35, 0)
        ..lineTo(14, 12)
        ..lineTo(19, 19)
        ..lineTo(0, 16)
        ..lineTo(-19, 19)
        ..lineTo(-14, 12)
        ..lineTo(-35, 0)
        ..lineTo(-29, -3)
        ..lineTo(-34, -15)
        ..lineTo(-24, -13)
        ..lineTo(-22, -20)
        ..lineTo(-11, -8)
        ..lineTo(-14, -28)
        ..lineTo(-7, -24)
        ..close();
      shade(p, mix(color, _gold, .42), color);
      fill(
        Path()
          ..moveTo(0, -37)
          ..lineTo(0, 16)
          ..lineTo(-19, 19)
          ..lineTo(-14, 12)
          ..lineTo(-35, 0)
          ..lineTo(-29, -3)
          ..lineTo(-34, -15)
          ..lineTo(-24, -13)
          ..lineTo(-22, -20)
          ..lineTo(-11, -8)
          ..lineTo(-14, -28)
          ..lineTo(-7, -24)
          ..close(),
        washOf(deep, .19),
      );
      line(
        Path()
          ..moveTo(0, 16)
          ..quadraticBezierTo(0, 27, 3, 33),
        deep,
        1.7,
      );
      line(
        Path()
          ..moveTo(0, 16)
          ..lineTo(0, -29)
          ..moveTo(-26, -8)
          ..lineTo(0, 13)
          ..lineTo(26, -8),
        washOf(light, .83),
        1.25,
      );
    });
  }

  void summer(bool top) {
    // A translucent sea fan catches warm light. The lower corner echoes
    // the changing angle of the fronds in the small foam crests.
    if (top) {
      glow(134, 15, 94, second, .49);
      at(194, -5, 1.0, rise * .067, () {
        final stem = Path()
          ..moveTo(0, 0)
          ..quadraticBezierTo(-82, 1, -137, 70);
        line(stem, deep, 1.25);
        for (int i = 0; i < 10; i++) {
          final f = (i + 1) * .088;
          final x = -164 * f + 27 * f * f;
          final y = 2 * f + 68 * f * f;
          final span = (1 - f) * 61 + 12;
          final tint = mix(main, deep, .35 + f * .62);
          final leaf = Path()
            ..moveTo(x, y)
            ..cubicTo(x - 9, y + 19, x + 9, y + span * .51, x - 22, y + span)
            ..cubicTo(x + 11, y + span * .68, x + 3, y + 12, x + 5, y - 2)
            ..close();
          shade(leaf, washOf(tint, .83), washOf(main, .08));
          line(
            Path()
              ..moveTo(x + 2, y)
              ..quadraticBezierTo(x - 2, y + span * .22, x - 4, y + span * .68),
            washOf(light, .48),
            .77,
          );
          shade(
            Path()
              ..moveTo(x + 1, y)
              ..quadraticBezierTo(x - 24, y - 8, x - span * .84, y + 4)
              ..quadraticBezierTo(x - 22, y - 13, x + 9, y - 5)
              ..close(),
            washOf(main, .23),
            washOf(tint, .84),
          );
        }
      });
    } else {
      for (int i = 0; i < 4; i++) {
        final y = 127.0 + i * 11;
        final x = 95.0 + i * 15;
        final edge = Path()
          ..moveTo(-20, y - 45)
          ..cubicTo(30, y + 11, x - 41, y - 25, x, y + 32);
        line(edge, washOf(i == 2 ? second : main, .86), 6.5);
        line(edge, light, 1.1);
      }
    }
  }

  void woodland(bool top) {
    if (top) {
      line(
        Path()
          ..moveTo(196, 3)
          ..quadraticBezierTo(136, 39, 77, 21),
        deep,
        2.2,
      );
      line(
        Path()
          ..moveTo(165, 17)
          ..quadraticBezierTo(149, 46, 123, 62),
        deep,
        1.7,
      );
      maple(81, 30, .69, -.9, second);
      maple(125, 62, .91, .58, main);
      maple(164, 48, .60, -.6, deep);
      maple(90 + drift * 9, 89 - drift * 18, .39, .86 + drift, second);
    } else {
      for (int i = 0; i < 6; i++) {
        maple(
          5.0 + i * 19,
          158.0 - 39 * math.cos(i * .66),
          .77 - i * .057,
          i * 1.7,
          i.isEven ? main : second,
        );
      }
      maple(54, 113 - drift * 15, .47, drift - .7, deep);
    }
  }

  void autumn(bool top) {
    if (top) {
      line(
        Path()
          ..moveTo(197, -4)
          ..quadraticBezierTo(84, 8, 53, 61),
        deep,
        2,
      );
      leaf(93, 26, 33, -1.34, second);
      leaf(133, 12, 30, 2.53, deep);
      maple(68, 45, .7, -1.9, second);
      maple(151, 60, 1.29, -2.86, main);
      maple(93, 95 - 22 * drift, .53, .48, deep);
      maple(171, 126 - 8 * drift, .46, -.74, second);
      for (int i = 0; i < 4; i++) {
        dot(111 + i * 6.0, 20 + i % 2 * 5.0, 3.1, deep);
      }
    } else {
      for (int i = 0; i < 3; i++) {
        line(
          Path()
            ..moveTo(-9, 187)
            ..quadraticBezierTo(
              24,
              99 + i * 19.0,
              51 + i * 36.0,
              64 + i * 38.0,
            ),
          washOf(deep, .68),
          1.5,
        );
      }
      for (int i = 0; i < 6; i++) {
        leaf(55 - i * 5.0, 102 + i * 9.0, 31, 1.2, i.isEven ? second : deep);
        leaf(19 + i * 5.0, 125 - i * 8.0, 27, -.68, second);
      }
      maple(28, 72, .87, .19, main);
      maple(85, 126, .98, .85, second);
      maple(20, 153, 1.03, -.44, deep);
      maple(132, 166, .58, 1.21, main);
    }
  }

  void heart(double x, double y, double r, double angle, Color color) {
    at(x, y, r / 25, angle, () {
      final form = Path()
        ..moveTo(0, 23)
        ..cubicTo(-9, 15, -37, -4, -20, -18)
        ..cubicTo(-12, -24, -3, -19, 0, -12)
        ..cubicTo(5, -21, 15, -24, 22, -16)
        ..cubicTo(34, -2, 10, 16, 0, 23);
      shade(form, mix(color, _white, .23), color);
      fill(
        Path()
          ..moveTo(0, 23)
          ..lineTo(0, -12)
          ..cubicTo(5, -21, 15, -24, 22, -16)
          ..cubicTo(34, -2, 10, 16, 0, 23),
        washOf(deep, .18),
      );
      line(
        Path()
          ..moveTo(-18, -6)
          ..quadraticBezierTo(-17, -14, -10, -14),
        washOf(light, .83),
        2.2,
      );
    });
  }

  void valentine(bool top) {
    if (top) {
      for (final h in [
        (53.0, 35.0, 12.0),
        (90.0, 67.0, 19.0),
        (139.0, 41.0, 30.0),
        (171.0, 99.0, 17.0),
      ]) {
        final x = h.$1 + math.sin(h.$2) * drift * 9;
        line(
          Path()
            ..moveTo(h.$1, -2)
            ..lineTo(x, h.$2),
          washOf(deep, .6),
          1,
        );
        dot(x, h.$2 - h.$3, 2.25, _gold);
        heart(x, h.$2, h.$3, drift * .22, h.$1 == 90 ? second : main);
      }
      heart(124, 112 - drift * 13, 8, -.24, deep);
    } else {
      heart(27, 42 + drift * 12, 13, -.21, second);
      heart(80, 67 + drift * 15, 19, .18, main);
      heart(111, 33 + drift * 8, 7, .33, second);
      at(53, 123, 1, -.18, () {
        box(-48, -30, 96, 60, main, 6);
        fill(
          Path()
            ..moveTo(-47, -29)
            ..lineTo(0, -66)
            ..lineTo(47, -29)
            ..close(),
          deep,
        );
        box(-36, -42, 72, 52, light, 3);
        heart(0, -26, 12, .04, main);
        fill(
          Path()
            ..moveTo(-48, -29)
            ..lineTo(0, 3)
            ..lineTo(48, -29)
            ..lineTo(48, 30)
            ..lineTo(-48, 30)
            ..close(),
          second,
        );
        shade(
          Path()
            ..moveTo(-48, 30)
            ..lineTo(0, -6)
            ..lineTo(48, 30)
            ..close(),
          main,
          deep,
        );
        line(
          Path()
            ..moveTo(-48, 30)
            ..lineTo(0, -6)
            ..lineTo(48, 30),
          washOf(light, .74),
        );
      });
    }
  }

  void anniversary(bool top) {
    if (top) {
      final gold = mix(_gold, main, .55);
      moon(126, 69, 51);
      // Two wedding bands exchange foreground at their lower intersection.
      void ring(double x, double y, double angle, {bool lap = false}) {
        at(x, y, 1, angle, () {
          final band = Rect.fromCenter(
            center: Offset.zero,
            width: 68,
            height: 55,
          );
          for (final stroke in [(10.0, deep), (8.0, gold), (2.0, light)]) {
            c.drawArc(
              band,
              lap ? 1.04 : 0,
              lap ? .85 : math.pi * 2,
              false,
              pen(stroke.$2, stroke.$1),
            );
          }
        });
      }

      ring(96, 68, -.38);
      ring(139, 83, .41);
      ring(96, 68, -.38, lap: true);
      at(84, 39, 1, -.36, () {
        final gem = Path()
          ..moveTo(-17, -8)
          ..lineTo(-9, -16)
          ..lineTo(9, -16)
          ..lineTo(17, -8)
          ..lineTo(0, 8)
          ..close();
        shade(gem, light, second);
        line(gem, deep, 1.3);
        line(
          Path()
            ..moveTo(-17, -8)
            ..lineTo(17, -8)
            ..moveTo(-9, -16)
            ..lineTo(0, 8)
            ..lineTo(9, -16),
          light,
          1.4,
        );
        spark(-9, -14, 8, _white);
      });
      spark(154, 46, 11, _gold);
    } else {
      line(
        Path()
          ..moveTo(-8, 172)
          ..quadraticBezierTo(87, 166, 88, 40),
        deep,
        1.8,
      );
      for (int i = 0; i < 8; i++) {
        final a = i * .16;
        final x = 89 * math.sin(a), y = 167 - 99 * (1 - math.cos(a));
        leaf(x, y, 29, -.35 + a * .6, main);
        leaf(x, y, 31, 1.9 - a * .58, second);
      }
      flower(24, 87, 24, second, petals: 8);
      flower(57, 120, 27, light, petals: 8);
      heart(68, 53, 16, .15, deep);
      spark(108, 81, 8, _gold);
    }
  }

  void birthday(bool top) {
    if (top) {
      void balloon(
        double x,
        double y,
        double scale,
        double angle,
        Color color,
      ) {
        final lift = 19 * drift * scale;
        line(
          Path()
            ..moveTo(x, y + lift)
            ..cubicTo(x - 12, 101, 145, 108, 140, 128)
            ..quadraticBezierTo(135, 139, 150, 150),
          washOf(deep, .6),
          1,
        );
        at(x, y + lift, scale, angle + .09 * drift, () {
          final balloon = Path()
            ..moveTo(0, 34)
            ..cubicTo(-23, 20, -36, -24, -4, -30)
            ..cubicTo(34, -36, 30, 17, 0, 34);
          shade(balloon, mix(color, _white, .26), color);
          fill(
            Path()
              ..moveTo(0, 32)
              ..lineTo(-4, 38)
              ..lineTo(4, 38)
              ..close(),
            color,
          );
          oval(-9, -16, 8, 12, washOf(light, .69));
          dot(-13, -6, 1.9, washOf(light, .75));
        });
      }

      balloon(74, 55, .88, -.34, second);
      balloon(152, 46, 1.18, .19, _gold);
      balloon(111, 77, 1.09, -.14, main);
      line(
        Path()
          ..moveTo(140, 126)
          ..cubicTo(105, 124, 127, 111, 140, 126)
          ..cubicTo(148, 105, 176, 124, 140, 126)
          ..quadraticBezierTo(117, 140, 123, 148),
        deep,
        2,
      );
    } else {
      // Scalloped buttercream with three striped candles and warm halos.
      at(50, 109, 1, 0, () {
        oval(0, 35, 119, 14, deep);
        box(-45, -8, 90, 42, mix(main, light, .45), 4);
        box(-45, 10, 90, 6, main);
        final icing = Path()
          ..moveTo(-45, -10)
          ..lineTo(-45, -2);
        for (int i = 0; i < 6; i++) {
          icing.relativeCubicTo(4, 13, 12, 10, 15, 0);
        }
        icing.lineTo(45, -10);
        fill(icing, light);
        oval(0, -10, 91, 14, light);
        for (int i = 0; i < 3; i++) {
          final x = -23 + i * 23.0, y = i == 1 ? -44.0 : -37.0;
          box(x - 3, y, 6, -9 - y, i == 1 ? main : second);
          for (int stripe = 0; stripe < 4; stripe++) {
            line(
              Path()
                ..moveTo(x - 3, y + 6 + stripe * 6.0)
                ..relativeLineTo(6, -3),
              light,
              1.45,
            );
          }
          glow(x, y - 8, 17, _gold, .67);
          at(x, y - 2, 1, .12 * math.sin(8 * t + i), () {
            shade(
              Path()
                ..moveTo(0, 0)
                ..cubicTo(-9, -2, -3, -10, 0, -15)
                ..cubicTo(0, -10, 11, -2, 0, 0),
              _gold,
              main,
            );
            oval(0, -4, 3, 6, light);
          });
        }
        for (int i = 0; i < 14; i++) {
          final x = -39 + i * 5.75;
          line(
            Path()
              ..moveTo(x, 21.0 + i % 3 * 2)
              ..relativeLineTo(i.isEven ? 3 : -3, 3),
            [deep, second, light][i % 3],
            2,
          );
        }
      });
      present(103, 159, .97, second);
    }
  }

  void burst(
    double x,
    double y,
    double radius,
    Color color,
    int count,
    double delay,
  ) {
    final f = Curves.easeOutQuart.transform(((t - delay) / .8).clamp(0.0, 1.0));
    final r = radius * (.36 + .64 * f);
    glow(x, y, r * 1.3, color, .37);
    at(x, y, 1, .3 + delay, () {
      for (int i = 0; i < count; i++) {
        c.rotate(math.pi * 2 / count);
        final length =
            r *
            (i % 3 == 0
                ? .68
                : i.isOdd
                ? .81
                : 1);
        final sparkColor = i % 4 == 0
            ? _gold
            : i % 4 == 1
            ? light
            : color;
        line(
          Path()
            ..moveTo(0, -length * .23)
            ..quadraticBezierTo(1, -length * .46, length * .07, -length * .87),
          sparkColor,
          1.4,
        );
        dot(length * .09, -length, i % 4 == 0 ? 2.15 : 1.25, sparkColor);
        if (i.isOdd) dot(length * .14, -length * 1.12, 1, washOf(color, .8));
      }
      spark(0, 0, 9, light);
    });
  }

  void newYear(bool top) {
    if (top) {
      glow(128, 42, 106, deep, dark ? .52 : .46);
      burst(81, 43, 32, main, 21, .12);
      burst(148, 76, 52, second, 27, 0);
      burst(82, 115, 21, _gold, 15, .2);
      spark(43, 84, 7, light);
    } else {
      burst(49, 51, 38, second, 24, .02);
      burst(100, 89, 29, main, 16, .16);
      // Reflections below a riverfront skyline.
      final shore = 146.0;
      for (int i = 0; i < 9; i++) {
        final x = i * 17.5 - 6;
        final h = 20 + ((i * 37 + 13) % 59) * (1 - i * .078);
        final y = shore - h;
        final wall = i.isEven ? deep : main;
        box(x, y, 18, h, wall);
        if (i % 3 == 1) {
          box(x + 5, y - 7, 8, 8, wall);
          line(
            Path()
              ..moveTo(x + 9, y)
              ..relativeLineTo(0, -17),
            wall,
            1.5,
          );
          dot(x + 9, y - 17, 1.55, _gold);
        }
        for (int floor = 0; floor < h / 8 - 1; floor++) {
          for (int j = 0; j < 2; j++) {
            if ((floor + j + i) % 3 != 0) {
              box(x + 4 + j * 6.0, y + 5 + floor * 8, 3, 4, light, .3);
            }
          }
        }
        for (int j = 0; j < 6; j++) {
          line(
            Path()
              ..moveTo(x + math.sin(j + i * 1.7 + drift) * 4, shore + 4 + j * 6)
              ..relativeLineTo(12 - j * 1.4, 0),
            washOf(j == 2 ? _gold : wall, .72 - j * .1),
            2.5,
          );
        }
      }
    }
  }
}
