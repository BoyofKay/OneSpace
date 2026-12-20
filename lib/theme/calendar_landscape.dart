import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import 'header_art.dart';
import 'motion.dart';

/// The visible month selects the same vignette in Plan, Calendar and Selfies.
/// A change of month starts one short scene. Changing the selected day, or
/// rebuilding a date label for a sync, leaves a settled scene undisturbed.
class CalendarLandscape extends StatelessWidget {
  const CalendarLandscape({super.key, required this.month})
    : assert(month >= 1 && month <= 12);
  final int month;

  @override
  Widget build(BuildContext context) {
    final still = SpaceMotion.still(context);
    final scheme = Theme.of(context).colorScheme;
    final rtl = Directionality.of(context) == TextDirection.rtl;
    final key = ValueKey(('month-art', month));
    Widget scene(double t) => CustomPaint(
      painter: _MonthPrint(month, scheme, rtl, t),
      size: Size.infinite,
    );
    final art = HeaderFade(
      quiet: MediaQuery.textScalerOf(context).scale(16) > 21,
      child: still
          ? KeyedSubtree(key: key, child: scene(1))
          : AnimatedSwitcher(
              duration: SpaceMotion.tap,
              switchInCurve: Curves.easeOut,
              layoutBuilder: (child, previous) => Stack(
                fit: StackFit.expand,
                // At most two prints are visible even when skipping many months.
                children: [if (previous.isNotEmpty) previous.last, ?child],
              ),
              child: TweenAnimationBuilder<double>(
                key: key,
                tween: Tween(begin: 0, end: 1),
                duration: SpaceMotion.illustrate,
                builder: (_, t, _) => scene(t),
              ),
            ),
    );
    // Keep longer labels such as September on quiet paper. On wider screens
    // constrain the full vignette so even its distant waterline fades out.
    return LayoutBuilder(
      builder: (context, box) => Align(
        alignment: AlignmentDirectional.centerEnd,
        child: SizedBox(
          width: math.min(box.maxWidth * .72, box.maxHeight * 3),
          height: box.maxHeight,
          child: art,
        ),
      ),
    );
  }
}

class _MonthPrint extends CustomPainter {
  const _MonthPrint(this.month, this.scheme, this.rtl, this.t);
  final int month;
  final ColorScheme scheme;
  final bool rtl;
  final double t;

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;
    canvas.save();
    if (rtl) {
      canvas.translate(size.width, 0);
      canvas.scale(-1, 1);
    }
    // Reserve the inline end for navigation. Never stretch the focal motif on
    // a tablet or allow enlarged month labels to push it outside the mask.
    final scale = math.min(size.height / 94, size.width / 256);
    canvas.translate(size.width * .656, size.height * .494);
    canvas.scale(scale);
    _Illustration(canvas, scheme, month, t).paint();
    canvas.restore();
  }

  @override
  bool shouldRepaint(_MonthPrint old) =>
      month != old.month ||
      scheme != old.scheme ||
      rtl != old.rtl ||
      t != old.t;
}

class _Illustration {
  _Illustration(this.c, this.scheme, this.month, this.t) {
    final (a, b, d, e) = _inks[month - 1];
    final dark = scheme.brightness == Brightness.dark;
    sky = mix(tone(a), scheme.surface, dark ? .78 : .14);
    far = mix(tone(b), scheme.surface, dark ? .36 : .05);
    ink = mix(tone(d), scheme.primary, dark ? .14 : .07);
    near = mix(ink, _navy, dark ? .62 : .23);
    accent = tone(e);
    gold = tone(0xffffbe51);
    cream = tone(0xfffff4cf);
    snow = tone(0xfffffff9);
  }

