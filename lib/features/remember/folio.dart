import 'package:onespace/theme/art_material.dart';
import 'package:onespace/theme/motion.dart';

import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

/// The same cut-paper illustrations mark the shelf, pages and writing tools.
/// All decoration is local. No thumbnails or record values are cached here.
enum FolioKind { story, page, map, people, time, inbox }

Duration folioMotion(BuildContext context, [int milliseconds = 270]) =>
    SpaceMotion.still(context)
    ? Duration.zero
    : Duration(milliseconds: milliseconds);

Color folioAccent(ColorScheme c, FolioKind kind) => switch (kind) {
  FolioKind.story => c.primary,
  FolioKind.page => Color.lerp(c.tertiary, const Color(0xffd58c2a), .64)!,
  FolioKind.map => Color.lerp(c.primary, const Color(0xff1b9980), .68)!,
  FolioKind.people => Color.lerp(c.secondary, const Color(0xffcf5983), .6)!,
  FolioKind.time => Color.lerp(c.primary, const Color(0xff6152bf), .56)!,
  FolioKind.inbox => c.secondary,
};

class FolioMark extends StatelessWidget {
  const FolioMark(this.kind, {super.key, this.size = 68});
  final FolioKind kind;
  final double size;
  @override
  Widget build(BuildContext context) {
    final c = Theme.of(context).colorScheme;
    return ExcludeSemantics(
      child: RepaintBoundary(
        child: TweenAnimationBuilder<double>(
          key: ValueKey((kind, SpaceMotion.still(context))),
          tween: Tween(begin: SpaceMotion.still(context) ? 1.0 : 0.0, end: 1),
          duration: folioMotion(context, 480),
          curve: SpaceMotion.settle,
          builder: (_, t, _) => CustomPaint(
            size: Size.square(size),
            painter: _PaperArt(kind, folioAccent(c, kind), t),
          ),
        ),
      ),
    );
  }
}

class _PaperArt extends CustomPainter {
  const _PaperArt(this.kind, this.accent, this.t);
  final FolioKind kind;
  final Color accent;
  final double t;
  @override
  void paint(Canvas canvas, Size size) {
    canvas.scale(size.width / 100);
    canvas.translate(50, 52 + 5 * (1 - t));
    canvas.rotate((1 - t) * -.12);
    final ink = Color.lerp(accent, const Color(0xff151329), .62)!;
    const paper = Color(0xfffff8ed);
    const gold = Color(0xffffbf65);
    final tint = Color.lerp(accent, paper, .64)!;
    Paint fill(Color color) => Paint()..color = color;
    void disk(double x, double y, double r, Color color) =>
        ArtMaterial.bead(canvas, Offset(x, y), r, color);
    void panel(
      double x,
      double y,
      double w,
      double h,
      double radius,
      Color color,
    ) => ArtMaterial.panel(canvas, Rect.fromLTWH(x, y, w, h), radius, color);
    void line(
      double x,
      double y,
      double a,
      double b,
      Color color, [
      double width = 3,
    ]) => canvas.drawLine(
      Offset(x, y),
      Offset(a, b),
      fill(color)
        ..strokeWidth = width
        ..strokeCap = StrokeCap.round,
    );
    void shape(List<double> xy, Color color) {
      final p = Path()..moveTo(xy.first, xy[1]);
      for (int i = 2; i < xy.length; i += 2) {
        p.lineTo(xy[i], xy[i + 1]);
      }
      canvas.drawPath(p..close(), ArtMaterial.paper(p.getBounds(), color));
    }

    ArtMaterial.shadow(canvas, const Rect.fromLTWH(-43, 22, 86, 21), ink);
    switch (kind) {
      case FolioKind.story:
        canvas.rotate(.04 + .12 * t);
        panel(-27, -31, 60, 59, 5, accent);
        canvas.rotate(-.07 - .23 * t);
        panel(-33, -28, 60, 62, 5, paper);
        panel(-28, -23, 50, 42, 3, tint);
        disk(10, -12, 7, gold);
        shape([-28, 8, -12, -8, 12, 19, -28, 19], accent);
        shape([-14, 19, 9, -2, 22, 10, 22, 19], ink);
        line(-9, 26, 6, 26, tint);
      case FolioKind.page:
        canvas.rotate(-.14);
        panel(-26, -31, 51, 66, 6, ink);
        panel(-25, -29, 49, 60, 4, paper);
        panel(-29, -33, 53, 60, 5, accent);
        line(-21, -32, -21, 25, ink, 2);
        panel(-13, -23, 28, 14, 3, paper);
        line(-7, -16, 9, -16, accent, 2);
        shape([2, 16, 2, 37, 8, 32, 14, 37, 14, 16], gold);
        canvas.rotate(.42 + .13 * t);
        panel(21, -35, 8, 46, 2, ink);
        shape([21, 11, 25, 23, 29, 11], paper);
        line(22, -26, 28, -26, gold);
      case FolioKind.map:
        shape([-38, -13, -13, -20, -13, 25, -38, 33], paper);
        shape([-13, -20, 13, -11, 13, 33, -13, 25], tint);
        shape([13, -11, 37, -19, 37, 25, 13, 33], paper);
        line(-36, 15, -13, 2, accent, 5);
        line(-13, 2, 13, 19, accent, 5);
        line(13, 19, 34, -2, accent, 5);
        canvas.translate(6, -18 - 6 * (1 - t));
        disk(0, 0, 16, ink);
        shape([-14, 8, 0, 29, 14, 8], ink);
        disk(0, 0, 8.5, gold);
        disk(-1, -2, 3.3, paper);
      case FolioKind.people:
        canvas.rotate(.17);
        panel(-28, -28, 63, 46, 7, ink);
        canvas.rotate(-.28);
        panel(-35, -17, 65, 46, 7, paper);
        disk(-17, 2, 8, accent);
        panel(-28, 12, 22, 10, 5, accent);
        line(0, 0, 20, 0, ink);
        line(0, 9, 15, 9, tint);
        disk(25, -15, 10, gold);
        line(25, -20, 25, -10, paper, 2.6);
        line(20, -15, 30, -15, paper, 2.6);
      case FolioKind.time:
        disk(0, 2, 34, ink);
        disk(0, 2, 29, paper);
        for (var i = 0; i < 12; i++) {
          final a = i * math.pi / 6;
          line(
            22 * math.cos(a),
            2 + 22 * math.sin(a),
            25 * math.cos(a),
            2 + 25 * math.sin(a),
            accent,
            2,
          );
        }
        line(0, 2, -12, -6, ink, 4);
        line(0, 2, 9 + 7 * (1 - t), -14, ink, 4);
        disk(0, 2, 4, gold);
        disk(22, -24, 8, gold);
      case FolioKind.inbox:
        panel(-34, -18, 68, 47, 6, ink);
        panel(-25, -29, 43, 40, 4, tint);
        canvas.rotate(.13 * t);
        panel(-19, -25, 43, 39, 4, paper);
        line(-11, -16, 15, -16, ink, 2);
        line(-11, -9, 9, -9, accent, 2);
        canvas.rotate(-.13 * t);
        shape([
          -36,
          -4,
          -12,
          -4,
          -8,
          5,
          8,
          5,
          12,
          -4,
          36,
          -4,
          31,
          29,
          -31,
          29,
        ], accent);
        panel(-10, 13, 20, 5, 2, gold);
    }
  }

