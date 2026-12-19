import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import 'onespace_appearance.dart';
import 'painted_paper.dart';
import 'look_landscape.dart';
import 'petal_canvas.dart';
import 'season_world.dart';

/// The same renderer is used behind the Navigator and in the live studio.
/// Only the pigment layer is swapped. The route stack, focus and unsaved
/// content retain their elements when someone changes the look.
class OneSpaceCanvas extends StatelessWidget {
  const OneSpaceCanvas({
    super.key,
    required this.child,
    required this.season,
    this.style = BackgroundStyle.plain,
    this.landscape,
  });
  final Widget child;
  final SeasonChoice season;
  final BackgroundStyle style;
  final String? landscape;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final tokens = theme.extension<OneSpaceVisualTokens>();
    if (tokens == null) return child;
    final ink = theme.colorScheme.primary;
    final paper = tokens.canvas;
    final seasonal =
        season != SeasonChoice.off && season != SeasonChoice.automatic;
    final contrast = MediaQuery.highContrastOf(context);
    final still =
        contrast ||
        MediaQuery.disableAnimationsOf(context) ||
        MediaQuery.accessibleNavigationOf(context);
    final art = contrast
        ? ColoredBox(color: paper)
        : seasonal
        ? SeasonWorld(season: season, paper: paper, ink: ink)
        : switch (style) {
            BackgroundStyle.plain => ColoredBox(color: paper),
            BackgroundStyle.petals => PetalCanvas(paper: paper, ink: ink),
            BackgroundStyle.pattern => CustomPaint(
              painter: _MeadowPaper(
                paper,
                ink,
                Directionality.of(context) == TextDirection.rtl,
              ),
            ),
            _ => PaintedPaper(style: style, paper: paper, ink: ink),
          };
    return Stack(
      fit: StackFit.passthrough,
      children: [
        Positioned.fill(
          child: ExcludeSemantics(
            child: IgnorePointer(
              child: AnimatedSwitcher(
                duration: still
                    ? Duration.zero
                    : const Duration(milliseconds: 440),
                switchInCurve: Curves.easeOutCubic,
                layoutBuilder: (current, previous) => Stack(
                  fit: StackFit.expand,
                  children: [...previous, ?current],
                ),
                child: KeyedSubtree(
                  key: ValueKey((style, season, contrast, landscape)),
                  child:
                      contrast ||
                          seasonal ||
                          landscape == null ||
                          landscape == 'saved' ||
                          landscape == 'porcelain' ||
                          // The stars background already paints its own moon.
                          landscape == 'midnight' ||
                          style == BackgroundStyle.plain
                      ? art
                      : Stack(
                          fit: StackFit.expand,
                          children: [
                            art,
                            Align(
                              alignment: AlignmentDirectional.topEnd,
                              child: ConstrainedBox(
                                constraints: const BoxConstraints(
                                  maxWidth: 560,
                                ),
                                child: AspectRatio(
                                  aspectRatio: 360 / 170,
                                  child: LandscapeWash(
                                    ambient: true,
                                    child: LookLandscape(
                                      id: landscape!,
                                      dark: theme.brightness == Brightness.dark,
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          ],
                        ),
                ),
              ),
            ),
          ),
        ),
        child,
      ],
    );
  }
}

/// Sparse wild grasses in the margin. Old custom combinations using the
/// persisted pattern key retain their palette, with a neutral botanical print.
class _MeadowPaper extends CustomPainter {
  const _MeadowPaper(this.paper, this.ink, this.rtl);
  final Color paper, ink;
  final bool rtl;

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;
    final bounds = Offset.zero & size;
    final dark = ThemeData.estimateBrightnessForColor(paper) == Brightness.dark;
    final amber = Color.lerp(ink, const Color(0xffffbf58), .48)!;
    final green = Color.lerp(ink, const Color(0xff687b40), .78)!;
    canvas.drawRect(bounds, Paint()..color = paper);
    canvas.save();
    canvas.clipRect(bounds);
    if (rtl) {
      canvas.translate(size.width, 0);
      canvas.scale(-1, 1);
    }
    canvas.drawRect(
      bounds,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topRight,
          end: Alignment.bottomLeft,
          colors: [
            amber.withValues(alpha: dark ? .13 : .21),
            paper,
            green.withValues(alpha: dark ? .18 : .11),
          ],
        ).createShader(bounds),
    );
    canvas.translate(0, size.height);
    final scale = math.min(size.shortestSide, 580.0) / 390;
    canvas.scale(scale);
    final pen = Paint()
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round;
    for (final (x, height, bend) in [
      (8.0, 281.0, 26.0),
      (18.0, 295.0, -33.0),
      (26.0, 170.0, 30.0),
      (41.0, 235.0, 49.0),
      (65.0, 133.0, 105.0),
      (95.0, 110.0, 157.0),
    ]) {
      final stem = Path()
        ..moveTo(x, 1)
        ..quadraticBezierTo(x - 45, -height * .54, bend, -height);
      final tint = x > 41 ? amber : green;
      canvas.drawPath(
        stem,
        pen
          ..color = tint.withValues(alpha: .23)
          ..strokeWidth = 1.8,
      );
      final curve = stem.computeMetrics().first;
      final seed = Paint()..color = tint.withValues(alpha: .22);
      for (int node = 0; node < 12; node++) {
        final tangent = curve.getTangentForOffset(curve.length - node * 4 - .4);
        if (tangent == null) continue;
        canvas.save();
        canvas.translate(tangent.position.dx, tangent.position.dy);
        canvas.rotate(tangent.vector.direction + (node.isEven ? -.52 : .52));
        canvas.drawOval(const Rect.fromLTWH(-1, -2.2, 14, 4.4), seed);
        canvas.restore();
      }
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(_MeadowPaper old) =>
      old.ink != ink || old.paper != paper || old.rtl != rtl;
}
