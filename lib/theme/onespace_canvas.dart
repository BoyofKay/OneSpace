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
              painter: _Arabesque(paper, ink),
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
                                  child: ShaderMask(
                                    blendMode: BlendMode.dstIn,
                                    shaderCallback: (rect) =>
                                        const LinearGradient(
                                          begin: Alignment.topCenter,
                                          end: Alignment.bottomCenter,
                                          colors: [
                                            Color(0x26FFFFFF),
                                            Color(0x42FFFFFF),
                                            Color(0x00FFFFFF),
                                          ],
                                          stops: [0, .46, 1],
                                        ).createShader(rect),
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

/// A tiled eight-point rosette. Edges fade towards the reading column.
class _Arabesque extends CustomPainter {
  const _Arabesque(this.paper, this.ink);
  final Color paper, ink;
  @override
  void paint(Canvas canvas, Size size) {
    final bounds = Offset.zero & size;
    canvas.drawRect(bounds, Paint()..color = paper);
    final r = size.shortestSide.clamp(100, 440) / 10;
    final cell = 2 * r;
    final pen = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1;
    for (double x = 0; x < size.width + cell; x += cell) {
      for (double y = 0; y < size.height + cell; y += cell) {
        final edge = math
            .max(
              (2 * x / size.width - 1).abs(),
              (2 * y / size.height - 1).abs(),
            )
            .clamp(0.0, 1.0);
        pen.color = ink.withValues(alpha: .022 + .114 * edge * edge);
        final flower = Path();
        for (int i = 0; i < 16; i++) {
          final a = i * math.pi / 8;
          final length = i.isEven ? r : r * .53;
          final dx = x + math.cos(a) * length, dy = y + math.sin(a) * length;
          if (i == 0) {
            flower.moveTo(dx, dy);
          } else {
            flower.lineTo(dx, dy);
          }
        }
        canvas.drawPath(flower..close(), pen);
        canvas.drawCircle(Offset(x, y), r * .22, pen);
        canvas.drawCircle(Offset(x + r, y + r), r * .41, pen);
      }
    }
  }

  @override
  bool shouldRepaint(_Arabesque old) => old.ink != ink || old.paper != paper;
}
