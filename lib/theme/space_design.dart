import 'package:material_ui/material_ui.dart';

import 'activity_choice_art.dart';
import 'experience_art.dart';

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
    'illustrated-today',
    'illustrated-plan',
    'illustrated-connect',
    'illustrated-library',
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
  Widget build(BuildContext context) {
    if (name == 'compare' || name == 'decision') {
      return ActivityChoiceArt(
        decision: name == 'decision',
        width: width,
        height: height,
        label: label,
      );
    }
    return SizedBox(
      width: width,
      height: height ?? width * 104 / 128,
      child: switch (name) {
        'tv' || 'game' || 'other' || 'great' => Semantics(
          image: label != null,
          label: label,
          child: FittedBox(
            fit: BoxFit.contain,
            child: name == 'great'
                ? const CustomPaint(size: Size(128, 104), painter: _GreatFace())
                : ExperienceArt(name),
          ),
        ),
        _ => Image.asset(
          path(name, SpaceDesign.of(context).dark),
          fit: BoxFit.contain,
          gaplessPlayback: true,
          excludeFromSemantics: label == null,
          semanticLabel: label,
          filterQuality: FilterQuality.medium,
        ),
      },
    );
  }
}

/// The same smile on the mood chooser, response and journal. The outline and
/// white teeth keep the expression readable without relying on hue.
class _GreatFace extends CustomPainter {
  const _GreatFace();
  @override
  void paint(Canvas canvas, Size size) {
    final ink = Paint()..color = const Color(0xff111932);
    canvas.drawCircle(
      const Offset(64, 52),
      46,
      Paint()..color = const Color(0xff22cd8f),
    );
    canvas.drawPath(
      Path()
        ..moveTo(25, 75)
        ..quadraticBezierTo(73, 109, 108, 63)
        ..cubicTo(102, 97, 51, 116, 25, 75),
      Paint()..color = const Color(0x19005c46),
    );
    final line = Paint()
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeWidth = 5;
    canvas.drawPath(
      Path()
        ..moveTo(32, 37)
        ..quadraticBezierTo(37, 22, 54, 19),
      line..color = const Color(0x88ffffff),
    );
    for (final x in [44.0, 84.0]) {
      canvas.drawPath(
        Path()
          ..moveTo(x - 9, 47)
          ..quadraticBezierTo(x, 30, x + 9, 47),
        line..color = ink.color,
      );
    }
    canvas.drawPath(
      Path()
        ..moveTo(47, 58)
        ..lineTo(81, 58)
        ..quadraticBezierTo(86, 58, 84, 64)
        ..cubicTo(76, 88, 52, 88, 44, 64)
        ..quadraticBezierTo(42, 58, 47, 58),
      ink,
    );
    canvas.drawPath(
      Path()
        ..moveTo(52, 63)
        ..lineTo(76, 63)
        ..lineTo(72, 68)
        ..lineTo(56, 68)
        ..close(),
      Paint()..color = Colors.white,
    );
  }

  @override
  bool shouldRepaint(_GreatFace oldDelegate) => false;
}

/// Carries the single saved choice through the navigator and its overlays.
class PaperPreference extends InheritedWidget {
  const PaperPreference({
    super.key,
    required this.illustrated,
    required super.child,
  });
  final bool illustrated;
  static bool of(BuildContext context) =>
      context
          .dependOnInheritedWidgetOfExactType<PaperPreference>()
          ?.illustrated ??
      true;
  @override
  bool updateShouldNotify(PaperPreference oldWidget) =>
      illustrated != oldWidget.illustrated;
}

/// One continuous sheet per surface. Keep the drawing still when the IME opens.
class SpacePaper extends StatelessWidget {
  const SpacePaper(
    this.pillar, {
    super.key,
    this.illustrated,
    this.preview = false,
    required this.child,
  });
  final bool? illustrated;
  final bool preview;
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
    final drawing = illustrated ?? PaperPreference.of(context);
    final picture = Image.asset(
      SpaceArt.path("${drawing ? 'illustrated' : 'paper'}-$key", d.dark),
      fit: drawing && !preview ? BoxFit.fitWidth : BoxFit.cover,
      matchTextDirection: drawing,
      opacity: drawing && !d.dark ? const AlwaysStoppedAnimation(.76) : null,
      alignment: Alignment.topCenter,
      width: double.infinity,
      height: double.infinity,
      excludeFromSemantics: true,
      gaplessPlayback: true,
      filterQuality: FilterQuality.medium,
    );
    return ColoredBox(
      color: d.paper,
      child: Stack(
        fit: StackFit.passthrough,
        children: [
          if (show)
            Positioned.fill(
              child: ClipRect(
                child: RepaintBoundary(
                  child: preview
                      ? picture
                      : OverflowBox(
                          alignment: Alignment.topCenter,
                          minHeight: MediaQuery.sizeOf(context).height,
                          maxHeight: MediaQuery.sizeOf(context).height,
                          child: picture,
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