  // Wash, distant layer, silhouette, focal accent. The same paper and ink
  // influence every month so a theme change carries through the illustration.
  static const _inks = [
    (0xff8cddeb, 0xff5b9fce, 0xff214987, 0xff72ffcd),
    (0xffffc8b7, 0xffcc80a6, 0xff69285c, 0xffeb2053),
    (0xff9cdbff, 0xff53ae93, 0xff0a6565, 0xffee5537),
    (0xffffd2e9, 0xffef90ae, 0xff732d50, 0xffe53470),
    (0xffe8f7a3, 0xff62be7f, 0xff165b50, 0xff7e44c6),
    (0xff8de9f8, 0xff21afc2, 0xff095987, 0xfffd6d48),
    (0xffffb07b, 0xffe66277, 0xff583d83, 0xffdc3b44),
    (0xffffe599, 0xfff58f34, 0xff773822, 0xffffaf07),
    (0xfff7b995, 0xff6374ae, 0xff153f5d, 0xfffb6926),
    (0xffffd78e, 0xffdd5d38, 0xff772334, 0xfff84719),
    (0xffacbded, 0xff6671b6, 0xff383261, 0xffff5645),
    (0xffb7d1fc, 0xff707fb4, 0xff252d64, 0xffc54546),
  ];
  static const _navy = Color(0xff0f1638);
  final Canvas c;
  final ColorScheme scheme;
  final int month;
  final double t;
  bool get dark => scheme.brightness == Brightness.dark;
  late final Color sky, far, ink, near, accent, gold, cream, snow;
  Color mix(Color a, Color b, double f) => Color.lerp(a, b, f)!;
  Color wash(Color a, double f) => a.withValues(alpha: f);
  Color tone(int value) {
    final p = scheme.primary;
    final color = Color(value);
    if ((p.r - p.g).abs() + (p.g - p.b).abs() < .04) {
      final gray = color.r * .213 + color.g * .715 + color.b * .072;
      return Color.from(alpha: 1, red: gray, green: gray, blue: gray);
    }
    return mix(color, p, .075);
  }

  double ease(double delay) =>
      Curves.easeOutCubic.transform(((t - delay) / (1 - delay)).clamp(0, 1));
  double get drift => 1 - ease(0);
  double get sway => math.sin(t * math.pi) * (1 - t);

  void at(double x, double y, double scale, double angle, VoidCallback draw) {
    c.save();
    c.translate(x, y);
    c.scale(scale);
    c.rotate(angle);
    draw();
    c.restore();
  }

  Paint paintOf(Color color) => Paint()..color = color;
  void fill(Path path, Color color) => c.drawPath(path, paintOf(color));
  Paint pen(Color color, double width) => paintOf(color)
    ..style = PaintingStyle.stroke
    ..strokeWidth = width
    ..strokeCap = StrokeCap.round
    ..strokeJoin = StrokeJoin.round;
  void stroke(Path p, Color color, double width) =>
      c.drawPath(p, pen(color, width));
  void line(
    double x,
    double y,
    double u,
    double v,
    Color color,
    double width,
  ) => c.drawLine(Offset(x, y), Offset(u, v), pen(color, width));
  void dot(double x, double y, double r, Color color) =>
      c.drawCircle(Offset(x, y), r, paintOf(color));
  void oval(double x, double y, double w, double h, Color color) => c.drawOval(
    Rect.fromCenter(center: Offset(x, y), width: w, height: h),
    paintOf(color),
  );
  void rect(double x, double y, double w, double h, Color color) =>
      c.drawRect(Rect.fromLTWH(x, y, w, h), paintOf(color));
  void shade(Path p, Color a, Color b, {bool across = false}) {
    c.drawPath(
      p,
      Paint()
        ..shader = LinearGradient(
          begin: across ? Alignment.topLeft : Alignment.topCenter,
          end: across ? Alignment.bottomRight : Alignment.bottomCenter,
          colors: [a, b],
        ).createShader(p.getBounds()),
    );
  }

  void glow(double x, double y, double r, Color color) {
    final area = Rect.fromCircle(center: Offset(x, y), radius: r);
    c.drawCircle(
      Offset(x, y),
      r,
      Paint()
        ..shader = RadialGradient(colors: [color, wash(color, 0)])
            .createShader(area),
    );
  }

  void spark(double x, double y, double r) {
    final k = r * (.75 + .25 * ease(.2) + .6 * sway);
    at(x, y, k, 0, () {
      fill(
        Path()
          ..moveTo(0, -1.4)
          ..quadraticBezierTo(.15, -.13, 1, 0)
          ..quadraticBezierTo(.15, .13, 0, 1.4)
          ..quadraticBezierTo(-.15, .13, -1, 0)
          ..quadraticBezierTo(-.15, -.13, 0, -1.4),
        snow,
      );
    });
  }

