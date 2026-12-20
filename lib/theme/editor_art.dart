import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import 'motion.dart';
import 'space_icon.dart';

/// An editor's existing symbol identifies its miniature. No editor owns an
/// animation controller. The single short entrance ends on a static frame.
class EditorArt extends StatelessWidget {
  const EditorArt({super.key, required this.symbol});

  final IconData symbol;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final rtl = Directionality.of(context) == TextDirection.rtl;
    final still =
        SpaceMotion.still(context) || !TickerMode.valuesOf(context).enabled;
    final subject = _Subject.of(symbol);
    final palette = _Inks(colors);
    // On a notebook the actual feature glyph is printed on the page. Keep
    // its reading direction natural when mirroring the rest of the still life.
    final printed = subject == _Subject.book || subject == _Subject.pass;
    return FittedBox(
      fit: BoxFit.scaleDown,
      alignment: AlignmentDirectional.centerEnd,
      child: RepaintBoundary(
        child: SizedBox(
          width: 132,
          height: 56,
          child: TweenAnimationBuilder<double>(
            key: ValueKey((symbol, still)),
            duration: still ? Duration.zero : SpaceMotion.illustrate,
            tween: Tween(begin: still ? 1 : 0, end: 1),
            child: !printed
                ? null
                : SpaceIcon(
                    symbol,
                    size: subject == _Subject.pass ? 16 : 22,
                    color: palette.deep,
                    applyTextScaling: false,
                  ),
            builder: (context, t, child) {
              final lift = _settle(t);
              return ClipRect(
                child: CustomPaint(
                  painter: _Vignette(subject, colors, rtl, t),
                  child: child == null
                      ? null
                      : Stack(
                          children: [
                            PositionedDirectional(
                              end: subject == _Subject.pass ? 36 : 28,
                              top: (subject == _Subject.pass ? 20 : 18) + lift,
                              child: Transform.rotate(
                                angle:
                                    (rtl ? -1 : 1) *
                                    (subject == _Subject.pass ? -.18 : .095),
                                child: child,
                              ),
                            ),
                          ],
                        ),
                ),
              );
            },
          ),
        ),
      ),
    );
  }
}

double _settle(double t) => (1 - Curves.easeOutBack.transform(t)) * 9;

enum _Subject {
  book,
  compass,
  hourglass,
  alarm,
  calendar,
  letter,
  support,
  pass,
  gift,
  bag,
  cake,
  map,
  plane,
  camera,
  photo,
  message,
  heart,
  sunshine,
  safe,
  archive;

  static _Subject of(IconData icon) => switch (icon) {
    Icons.explore_outlined => compass,
    Icons.hourglass_bottom_outlined => hourglass,
    Icons.alarm_rounded => alarm,
    Icons.edit_calendar_outlined || Icons.event_outlined => calendar,
    Icons.mail_outline_rounded => letter,
    Icons.mail_outline => support,
    Icons.confirmation_number_outlined ||
    Icons.payments_outlined ||
    Icons.sell_outlined => pass,
    Icons.card_giftcard_outlined => gift,
    Icons.shopping_bag_outlined => bag,
    Icons.celebration_outlined || Icons.auto_awesome_rounded => cake,
    Icons.map_outlined || Icons.route_outlined || Icons.place_outlined => map,
    Icons.flight_takeoff_rounded || Icons.flight_rounded => plane,
    Icons.photo_camera_front_outlined => camera,
    Icons.photo_album_outlined ||
    Icons.photo_outlined ||
    Icons.auto_stories_outlined => photo,
    Icons.chat_bubble_outline => message,
    Icons.volunteer_activism_outlined || Icons.favorite_border_rounded => heart,
    Icons.mood_outlined || Icons.wb_sunny_outlined => sunshine,
    Icons.shield_outlined || Icons.lock_outline_rounded => safe,
    Icons.inbox_outlined || Icons.inventory_2_outlined => archive,
    _ => book,
  };
}

