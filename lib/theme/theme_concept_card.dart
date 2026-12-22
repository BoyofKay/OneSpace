import 'package:onespace/theme/space_icon.dart';

import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import 'onespace_appearance.dart';
import '../l10n/onespace_strings.dart';

/// A shared illustration for profile, palette thumbnails and appearance preview.
/// Each palette uses its real canvas and seed. The ink is decorative only.
class Horizon extends StatelessWidget {
  const Horizon({
    super.key,
    required this.palette,
    required this.dark,
    this.child,
    this.small = false,
  });
  final OneSpacePalette palette;
  final bool dark, small;
  final Widget? child;
  @override
  Widget build(BuildContext context) {
    final rtl = Directionality.of(context) == TextDirection.rtl;
    return RepaintBoundary(
      child: CustomPaint(
        painter: _HorizonPainter(palette, dark, rtl, small),
        child: child ?? const SizedBox.expand(),
      ),
    );
  }
}

class _HorizonPainter extends CustomPainter {
  const _HorizonPainter(this.palette, this.dark, this.rtl, this.small);
  final OneSpacePalette palette;
  final bool dark, rtl, small;
  @override
  void paint(Canvas c, Size size) {
    final w = size.width, h = size.height;
    if (size.isEmpty) return;
    c.save();
    c.clipRect(Offset.zero & size);
    if (rtl) {
      c.translate(w, 0);
      c.scale(-1, 1);
    }
    final seed = OneSpaceAppearance.paletteSeed(palette);
    final paper = OneSpaceAppearance.paletteCanvas(palette, dark).$1;
    Color mix(Color x, Color y, double t) => Color.lerp(x, y, t)!;
    final sky = mix(paper, seed, dark ? 0.16 : .45);
    final dusk = dark
        ? mix(paper, seed, .60)
        : mix(const Color(0xffffd4a2), paper, .32);
    final ink = mix(seed, const Color(0xff0d0717), dark ? 0.78 : .54);
    final brush = Paint();
    c.drawRect(
      Offset.zero & size,
      brush
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [sky, dusk, ink],
          stops: const [0, .61, 1],
        ).createShader(Offset.zero & size),
    );
    brush.shader = null;
    final sun = Offset(w * .73, h * .365);
    final r = math.min(w * .123, h * .192);
    c.drawCircle(
      sun,
      r * 1.42,
      brush..color = Colors.white.withValues(alpha: .1),
    );
    c.drawCircle(
      sun,
      r,
      brush..color = dark ? const Color(0xfff6ebdb) : const Color(0xfffff1ce),
    );
    if (dark) {
      c.drawCircle(
        sun + Offset(-r * .42, -r * .29),
        r * .91,
        brush..color = mix(sky, dusk, .53),
      );
      for (int i = 0; i < 18; i++) {
        c.drawCircle(
          Offset(w * ((i * 31 % 97) / 98), h * ((i * 47 % 61) / 135)),
          i % 3 == 0 ? 1 : .55,
          brush..color = Colors.white70,
        );
      }
    }
    void ridge(double y, double lift, double phase, Color tone) {
      final path = Path()..moveTo(0, h);
      for (int i = 0; i <= 100; i++) {
        final t = i / 100;
        path.lineTo(
          t * w,
          h *
              (y +
                  lift *
                      (math.sin(5 * t + phase) +
                          .34 * math.cos(13 * t + phase) +
                          .13 * math.sin(29 * t + phase))),
        );
      }
      c.drawPath(
        path
          ..lineTo(w, h)
          ..close(),
        brush..color = tone,
      );
    }

    ridge(.55, .084, 3.78, mix(dusk, seed, .37));
    ridge(.625, .092, 5.17, mix(ink, dusk, .56));
    c.drawRect(
      Rect.fromLTWH(0, h * .666, w, h * .34),
      brush..color = mix(dusk, seed, .45),
    );
    for (int i = 0; i < 12; i++) {
      final yy = h * (.67 + i * .018);
      final dx = w * (.73 + .032 * math.sin(i * 2));
      final len = w * (.015 + .062 * math.cos(i * .8).abs());
      c.drawLine(
        Offset(dx - len, yy),
        Offset(dx + len, yy),
        brush
          ..strokeWidth = h * .006
          ..color = const Color(0x91fff1d0),
      );
    }
    ridge(.81, .135, 4.16, mix(ink, seed, .49));
    ridge(.946, .16, 2.45, ink);
    if (!small) {
      for (final a in [(.50, .24, 1.0), (.56, .18, .66)]) {
        final x = w * a.$1, y = h * a.$2, l = w * .032 * a.$3;
        c.drawPath(
          Path()
            ..moveTo(x - l, y - l * .4)
            ..quadraticBezierTo(x - l * .3, y - l * .38, x, y + l * .24)
            ..quadraticBezierTo(x + l * .18, y - l * .3, x + l, y - l * .6),
          Paint()
            ..color = dark ? Colors.white70 : ink
            ..style = PaintingStyle.stroke
            ..strokeCap = StrokeCap.round
            ..strokeWidth = 1.4,
        );
      }
    }
    c.restore();
  }

  @override
  bool shouldRepaint(_HorizonPainter old) =>
      old.palette != palette ||
      old.dark != dark ||
      old.rtl != rtl ||
      old.small != small;
}

class ThemeConceptCard extends StatelessWidget {
  const ThemeConceptCard({
    super.key,
    required this.palette,
    required this.selected,
    required this.onTap,
    required this.label,
    this.dark = false,
  });
  final OneSpacePalette palette;
  final bool selected, dark;
  final VoidCallback onTap;
  final String label;
  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Semantics(
      button: true,
      selected: selected,
      label: label,
      hint: tr(context, 'tagline'),
      excludeSemantics: true,
      onTap: onTap,
      child: InkWell(
        borderRadius: BorderRadius.circular(18),
        onTap: onTap,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            AnimatedContainer(
              duration: MediaQuery.disableAnimationsOf(context)
                  ? Duration.zero
                  : const Duration(milliseconds: 180),
              padding: const EdgeInsets.all(3),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(18),
                border: Border.all(
                  color: selected ? scheme.primary : Colors.transparent,
                  width: 2,
                ),
              ),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(13),
                child: SizedBox(
                  height: 70,
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      Horizon(palette: palette, dark: dark, small: true),
                      if (selected)
                        PositionedDirectional(
                          top: 6,
                          end: 6,
                          child: CircleAvatar(
                            radius: 11,
                            backgroundColor: scheme.primary,
                            child: SpaceIcon(
                              Icons.check_rounded,
                              size: 16,
                              color: scheme.onPrimary,
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
              ),
            ),
            Text(
              label,
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.labelLarge?.copyWith(
                fontWeight: selected ? FontWeight.bold : FontWeight.w500,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