  void paint() {
    const skyBox = Rect.fromLTRB(-400, -200, 400, 200);
    c.drawRect(
      skyBox,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [mix(sky, far, .54), sky, mix(sky, dark ? far : cream, .56)],
          stops: const [0, .38, 1],
        ).createShader(const Rect.fromLTRB(-120, -42, 120, 22)),
    );
    if (dark) {
      for (var i = 0; i < 17; i++) {
        dot(
          (i * 37 % 109) - 53.0,
          (i * 17 % 36) - 39.0,
          .45 + i % 3 * .19,
          wash(snow, .69),
        );
      }
    }
    // Wind and clouds progress more slowly than the ground and foreground.
    for (int i = 0; i < 4; i++) {
      final x = (i.isEven ? -38.0 : 39.0) + drift * 9 + i * 2;
      final y = -24.0 + i * 5;
      oval(x, y, 24.0 + i * 7, 1.25, wash(snow, dark ? .09 : .34));
    }
    switch (month) {
      case 1:
        northernLights();
      case 2:
        balloons();
      case 3:
        kite();
      case 4:
        blossom();
      case 5:
        meadow();
      case 6:
        regatta();
      case 7:
        lighthouse();
      case 8:
        sunflowers();
      case 9:
        mountainLake();
      case 10:
        maple();
      case 11:
        rain();
      case 12:
        cabin();
    }
  }

  void light(double x, double y, double r) {
    y += 5 * drift;
    glow(x, y, r * 2.8, wash(dark ? cream : gold, dark ? .44 : .72));
    dot(x, y, r + 2.5, wash(snow, .19));
    shade(
      Path()..addOval(Rect.fromCircle(center: Offset(x, y), radius: r)),
      snow,
      dark ? mix(cream, far, .28) : mix(cream, gold, .22),
    );
    if (dark) {
      dot(x + r * .33, y - r * .26, r * .19, wash(far, .2));
      dot(x - r * .37, y + r * .22, r * .13, wash(far, .18));
    }
  }

  void hill(double y, double tilt, Color a, Color b) {
    final z = y + 4 * drift;
    shade(
      Path()
        ..moveTo(-250, 65)
        ..lineTo(-250, z)
        ..cubicTo(-118, z - tilt, -64, z + tilt * 1.7, -17, z)
        ..cubicTo(26, z - tilt, 68, z - tilt, 94, z - 6)
        ..lineTo(250, z)
        ..lineTo(250, 65)
        ..close(),
      a,
      b,
    );
  }

  void valley() {
    hill(5, 14, mix(far, sky, .46), far);
    hill(15, -21, far, ink);
    hill(24, 17, mix(far, ink, .52), near);
    hill(32, -10, near, ink);
  }

  void water(double y, double x) {
    shade(
      Path()..addRect(Rect.fromLTRB(-160, y, 160, 68)),
      mix(far, sky, .4),
      near,
    );
    for (int i = 0; i < 26; i++) {
      final px = (i * 41 % 123) - 61.0;
      final py = y + 1 + (i * 29 % 31);
      line(
        px,
        py,
        px + 1 + (i % 5) * 2,
        py,
        wash(i.isEven ? snow : ink, .35),
        .8,
      );
    }
    for (int i = 0; i < 9; i++) {
      final py = y + 1.0 + i * 2.7;
      final px = x + math.sin(i * 2.3 + t * math.pi * 1.5) * 3;
      final w = (12.5 - i * 1.22) * (i.isEven ? 1 : .6);
      line(
        px - w,
        py,
        px + w,
        py,
        wash(i % 3 == 0 ? gold : cream, .9 - i * .065),
        1.45,
      );
    }
  }

  void bird(double x, double y, double scale) {
    at(x + 8 * drift, y - 5 * sway, scale, .09, () {
      stroke(
        Path()
          ..moveTo(-6, -2)
          ..quadraticBezierTo(-2, -3, 0, 1)
          ..quadraticBezierTo(1, -3, 6, -4),
        dark ? cream : near,
        1.6,
      );
    });
  }

  void fir(
    double x,
    double y,
    double scale,
    Color color, {
    bool frost = false,
  }) {
    at(x, y, scale, 0, () {
      line(0, -27, 0, 0, color, 1.65);
      for (var i = 0; i < 4; i++) {
        final w = 3.7 + 1.62 * i, yy = -28.0 + i * 5.8;
        fill(
          Path()
            ..moveTo(0, yy - 6)
            ..quadraticBezierTo(w * .42, yy + 1, w, yy + 5)
            ..lineTo(w * .3, yy + 4)
            ..lineTo(0, yy + 6)
            ..lineTo(-w, yy + 5)
            ..quadraticBezierTo(-w * .4, yy + 1, 0, yy - 6),
          color,
        );
        fill(
          Path()
            ..moveTo(.1, yy - 6)
            ..lineTo(.1, yy + 5)
            ..lineTo(w, yy + 5)
            ..close(),
          wash(_navy, .3),
        );
        if (frost) {
          stroke(
            Path()
              ..moveTo(-w, yy + 4.6)
              ..quadraticBezierTo(-w * .46, yy + 1, 0, yy - 5)
              ..lineTo(w * .43, yy + .4),
            mix(snow, far, .1),
            1.55,
          );
        }
      }
    });
  }

  void flurry() {
    final fall = 1 - ease(.12);
    for (int i = 0; i < 29; i++) {
      final x = (i * 41 % 121) - 60.0 + fall * 4;
      final y = (i * 29 % 71) - 34.0 - fall * (7 + i % 7);
      dot(x, y, .43 + i % 3 * .41, wash(snow, .87));
    }
  }

  void northernLights() {
    for (int i = 0; i < 3; i++) {
      at((i - 1) * 12.0 + drift * 14, i * 6.0, 1, 0, () {
        shade(
          Path()
            ..moveTo(-55, -46)
            ..cubicTo(-20, -32, -4, 5, 46, -32)
            ..lineTo(58, -47)
            ..lineTo(-53, -58)
            ..close(),
          wash(far, 0),
          wash(i == 1 ? tone(0xffaf8dff) : accent, .91),
        );
      });
    }
    light(-14, -15, 9.5);
    hill(6, -18, mix(far, sky, .13), ink);
    hill(13, 16, ink, near);
    water(14, -12);
    for (int i = 0; i < 15; i++) {
      fir(-38 + i * 5.6, 14, .17 + .075 * (i % 4), ink);
    }
    fir(-31, 24, 1.04, near, frost: true);
    fir(26, 23, 1.11, ink, frost: true);
    fir(12, 28, 1.51, near, frost: true);
    hill(30, -8, snow, far);
    flurry();
    spark(-30, -21, 2.4);
    spark(3, -17, 2.1);
  }

  void balloons() {
    light(-25, -13, 13);
    valley();
    void heart(double x, double y, double k, double delay) {
      final d = 1 - ease(delay);
      at(x - 4 * d, y + 14 * d, k, .09 * d - .045, () {
        for (final a in [-1, 1]) {
          line(a * 9.0, 9, a * 2.0, 24, near, .85);
        }
        shade(
          Path()
            ..moveTo(-4, 23)
            ..lineTo(4, 23)
            ..lineTo(3, 29)
            ..lineTo(-3, 29)
            ..close(),
          gold,
          ink,
        );
        line(-4, 23, 4, 23, near, 1.6);
        final heart = Path()
          ..moveTo(0, 17)
          ..cubicTo(-43, -7, -14, -30, 0, -15)
          ..cubicTo(14, -30, 43, -7, 0, 17)
          ..close();
        shade(
          heart,
          mix(accent, cream, .18),
          mix(accent, ink, .5),
          across: true,
        );
        fill(
          Path()
            ..moveTo(0, -15)
            ..cubicTo(8, -30, 24, -6, 0, 17)
            ..close(),
          wash(ink, .28),
        );
        fill(
          Path()
            ..moveTo(0, -15)
            ..cubicTo(-10, -27, -21, -6, 0, 17)
            ..close(),
          wash(cream, .25),
        );
        stroke(
          Path()
            ..moveTo(-16, -8)
            ..quadraticBezierTo(-16, -13, -11, -14),
          snow,
          1.85,
        );
      });
    }

    heart(-22, 2, .59, 0);
    heart(9, -9, 1.04, .11);
    spark(-12, -20, 2.8);
    spark(34, 5, 2.3);
  }

  void kite() {
    light(-17, -13, 13);
    valley();
    bird(35, -14, .8);
    bird(-36, -5, .6);
    at(5 + 6 * sway, -12 + 8 * drift, 1, .29 - .35 * sway, () {
      stroke(
        Path()
          ..moveTo(0, 21)
          ..cubicTo(-3, 44, -29, 19, -42, 43)
          ..quadraticBezierTo(-47, 53, -58, 51),
        near,
        1.1,
      );
      for (final (x, y) in [(-3.0, 28.0), (-16.0, 32.0), (-31.0, 34.0)]) {
        at(x, y, 1, .27, () {
          fill(
            Path()
              ..moveTo(-3, -4)
              ..lineTo(4, 3)
              ..lineTo(-3, 1)
              ..lineTo(3, -2)
              ..close(),
            accent,
          );
        });
      }
      shade(
        Path()
          ..moveTo(0, -19)
          ..lineTo(19, -3)
          ..lineTo(0, 22)
          ..lineTo(-19, -3)
          ..close(),
        gold,
        accent,
      );
      fill(
        Path()
          ..moveTo(0, -19)
          ..lineTo(19, -3)
          ..lineTo(0, -3)
          ..close(),
        cream,
      );
      fill(
        Path()
          ..moveTo(0, -3)
          ..lineTo(19, -3)
          ..lineTo(0, 22)
          ..close(),
        mix(accent, ink, .26),
      );
      fill(
        Path()
          ..moveTo(-19, -3)
          ..lineTo(0, -3)
          ..lineTo(0, -19)
          ..close(),
        accent,
      );
      line(0, -18, 0, 21, snow, .95);
      line(-18, -3, 18, -3, snow, .95);
    });
  }

  void leaf(double x, double y, double k, double angle, Color color) {
    at(x, y, k, angle, () {
      final p = Path()
        ..moveTo(0, 0)
        ..quadraticBezierTo(-11, -8, 0, -22)
        ..quadraticBezierTo(10, -9, 0, 0);
      shade(p, color, mix(color, near, .45), across: true);
      line(0, 0, 0, -17, wash(cream, .49), .9);
    });
  }

  void bloom(
    double x,
    double y,
    double k,
    int count,
    Color a,
    Color b,
    Color core,
  ) {
    at(x, y, k, .2 + sway * .32, () {
      final p = Path()
        ..moveTo(0, 0)
        ..cubicTo(-4, -1, -9, -15, 0, -11)
        ..cubicTo(9, -15, 4, -1, 0, 0);
      for (int i = 0; i < count; i++) {
        c.rotate(2 * math.pi / count);
        shade(p, a, b);
      }
      dot(0, 0, 3.2, core);
      for (var j = 0; j < 5; j++) {
        c.rotate(2 * math.pi / 5);
        dot(0, -3.5, .78, gold);
      }
    });
  }

  void blossom() {
    light(-25, -15, 14);
    hill(23, 21, wash(far, .44), ink);
    stroke(
      Path()
        ..moveTo(73, -31)
        ..quadraticBezierTo(49, -5, 14, -3)
        ..quadraticBezierTo(-5, -1, -42, 19),
      near,
      3.6,
    );
    stroke(
      Path()
        ..moveTo(6, -2)
        ..quadraticBezierTo(-12, -5, -19, -21),
      ink,
      2.1,
    );
    stroke(
      Path()
        ..moveTo(27, -5)
        ..quadraticBezierTo(16, 3, 20, 20),
      ink,
      1.7,
    );
    leaf(4, -2, .86, .24, ink);
    leaf(-19, 9, .8, -1.12, ink);
    leaf(16, 4, .7, 2.13, near);
    leaf(17, -8, .9, .85, near);
    for (final (x, y, k) in [
      (-27.0, 11.0, .74),
      (-16.0, -15.0, .9),
      (2.0, -17.0, .55),
      (21.0, -11.0, 1.1),
      (19.0, 12.0, .73),
      (-3.0, 3.0, 1.43),
    ]) {
      bloom(
        x,
        y,
        k * (.8 + .2 * ease(.12)),
        5,
        k < 1 ? far : snow,
        k < 1 ? accent : mix(far, snow, .25),
        accent,
      );
    }
    for (int i = 0; i < 6; i++) {
      at(
        -36 + (i * 29 % 71).toDouble() + 6 * drift,
        18 + (i * 5 % 11).toDouble() - 14 * drift,
        1,
        .6 * i + drift,
        () {
          oval(0, 0, 3, 6, i % 2 == 0 ? far : snow);
        },
      );
    }
  }

  void meadow() {
    light(-20, -12, 15);
    valley();
    for (int i = 0; i < 7; i++) {
      final x = i * 11.0 - 35, y = i * 19.0 % 17 + 7;
      line(x, y, x + 4, 43, near, 1.6);
      leaf(x + 2, y + 17, .67, i.isEven ? -1 : .85, ink);
      bloom(x, y, .4 + i % 3 * .16, 8, snow, cream, gold);
    }
    at(2 + 4 * drift, -11 + 10 * drift, 1, -.28 - .34 * sway, () {
      for (int i = 0; i < 2; i++) {
        c.save();
        c.scale(i == 1 ? -1.0 : 1.0, 1);
        c.scale(1 - .38 * sway, 1);
        final wing = Path()
          ..moveTo(0, 1)
          ..cubicTo(3, -12, 23, -22, 22, -11)
          ..quadraticBezierTo(21, -1, 12, 3)
          ..cubicTo(21, 14, 4, 22, 0, 6)
          ..close();
        shade(wing, mix(accent, snow, .32), ink, across: true);
        stroke(wing, near, 1.2);
        fill(
          Path()
            ..moveTo(1, 2)
            ..quadraticBezierTo(5, -6, 17, -10)
            ..quadraticBezierTo(14, 1, 1, 2),
          mix(accent, gold, .42),
        );
        dot(8, 9, 2.8, cream);
        for (int j = 0; j < 3; j++) {
          dot(18 - j * 2.0, -10 + j * 4.1, 1.15, snow);
        }
        stroke(
          Path()
            ..moveTo(0, -4)
            ..quadraticBezierTo(1, -10, 5, -10),
          ink,
          1,
        );
        c.restore();
      }
      oval(0, 2, 3.5, 17, near);
    });
  }

  void regatta() {
    light(16, -11, 15.4);
    hill(12, -16, far, ink);
    water(11, 15);
    bird(-27, -17, .86);
    bird(-36, -9, .54);
    bird(31, -21, .58);
    at(-5 - 15 * drift, 4 + 1.7 * sway, 1, -.11 * sway, () {
      for (int i = 0; i < 4; i++) {
        line(
          -32.0 + i * 4,
          15.0 + i * 3,
          13.0 - i * 5,
          15.0 + i * 3,
          wash(near, .68 - i * .14),
          1.9,
        );
      }
      line(0, -34, 0, 4, near, 1.5);
      fill(
        Path()
          ..moveTo(0, -34)
          ..lineTo(11, -31)
          ..lineTo(0, -29),
        accent,
      );
      shade(
        Path()
          ..moveTo(-2, -32)
          ..quadraticBezierTo(-11, -22, -23, -2)
          ..lineTo(-2, 0)
          ..close(),
        snow,
        cream,
      );
      fill(
        Path()
          ..moveTo(-2, -32)
          ..quadraticBezierTo(-5, -12, -17, -2)
          ..lineTo(-2, 0),
        wash(far, .36),
      );
      shade(
        Path()
          ..moveTo(2, -26)
          ..quadraticBezierTo(15, -20, 19, 0)
          ..lineTo(2, -2)
          ..close(),
        gold,
        accent,
        across: true,
      );
      stroke(
        Path()
          ..moveTo(3, -10)
          ..lineTo(16, -9.2),
        cream,
        2,
      );
      fill(
        Path()
          ..moveTo(-27, 2)
          ..lineTo(25, 1)
          ..quadraticBezierTo(19, 10, 13, 11)
          ..lineTo(-20, 11)
          ..close(),
        near,
      );
      line(-24, 3, 22, 2.4, snow, 1);
      for (var i = 0; i < 4; i++) {
        dot(-13.0 + i * 6, 6.8, 1, gold);
      }
      stroke(
        Path()
          ..moveTo(-37, 11)
          ..quadraticBezierTo(-30, 8, -21, 11)
          ..quadraticBezierTo(-8, 15, 4, 12),
        snow,
        1.1,
      );
    });
  }

  void lighthouse() {
    light(-15, -8, 18);
    hill(15, -16, far, ink);
    water(13, -15);
    bird(-29, -20, .76);
    bird(-15, -17, .53);
    bird(32, -13, .62);
    shade(
      Path()
        ..moveTo(-10, 33)
        ..lineTo(1, 21)
        ..lineTo(8, 16)
        ..lineTo(32, 13)
        ..lineTo(41, 8)
        ..lineTo(123, 4)
        ..lineTo(123, 58)
        ..lineTo(-22, 58),
      near,
      ink,
    );
    at(15, 17, 1, 0, () {
      final wall = Path()
        ..moveTo(-9, 0)
        ..lineTo(-5, -31)
        ..lineTo(5, -31)
        ..lineTo(9, 0)
        ..close();
      shade(wall, snow, mix(cream, far, .32), across: true);
      c.save();
      c.clipPath(wall);
      for (int i = 0; i < 2; i++) {
        line(-12, -2 - i * 14.0, 12, -10 - i * 14.0, accent, 6.5);
      }
      rect(2, -31, 8, 32, wash(near, .34));
      c.restore();
      rect(-5, -40, 10, 9, ink);
      rect(-3, -39, 6, 7, cream);
      fill(
        Path()
          ..moveTo(-6, -40)
          ..lineTo(0, -46)
          ..lineTo(6, -40)
          ..close(),
        near,
      );
      line(-7, -31, 7, -31, near, 2);
      glow(0, -35, 12, wash(gold, .76));
      fill(
        Path()
          ..moveTo(-2, -36)
          ..lineTo(-48, -44 + 16 * drift)
          ..lineTo(-48, -24 + 16 * drift)
          ..lineTo(-2, -34)
          ..close(),
        wash(cream, .58),
      );
      rect(-2, -7, 4, 7, ink);
    });
  }

  void sunflower(double x, double y, double k, double angle) {
    final green = tone(0xff38775a);
    at(x, y, k, angle - sway * .21, () {
      line(0, 0, 2, 53, green, 2.9);
      leaf(2, 39, 1.5, 1.02, green);
      leaf(2, 41, 1.44, -.99, green);
      final p = Path()
        ..moveTo(0, -5)
        ..cubicTo(-7, -11, -6, -20, 0, -24)
        ..cubicTo(6, -20, 6, -10, 0, -5);
      for (var j = 0; j < 2; j++) {
        c.rotate(.2);
        c.scale(j == 0 ? 1.0 : .87);
        for (int i = 0; i < 15; i++) {
          c.rotate(math.pi * 2 / 15);
          shade(
            p,
            j == 0 ? accent : mix(gold, snow, .49),
            j == 0 ? mix(far, ink, .3) : accent,
          );
        }
      }
      dot(0, 0, 10, ink);
      dot(0, 0, 7.4, near);
      for (int i = 1; i < 32; i++) {
        final r = 1.53 * math.sqrt(i);
        dot(r * math.sin(i * 2.4), r * math.cos(i * 2.4), .61, wash(gold, .58));
      }
    });
  }

  void sunflowers() {
    light(15, -14, 13);
    hill(16, -8, mix(gold, far, .52), ink);
    hill(24, 12, ink, near);
    sunflower(-29, 6, .6, -.26);
    sunflower(24, 8, .69, .43);
    sunflower(-4, -6, 1.07, .12);
  }

  void mountainLake() {
    light(-14, -13, 15);
    for (int i = 0; i < 3; i++) {
      final x = [-26.0, 37.0, 9.0][i];
      final y = [-9.0, -14.0, -26.0][i] + (i + 1) * drift;
      final face = i == 2 ? ink : far;
      at(x, y, 1, 0, () {
        shade(
          Path()
            ..moveTo(-53, 44)
            ..lineTo(0, 0)
            ..lineTo(40, 43)
            ..close(),
          mix(face, accent, .42),
          face,
        );
        fill(
          Path()
            ..moveTo(-53, 44)
            ..lineTo(0, 0)
            ..lineTo(-6, 15)
            ..lineTo(-1, 16)
            ..lineTo(-19, 30)
            ..lineTo(-14, 32)
            ..lineTo(-26, 43),
          mix(face, near, .58),
        );
        fill(
          Path()
            ..moveTo(-19, 16)
            ..lineTo(0, 0)
            ..lineTo(15, 16)
            ..lineTo(4, 10)
            ..lineTo(4, 15)
            ..lineTo(-4, 9)
            ..close(),
          snow,
        );
      });
    }
    water(14, -13);
    for (final sign in [-1, 1]) {
      for (int i = 0; i < 7; i++) {
        fir(
          sign * (17.0 + i * (sign < 0 ? 2.35 : 4.0)),
          21 + i * 1.4,
          .36 + (sign < 0 ? .068 : .12) * i,
          i.isOdd ? accent : near,
        );
      }
    }
    bird(-34, -18, .7);
    bird(-23, -23, .57);
  }

  void maple() {
    light(-23, -9, 15);
    valley();
    for (final (x, y, k, angle) in [
      (-25.0, 6.0, .59, -1.05),
      (27.0, -14.0, .53, .94),
      (4.0, -4.0, 1.08, .23),
    ]) {
      at(
        x + 8 * drift,
        y - 14 * drift,
        k,
        angle + .63 * drift - .37 * sway,
        () {
          final p = Path()
            ..moveTo(0, -25)
            ..lineTo(6, -15)
            ..lineTo(10, -19)
            ..lineTo(8, -4)
            ..lineTo(18, -13)
            ..lineTo(18, -7)
            ..lineTo(24, -8)
            ..lineTo(20, -1)
            ..lineTo(24, 2)
            ..lineTo(10, 11)
            ..lineTo(13, 15)
            ..lineTo(0, 13)
            ..lineTo(-14, 16)
            ..lineTo(-11, 11)
            ..lineTo(-24, 2)
            ..lineTo(-20, -1)
            ..lineTo(-24, -8)
            ..lineTo(-17, -6)
            ..lineTo(-17, -13)
            ..lineTo(-8, -4)
            ..lineTo(-10, -19)
            ..lineTo(-6, -15)
            ..close();
          shade(p, k < 1 ? gold : accent, k < 1 ? accent : ink, across: true);
          fill(
            Path()
              ..moveTo(0, -25)
              ..lineTo(6, -15)
              ..lineTo(10, -19)
              ..lineTo(8, -4)
              ..lineTo(18, -13)
              ..lineTo(18, -7)
              ..lineTo(24, -8)
              ..lineTo(0, 11),
            wash(gold, .52),
          );
          line(0, -18, 0, 11, cream, .99);
          line(-13, -4, 0, 8, cream, .88);
          line(13, -4, 0, 8, cream, .88);
          stroke(
            Path()
              ..moveTo(0, 10)
              ..quadraticBezierTo(0, 19, -6, 25),
            near,
            1.48,
          );
        },
      );
    }
  }

  void rain() {
    light(-23, -17, 11);
    for (int i = 0; i < 14; i++) {
      final x = i * 8.0 - 55, y = 5.0 + (i * 31) % 17;
      rect(x, y, 9, 34, wash(ink, .32));
      rect(x + 2, y + 4, 2, 2, gold);
    }
    water(21, -18);
    final d = 1 - ease(.08);
    for (int i = 0; i < 32; i++) {
      final x = (i * 37 % 117) - 56.0 + 6 * d,
          y = (i * 41 % 62) - 34.0 - 13 * d;
      line(x, y, x - 1.65, y + 4.8, wash(snow, .83), .89);
    }
    at(3 + 4 * d, -1 - 7 * d, 1, .17 - .26 * sway, () {
      stroke(
        Path()
          ..moveTo(0, -25)
          ..lineTo(0, 20)
          ..cubicTo(0, 29, 10, 29, 10, 20),
        near,
        2.35,
      );
      final canopy = Path()
        ..moveTo(-29, 2)
        ..cubicTo(-28, -29, 28, -29, 29, 2);
      for (int i = 0; i < 3; i++) {
        canopy.relativeQuadraticBezierTo(-9.66, -7, -19.33, 0);
      }
      shade(canopy, mix(accent, gold, .31), accent);
      shade(
        Path()
          ..moveTo(-9.66, 2)
          ..quadraticBezierTo(0, -44, 9.66, 2)
          ..quadraticBezierTo(0, -5, -9.66, 2),
        cream,
        gold,
      );
      stroke(canopy, mix(ink, accent, .55), .9);
      line(0, -19, 0, -23, near, 1.7);
    });
    for (int j = 0; j < 3; j++) {
      oval(-21 + j * 20.0, 25.0 + j * 3, 12 * (1 - d) + 1, 1, wash(cream, .82));
    }
  }

  void cabin() {
    light(-20, -16, 12.5);
    hill(7, -14, far, ink);
    for (int i = 0; i < 9; i++) {
      fir(-33 + i * 8.1, 15, .45 + .17 * (i % 3), ink);
    }
    fir(-29, 24, 1.17, near, frost: true);
    fir(22, 26, 1.52, near, frost: true);
    fir(35, 27, 1, ink, frost: true);
    rect(6, -17, 5, 12, ink);
    for (int i = 0; i < 5; i++) {
      dot(
        8 + i * .55 + drift * 5,
        -17.0 - i * 3 + drift * 8,
        1.5 + i * .63,
        wash(snow, .56 - i * .09),
      );
    }
    shade(
      Path()
        ..moveTo(-19, 4)
        ..lineTo(-2, -12)
        ..lineTo(15, 4)
        ..lineTo(15, 22)
        ..lineTo(-19, 22)
        ..close(),
      accent,
      near,
    );
    stroke(
      Path()
        ..moveTo(-22, 5)
        ..lineTo(-2, -14)
        ..lineTo(18, 5),
      near,
      6,
    );
    stroke(
      Path()
        ..moveTo(-23, 3)
        ..lineTo(-2, -16)
        ..lineTo(19, 3),
      snow,
      3.75,
    );
    rect(-4, 8, 6, 14, near);
    dot(-1, -3, 2.9, cream);
    for (final x in [-12.0, 8.0]) {
      glow(x, 11, 10, wash(gold, .68 * ease(.1)));
      rect(x - 3, 8, 6, 7, cream);
      line(x, 8, x, 15, ink, .85);
      line(x - 3, 11, x + 3, 11, ink, .85);
    }
    hill(23, 3, snow, far);
    flurry();
    spark(-2, -25, 2.4);
    spark(29, -18, 2);
  }
}