class _Inks {
  _Inks(ColorScheme c) {
    final dark = c.brightness == Brightness.dark;
    final mono = c.primary.r == c.primary.g && c.primary.g == c.primary.b;
    ink = c.primary;
    deep = Color.lerp(ink, const Color(0xff101733), dark ? .62 : .36)!;
    tone = Color.lerp(ink, Colors.white, dark ? .14 : .46)!;
    warm = mono
        ? const Color(0xff8d8f9c)
        : Color.lerp(const Color(0xffff7965), c.tertiary, .18)!;
    gold = mono ? const Color(0xffd1d4d9) : const Color(0xffffbf59);
    paper = mono ? const Color(0xfffbfbfc) : const Color(0xfffff7dd);
    shadow = dark ? Colors.black : deep;
  }
  late final Color ink, deep, tone, warm, gold, paper, shadow;
}

class _Vignette extends CustomPainter {
  const _Vignette(this.subject, this.colors, this.rtl, this.t);
  final _Subject subject;
  final ColorScheme colors;
  final bool rtl;
  final double t;
  @override
  bool shouldRepaint(_Vignette old) =>
      t != old.t ||
      rtl != old.rtl ||
      colors != old.colors ||
      subject != old.subject;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.save();
    canvas.translate(rtl ? 39 : 93, 28);
    if (rtl) canvas.scale(-1, 1);
    _Desk(canvas, colors, t).draw(subject);
    canvas.restore();
  }
}

class _Desk extends _Inks {
  _Desk(this.c, ColorScheme scheme, this.t) : super(scheme);
  final Canvas c;
  final double t;
  double get drift => 1 - Curves.easeOutCubic.transform(t);
  double get lateLift =>
      1 - Curves.easeOutBack.transform(((t - .18) / .82).clamp(0.0, 1.0));
  double get gleam => math.pow(math.sin(math.pi * t), 2).toDouble();
  Color fade(Color col, double a) => col.withValues(alpha: a);
  Color mix(Color a, Color b, double f) => Color.lerp(a, b, f)!;
  Paint paint(Color col) => Paint()..color = col;
  Paint stroke(Color col, double width) => paint(col)
    ..strokeWidth = width
    ..style = PaintingStyle.stroke
    ..strokeCap = StrokeCap.round
    ..strokeJoin = StrokeJoin.round;
  void line(Path p, Color col, [double w = 1.1]) =>
      c.drawPath(p, stroke(col, w));
  void segment(
    double x,
    double y,
    double a,
    double b,
    Color col, [
    double w = 1.1,
  ]) => c.drawLine(Offset(x, y), Offset(a, b), stroke(col, w));
  void dot(double x, double y, double radius, Color col) =>
      c.drawCircle(Offset(x, y), radius, paint(col));
  void at(double x, double y, double radians, VoidCallback body) {
    c.save();
    c.translate(x, y);
    c.rotate(radians);
    body();
    c.restore();
  }

  Paint shade(Rect r, Color a, Color b) => Paint()
    ..shader = LinearGradient(
      begin: Alignment.topLeft,
      end: Alignment.bottomRight,
      colors: [a, b],
    ).createShader(r);
  void fill(Path p, Color a, [Color? b]) =>
      c.drawPath(p, b == null ? paint(a) : shade(p.getBounds(), a, b));
  void box(
    double x,
    double y,
    double w,
    double h,
    double radius,
    Color a, [
    Color? b,
  ]) {
    final r = Rect.fromLTWH(x, y, w, h);
    c.drawRRect(
      RRect.fromRectAndRadius(r, Radius.circular(radius)),
      b == null ? paint(a) : shade(r, a, b),
    );
  }

  void orb(double x, double y, double radius, Color a, Color b) {
    final r = Rect.fromCircle(center: Offset(x, y), radius: radius);
    c.drawOval(r, shade(r, a, b));
  }

