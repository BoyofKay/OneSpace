import 'package:material_ui/material_ui.dart';
import 'package:onespace/l10n/phrases.dart';
import 'package:onespace/theme/space_icon.dart';

/// A single action opens the gesture picker. A tap on the artwork never
/// sends a message. Solo accounts see how gestures become available.
class GesturePreview extends StatelessWidget {
  const GesturePreview({super.key, required this.paired, required this.onTap});
  final bool paired;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final ar = OneSpacePhrases.arabic;
    final c = theme.colorScheme;
    final quiet =
        MediaQuery.disableAnimationsOf(context) ||
        MediaQuery.accessibleNavigationOf(context);
    return Semantics(
      button: true,
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: BorderRadius.circular(20),
          onTap: onTap,
          child: LayoutBuilder(
            builder: (context, constraints) {
              final compact =
                  constraints.maxWidth < 310 ||
                  MediaQuery.textScalerOf(context).scale(16) > 22;
              final art = ExcludeSemantics(
                child: TweenAnimationBuilder<double>(
                  tween: Tween(begin: quiet ? 1.0 : 0.0, end: 1.0),
                  duration: quiet
                      ? Duration.zero
                      : const Duration(milliseconds: 750),
                  curve: Curves.easeOutCubic,
                  builder: (context, progress, _) => CustomPaint(
                    size: compact ? const Size(76, 64) : const Size(133, 112),
                    painter: _LoveNotes(c, progress, ar),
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
                          paired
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

/// Folded paper hearts, one lifted from the other. The center folds use
/// the active theme ink and the paper palette from Letters.
class _LoveNotes extends CustomPainter {
  const _LoveNotes(this.c, this.t, this.rtl);
  final ColorScheme c;
  final double t;
  final bool rtl;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.save();
    canvas.scale(size.width / 133, size.height / 112);
    if (rtl) {
      canvas.translate(133, 0);
      canvas.scale(-1, 1);
    }
    final p = Paint();
    final tint = Color.lerp(c.tertiary, const Color(0xffeb6c7f), .72)!;
    canvas.drawCircle(
      const Offset(69, 55),
      51,
      p..color = tint.withValues(alpha: .1),
    );
    canvas.drawCircle(
      const Offset(70, 57),
      44,
      p..color = c.primary.withValues(alpha: .06),
    );
    void heart(double x, double y, double angle, double scale, Color ink) {
      canvas.save();
      canvas.translate(x, y);
      canvas.rotate(angle);
      canvas.scale(scale);
      final half = Path()
        ..moveTo(0, -17)
        ..cubicTo(16, -45, 53, -15, 29, 11)
        ..quadraticBezierTo(21, 20, 0, 35)
        ..close();
      for (final side in [1.0, -1.0]) {
        canvas.scale(side, 1);
        canvas.drawShadow(half, c.shadow.withValues(alpha: .4), 3, false);
        canvas.drawPath(
          half,
          p
            ..color = side == 1
                ? ink
                : Color.lerp(ink, const Color(0xfffff7de), .46)!,
        );
      }
      canvas.restore();
    }

    heart(82 + t * 5, 52 - t * 9, .34, .82, c.primary);
    heart(53 - t * 4, 61 - t * 2, -.21, .94, tint);
    for (final a in const [Offset(30, 20), Offset(106, 80), Offset(14, 82)]) {
      final r = 4 + 3 * t;
      canvas.drawPath(
        Path()
          ..moveTo(a.dx, a.dy - r)
          ..relativeLineTo(r * .24, r * .76)
          ..relativeLineTo(r * .66, r * .24)
          ..relativeLineTo(-r * .66, r * .24)
          ..relativeLineTo(-r * .24, r * .76)
          ..relativeLineTo(-r * .24, -r * .76)
          ..relativeLineTo(-r * .66, -r * .24)
          ..relativeLineTo(r * .66, -r * .24)
          ..close(),
        p..color = const Color(0xffeca748),
      );
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(_LoveNotes old) =>
      t != old.t || c != old.c || rtl != old.rtl;
}
