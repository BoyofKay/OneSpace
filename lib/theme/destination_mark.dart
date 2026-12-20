import 'package:onespace/theme/art_material.dart';
import 'package:material_ui/material_ui.dart';

import 'space_icon.dart';

/// Small paper objects for the two destination shelves. Each retains its
/// original monochrome symbol for people using high contrast.
enum DestinationArt {
  calendar(Icons.calendar_month_outlined),
  lists(Icons.checklist_rounded),
  reminders(Icons.alarm_outlined),
  activities(Icons.hub_outlined),
  trips(Icons.flight_takeoff_outlined),
  occasions(Icons.card_giftcard_outlined),
  experiences(Icons.theaters_outlined),
  checkIns(Icons.history_rounded),
  scrapbook(Icons.auto_stories_outlined),
  selfie(Icons.photo_camera_front_outlined);

  const DestinationArt(this.symbol);
  final IconData symbol;
}

class DestinationMark extends StatelessWidget {
  const DestinationMark(this.art, {super.key, this.size = 48});
  final DestinationArt art;
  final double size;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    // Use a little pigment alongside the theme so warm and cool pieces
    // remain distinguishable even when the user picks a monochrome palette.
    final color = switch (art) {
      DestinationArt.calendar ||
      DestinationArt.occasions ||
      DestinationArt.checkIns => scheme.primary,
      DestinationArt.activities || DestinationArt.experiences => Color.lerp(
        scheme.secondary,
        const Color(0xff8057ae),
        .60,
      )!,
      DestinationArt.lists || DestinationArt.scrapbook => Color.lerp(
        scheme.tertiary,
        const Color(0xffdb873c),
        .65,
      )!,
      _ => Color.lerp(scheme.secondary, const Color(0xff29978e), .55)!,
    };
    return ExcludeSemantics(
      child: SizedBox.square(
        dimension: size,
        child: MediaQuery.highContrastOf(context)
            ? Center(
                child: SpaceIcon(art.symbol, size: 25, color: scheme.onSurface),
              )
            : CustomPaint(painter: _CutPaper(art, color)),
      ),
    );
  }
}

class _CutPaper extends CustomPainter {
  const _CutPaper(this.art, this.color);
  final DestinationArt art;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.save();
    canvas.scale(size.width / 48);
    canvas.translate(24, 24);
    const cream = Color(0xfffff8ed);
    const gold = Color(0xffffbf65);
    final ink = Color.lerp(color, const Color(0xff151329), .63)!;
    final tint = Color.lerp(color, cream, .56)!;
    void box(double x, double y, double w, double h, Color c, [double r = 3]) =>
        ArtMaterial.panel(canvas, Rect.fromLTWH(x, y, w, h), r, c);
    void dot(double x, double y, double radius, Color c) =>
        ArtMaterial.bead(canvas, Offset(x, y), radius, c);
    void shape(Color c, List<double> points) {
      final p = Path()..moveTo(points[0], points[1]);
      for (int i = 2; i < points.length; i += 2) {
        p.lineTo(points[i], points[i + 1]);
      }
      canvas.drawPath(p..close(), ArtMaterial.paper(p.getBounds(), c));
    }

    void check(double x, double y, Color c) {
      canvas.drawPath(
        Path()
          ..moveTo(x - 3, y)
          ..relativeLineTo(2, 2)
          ..relativeLineTo(5, -5),
        Paint()
          ..color = c
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2.2
          ..strokeJoin = StrokeJoin.round
          ..strokeCap = StrokeCap.round,
      );
    }