  void glow(double x, double y, double w, double h, Color col) {
    c.save();
    c.translate(x, y);
    c.scale(1, h / w);
    c.drawCircle(
      Offset.zero,
      w / 2,
      Paint()
        ..shader = RadialGradient(colors: [col, fade(col, 0)]).createShader(
          Rect.fromCenter(center: Offset.zero, width: w, height: w),
        ),
    );
    c.restore();
  }

  void glint(double x, double y, double r, Color tint) {
    at(x, y, drift * .33, () {
      final k = r * (1 + gleam * .32 - drift * .64);
      fill(
        Path()
          ..moveTo(0, -k)
          ..quadraticBezierTo(.13 * k, -.1 * k, k * .82, 0)
          ..quadraticBezierTo(.1 * k, .1 * k, 0, k)
          ..quadraticBezierTo(-.1 * k, .1 * k, -k * .82, 0)
          ..quadraticBezierTo(-.1 * k, -.1 * k, 0, -k),
        tint,
      );
    });
  }

  void draw(_Subject subject) {
    glow(-10, 0, 96, 54, fade(tone, .36));
    glow(0, 21, 69, 10, fade(shadow, .28));
    switch (subject) {
      case _Subject.plane ||
          _Subject.support ||
          _Subject.map ||
          _Subject.compass ||
          _Subject.photo:
        landscape();
      case _Subject.letter ||
          _Subject.heart ||
          _Subject.gift ||
          _Subject.message ||
          _Subject.cake ||
          _Subject.bag:
        confetti();
      default:
        branch();
    }
    at(0, _settle(t), 0, () {
      switch (subject) {
        case _Subject.book:
          journal();
        case _Subject.calendar:
          calendar();
        case _Subject.compass:
          instrument(compass: true);
        case _Subject.alarm:
          instrument(compass: false);
        case _Subject.hourglass:
          glass();
        case _Subject.map:
          map();
        case _Subject.plane:
          plane();
        case _Subject.camera:
          camera();
        case _Subject.photo:
          photo();
        case _Subject.pass:
          ticket();
        case _Subject.heart:
          hearts();
        case _Subject.sunshine:
          sun();
        case _Subject.letter:
          letter();
        case _Subject.support:
          lifeRing();
        case _Subject.message:
          chat();
        case _Subject.cake:
          cake();
        case _Subject.gift || _Subject.bag:
          parcel(bag: subject == _Subject.bag);
        case _Subject.safe:
          lock();
        case _Subject.archive:
          folder();
      }
    });
    glint(29, -13, 4.2, gold);
    glint(-34, -17, 3.7, fade(ink, .75));
  }

  void landscape() {
    orb(-35 + drift * 14, -6 + drift * 11, 8, paper, gold);
    for (int i = 0; i < 3; i++) {
      at(-5 * drift * i, i * 3, 0, () {
        final p = Path()
          ..moveTo(-78 + i * 10, 13)
          ..quadraticBezierTo(-57, i * 1.0 + 8, -36 + i * 6.0, i * 5.0 - 4)
          ..quadraticBezierTo(-28, -5, -22, -1)
          ..quadraticBezierTo(12, 15, 27, 9)
          ..quadraticBezierTo(34, 22, -78 + i * 10, 13);
        fill(p, fade(tone, 0), fade(ink, .19 + i * .12));
      });
    }
    for (final x in [-51.0, -43.0]) {
      at(x, -9 + (x + 50) * .31 + drift * 3, .18, () {
        line(
          Path()
            ..moveTo(-3, 0)
            ..quadraticBezierTo(-1, -1, 0, 1)
            ..quadraticBezierTo(1, -1, 3, 0),
          fade(ink, .57),
          .86,
        );
      });
    }
  }

