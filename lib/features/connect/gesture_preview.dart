import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:onespace/l10n/phrases.dart';
import 'package:onespace/theme/space_icon.dart';

/// A single action opens the gesture picker. A tap on the artwork never
/// sends a message. Solo accounts see how gestures become available.
class GesturePreview extends StatefulWidget {
  const GesturePreview({super.key, required this.paired, required this.onTap});
  final bool paired;
  final VoidCallback onTap;

  @override
  State<GesturePreview> createState() => _GesturePreviewState();
}

class _GesturePreviewState extends State<GesturePreview> {
  bool _pressed = false;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final ar = OneSpacePhrases.arabic;
    final c = theme.colorScheme;
    final quiet =
        MediaQuery.disableAnimationsOf(context) ||
        MediaQuery.accessibleNavigationOf(context) ||
        MediaQuery.highContrastOf(context);
    return Semantics(
      button: true,
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: BorderRadius.circular(20),
          onTap: widget.onTap,
          onHighlightChanged: (down) {
            if (mounted && down != _pressed) setState(() => _pressed = down);
          },
          child: LayoutBuilder(
            builder: (context, constraints) {
              final compact =
                  constraints.maxWidth < 310 ||
                  MediaQuery.textScalerOf(context).scale(16) > 22;
              final art = ExcludeSemantics(
                child: RepaintBoundary(
                  child: AnimatedScale(
                    duration: quiet
                        ? Duration.zero
                        : Duration(milliseconds: _pressed ? 96 : 290),
                    curve: _pressed ? Curves.easeOut : Curves.easeOutBack,
                    scale: _pressed && !quiet ? .93 : 1,
                    child: TweenAnimationBuilder<double>(
                      key: ValueKey(quiet),
                      tween: Tween(begin: quiet ? 1.0 : 0.0, end: 1.0),
                      duration: quiet
                          ? Duration.zero
                          : const Duration(milliseconds: 720),
                      builder: (context, progress, _) => CustomPaint(
                        size: compact
                            ? const Size(76, 64)
                            : const Size(133, 112),
                        painter: _BalloonPair(
                          c,
                          progress,
                          Directionality.of(context) == TextDirection.rtl,
                        ),
                      ),
                    ),
                  ),
                ),
              );
              final labels = Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    tt('A little love'),
                    style: theme.textTheme.headlineSmall?.copyWith(
                      fontFamily: ar ? null : 'Editorial',
                      fontSize: 26,
                      height: 1.16,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: 7),
                  Row(
                    children: [
                      Flexible(
                        child: Text(
                          widget.paired
                              ? (ar ? 'اختر لفتة حب' : 'Choose a gesture')
                              : tt('Connect your partner to send a gesture.'),
                          style: theme.textTheme.titleSmall?.copyWith(
                            color: c.primary,
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      SpaceIcon(
                        Icons.arrow_forward_rounded,
                        color: c.primary,
                        size: 20,
                      ),
                    ],
                  ),
                ],
              );
              return Padding(
                padding: const EdgeInsets.symmetric(vertical: 9),
                child: Row(
                  children: [
                    Expanded(child: labels),
                    const SizedBox(width: 6),
                    art,
                  ],
                ),
              );
            },
          ),
        ),
      ),
    );
  }
}

/// Two foil balloons. Each string is drawn from its knot at the current
/// position and angle, so it stays attached through the entire lift.
class _BalloonPair extends CustomPainter {
  const _BalloonPair(this.colors, this.t, this.rtl);
  final ColorScheme colors;
  final double t;
  final bool rtl;

  static final Path _heart = Path()
    ..moveTo(0, -17)
    ..cubicTo(10, -35, 33, -29, 33, -10)
    ..cubicTo(33, 6, 13, 21, 2, 29)
    ..quadraticBezierTo(0, 30, -2, 29)
    ..cubicTo(-13, 21, -33, 6, -33, -10)
    ..cubicTo(-33, -29, -10, -35, 0, -17)
    ..close();
  static final Path _knot = Path()
    ..moveTo(0, 28)
    ..lineTo(-4, 34)
    ..quadraticBezierTo(1, 36, 4, 34)
    ..close();
  static const _ivory = Color(0xfffff3d7);
  static const _plum = Color(0xff441137);

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;
    canvas.save();
    canvas.scale(size.width / 133, size.height / 112);
    if (rtl) {
      canvas.translate(133, 0);
      canvas.scale(-1, 1);
    }
    final dark = colors.brightness == Brightness.dark;
    final theme = colors.primary;
    final mono = theme.r == theme.g && theme.g == theme.b;
    final berry = mono
        ? colors.onSurface
        : Color.lerp(const Color(0xfff04169), colors.tertiary, .12)!;
    final gold = mono
        ? theme
        : dark
        ? const Color(0xffffce83)
        : const Color(0xffb77324);
    final rim = mono ? Colors.black : _plum;
    final light = mono ? Colors.white : _ivory;
    final paint = Paint();
    const halo = Rect.fromLTWH(0, 0, 133, 110);
    canvas.drawOval(
      halo,
      paint
        ..shader = RadialGradient(
          center: const Alignment(0, -.1),
          colors: [
            berry.withValues(alpha: dark ? .22 : .17),
            theme.withValues(alpha: 0),
          ],
        ).createShader(halo),
    );
    final line = Paint()
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round;

