import 'package:material_ui/material_ui.dart';

/// Screen-independent tokens from the approved OneSpace phone layouts.
@immutable
class SpaceDesign {
  const SpaceDesign(this.dark, {this.rtl = false});
  factory SpaceDesign.of(BuildContext context) => SpaceDesign(
    Theme.of(context).brightness == Brightness.dark,
    rtl: Directionality.of(context) == TextDirection.rtl,
  );

  final bool dark;
  final bool rtl;
  static const blue = Color(0xff155bf5);
  static const rose = Color(0xffdb1d60);
  static const orange = Color(0xffff9b34);
  static const jade = Color(0xff00ba88);

  Color get ink => dark ? const Color(0xfff6f7fb) : const Color(0xff111932);
  Color get sub => dark ? const Color(0xffbcc4d1) : const Color(0xff46546c);
  Color get paper => dark ? const Color(0xff15171c) : const Color(0xfff7f8fc);
  Color get nav => dark ? const Color(0xff1b1d22) : Colors.white;
  Color get base => dark ? const Color(0xff2c2e34) : Colors.white;
  Color get link => dark ? const Color(0xff91b8ff) : blue;
  Color get danger => dark ? const Color(0xffff91a9) : const Color(0xffa71a43);
  Color get soft => dark ? const Color(0xf0272a30) : const Color(0xd6ffffff);
  Color get well => dark ? const Color(0xff23262d) : const Color(0xffdbe3ef);
  Color get line => dark ? const Color(0x19ffffff) : const Color(0x14111932);
  Color get pink => dark ? const Color(0xffff709e) : rose;
  Color get green => dark ? const Color(0xff66e5bc) : const Color(0xff007756);
  Color get amber => dark ? const Color(0xffffc980) : const Color(0xff934700);

  Color tint(String tone) => switch (tone) {
    'jade' ||
    'green' => dark ? const Color(0xff1d332d) : const Color(0x1b00c28f),
    'rose' ||
    'red' ||
    'pink' ||
    'danger' => dark ? const Color(0xff36232e) : const Color(0x1bff3c74),
    'orange' ||
    'amber' => dark ? const Color(0xff332c22) : const Color(0x26ffa527),
    'plain' || 'paper' => soft,
    _ => dark ? const Color(0xff242e43) : const Color(0x1a2b64fd),
  };

  TextStyle title(double size) => TextStyle(
    fontFamily: rtl ? 'OneSpaceArabic' : 'Editorial',
    fontFamilyFallback: const ['OneSpaceArabic', 'Inter'],
    fontSize: size,
    fontWeight: FontWeight.w700,
    color: ink,
    height: rtl ? 1.4 : 1.2,
    letterSpacing: rtl ? 0 : -.035 * size,
  );
}

/// Transparent drawings exported at 3× from the 128 × 104 source drawings.
/// Bundled assets keep first-use and offline screens independent of the network.
class SpaceArt extends StatelessWidget {
  const SpaceArt(
    this.name, {
    super.key,
    this.width = 76,
    this.height,
    this.label,
  });
  final String name;
  final double width;
  final double? height;
  final String? label;

  static const _night = {
    'clay',
    'jazz',
    'dinner',
    'event',
    'trips',
    'occasions',
    'checkin',
    'scrapbook',
    'notes',
    'places',
    'contacts',
    'paper-today',
    'paper-connect',
    'paper-library',
    'paper-plan',
  };

  static String path(String name, bool dark) {
    final variant = dark && _night.contains(name) ? '-dark' : '';
    return 'assets/space/$name$variant.png';
  }

  @override
  Widget build(BuildContext context) => SizedBox(
    width: width,
    height: height ?? width * 104 / 128,
    child: Image.asset(
      path(name, SpaceDesign.of(context).dark),
      fit: BoxFit.contain,
      gaplessPlayback: true,
      excludeFromSemantics: label == null,
      semanticLabel: label,
      filterQuality: FilterQuality.medium,
    ),
  );
}

/// One continuous sheet per surface. Keep the drawing still when the IME opens.
class SpacePaper extends StatelessWidget {
  const SpacePaper(this.pillar, {super.key, required this.child});
  final String pillar;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final d = SpaceDesign.of(context);
    final show = !MediaQuery.highContrastOf(context);
    final key = switch (pillar.toLowerCase()) {
      'plan' || 'travel' => 'plan',
      'connect' => 'connect',
      'library' => 'library',
      _ => 'today',
    };
    return ColoredBox(
      color: d.paper,
      child: Stack(
        fit: StackFit.passthrough,
        children: [
          if (show)
            Positioned.fill(
              child: ClipRect(
                child: OverflowBox(
                  alignment: Alignment.topCenter,
                  minHeight: MediaQuery.sizeOf(context).height,
                  maxHeight: MediaQuery.sizeOf(context).height,
                  child: RepaintBoundary(
                    child: Image.asset(
                      SpaceArt.path('paper-$key', d.dark),
                      fit: BoxFit.cover,
                      width: double.infinity,
                      height: double.infinity,
                      excludeFromSemantics: true,
                      gaplessPlayback: true,
                    ),
                  ),
                ),
              ),
            ),
          child,
        ],
      ),
    );
  }
}