  void branch() {
    at(-12, 15 - 4 * drift, -drift * .13, () {
      line(
        Path()
          ..moveTo(-48, -9)
          ..quadraticBezierTo(-32, 0, 2, 1),
        fade(ink, .47),
      );
      for (int i = 0; i < 5; i++) {
        final x = -40 + 8.0 * i;
        final y = -(x * x) / 260;
        for (final side in [-1, 1]) {
          at(x, y, side * (.4 + i * .2), () {
            final l = (side == -1 ? 10 + i * .25 : 11 + i * 1.25) - 5 * drift;
            final leaf = Path()
              ..moveTo(0, 0)
              ..quadraticBezierTo(-l * .7, -7, -l, 0)
              ..quadraticBezierTo(-l * .5, 4.5, 0, 0);
            fill(leaf, fade(tone, .26), fade(ink, .66));
          });
        }
      }
    });
    dot(-52, 1, 2.1, fade(gold, .84));
  }

  void confetti() {
    for (int i = 0; i < 10; i++) {
      final x = i.isEven ? -32.0 - i * 3 : 24.0 + i;
      final y = math.sin(i * 2.7) * 16;
      final color = [ink, warm, gold, tone][i % 4];
      at(
        x * (1 - .56 * drift),
        y * (1 - drift) + 8 * drift,
        i * 2.0 + drift,
        () {
          if (i % 3 == 0) {
            dot(0, 0, 1.65, fade(color, .72));
          } else {
            line(
              Path()
                ..moveTo(0, 0)
                ..quadraticBezierTo(-.5, 2, 1.4, 4),
              fade(color, .77),
              1.7,
            );
          }
        },
      );
    }
  }

  void journal() {
    at(-7, 0, -.18, () {
      box(-14, -18, 29, 39, 4, ink, deep);
      box(-12, -16, 26, 35, 3, paper, tone);
    });
    at(0, 0, .095, () {
      box(-16, -19, 34, 41, 5, ink, deep);
      box(-13, -18, 31, 37, 4, Colors.white, mix(paper, tone, .25));
      box(-16, -19, 4, 40, 2, tone, ink);
      for (int i = 0; i < 4; i++) {
        final y = -12.0 + i * 8;
        segment(-19, y, -11, y, deep, 2.6);
        segment(-19, y - .5, -12, y - .5, paper, 1.3);
      }
      fill(
        Path()
          ..moveTo(5, -19)
          ..lineTo(11, -19)
          ..lineTo(11, -10)
          ..lineTo(8, -13)
          ..lineTo(5, -10),
        gold,
        warm,
      );
    });
    at(20 + lateLift * 6, 7 + lateLift * 7, .42 + lateLift * .2, () {
      box(-3, -14, 6, 27, 1.4, gold, warm);
      segment(-2, -11, -2, 12, paper, .8);
      box(-3, -14, 6, 3, 1.3, ink, deep);
      fill(
        Path()
          ..moveTo(-3, 13)
          ..lineTo(3, 13)
          ..lineTo(0, 19),
        paper,
        gold,
      );
      dot(0, 18, 1, deep);
    });
  }

  void calendar() {
    at(0, 1, .09, () {
      box(-21, -17, 42, 36, 5, ink, deep);
      box(-20, -17, 40, 33, 4, Colors.white, paper);
      box(-20, -17, 40, 9, 3, tone, ink);
      for (final x in [-11.0, 11.0]) {
        segment(x, -21, x, -13, deep, 4);
        segment(x - .5, -21, x - .5, -13, gold, 2.6);
      }
      for (int i = 0; i < 8; i++) {
        final x = (i % 4) * 8.5 - 13, y = (i ~/ 4) * 9.0 - 1;
        if (i == 6) {
          dot(x, y, 5 - lateLift * 3, warm);
          glint(x, y, 3.2, paper);
        } else {
          box(x - 2, y - 2, 4, 4, 1.2, tone);
        }
      }
    });
  }

