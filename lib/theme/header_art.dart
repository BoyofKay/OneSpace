import 'package:material_ui/material_ui.dart';

import 'look_landscape.dart';
import 'onespace_appearance.dart';
import 'space_look.dart';

/// Artwork belongs to the page. The transparent guard band is deliberately
/// wider than one physical pixel even on a short calendar header. Content is
/// clipped *before* compositing so an image cannot paint past the mask.
class HeaderFade extends StatelessWidget {
  const HeaderFade({
    super.key,
    required this.child,
    this.quiet = false,
    this.photo = false,
  });
  final Widget child;
  final bool quiet;
  final bool photo;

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
                  stops: photo
                      ? const [0, .06, .425, .68, .865, .997, 1]
                      : const [0, .15, .45, .66, .88, .989, 1],
                ).createShader(bounds),
                // Subpixel scroll offsets can round the saveLayer and the mask
                // to different device rows. Keep source pixels inside *both*
                // shader bounds even while the page is in motion.
                child: Padding(
                  padding: const EdgeInsets.all(1.5),
                  child: ClipRect(
                    child: !photo
                        ? child
                        : ShaderMask(
                            blendMode: BlendMode.dstIn,
                            shaderCallback: (bounds) => RadialGradient(
                              center: Alignment(rtl ? -.42 : .42, 0),
                              radius: .68,
                              colors: const [
                                Colors.black,
                                Colors.black,
                                Colors.transparent,
                              ],
                              stops: const [0, .37, 1],
                            ).createShader(bounds),
                            child: child,
                          ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// A theme owns its photograph. Each sheet has four equal scenes.
/// Keeping a single sheet per four tiles lets the grid reuse decoded images.
typedef HeaderPhoto = ({String asset, int grid, int index});

const _seasons = ['winter', 'spring', 'summer', 'autumn'];
const _everyday = [
  'daybreak',
  'porcelain',
  'coast',
  'olive',
  'meadow',
  'love',
  'coral',
  'linen',
  'midnight',
  'graphite',
  'indigo',
  'aurora',
];
const _celebrations = [
  SeasonChoice.christmas,
  SeasonChoice.newYear,
  SeasonChoice.valentines,
  SeasonChoice.anniversary,
  SeasonChoice.birthday,
  SeasonChoice.halloween,
  SeasonChoice.thanksgiving,
  SeasonChoice.winter,
];

HeaderPhoto _tile(String file, int index) =>
    (asset: 'assets/editorial/$file.webp', grid: 2, index: index);

HeaderPhoto headerPhotoFor(SpaceLook look, {bool dark = false}) {
  final holiday = _celebrations.indexOf(look.season);
  if (holiday >= 0) {
    return _tile('holiday_${holiday ~/ 2}', (holiday % 2) * 2 + (dark ? 1 : 0));
  }
  if (look.season == SeasonChoice.spring ||
      look.season == SeasonChoice.summer ||
      look.season == SeasonChoice.autumn) {
    return _tile('havens_${look.season.name}', dark ? 2 : 0);
  }
  final slot = _everyday.indexOf(look.id);
  final index = slot >= 0 ? slot : (dark ? 8 : 0);
  return _tile('everyday_${index ~/ 4}', index % 4);
}

/// Use the phone's clock and the selected look. Never infer anyone's
/// appearance or select a photo from profile data.
typedef HeroFrame = ({HeaderPhoto subject, HeaderPhoto background, bool night});
HeroFrame heroFrameFor(
  SpaceLook look,
  DateTime local, {
  required bool paired,
  ThemeMode mode = ThemeMode.system,
}) {
  final season = look.season;
  final night = SpaceLook.modeAt(mode, local) == ThemeMode.dark;
  final row = switch (season) {
    SeasonChoice.winter || SeasonChoice.christmas || SeasonChoice.newYear => 0,
    SeasonChoice.spring || SeasonChoice.valentines => 1,
    SeasonChoice.summer => 2,
    SeasonChoice.autumn ||
    SeasonChoice.halloween ||
    SeasonChoice.thanksgiving => 3,
    _ => (local.month % 12) ~/ 3,
  };
  final variant = (local.day + local.month + _everyday.indexOf(look.id)) % 2;
  final column = variant + (night ? 2 : 0);
  // The default blues follow the season. A chosen art direction (for
  // example, Coastline) should keep its own scene, even in winter.
  final backdrop =
      (look.id == 'daybreak' || look.id == 'midnight') &&
          season == SeasonChoice.off
      ? _tile('havens_${_seasons[row]}', column)
      : headerPhotoFor(look, dark: night);
  return (
    subject: paired ? _tile('portraits_${_seasons[row]}', column) : backdrop,
    background: backdrop,
    night: night,
  );
}

class ThemePhotograph extends StatelessWidget {
  const ThemePhotograph({super.key, required this.look, required this.dark});
  final SpaceLook look;
  final bool dark;

  @override
  Widget build(BuildContext context) =>
      _Exposure(look, dark, headerPhotoFor(look, dark: dark));
}

class _Exposure extends StatelessWidget {
  const _Exposure(this.look, this.dark, this.photo);
  final HeaderPhoto photo;
  final SpaceLook look;
  final bool dark;
  @override
  Widget build(BuildContext context) {
    // Clip first. A fractional gutter keeps sheet seams out of a high-DPI
    // render, even on a split-screen device or at a fractional scroll offset.
    final grid = photo.grid;
    const inset = 6.0;
    final (width, height) = photo.asset.contains('/holiday_')
        ? (1536.0, 1024.0)
        : photo.asset.contains('/havens_')
        ? (1440.0, 1080.0)
        : (1254.0, 1254.0);
    final tileHeight = height / grid;
    final tile = width / grid;
    return FittedBox(
      fit: BoxFit.cover,
      alignment: look.season == SeasonChoice.anniversary
          ? const Alignment(0, .34)
          : Alignment.center,
      clipBehavior: Clip.hardEdge,
      child: SizedBox(
        width: tile - 2 * inset,
        height: tileHeight - 2 * inset,
        child: Stack(
          clipBehavior: Clip.hardEdge,
          children: [
            Positioned(
              left: -tile * (photo.index % grid) - inset,
              top: -tileHeight * (photo.index ~/ grid) - inset,
              width: width,
              height: height,
              child: Image.asset(
                photo.asset,
                fit: BoxFit.fill,
                filterQuality: FilterQuality.medium,
                excludeFromSemantics: true,
                errorBuilder: (_, _, _) =>
                    LookLandscape(id: look.id, dark: dark),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class HeaderPhotograph extends StatelessWidget {
  const HeaderPhotograph({super.key, this.quiet = false, this.paired = false});
  final bool quiet, paired;
  @override
  Widget build(BuildContext context) {
    final state = OneSpaceAppearance.instance;
    return ListenableBuilder(
      listenable: state,
      builder: (context, _) {
        final now = DateTime.now();
        final look = state.lookAt(now);
        final frame = heroFrameFor(look, now, paired: paired, mode: state.mode);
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
        // Change the whole switcher on separation, so an outgoing portrait
        // cannot linger for even one frame in a solo or unauthenticated view.
        return HeaderFade(
          photo: true,
          quiet: quiet,
          child: AnimatedSwitcher(
            key: ValueKey(paired),
            duration: still ? Duration.zero : const Duration(milliseconds: 360),
            switchInCurve: Curves.easeOutCubic,
            layoutBuilder: (child, previous) =>
                Stack(fit: StackFit.expand, children: [...previous, ?child]),
            child: Transform.flip(
              key: ValueKey((look.id, dark, frame)),
              flipX: rtl,
              child: ColorFiltered(
                colorFilter: accent,
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    // One focal photograph. Blend its edge with the canvas
                    // instead of superimposing two incompatible horizons.
                    Align(
                      alignment: Alignment.centerRight,
                      child: FractionallySizedBox(
                        widthFactor: paired ? .57 : .67,
                        heightFactor: 1,
                        child: ShaderMask(
                          blendMode: BlendMode.dstIn,
                          shaderCallback: (r) => const LinearGradient(
                            colors: [
                              Colors.transparent,
                              Colors.black,
                              Colors.black,
                            ],
                            stops: [0, .35, 1],
                          ).createShader(r),
                          child: _Exposure(look, dark, frame.subject),
                        ),
                      ),
                    ),
                    if (dark)
                      ColoredBox(color: colors.surface.withValues(alpha: .045)),
                  ],
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}