    ArtMaterial.shadow(canvas, const Rect.fromLTWH(-22, 13, 44, 10), ink);
    switch (art) {
      case DestinationArt.calendar:
        canvas.rotate(-.08);
        box(-18, -15, 36, 33, color, 5);
        box(-17, -7, 34, 23, cream);
        for (final x in [-10.0, 10.0]) {
          dot(x, -12, 2.6, ink);
          box(x - 1.4, -19, 2.8, 8, gold);
          box(x - .8, -18.6, .7, 6, cream);
        }
        for (final y in [0.0, 9.0]) {
          for (final x in [-10.0, 0.0, 10.0]) {
            box(x - 2.5, y - 2.5, 5, 5, tint, 1);
          }
        }
        dot(0, 9, 4.3, color);
        canvas.save();
        canvas.translate(0, 9);
        canvas.scale(.67);
        check(-.3, .15, cream);
        canvas.restore();
      case DestinationArt.lists:
        canvas.rotate(.13);
        box(-15, -17, 30, 36, ink);
        box(-13, -15, 26, 31, cream);
        box(-7, -20, 14, 8, color);
        box(-3, -17, 6, 1.5, gold);
        for (final y in [-6.0, 2.0, 10.0]) {
          box(-1, y - 1.3, 11, 2.6, tint);
          if (y == 10) {
            dot(-7, y, 2.6, gold);
          } else {
            check(-7, y, color);
          }
        }
      case DestinationArt.reminders:
        canvas.rotate(-.13);
        dot(-12, -11, 8, color);
        dot(12, -11, 8, color);
        box(-12, 12, 5, 8, ink);
        box(7, 12, 5, 8, ink);
        dot(0, 2, 17, ink);
        dot(0, 2, 14, cream);
        canvas.save();
        canvas.translate(0, 2);
        for (int i = 0; i < 12; i++) {
          box(-.6, -12.7, 1.2, i % 3 == 0 ? 2.9 : 1.6, ink);
          canvas.rotate(3.141592653589793 / 6);
        }
        canvas.restore();
        box(-1.5, -8, 3, 12, color);
        box(-1.5, 1, 10, 3, color);
        dot(0, 2, 3, gold);
      case DestinationArt.activities:
        // A compass needle matches the illustration in the activity editor.
        canvas.rotate(.09);
        dot(0, -16, 5, ink);
        dot(0, -16, 2.6, gold);
        dot(0, 1, 18, ink);
        dot(0, 1, 16.2, gold);
        dot(0, 1, 14.8, cream);
        for (final v in [-11.6, 11.6]) {
          dot(0, 1 + v, 1.3, color);
          dot(v, 1, 1.3, color);
        }
        shape(color, [-3, -2, 9, -9, 3, 4]);
        shape(ink, [-3, -2, -9, 11, 3, 4]);
        dot(0, 1, 2.6, gold);
      case DestinationArt.trips:
        canvas.rotate(-.14);
        box(-8, -19, 16, 11, ink);
        box(-5, -16, 10, 7, tint);
        box(-13, 13, 5, 6, ink);
        box(8, 13, 5, 6, ink);
        box(-19, -11, 38, 27, color, 5);
        box(-12, -11, 4, 27, ink);
        box(8, -11, 4, 27, ink);
        canvas.rotate(.4);
        box(-7, -6, 13, 9, cream, 1);
        box(-5, 0, 7, 1, tint);
        box(-5, -4, 2, 2, ink);
        dot(1, -2, 2.5, gold);
      case DestinationArt.occasions:
        canvas.rotate(.1);
        for (final x in [-7.0, 7.0]) {
          dot(x, -12, 7, gold);
          dot(x, -12, 3, ink);
        }
        box(-16, -6, 32, 24, color);
        box(-16, -5, 32, 8, ink);
        box(-19, -8, 38, 8, tint);
        box(-3, -10, 6, 28, gold, 1);
        box(-1.9, -7, 1.2, 24, cream, 1);
        dot(0, -9, 4, gold);
      case DestinationArt.experiences:
        // A hinged film slate.
        canvas.rotate(-.1);
        box(-18, -7, 36, 25, ink);
        shape(gold, [-5, -1, 7, 6, -5, 13]);
        canvas.translate(-18, -7);
        canvas.rotate(-.21);
        box(0, -8, 36, 8, color, 2);
        for (final x in [2.0, 13.0, 24.0]) {
          shape(cream, [x, 0, x + 5, -8, x + 10, -8, x + 5, 0]);
        }
      case DestinationArt.checkIns:
        canvas.rotate(-.1);
        box(-19, -15, 38, 29, color, 10);
        shape(color, [-12, 9, -13, 21, 0, 13]);
        dot(-6, -5, 2, cream);
        dot(6, -5, 2, cream);
        canvas.drawPath(
          Path()
            ..moveTo(-7, 2)
            ..quadraticBezierTo(0, 11, 7, 2),
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = 2.6
            ..strokeCap = StrokeCap.round
            ..color = gold,
        );
      case DestinationArt.scrapbook:
        canvas.rotate(.13);
        box(-16, -18, 32, 37, ink, 4);
        box(-15, -16, 30, 33, cream);
        box(-16, -18, 32, 33, color);
        for (final y in [-12.0, -3.0, 6.0]) {
          box(-19, y, 7, 3, ink);
        }
        canvas.rotate(-.24);
        box(-7, -12, 20, 21, cream, 1);
        box(-5, -10, 16, 14, tint, 1);
        dot(6, -6, 3, gold);
        shape(ink, [-5, 4, -5, 0, 0, -5, 9, 4]);
      case DestinationArt.selfie:
        canvas.rotate(-.1);
        box(-12, -16, 16, 9, ink);
        box(-20, -11, 40, 27, color, 6);
        box(-19, -11, 38, 10, tint);
        dot(1, 3, 12, cream);
        dot(1, 3, 9, ink);
        dot(1, 3, 6.5, color);
        dot(1, 3, 4.6, ink);
        dot(4, 0, 2.4, cream);
        dot(-3, 5, 1, tint);
        dot(14, -6, 2.6, gold);
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(_CutPaper oldDelegate) =>
      oldDelegate.art != art || oldDelegate.color != color;
}