  void instrument({required bool compass}) {
    if (!compass) {
      for (final s in [-1.0, 1.0]) {
        segment(s * 9, 14, s * 13, 20, deep, 3.2);
        at(s * 14, -14, s * .74 + drift * .24, () {
          box(-8, -5, 16, 8, 4, gold, warm);
          segment(-7, 2, 7, 2, deep, 1.4);
        });
      }
    } else {
      c.drawCircle(const Offset(0, -19), 4, stroke(gold, 2.3));
    }
    orb(0, 1, 20, tone, deep);
    orb(0, -.2, 18.8, compass ? gold : ink, compass ? warm : deep);
    orb(0, 0, 16.9, paper, Colors.white);
    for (int i = 0; i < 12; i++) {
      at(0, 0, i * math.pi / 6, () {
        segment(
          0,
          -14,
          0,
          i % 3 == 0 ? -11 : -13,
          i % 3 == 0 ? deep : tone,
          i % 3 == 0 ? 1.7 : .9,
        );
      });
    }
    if (compass) {
      at(0, 0, .68 - 2.5 * lateLift, () {
        fill(
          Path()
            ..moveTo(0, -16)
            ..lineTo(-5, 0)
            ..lineTo(0, 16)
            ..lineTo(5, 0),
          warm,
          ink,
        );
        fill(
          Path()
            ..moveTo(0, -16)
            ..lineTo(5, 0)
            ..lineTo(0, 0),
          warm,
        );
        fill(
          Path()
            ..moveTo(0, 16)
            ..lineTo(5, 0)
            ..lineTo(0, 0),
          deep,
        );
      });
    } else {
      segment(0, 0, -5, -5, deep, 2.2);
      at(0, 0, 1.26 - 2.0 * lateLift, () {
        segment(0, 0, 0, -11, ink, 1.9);
      });
    }
    dot(0, 0, 2.7, deep);
    dot(0, 0, 1.4, gold);
  }

  void glass() {
    for (final x in [-14.0, 14.0]) {
      segment(x, -18, x, 18, deep, 2);
      segment(x - .5, -18, x - .5, 18, tone, 1);
    }
    for (final top in [true, false]) {
      at(0, 0, top ? 0 : math.pi, () {
        final glass = Path()
          ..moveTo(-11, -17)
          ..cubicTo(-11, -5, -4, -5, -1, 0)
          ..lineTo(1, 0)
          ..cubicTo(4, -5, 11, -5, 11, -17)
          ..close();
        fill(glass, Colors.white, mix(ink, paper, .33));
        line(glass, tone);
        final sand = Path()
          ..moveTo(-12, -17)
          ..lineTo(12, -17)
          ..lineTo(12, -9)
          ..quadraticBezierTo(0, top ? -7 - drift * 5 : -1 - drift * 4, -12, -9)
          ..close();
        c.save();
        c.clipPath(glass);
        fill(sand, gold, warm);
        c.restore();
        box(-18, -21, 36, 5, 2.4, tone, deep);
        segment(-15, -20, 15, -20, paper, .75);
      });
    }
    segment(0, -1, 0, 10, gold, 1.2);
    dot(0, 3 + t * 7, 1.2, warm);
  }

  void map() {
    for (int i = 0; i < 3; i++) {
      final x = -23 + i * 15.0,
          y = i == 1 ? -11.0 : -6.0,
          sign = i == 1 ? 1.0 : -1.0;
      at(x, y, 0, () {
        final panel = Path()
          ..moveTo(0, 0)
          ..lineTo(15, sign * 5)
          ..lineTo(15, sign * 5 + 28)
          ..lineTo(0, 28)
          ..close();
        fill(panel, i == 1 ? tone : paper, i == 1 ? ink : tone);
        line(panel, paper, .8);
        for (final j in [8, 18]) {
          segment(1, j + sign, 14, j + sign * 5, paper);
        }
      });
    }
    at(6, -11 - lateLift * 8, 0, () {
      final pin = Path()
        ..moveTo(0, 17)
        ..cubicTo(-3, 12, -11, 6, -11, 0)
        ..arcToPoint(const Offset(11, 0), radius: const Radius.circular(11))
        ..cubicTo(11, 6, 3, 12, 0, 17);
      fill(pin, warm, mix(warm, deep, .3));
      dot(0, 0, 4.6, paper);
    });
  }