    void balloon(
      double x,
      double y,
      double angle,
      double scale,
      Color dye,
      bool front,
    ) {
      final neck = Offset(
        x - 32 * scale * math.sin(angle),
        y + 32 * scale * math.cos(angle),
      );
      final bend = front ? -1 : 1;
      final string = Path()
        ..moveTo(neck.dx, neck.dy)
        ..cubicTo(neck.dx + bend * 6, neck.dy + 9, 68 + bend * 3, 87, 67, 94)
        ..quadraticBezierTo(67 - bend * 5, 101, 65 - bend * 11, 105);
      canvas.drawPath(
        string,
        line
          ..color = gold
          ..strokeWidth = 1.1,
      );
      canvas.save();
      canvas.translate(x, y);
      canvas.rotate(angle);
      canvas.scale(scale);
      final shade = Color.lerp(dye, rim, .55)!;
      final satin = Color.lerp(dye, light, .56)!;
      canvas.drawPath(_knot, Paint()..color = shade);
      canvas.drawLine(
        const Offset(-2, 31),
        const Offset(2, 31),
        line
          ..color = gold
          ..strokeWidth = 1.7,
      );
      canvas.drawShadow(_heart, rim.withValues(alpha: .55), 2.8, false);
      // Reflected light wraps around the turned edge. The two lobes
      // receive distinct highlights, like curved surfaces facing a window.
      const bounds = Rect.fromLTRB(-33, -28, 33, 30);
      canvas.drawPath(
        _heart,
        paint
          ..shader = RadialGradient(
            center: const Alignment(-.30, -.48),
            radius: .79,
            colors: [satin, dye, shade, Color.lerp(satin, dye, .34)!],
            stops: const [0, .52, .86, 1],
          ).createShader(bounds),
      );
      canvas.drawPath(
        _heart,
        line
          ..strokeWidth = .85
          ..color = shade.withValues(alpha: .62),
      );
      canvas.save();
      canvas.clipPath(_heart);
      const sheen = Rect.fromLTWH(1, -33, 40, 38);
      canvas.drawOval(
        sheen,
        paint
          ..shader = RadialGradient(
            colors: [satin.withValues(alpha: .87), satin.withValues(alpha: 0)],
          ).createShader(sheen),
      );
      final reflected = Path()
        ..moveTo(-28, -9)
        ..cubicTo(-29, -20, -18, -27, -10, -23)
        ..quadraticBezierTo(-9, -20, -15, -19)
        ..quadraticBezierTo(-23, -17, -25, -8)
        ..quadraticBezierTo(-27, -5, -28, -9);
      canvas.drawPath(
        reflected,
        Paint()..color = Colors.white.withValues(alpha: .72),
      );
      canvas.drawPath(
        Path()
          ..moveTo(6, -17)
          ..quadraticBezierTo(14, -27, 23, -21),
        line
          ..strokeWidth = 1.8
          ..color = Colors.white60,
      );
      canvas.drawPath(
        Path()
          ..moveTo(29, -10)
          ..quadraticBezierTo(30, 2, 16, 12),
        line
          ..strokeWidth = 1.3
          ..color = light.withValues(alpha: .54),
      );
      canvas.drawCircle(
        const Offset(-24, -3),
        1.7,
        Paint()..color = Colors.white70,
      );
      canvas.restore();
      canvas.restore();
    }

    final rear = Curves.easeOutBack.transform((t / .86).clamp(0.0, 1.0));
    final front = Curves.easeOutBack.transform(
      ((t - .09) / .91).clamp(0.0, 1.0),
    );
    balloon(
      80 + 8 * rear,
      51 - 18 * rear,
      .16 + .14 * rear,
      .75 + .07 * rear,
      theme,
      false,
    );
    balloon(
      59 - 11 * front,
      63 - 14 * front,
      -.06 - .17 * front,
      .84 + .17 * front,
      berry,
      true,
    );
    final bow = Path()
      ..moveTo(67, 94)
      ..cubicTo(51, 91, 55, 82, 67, 94)
      ..cubicTo(81, 81, 81, 93, 67, 94);
    canvas.drawPath(
      bow,
      line
        ..color = gold
        ..strokeWidth = 1.6,
    );
    canvas.drawCircle(const Offset(67, 94), 2, Paint()..color = gold);
    for (final (x, y, r, delay) in const [
      (29.0, 12.0, 5.5, .16),
      (112.0, 67.0, 6.0, .42),
      (24.0, 81.0, 3.4, .58),
    ]) {
      final lightUp = Curves.easeOutBack.transform(
        ((t - delay) / .36).clamp(0.0, 1.0),
      );
      final radius = r * lightUp;
      final glint = Path()..moveTo(x, y - radius);
      for (final (dx, dy) in const [
        (.75, 0.0),
        (0.0, 1.0),
        (-.75, 0.0),
        (0.0, -1.0),
      ]) {
        glint.quadraticBezierTo(x, y, x + radius * dx, y + radius * dy);
      }
      canvas.drawPath(glint, Paint()..color = gold);
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(_BalloonPair old) =>
      old.colors != colors || old.t != t || old.rtl != rtl;
}