  @override
  bool shouldRepaint(_PaperArt old) =>
      old.kind != kind || old.accent != accent || old.t != t;
}

/// A folded book cover with a tint that follows the active appearance.
class FolioSheet extends StatelessWidget {
  const FolioSheet({
    super.key,
    required this.kind,
    required this.child,
    this.onTap,
    this.onLongPress,
    this.emphasis = false,
    this.margin = EdgeInsets.zero,
    this.padding = const EdgeInsets.all(16),
  });
  final FolioKind kind;
  final Widget child;
  final bool emphasis;
  final VoidCallback? onTap, onLongPress;
  final EdgeInsetsGeometry padding, margin;
  @override
  Widget build(BuildContext context) {
    final c = Theme.of(context).colorScheme;
    final hue = folioAccent(c, kind);
    final shape = RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(23),
      side: BorderSide(color: hue.withValues(alpha: emphasis ? .45 : .16)),
    );
    return Padding(
      padding: margin,
      child: Material(
        shape: shape,
        clipBehavior: Clip.antiAlias,
        color: c.surface,
        child: Ink(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: AlignmentDirectional.topEnd,
              end: AlignmentDirectional.bottomStart,
              colors: [
                hue.withValues(alpha: emphasis ? .28 : .16),
                hue.withValues(alpha: .035),
                c.surface,
              ],
              stops: const [0, .68, 1],
            ),
          ),
          child: InkWell(
            onTap: onTap,
            onLongPress: onLongPress,
            child: Padding(padding: padding, child: child),
          ),
        ),
      ),
    );
  }
}

class FolioSection extends StatelessWidget {
  const FolioSection({
    super.key,
    required this.kind,
    required this.children,
    this.intro,
    this.title,
  });
  final FolioKind kind;
  final Widget? intro;
  final String? title;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => FolioSheet(
    kind: kind,
    margin: const EdgeInsets.only(bottom: 14),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (title != null || intro != null)
          Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: Row(
              children: [
                Expanded(
                  child:
                      intro ??
                      Text(
                        title!,
                        style: Theme.of(context).textTheme.titleLarge?.copyWith(
                          fontFamily: 'Editorial',
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                ),
                const SizedBox(width: 6),
                FolioMark(kind, size: 56),
              ],
            ),
          ),
        ...children,
      ],
    ),
  );
}

/// Keep focus and the editing subtree stable across rotations and resizes.
class FolioSpread extends StatelessWidget {
  const FolioSpread({super.key, required this.main, required this.side});
  final List<Widget> main;
  final List<Widget> side;
  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, box) {
      final wide =
          box.maxWidth >=
          730 * (MediaQuery.textScalerOf(context).scale(16) / 16).clamp(1, 1.7);
      final available = box.maxWidth;
      return Wrap(
        spacing: 18,
        children: [
          SizedBox(
            width: wide ? (available - 18) * .56 : available,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: main,
            ),
          ),
          SizedBox(
            width: wide ? (available - 18) * .44 : available,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: side,
            ),
          ),
        ],
      );
    },
  );
}