  void plane() {
    final approach = Path()
      ..moveTo(-78, 3)
      ..cubicTo(-29, 29, -25, -13, -43, -3)
      ..cubicTo(-52, 6, -21, 15, 2, 0);
    final trail = approach.computeMetrics().first;
    for (double x = 1; x < trail.length * (1 - drift); x += 6) {
      line(trail.extractPath(x, x + 3), fade(ink, .75), 1.35);
    }
    at(-34 * drift, 12 * drift, -.15 + drift * .2, () {
      fill(
        Path()
          ..moveTo(-22, -7)
          ..lineTo(26, -17)
          ..lineTo(6, 19)
          ..lineTo(-5, 3),
        Colors.white,
        tone,
      );
      fill(
        Path()
          ..moveTo(-5, 3)
          ..lineTo(-12, 15)
          ..lineTo(-10, -1)
          ..lineTo(26, -17),
        deep,
        ink,
      );
      fill(
        Path()
          ..moveTo(-5, 3)
          ..lineTo(0, 10)
          ..lineTo(-12, 15),
        warm,
        gold,
      );
      line(
        Path()
          ..moveTo(-22, -7)
          ..lineTo(26, -17)
          ..lineTo(6, 19),
        tone,
        .8,
      );
    });
  }

  void photo() {
    at(-8, 0, -.27, () {
      box(-15, -17, 30, 37, 2, tone, deep);
      box(-12, -14, 24, 25, 1, gold, warm);
    });
    at(4, 0, .18 + lateLift * .18, () {
      box(-17, -18, 35, 40, 2, deep);
      box(-17, -19, 35, 39, 2, Colors.white, paper);
      box(-14, -16, 29, 27, 1, tone, Colors.white);
      dot(5, -8, 5, gold);
      fill(
        Path()
          ..moveTo(-14, 6)
          ..lineTo(-4, -6)
          ..lineTo(8, 11)
          ..lineTo(-14, 11),
        tone,
        ink,
      );
      fill(
        Path()
          ..moveTo(-13, 11)
          ..lineTo(8, -2)
          ..lineTo(15, 5)
          ..lineTo(15, 11),
        ink,
        deep,
      );
      box(-7, -21, 15, 5, 1, fade(gold, .83));
    });
  }

  void sun() {
    at(0, -2 + drift * 8, -.21, () {
      glow(0, 0, 74, 55, fade(gold, .41));
      for (int i = 0; i < 12; i++) {
        at(0, 0, math.pi / 6 * i + drift * .35, () {
          segment(0, 17, 0, 21, i.isEven ? warm : gold, 2.4);
        });
      }
      orb(0, 0, 14, paper, gold);
      dot(-5, -2, 1.35, deep);
      dot(5, -2, 1.35, deep);
      line(
        Path()
          ..moveTo(-4, 4)
          ..quadraticBezierTo(0, 8, 4, 4),
        deep,
        1.45,
      );
    });
    at(-16 + drift * 8, 11, 0, () {
      orb(-9, 1, 6, Colors.white, tone);
      orb(0, -3, 9, Colors.white, tone);
      orb(9, 2, 6, Colors.white, tone);
      box(-15, 1, 30, 7, 3, Colors.white, tone);
    });
  }

  void camera() {
    at(0, 1, .08, () {
      box(-18, -16, 8, 5, 2, warm);
      box(-8, -19, 18, 8, 2, ink, deep);
      box(-22, -13, 44, 30, 5, tone, deep);
      box(-22, -10, 44, 6, 1, Colors.white, paper);
      orb(1, 3, 13, paper, ink);
      orb(1, 3, 10, ink, deep);
      orb(1, 3, 6, deep, tone);
      dot(-1, 0, 2.2, paper);
      dot(16, -7, 2, warm);
      glint(13, -12, 4 + gleam * 6, Colors.white);
    });
  }

