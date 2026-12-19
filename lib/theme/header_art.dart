import 'package:material_ui/material_ui.dart';

import 'look_landscape.dart';
import 'onespace_appearance.dart';
import 'space_look.dart';

/// Artwork belongs to the page. The transparent guard band is deliberately
/// wider than one physical pixel even on a short calendar header. Content is
/// clipped *before* compositing so an image cannot paint past the mask.
class HeaderFade extends StatelessWidget {
  const HeaderFade({super.key, required this.child, this.quiet = false});
  final Widget child;
  final bool quiet;

  @override
  Widget build(BuildContext context) {
    final rtl = Directionality.of(context) == TextDirection.rtl;
    final subdued = quiet || MediaQuery.highContrastOf(context);
    return IgnorePointer(
      child: ExcludeSemantics(
        child: RepaintBoundary(
          child: ClipRect(
            child: ShaderMask(
              blendMode: BlendMode.dstIn,
              shaderCallback: (bounds) => const LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [
                  Colors.transparent,
                  Colors.transparent,
                  Colors.black,
                  Colors.black,
                  Colors.transparent,
                  Colors.transparent,
                ],
                stops: [0, .035, .28, .67, .965, 1],
              ).createShader(bounds),
              child: ShaderMask(
                blendMode: BlendMode.dstIn,
                shaderCallback: (bounds) => LinearGradient(
                  begin: rtl ? Alignment.centerRight : Alignment.centerLeft,
                  end: rtl ? Alignment.centerLeft : Alignment.centerRight,
                  colors: [
                    Colors.transparent,
                    Colors.transparent,
                    subdued ? Colors.transparent : Colors.black12,
                    subdued ? Colors.black26 : Colors.black,
                    subdued ? Colors.black38 : Colors.black,
                    Colors.transparent,
                    Colors.transparent,
                  ],
                  stops: const [0, .15, .45, .66, .88, .989, 1],
                ).createShader(bounds),
                // Subpixel scroll offsets can round the saveLayer and the mask
                // to different device rows. Keep source pixels inside *both*
                // shader bounds even while the page is in motion.
                child: Padding(
                  padding: const EdgeInsets.all(1.5),
                  child: ClipRect(child: child),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// All twenty covers have their own original scene. These contact sheets are
/// local assets. Using a single sheet for related looks avoids a fetch per tile.
typedef HeaderPhoto = ({String asset, int grid, int index});
HeaderPhoto headerPhotoFor(SpaceLook look) {
  const special = [
    'winter',
    'spring',
    'valentines',
    'birthday',
    'anniversary',
    'halloween',
    'thanksgiving',
    'christmas',
    'newYear',
  ];
  const everyday = ['midnight', 'olive', 'indigo', 'coral'];
  final season = special.indexOf(look.id);
  if (season >= 0)
    return (asset: 'assets/editorial/seasons.webp', grid: 3, index: season);
  final section = everyday.indexOf(look.id);
  if (section >= 0)
    return (asset: 'assets/editorial/everyday.webp', grid: 2, index: section);
  final name = switch (look.id) {
    'coast' => 'coast.jpg',
    'aurora' => 'winter.webp',
    'meadow' => 'meadow.webp',
    'love' => 'letter.jpg',
    'graphite' => 'flower.jpg',
    'linen' => 'coffee.jpg',
    _ => 'porcelain.webp',
  };
  return (asset: 'assets/editorial/$name', grid: 1, index: 0);
}

class _Exposure extends StatelessWidget {
  const _Exposure(this.look, this.dark);
  final SpaceLook look;
  final bool dark;
  @override
  Widget build(BuildContext context) {
    final photo = headerPhotoFor(look);
    final grid = photo.grid;
    final image = Image.asset(
      photo.asset,
      fit: BoxFit.cover,
      alignment: const Alignment(.58, .04),
      excludeFromSemantics: true,
      gaplessPlayback: true,
      errorBuilder: (_, _, _) => LookLandscape(id: look.id, dark: dark),
    );
    if (grid == 1) return image;
    // Source framing is explicit. Fitting the full sheet to the viewport
    // first would change crops or show a neighbouring photo on rotation.
    const width = 1860.0, height = 846.0, inset = 6.0;
    return FittedBox(
      fit: BoxFit.cover,
      alignment: const Alignment(.58, .05),
      clipBehavior: Clip.hardEdge,
      child: SizedBox(
        width: width / grid - 2 * inset,
        height: height / grid - 2 * inset,
        child: Stack(
          clipBehavior: Clip.hardEdge,
          children: [
            Positioned(
              left: -width / grid * (photo.index % grid) - inset,
              top: -height / grid * (photo.index ~/ grid) - inset,
              width: width,
              height: height,
              child: image,
            ),
          ],
        ),
      ),
    );
  }
}

class HeaderPhotograph extends StatelessWidget {
  const HeaderPhotograph({super.key, this.quiet = false});
  final bool quiet;
  @override
  Widget build(BuildContext context) {
    final state = OneSpaceAppearance.instance;
    return ListenableBuilder(
      listenable: state,
      builder: (context, _) {
        final look = SpaceLook.current.resolved(
          DateTime.now(),
          personal: state.personalSeason,
        );
        final colors = Theme.of(context).colorScheme;
        final dark = colors.brightness == Brightness.dark;
        final still =
            MediaQuery.disableAnimationsOf(context) ||
            MediaQuery.accessibleNavigationOf(context);

        final ink =
            OneSpaceAppearance.seasonAccent(look.season) ?? colors.primary;
        final rtl = Directionality.of(context) == TextDirection.rtl;
        final accent = look.id == 'graphite'
            ? const ColorFilter.matrix(<double>[
                .213,
                .715,
                .072,
                0,
                0,
                .213,
                .715,
                .072,
                0,
                0,
                .213,
                .715,
                .072,
                0,
                0,
                0,
                0,
                0,
                1,
                0,
              ])
            : ColorFilter.mode(
                ink.withValues(
                  alpha: dark
                      ? .27
                      : look.id == 'porcelain'
                      ? .055
                      : .19,
                ),
                BlendMode.softLight,
              );
        return HeaderFade(
          quiet: quiet,
          child: AnimatedSwitcher(
            duration: still ? Duration.zero : const Duration(milliseconds: 360),
            switchInCurve: Curves.easeOutCubic,
            layoutBuilder: (child, previous) =>
                Stack(fit: StackFit.expand, children: [...previous, ?child]),
            child: Stack(
              key: ValueKey((look.id, dark)),
              fit: StackFit.expand,
              children: [
                Transform.flip(
                  flipX: rtl,
                  child: ColorFiltered(
                    colorFilter: accent,
                    child: _Exposure(look, dark),
                  ),
                ),
                if (dark)
                  ColoredBox(color: colors.surface.withValues(alpha: .22)),
              ],
            ),
          ),
        );
      },
    );
  }
}
