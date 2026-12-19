import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import 'header_art.dart';

/// The visible month, not the current date, selects the print on both screens.
class CalendarLandscape extends StatelessWidget {
  const CalendarLandscape({super.key, required this.month})
    : assert(month >= 1 && month <= 12);
  final int month;
  @override
  Widget build(BuildContext context) {
    final still =
        MediaQuery.disableAnimationsOf(context) ||
        MediaQuery.accessibleNavigationOf(context);
    final scheme = Theme.of(context).colorScheme;
    final rtl = Directionality.of(context) == TextDirection.rtl;
    return HeaderFade(
      quiet: MediaQuery.textScalerOf(context).scale(16) > 21,
      child: AnimatedSwitcher(
        duration: still ? Duration.zero : const Duration(milliseconds: 360),
        layoutBuilder: (child, previous) =>
            Stack(fit: StackFit.expand, children: [...previous, ?child]),
        child: CustomPaint(
          key: ValueKey(('month-art', month)),
          painter: _Print(month, scheme, rtl),
          size: Size.infinite,
        ),
      ),
    );
  }
}

class _Print extends CustomPainter {
  const _Print(this.month, this.scheme, this.rtl);
  final int month;
  final ColorScheme scheme;
  final bool rtl;
  static const tones = [
    (0xffd1eaf7, 0xff639dc7, 0xff315377),
    (0xffffd6d5, 0xffe78891, 0xff983659),
    (0xffb8deef, 0xff74b6b1, 0xff33676e),
    (0xffffd5e5, 0xffed93ad, 0xff924263),
    (0xffe1eeba, 0xff92b469, 0xff365d4b),
    (0xffaee5e1, 0xff53abbe, 0xff165676),
    (0xffffdda4, 0xfff59674, 0xffa64753),
    (0xffffdf8f, 0xffe39536, 0xff844125),
    (0xfff1d5b3, 0xffc78572, 0xff7e4959),
    (0xffffc981, 0xffd1683b, 0xff81384b),
    (0xffc3d2e8, 0xff9099bc, 0xff423a66),
    (0xffabd3e9, 0xff7486b4, 0xff273459),
  ];
  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;
    canvas.save();
    if (rtl) {
      canvas.translate(size.width, 0);
      canvas.scale(-1, 1);
    }
    final dark = scheme.brightness == Brightness.dark;
    final (a, b, c) = tones[month - 1];
    final mono =
        scheme.primary.r == scheme.primary.g &&
        scheme.primary.g == scheme.primary.b;
    Color tint(int n, double t) =>
        Color.lerp(Color(n), scheme.primary, mono ? .88 : t)!;
    final sky = tint(a, .15),
        mid = tint(b, .23),
        ink = tint(c, dark ? .49 : .22);
    final snow = Color.lerp(const Color(0xfffffaf0), sky, .15)!;
    final sun = tint(0xffffda81, .1);
    final red = tint(0xffe7584e, .17);
    final bounds = Offset.zero & size;
    canvas.drawRect(
      bounds,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            dark ? ink : sky,
            Color.lerp(dark ? mid : sky, scheme.surface, .53)!,
            scheme.surface.withValues(alpha: 0),
          ],
        ).createShader(bounds),
    );
    // Keep each drawing in a consistent aspect ratio even on a wide tablet.
    final scale = math.min(size.height / 110, size.width / 290);
    canvas.translate(size.width * .712, size.height * .49);
    canvas.scale(scale);
    void shape(Path p, Color color) =>
        canvas.drawPath(p, Paint()..color = color);
    void dot(double x, double y, double r, Color color) =>
        canvas.drawCircle(Offset(x, y), r, Paint()..color = color);
    void line(
      double x,
      double y,
      double u,
      double v,
      double width,
      Color color,
    ) => canvas.drawLine(
      Offset(x, y),
      Offset(u, v),
      Paint()
        ..color = color
        ..strokeCap = StrokeCap.round
        ..strokeWidth = width,
    );
    void stroke(Path p, Color color, double width) => canvas.drawPath(
      p,
      Paint()
        ..color = color
        ..style = PaintingStyle.stroke
        ..strokeWidth = width
        ..strokeCap = StrokeCap.round,
    );
    void sparkle(double x, double y, double r) {
      line(x - r, y, x + r, y, 1.3, snow);
      line(x, y - r * 1.35, x, y + r * 1.35, 1.3, snow);
    }

    void hill(double h, Color color, double rise) {
      shape(
        Path()
          ..moveTo(-210, 42)
          ..cubicTo(-90, h + 20, -80, h - 20, -40, h)
          ..cubicTo(30, h + rise, 65, h - rise, 170, h - 9)
          ..lineTo(170, 116)
          ..lineTo(-210, 116)
          ..close(),
        color,
      );
    }

    void pine(double x, double y, double k, Color color) {
      line(x, y, x, y - 8 * k, 1.6 * k, color);
      for (int i = 0; i < 3; i++) {
        final w = (8 - i * 1.65) * k, t = y - (4 + i * 7) * k;
        shape(
          Path()
            ..moveTo(x - w, t)
            ..lineTo(x, t - 15 * k)
            ..lineTo(x + w, t)
            ..close(),
          color,
        );
      }
    }

    void bird(double x, double y, double k) {
      stroke(
        Path()
          ..moveTo(x - 7 * k, y - 3 * k)
          ..quadraticBezierTo(x - 2 * k, y - 4 * k, x, y)
          ..quadraticBezierTo(x + 2 * k, y - 5 * k, x + 7 * k, y - 5 * k),
        ink,
        1.5,
      );
    }

    void flower(
      double x,
      double y,
      double r,
      int petals,
      Color petal,
      Color centre,
    ) {
      canvas.save();
      canvas.translate(x, y);
      for (int i = 0; i < petals; i++) {
        canvas.rotate(2 * math.pi / petals);
        canvas.drawOval(
          Rect.fromCenter(
            center: Offset(0, r * .6),
            width: r * (petals < 8 ? .78 : .37),
            height: r * .95,
          ),
          Paint()..color = petal,
        );
      }
      canvas.restore();
      dot(x, y, r * .32, centre);
    }

    void balloon(double x, double y, double k) {
      canvas.save();
      canvas.translate(x, y);
      canvas.scale(k);
      shape(
        Path()
          ..moveTo(0, -4)
          ..cubicTo(-20, -22, -28, 3, 0, 19)
          ..cubicTo(28, 3, 20, -22, 0, -4),
        red,
      );
      line(0, 19, 0, 29, .9, ink);
      line(-3, 29, 3, 29, 4, ink);
      stroke(
        Path()
          ..moveTo(-12, 0)
          ..quadraticBezierTo(-11, -6, -6, -5),
        snow,
        1.2,
      );
      canvas.restore();
    }

    hill(10, mid.withValues(alpha: .48), -16);
    hill(23, ink.withValues(alpha: .79), 20);
    switch (month) {
      case 1:
        dot(4, -17, 14, snow);
        for (final (x, y, k) in [
          (-29.0, 23.0, 1.25),
          (-15.0, 25.0, 1.7),
          (11.0, 32.0, .97),
          (28.0, 24.0, 1.35),
        ]) {
          pine(x, y, k, ink);
        }
        hill(29, snow, 10);
        for (var i = 0; i < 30; i++) {
          dot(
            (i * 67 % 120) - 60.0,
            (i * 23 % 64) - 36.0,
            i % 3 * .55 + .6,
            snow,
          );
        }
      case 2:
        balloon(-16, -4, .69);
        balloon(11, -15, 1.18);
        sparkle(-9, -23, 3);
        sparkle(35, 5, 2.1);
      case 3:
        stroke(
          Path()
            ..moveTo(0, -5)
            ..cubicTo(-7, 21, -35, -9, -49, 16)
            ..quadraticBezierTo(-54, 23, -66, 22),
          ink,
          1.1,
        );
        shape(
          Path()
            ..moveTo(-12, -22)
            ..lineTo(11, -31)
            ..lineTo(20, -11)
            ..lineTo(-2, 2)
            ..close(),
          red,
        );
        shape(
          Path()
            ..moveTo(-12, -22)
            ..lineTo(5, -16)
            ..lineTo(-2, 2)
            ..close(),
          sun,
        );
        shape(
          Path()
            ..moveTo(11, -31)
            ..lineTo(5, -16)
            ..lineTo(20, -11)
            ..close(),
          snow,
        );
        bird(34, -22, .65);
        bird(-40, -10, .8);
      case 4:
        stroke(
          Path()
            ..moveTo(64, -32)
            ..quadraticBezierTo(18, 10, -43, -3),
          ink,
          3,
        );
        stroke(
          Path()
            ..moveTo(14, -7)
            ..quadraticBezierTo(-12, -6, -17, -25),
          ink,
          1.6,
        );
        for (final (x, y, r) in [
          (-33.0, -3.0, 8.0),
          (-16.0, -19.0, 11.0),
          (-7.0, 1.0, 15.0),
          (12.0, -9.0, 11.0),
          (27.0, -5.0, 9.0),
        ]) {
          flower(x, y, r, 5, r > 10 ? snow : mid, sun);
        }
        flower(9, 16, 6, 5, snow, ink);
      case 5:
        dot(-12, -16, 15, sun);
        for (final (x, y, k) in [
          (-24.0, 2.0, .65),
          (3.0, -9.0, 1.2),
          (21.0, 0.0, .83),
          (36.0, 8.0, .64),
        ]) {
          line(x, y, x + 3, 36, 2, ink);
          flower(x, y, 10 * k, 6, snow, sun);
        }
      case 6:
        dot(14, -14, 16, sun);
        shape(
          Path()
            ..moveTo(-25, 6)
            ..lineTo(18, 6)
            ..lineTo(11, 14)
            ..lineTo(-17, 14)
            ..close(),
          ink,
        );
        shape(
          Path()
            ..moveTo(-4, 3)
            ..lineTo(-4, -28)
            ..lineTo(-23, 3)
            ..close(),
          snow,
        );
        shape(
          Path()
            ..moveTo(-1, 3)
            ..lineTo(-1, -21)
            ..lineTo(14, 3)
            ..close(),
          red,
        );
        for (int i = 0; i < 4; i++) {
          line(
            -23.0 + i * 6,
            18.0 + i * 4,
            18.0 - i * 5,
            18.0 + i * 4,
            1,
            snow,
          );
        }
        bird(39, -15, .76);
      case 7:
        dot(0, -10, 21, sun);
        dot(0, -10, 15, snow);
        for (var i = 0; i < 5; i++) {
          line(
            -20.0 + i * 3,
            12.0 + i * 4,
            20.0 - i * 3,
            12.0 + i * 4,
            1.8,
            sun,
          );
        }
        bird(-24, -21, 1);
        bird(-36, -10, .66);
        bird(29, -6, .85);
      case 8:
        for (final (x, y, k) in [
          (-23.0, 5.0, .64),
          (19.0, 3.0, .78),
          (-2.0, -9.0, 1.0),
        ]) {
          line(x, y, x - 2, 37, 2.3, ink);
          flower(x, y, 19 * k, 13, sun, ink);
          dot(x, y, 7 * k, ink);
        }
      case 9:
        dot(-12, -15, 15, snow);
        shape(
          Path()
            ..moveTo(-75, 27)
            ..lineTo(-16, -8)
            ..lineTo(9, 16)
            ..lineTo(39, -1)
            ..lineTo(65, 30)
            ..close(),
          mid,
        );
        shape(
          Path()
            ..moveTo(-44, 27)
            ..lineTo(8, -24)
            ..lineTo(56, 29)
            ..close(),
          ink,
        );
        shape(
          Path()
            ..moveTo(-10, -6)
            ..lineTo(8, -24)
            ..lineTo(25, -5)
            ..lineTo(11, -11)
            ..lineTo(7, -6)
            ..lineTo(3, -11)
            ..close(),
          snow,
        );
        bird(-36, -17, .82);
        bird(-22, -26, .54);
      case 10:
        for (int i = 0; i < 3; i++) {
          canvas.save();
          canvas.translate(-29.0 + i * 27, -11.0 + i * 9);
          canvas.rotate([-.64, .32, 1.12][i]);
          line(0, 0, 0, 27, 1.3, ink);
          shape(
            Path()
              ..moveTo(0, -20)
              ..cubicTo(22, -9, 10, 9, 0, 17)
              ..cubicTo(-19, 5, -15, -9, 0, -20),
            [sun, red, mid][i],
          );
          line(0, -11, 0, 16, 1.1, snow);
          line(0, 4, -6, -2, 1, snow);
          line(0, -1, 6, -7, 1, snow);
          canvas.restore();
        }
      case 11:
        for (int i = 0; i < 22; i++) {
          final x = (i * 59 % 111) - 58.0, y = (i * 37 % 47) - 33.0;
          line(x, y, x - 2, y + 4, 1.3, snow);
        }
        stroke(
          Path()
            ..moveTo(0, -23)
            ..lineTo(0, 21)
            ..cubicTo(0, 28, 9, 28, 9, 22),
          ink,
          2.2,
        );
        final canopy = Path()
          ..moveTo(-27, 1)
          ..cubicTo(-25, -29, 25, -29, 27, 1);
        for (int i = 0; i < 3; i++) {
          canopy.relativeQuadraticBezierTo(-9, -7, -18, 0);
        }
        shape(canopy, red);
        shape(
          Path()
            ..moveTo(-9, 1)
            ..quadraticBezierTo(0, -42, 9, 1)
            ..quadraticBezierTo(0, -6, -9, 1),
          sun,
        );
      case 12:
        dot(-19, -16, 13, snow);
        pine(19, 22, 1.5, ink);
        pine(31, 26, 1.0, ink);
        pine(-29, 24, .93, ink);
        canvas.drawRect(
          const Rect.fromLTWH(-16, 2, 25, 19),
          Paint()..color = ink,
        );
        shape(
          Path()
            ..moveTo(-21, 3)
            ..lineTo(-4, -12)
            ..lineTo(13, 3)
            ..close(),
          red,
        );
        stroke(
          Path()
            ..moveTo(-21, 3)
            ..lineTo(-4, -12)
            ..lineTo(13, 3),
          snow,
          3,
        );
        canvas.drawRect(const Rect.fromLTWH(-9, 8, 9, 8), Paint()..color = sun);
        hill(22, snow, -7);
        sparkle(9, -24, 3);
        sparkle(32, -15, 1.9);
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(_Print old) =>
      month != old.month || scheme != old.scheme || rtl != old.rtl;
}