  void ticket() {
    at(0, 0, .19, () {
      box(-19, -14, 43, 28, 4, ink, deep);
      box(9, -14, 8, 28, 1, tone, ink);
    });
    at(0, 0, -.18, () {
      box(-23, -14, 46, 28, 4, Colors.white, paper);
      box(8, -14, 15, 28, 3, gold, warm);
      for (double y = -11; y < 12; y += 4) {
        segment(8, y, 8, y + 1.3, deep);
      }
      glint(15, 0, 5, paper);
      segment(-16, 10, 0, 10, tone, 1.5);
    });
  }

  void heart(double x, double y, double scale, double angle, Color a, Color b) {
    at(x, y, angle, () {
      c.scale(scale);
      final h = Path()
        ..moveTo(0, 17)
        ..cubicTo(-28, 0, -14, -19, 0, -8)
        ..cubicTo(14, -19, 28, 0, 0, 17);
      fill(h, a, b);
      fill(
        Path()
          ..moveTo(0, 17)
          ..lineTo(0, -8)
          ..cubicTo(14, -19, 28, 0, 0, 17),
        fade(deep, .16),
      );
      line(
        Path()
          ..moveTo(-11, -5)
          ..quadraticBezierTo(-9, -9, -6, -8),
        fade(paper, .65),
        1.6,
      );
    });
  }

  void hearts() {
    heart(8, -6, 1, .3 + drift, tone, ink);
    heart(-7, -1 - 6 * gleam, 1.22 - .34 * lateLift, -.26, gold, warm);
    heart(15, 11, .43, .22, warm, gold);
  }

  void lifeRing() {
    at(0, 0, .23 - drift * .9, () {
      c.drawCircle(Offset.zero, 21, stroke(ink, 1.5));
      c.drawCircle(const Offset(0, 1), 14, stroke(deep, 10));
      c.drawCircle(Offset.zero, 14, stroke(paper, 10));
      for (int i = 0; i < 4; i++) {
        c.rotate(math.pi / 2);
        c.drawArc(
          const Rect.fromLTWH(-14, -14, 28, 28),
          -.32,
          .64,
          false,
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = 10
            ..color = warm,
        );
        segment(0, -19, 0, -21, ink, 2);
        segment(0, -10, 0, -18, fade(Colors.white, .3), 1.1);
      }
    });
  }

  void letter() {
    fill(
      Path()
        ..moveTo(-22, -5)
        ..lineTo(0, -22)
        ..lineTo(22, -5)
        ..lineTo(22, 17)
        ..lineTo(-22, 17),
      ink,
      deep,
    );
    at(0, 11 * drift, -.098, () {
      box(-16, -16, 32, 27, 2, Colors.white, paper);
      for (int i = 0; i < 3; i++) {
        segment(-11, -10 + i * 4, 10 - i * 3, -10 + i * 4, tone);
      }
    });
    fill(
      Path()
        ..moveTo(-22, -5)
        ..lineTo(0, 8)
        ..lineTo(22, -5)
        ..lineTo(22, 19)
        ..lineTo(-22, 19),
      tone,
      ink,
    );
    fill(
      Path()
        ..moveTo(-22, 19)
        ..lineTo(0, 2)
        ..lineTo(22, 19),
      Colors.white,
      tone,
    );
    heart(0, 5, .48, .055, gold, warm);
  }

  void chat() {
    box(-22, -17, 35, 24, 9, tone, ink);
    fill(
      Path()
        ..moveTo(-10, 5)
        ..lineTo(-18, 11)
        ..lineTo(-17, 0),
      ink,
    );
    heart(-7, -6, .45, 0, paper, gold);
    at(0, lateLift * 7, 0, () {
      box(-8, -4, 33, 21, 9, paper, Colors.white);
      fill(
        Path()
          ..moveTo(16, 16)
          ..lineTo(22, 21)
          ..lineTo(21, 12),
        paper,
      );
      for (int i = 0; i < 3; i++) {
        dot(2 + 6.0 * i, 7 + gleam * 2 * math.sin(t * 10 + i), 1.7, ink);
      }
    });
  }

  void cake() {
    box(-23, 17, 46, 4, 2, ink, deep);
    box(-18, -3, 36, 20, 4, gold, warm);
    box(-18, 8, 36, 3, 1, paper);
    box(-19, -6, 38, 9, 4, Colors.white, paper);
    for (int i = 0; i < 6; i++) {
      dot(-15 + i * 6.0, i.isEven ? 2 : 0, 3.25, paper);
    }
    for (final x in [-10.0, 0.0, 10.0]) {
      box(x - 1.8, -14, 3.6, 9, 1, x == 0 ? warm : tone, ink);
      at(x, -18, .38 * gleam, () {
        glow(0, 0, 15, 15, fade(gold, .6));
        fill(
          Path()
            ..moveTo(0, -5)
            ..cubicTo(-10, 7, 9, 3, 0, -5),
          gold,
          warm,
        );
      });
    }
  }

  void parcel({required bool bag}) {
    if (bag) {
      line(
        Path()
          ..moveTo(-9, -5)
          ..cubicTo(-9, -26, 9, -26, 9, -5),
        ink,
        3,
      );
      fill(
        Path()
          ..moveTo(14, -10)
          ..lineTo(19, -8)
          ..lineTo(23, 17)
          ..lineTo(14, 20),
        tone,
        deep,
      );
      fill(
        Path()
          ..moveTo(-17, -10)
          ..lineTo(14, -10)
          ..lineTo(17, 20)
          ..lineTo(-21, 20),
        tone,
        ink,
      );
      heart(-2, 3, .57, -.12, paper, gold);
      return;
    }
    box(-19, -6, 38, 26, 2, ink, deep);
    box(-3, -6, 6, 26, 1, warm, gold);
    at(0, -5 - lateLift * 6, -.05 - .18 * drift, () {
      for (final sign in [-1.0, 1.0]) {
        line(
          Path()
            ..moveTo(0, -4)
            ..cubicTo(9 * sign, -24, 22 * sign, -7, 0, -4),
          gold,
          3.5,
        );
      }
      box(-22, -6, 44, 9, 2, tone, ink);
      box(-3, -6, 6, 9, 1, gold, warm);
      dot(0, -7, 4, warm);
    });
  }

  void lock() {
    at(0, lateLift * -5, 0, () {
      line(
        Path()
          ..moveTo(-10, 0)
          ..lineTo(-10, -10)
          ..arcToPoint(const Offset(10, -10), radius: const Radius.circular(10))
          ..lineTo(10, 0),
        deep,
        5,
      );
      line(
        Path()
          ..moveTo(-11, 0)
          ..lineTo(-11, -10)
          ..arcToPoint(const Offset(9, -10), radius: const Radius.circular(10)),
        tone,
        2,
      );
    });
    box(-17, -5, 34, 25, 6, tone, deep);
    dot(0, 4, 4, gold);
    box(-2, 4, 4, 10, 1.4, gold, paper);
  }

  void folder() {
    box(-21, -17, 18, 12, 3, gold, warm);
    box(-21, -12, 42, 31, 4, gold, warm);
    at(0, lateLift * 10, .15, () {
      box(-15, -17, 31, 29, 2, Colors.white, paper);
      for (int i = 0; i < 3; i++) {
        segment(-10, -11.0 + i * 4, 8 - i * 2.0, -11.0 + i * 4, tone);
      }
    });
    fill(
      Path()
        ..moveTo(-23, -3)
        ..lineTo(24, -3)
        ..lineTo(20, 19)
        ..lineTo(-20, 19),
      tone,
      ink,
    );
    box(-8, 3, 16, 4, 2, paper);
  }
}
