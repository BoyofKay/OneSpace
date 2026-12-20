import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import 'header_art.dart';
import 'motion.dart';
import 'onespace_appearance.dart';
import 'space_icon.dart';

enum SceneMode { plan, library, connect, travel, personal }

/// Hand-drawn miniatures use the same inks as the user's chosen palette.
/// Decorative elements live outside the accessible reading order.
class SceneHeader extends StatelessWidget {
  const SceneHeader({
    super.key,
    required this.title,
    this.detail,
    required this.icon,
    this.trailing,
    this.mode = SceneMode.personal,
  });
  final String title;
  final String? detail;
  final IconData icon;
  final Widget? trailing;
  final SceneMode mode;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    return LayoutBuilder(
      builder: (context, box) {
        final compact =
            box.maxWidth < 310 ||
            MediaQuery.textScalerOf(context).scale(16) > 21;
        return Stack(
          clipBehavior: Clip.none,
          alignment: AlignmentDirectional.centerStart,
          children: [
            PositionedDirectional(
              start: -12,
              end: -12,
              top: -8,
              bottom: -8,
              child: HeaderFade(
                quiet: compact,
                child: SceneArt(mode: mode),
              ),
            ),
            ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 100),
              child: Padding(
                padding: EdgeInsetsDirectional.fromSTEB(
                  2,
                  10,
                  compact ? 14 : math.min(box.maxWidth * .345, 202),
                  17,
                ),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Row(
                      children: [
                        SpaceIcon(icon, color: colors.primary, size: 22),
                        if (trailing != null) ...[
                          const SizedBox(width: 8),
                          Flexible(child: trailing!),
                        ],
                      ],
                    ),
                    const SizedBox(height: 7),
                    Semantics(
                      header: true,
                      child: Text(title, style: theme.textTheme.headlineSmall),
                    ),
                    if (detail?.isNotEmpty == true) ...[
                      const SizedBox(height: 4),
                      Text(
                        detail!,
                        style: theme.textTheme.bodyMedium?.copyWith(
                          color: colors.onSurface,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ),
          ],
        );
      },
    );
  }
}

class SceneSurface extends StatelessWidget {
  const SceneSurface({super.key, required this.child});
  final Widget child;
  @override
  Widget build(BuildContext context) {
    final c = Theme.of(context).colorScheme;
    return Material(
      type: MaterialType.transparency,
      child: Ink(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(26),
          gradient: LinearGradient(
            begin: AlignmentDirectional.topStart,
            end: AlignmentDirectional.bottomEnd,
            colors: [
              c.primaryContainer.withValues(alpha: .39),
              c.secondaryContainer.withValues(alpha: .16),
            ],
          ),
        ),
        child: child,
      ),
    );
  }
}

/// The illustrations have one short entrance. A stable key prevents sheet
/// updates, text entry and parent rebuilds from replaying it.
class SceneArt extends StatelessWidget {
  const SceneArt({super.key, required this.mode, this.isolated = false});

  /// For square, dedicated art slots with no text superimposed.
  final bool isolated;
  final SceneMode mode;

  @override
  Widget build(BuildContext context) {
    if (MediaQuery.highContrastOf(context)) return const SizedBox.expand();
    final theme = Theme.of(context);
    // Material synthesizes a blue primary even for neutral seeds. Follow
    // the selected ink here so Graphite prints in silver and charcoal.
    final graphite =
        theme.extension<OneSpaceVisualTokens>()?.highlight ==
        OneSpaceAppearance.paletteSeed(OneSpacePalette.monochrome);
    final scheme = graphite
        ? theme.colorScheme.copyWith(
            primary: theme.brightness == Brightness.dark
                ? const Color(0xffcdcdcd)
                : const Color(0xff474747),
          )
        : theme.colorScheme;
    final rtl = Directionality.of(context) == TextDirection.rtl;
    final still =
        SpaceMotion.still(context) || !TickerMode.valuesOf(context).enabled;
    final quiet = MediaQuery.textScalerOf(context).scale(16) > 21;
    Widget image(double progress) => CustomPaint(
      size: Size.infinite,
      painter: _Miniature(scheme, mode, rtl, progress, isolated),
      willChange: progress < 1,
    );
    return ExcludeSemantics(
      child: IgnorePointer(
        child: LayoutBuilder(
          builder: (context, box) => Opacity(
            // Very short cards have a full-width line of text over the artwork.
            opacity:
                !isolated && (quiet || box.maxWidth < 310 || box.maxHeight < 82)
                ? .19
                : 1,
            child: RepaintBoundary(
              child: still
                  ? image(1)
                  : TweenAnimationBuilder<double>(
                      key: ValueKey(mode),
                      duration: SpaceMotion.illustrate,
                      tween: Tween(begin: 0.0, end: 1.0),
                      builder: (_, progress, _) => image(progress),
                    ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Work in a local coordinate system so taller titles and wide screens
/// preserve the proportions of the stationery. The same composition is
/// reflected as a unit for RTL, including the opening motion.
class _Miniature extends CustomPainter {
  const _Miniature(
    this.colors,
    this.mode,
    this.rtl,
    this.progress,
    this.isolated,
  );
  final ColorScheme colors;
  final SceneMode mode;
  final bool rtl, isolated;
  final double progress;

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty || !size.isFinite) return;
    final w = size.width, h = size.height;
    final scale = isolated
        ? math.min(h / 106, w / 124)
        : math.min(h / 122, w / 352);
    canvas.save();
    canvas.clipRect(Offset.zero & size);
    if (rtl) {
      canvas.translate(w, 0);
      canvas.scale(-1, 1);
    }
    canvas.translate((isolated ? .50 : .781) * w, h * .49);
    canvas.scale(scale, scale);
    final art = _Desk(canvas, colors, progress, isolated);
    switch (mode) {
      case SceneMode.plan:
        art.agenda(rtl);
      case SceneMode.library:
        art.prints();
      case SceneMode.connect:
        art.letter();
      case SceneMode.travel:
        art.balloon();
      case SceneMode.personal:
        art.bouquet();
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(_Miniature old) =>
      colors != old.colors ||
      mode != old.mode ||
      rtl != old.rtl ||
      isolated != old.isolated ||
      progress != old.progress;
}

Color _mix(Color a, Color b, double amount) => Color.lerp(a, b, amount)!;

/// A shared palette, light source and drawing vocabulary. All depth is
/// painted directly with gradients. No blurred layers, bitmaps or timers.
class _Desk {
  _Desk(this.canvas, this.colors, this.progress, this.isolated);
  final bool isolated;
  final Canvas canvas;
  final ColorScheme colors;
  final double progress;
  late final dark = colors.brightness == Brightness.dark;
  late final mono =
      (colors.primary.r - colors.primary.g).abs() < .015 &&
      (colors.primary.g - colors.primary.b).abs() < .015;
  Color ink(int rgb, [double tint = .13]) {
    final local = Color(0xff000000 | rgb);
    if (mono) {
      final v = local.r * .26 + local.g * .65 + local.b * .09;
      return Color.from(alpha: 1, red: v, green: v, blue: v);
    }
    return _mix(local, colors.primary, tint);
  }

  late final paper = ink(0xfff8ea, dark ? .21 : .025);
  late final light = ink(0xfffdf3, .01);
  late final shadow = ink(0x1b1737, .065);
  late final inkBlue = ink(0x152650, .27);
  late final blue = ink(0x366ee6, .5);
  late final sea = ink(0x19aa9d, .19);
  late final pine = ink(0x095a59, .20);
  late final peach = ink(0xffab71, .045);
  late final ruby = ink(0xb82246, .1);
  late final coral = ink(0xff544b, .06);
  late final gold = ink(0xffad30, .055);
  late final brass = ink(0x9e511e, .08);
  late final gilded = ink(0xffedab, .03);
  late final arrival = Curves.easeOutCubic.transform(progress);
  late final settle = math.sin(math.pi * progress) * (1 - progress);
  double part(double start, double end) => Curves.easeInOutCubic.transform(
    ((progress - start) / (end - start)).clamp(0.0, 1.0),
  );

  void local(
    double x,
    double y,
    double angle,
    void Function() draw, {
    double scale = 1,
  }) {
    canvas.save();
    canvas.translate(x, y);
    canvas.rotate(angle);
    canvas.scale(scale, scale);
    draw();
    canvas.restore();
  }

  Path box(double x, double y, double w, double h, [double radius = 0]) =>
      Path()..addRRect(
        RRect.fromRectAndRadius(
          Rect.fromLTWH(x, y, w, h),
          Radius.circular(radius),
        ),
      );
  Path oval(double x, double y, double rx, double ry) => Path()
    ..addOval(
      Rect.fromCenter(center: Offset(x, y), width: rx * 2, height: ry * 2),
    );
  void fill(Path shape, Color color) =>
      canvas.drawPath(shape, Paint()..color = color);
  void line(Path shape, Color color, [double width = 1]) => canvas.drawPath(
    shape,
    Paint()
      ..style = PaintingStyle.stroke
      ..color = color
      ..strokeWidth = width
      ..strokeJoin = StrokeJoin.round
      ..strokeCap = StrokeCap.round,
  );
  void dot(double x, double y, double r, Color color) =>
      canvas.drawCircle(Offset(x, y), r, Paint()..color = color);
  void gradient(Path shape, List<Color> tones, {bool across = false}) {
    final bounds = shape.getBounds();
    if (bounds.isEmpty) return;
    canvas.drawPath(
      shape,
      Paint()
        ..shader = LinearGradient(
          begin: across ? Alignment.centerLeft : Alignment.topLeft,
          end: across ? Alignment.centerRight : Alignment.bottomRight,
          colors: tones,
        ).createShader(bounds),
    );
  }

  void glow(
    double x,
    double y,
    double rx,
    double ry,
    Color color,
    double alpha,
  ) {
    local(x, y, 0, () {
      // A dedicated quick-add slot has no outer header fade. Keep the
      // glow inside its own bounds, including the halo around the moon.
      canvas.scale(
        isolated ? math.min(rx, 59 - x.abs()) : rx,
        isolated ? math.min(ry, 49 - y.abs()) : ry,
      );
      canvas.drawCircle(
        Offset.zero,
        1,
        Paint()
          ..shader = RadialGradient(
            colors: [
              color.withValues(alpha: alpha),
              color.withValues(alpha: 0),
            ],
          ).createShader(const Rect.fromLTRB(-1, -1, 1, 1)),
      );
    });
  }

  void spark(double x, double y, double radius, Color color) {
    final r =
        radius *
        (1 +
            .38 *
                math.sin(progress * math.pi * 2 + radius) *
                math.sin(progress * math.pi));
    fill(
      Path()
        ..moveTo(x, y - r)
        ..quadraticBezierTo(x + r * .14, y - r * .13, x + r * .73, y)
        ..quadraticBezierTo(x + r * .14, y + r * .13, x, y + r)
        ..quadraticBezierTo(x - r * .14, y + r * .13, x - r * .73, y)
        ..quadraticBezierTo(x - r * .14, y - r * .13, x, y - r),
      color,
    );
  }

  void wash(Color hue) {
    glow(-5, 1, 105, 62, hue, dark ? .33 : .45);
    glow(-11, -20, 59, 50, dark ? colors.primary : light, dark ? .25 : .72);
    glow(2, 34, 57, 11, shadow, dark ? .92 : .34);
  }

  void leaf(double x, double y, double length, double angle, Color color) {
    local(x, y, angle, () {
      final p = Path()
        ..moveTo(0, 0)
        ..cubicTo(-9, -9, -3, -18, 0, -20)
        ..cubicTo(6, -11, 4, -4, 0, 0);
      gradient(p, [
        _mix(color, light, .31),
        color,
        _mix(color, shadow, .28),
      ], across: true);
      line(
        Path()
          ..moveTo(0, 0)
          ..quadraticBezierTo(-1, -8, 0, -16),
        light.withValues(alpha: .55),
        .53,
      );
    }, scale: length / 20);
  }

  void agenda(bool rtl) {
    wash(peach);
    spark(-48, -20, 4.7, dark ? gilded : colors.primary);
    spark(39, -30, 3.8, dark ? light : gold);
    dot(-43, -28, 1.5, gold);
    local(-1, 5, -.2 + .09 * (1 - arrival), () {
      // Enamel cover, stitching and a block of cream paper.
      final cover = box(-32, -32, 66, 65, 7);
      fill(cover.shift(const Offset(1, 3)), shadow.withValues(alpha: .28));
      gradient(cover, [blue, colors.primary, inkBlue]);
      final page = box(-29, -31, 59, 58, 5);
      fill(page.shift(const Offset(0, 2)), _mix(paper, inkBlue, .24));
      gradient(page, [light, paper, _mix(paper, peach, .31)]);
      final band = Path()
        ..moveTo(-29, -16)
        ..lineTo(-29, -26)
        ..quadraticBezierTo(-29, -31, -24, -31)
        ..lineTo(25, -31)
        ..quadraticBezierTo(30, -31, 30, -26)
        ..lineTo(30, -16)
        ..close();
      gradient(band, [peach, coral, ruby], across: true);
      for (final x in [-20.0, -7.0, 6.0, 19.0]) {
        dot(x, -24.5, 2.7, ruby);
        gradient(box(x - 1.75, -36, 3.5, 13, 1.75), [
          brass,
          gilded,
          gold,
          brass,
        ], across: true);
      }
      for (int row = 0; row < 3; row++) {
        for (int col = 0; col < 4; col++) {
          final x = -19.0 + col * 12.0, y = -8.0 + row * 11.5;
          if (row == 1 && col == 2) continue;
          fill(
            box(x - 3.4, y - 2.3, 6.8, 4.6, 1.35),
            row == 0 && col == 0 || row == 2 && col == 3
                ? peach
                : blue.withValues(alpha: .24 + ((col + row) % 3) * .09),
          );
        }
      }
      final tick = part(.15, .78);
      local(5, 3.5, 0, () {
        dot(0, .9, 6.3, ruby);
        dot(0, 0, 6.3, coral);
        // A checkmark, like a clock or digits, keeps its handedness.
        if (rtl) canvas.scale(-1, 1);
        final check = Path()
          ..moveTo(-3, 0)
          ..lineTo(-1, 2)
          ..lineTo(3.2, -2.5);
        final metric = check.computeMetrics().first;
        line(metric.extractPath(0, metric.length * tick), light, 1.75);
      }, scale: .75 + .25 * tick + .13 * math.sin(tick * math.pi));
    });
    // The brass pencil settles against the open page.
    local(
      27 + (isolated ? 6 : 12) * (1 - arrival),
      8 - 10 * (1 - arrival),
      .56 + .33 * (1 - arrival) - .15 * settle,
      () {
        final pencil = box(-4, -27, 8, 49, 1);
        fill(pencil.shift(const Offset(1.8, 2)), shadow.withValues(alpha: .27));
        gradient(pencil, [brass, gold, gilded, gold, brass], across: true);
        gradient(box(-4, -30, 8, 8, 2.4), [coral, peach, ruby], across: true);
        gradient(box(-4.4, -25, 8.8, 5, 1), [
          inkBlue,
          blue,
          light,
          inkBlue,
        ], across: true);
        gradient(
          Path()
            ..moveTo(-4, 22)
            ..lineTo(0, 32)
            ..lineTo(4, 22)
            ..close(),
          [light, peach, brass],
          across: true,
        );
        fill(
          Path()
            ..moveTo(-1.5, 28.5)
            ..lineTo(0, 32)
            ..lineTo(1.5, 28.5),
          inkBlue,
        );
      },
    );
  }

  void prints() {
    wash(blue);
    spark(-42, 6, 5.8, dark ? light : gold);
    dot(-46, -3, 1.4, dark ? gilded : colors.primary);
    dot(43, 5, 1.7, gold);
    // The two photographs fan out from the same point.
    local(11 - 12 * (1 - arrival), 0, .24 * arrival + .10 * settle, () {
      final frame = box(-27, -33, 54, 68, 2.4);
      fill(frame.shift(const Offset(1, 2)), shadow.withValues(alpha: .20));
      gradient(frame, [paper, light, _mix(paper, blue, .35)]);
      canvas.save();
      final view = box(-23, -29, 46, 52, 1.4);
      canvas.clipPath(view);
      gradient(view, [ruby, peach, gilded]);
      dot(11, -12, 8, light);
      for (int i = 0; i < 4; i++) {
        final y = 2.0 + 6 * i;
        gradient(
          Path()
            ..moveTo(-30, y)
            ..quadraticBezierTo(-2, y + 7, 24, y - 4)
            ..lineTo(25, 30)
            ..lineTo(-31, 30)
            ..close(),
          [sea, _mix(pine, inkBlue, .25 * i)],
        );
        fill(box(7.0 + (i % 2) * 2, y + 1.5, 10, 1, .5), gilded);
      }
      canvas.restore();
    });
    local(-8 + 9 * (1 - arrival), 2, -.17 * arrival - .11 * settle, () {
      final frame = box(-30, -31, 60, 64, 2.1);
      fill(frame.shift(const Offset(1, 3)), shadow.withValues(alpha: .34));
      gradient(frame, [light, paper, _mix(paper, blue, .18)]);
      canvas.save();
      final view = box(-26, -27, 52, 46, 1.2);
      canvas.clipPath(view);
      gradient(
        view,
        dark ? [inkBlue, blue, peach] : [blue, ink(0x77baff), gilded],
      );
      dot(-12, -13, 6, gilded);
      if (dark) dot(-10, -15, 5.2, blue);
      // Snow along the mountain's illuminated edge.
      fill(
        Path()
          ..moveTo(-30, 2)
          ..lineTo(-11, -3)
          ..lineTo(-5, -1)
          ..lineTo(9, -17)
          ..lineTo(18, -5)
          ..lineTo(25, -8)
          ..lineTo(30, 9)
          ..lineTo(-30, 8)
          ..close(),
        blue,
      );
      fill(
        Path()
          ..moveTo(-5, -1)
          ..lineTo(9, -17)
          ..lineTo(5, -6)
          ..lineTo(2, -7)
          ..close(),
        light,
      );
      fill(
        Path()
          ..moveTo(5, -6)
          ..lineTo(9, -17)
          ..lineTo(15, -9)
          ..lineTo(10, -12)
          ..lineTo(9, -9)
          ..lineTo(8, -10)
          ..close(),
        _mix(blue, light, .55),
      );
      gradient(
        Path()
          ..moveTo(-30, 0)
          ..cubicTo(-8, 12, 14, -4, 30, 2)
          ..lineTo(30, 19)
          ..lineTo(-30, 19)
          ..close(),
        [sea, inkBlue],
      );
      for (int i = 0; i < 3; i++) {
        fill(
          box(-17.0 + (i % 2) * 2, 6.0 + 2 * i, 10 - i * 2.0, .7, .3),
          light.withValues(alpha: .7),
        );
      }
      for (int i = 0; i < 7; i++) {
        final x = 3.0 + i * 4;
        final top = 9.0 - i * 3.0 + (i % 2) * 5;
        fill(
          Path()
            ..moveTo(x, top)
            ..lineTo(x + 6, 20)
            ..lineTo(x - 6, 20),
          inkBlue,
        );
      }
      final glint = part(.08, .94);
      local(-51 + 102 * glint, 0, .47, () {
        gradient(box(-12, -50, 24, 100), [
          light.withValues(alpha: 0),
          light.withValues(alpha: .28),
          light.withValues(alpha: 0),
        ], across: true);
      });
      canvas.restore();
      line(
        Path()
          ..moveTo(-16, 26)
          ..quadraticBezierTo(-5, 23, 7, 25)
          ..lineTo(12, 24),
        blue.withValues(alpha: .55),
        1.2,
      );
      local(1, -31, .08, () {
        gradient(box(-11, -4, 22, 9, 1), [gilded, peach, gold], across: true);
        for (int i = 0; i < 7; i++) {
          line(
            Path()
              ..moveTo(-10 + i * 3.0, -3)
              ..relativeLineTo(2, 7),
            light.withValues(alpha: .53),
            .9,
          );
        }
      });
    });
  }

  void heart(double x, double y, double size, Color color) {
    local(x, y, 0, () {
      fill(
        Path()
          ..moveTo(0, 8)
          ..cubicTo(-3, 6, -11, -.5, -8, -5)
          ..cubicTo(-6, -8, -1, -7, 0, -4)
          ..cubicTo(1, -7, 6, -8, 8, -5)
          ..cubicTo(11, -.5, 3, 6, 0, 8),
        color,
      );
    }, scale: size / 16);
  }

  void letter() {
    wash(coral);
    spark(-34, -23, 4, dark ? light : gold);
    dot(-41, -13, 1.2, coral);
    local(-1, 9, -.15 + .10 * (1 - arrival), () {
      // An open flap is shaded beneath a note and two folded wings.
      final lining = Path()
        ..moveTo(-34, -15)
        ..lineTo(-4, -42)
        ..quadraticBezierTo(0, -45, 4, -42)
        ..lineTo(34, -15)
        ..lineTo(32, 21)
        ..lineTo(-32, 21)
        ..close();
      gradient(lining, [coral, ruby, shadow]);
      local(1, -15 + 15 * (1 - arrival), .11 - .12 * (1 - arrival), () {
        final note = box(-25, -19, 50, 42, 3);
        gradient(note, [light, paper, _mix(paper, peach, .31)]);
        heart(0, -10, 12, coral);
        for (int i = 0; i < 3; i++) {
          fill(
            box(-15, -2 + i * 4.0, 30 - i * 4.0, 1.3, .65),
            ruby.withValues(alpha: .37),
          );
        }
      });
      local(2, 2, .1 * (1 - arrival), () {
        line(
          Path()
            ..moveTo(8, -4)
            ..quadraticBezierTo(36, -16, 41, -40),
          pine,
          1.2,
        );
        leaf(35, -24, 17, -.3, sea);
        leaf(28, -18, 19, 1.34, pine);
        flower(41, -39, 10, gold, peach);
      });
      final body = box(-34, -15, 68, 40, 4);
      fill(body.shift(const Offset(0, 2)), shadow.withValues(alpha: .29));
      final wings = Path()
        ..moveTo(-34, -15)
        ..lineTo(0, 8)
        ..lineTo(34, -15)
        ..lineTo(34, 21)
        ..quadraticBezierTo(34, 25, 30, 25)
        ..lineTo(-30, 25)
        ..quadraticBezierTo(-34, 25, -34, 21)
        ..close();
      gradient(wings, [peach, coral, ruby], across: true);
      line(
        Path()
          ..moveTo(-34, -15)
          ..lineTo(0, 8)
          ..lineTo(34, -15),
        paper.withValues(alpha: .85),
        1,
      );
      final front = Path()
        ..moveTo(-33, 24)
        ..lineTo(-4, 2)
        ..quadraticBezierTo(0, -1, 4, 2)
        ..lineTo(33, 24)
        ..quadraticBezierTo(32, 25, 30, 25)
        ..lineTo(-30, 25)
        ..close();
      fill(front.shift(const Offset(1, -1.4)), ruby.withValues(alpha: .46));
      gradient(front, [paper, peach, coral]);
      // A raised wax seal catches the light at the end of the movement.
      final lock = part(.37, .9);
      local(0, 6 - 4 * (1 - lock), -.12 * (1 - lock), () {
        dot(0, 1, 9, shadow.withValues(alpha: .4));
        gradient(oval(0, 0, 9, 9), [gilded, coral, ruby, ink(0x771238)]);
        line(oval(0, 0, 7, 7), gilded, .8);
        heart(0, 0, 8, gilded);
      }, scale: .82 + .18 * lock + .12 * math.sin(math.pi * lock));
    });
  }

  void balloon() {
    wash(sea);
    spark(-32, -29, 4.5, dark ? gilded : colors.primary);
    dot(-40, -24, 1.25, dark ? light : gold);
    glow(-18, -5, 65, 43, blue, .20);
    final drift = 1 - arrival;
    dot(-18, -12, 13, dark ? light : gilded);
    if (dark) dot(-14, -15, 11, _mix(blue, inkBlue, .57));
    for (int i = 0; i < 2; i++) {
      final x = i == 0 ? -33.0 - 8 * drift : 41.0 + 6 * drift;
      final y = i == 0 ? -9.0 : -16.0;
      fill(box(x - 13, y, 26, 3, 2), light.withValues(alpha: .68));
      fill(box(x - 8, y - 3, 12, 3, 1.5), light.withValues(alpha: .64));
    }
    for (int i = 0; i < 3; i++) {
      final y = 6 + i * 6.0;
      final off = (i.isEven ? -1 : 1) * (i * 6 + 10) * drift;
      final ridge = Path()
        ..moveTo(-53, 26)
        ..cubicTo(-39 + off * .35, y + 7, -37 + off, y - 17, -17 + off, y)
        ..cubicTo(1 + off, y + 12, 24 + off, y - 18, 41, y - 5)
        ..quadraticBezierTo(51, y + 2, 56, 26)
        ..cubicTo(17, 36, -34, 37, -53, 26)
        ..close();
      gradient(ridge, [
        _mix(sea, light, .47 - i * .21),
        _mix(pine, inkBlue, i * .34),
      ]);
    }
    gradient(
      Path()
        ..moveTo(-53, 26)
        ..quadraticBezierTo(-5, 22, 56, 26)
        ..cubicTo(27, 47, -27, 44, -53, 26),
      [sea, blue, pine],
    );
    for (int i = 0; i < 4; i++) {
      fill(box(-25 + i * 2.0, 26 + i * 3.0, 15 - i * 3.0, .75, .4), gilded);
    }
    local(
      12 - 9 * drift,
      -11 + 14 * drift - .9 * settle,
      -.1 + .15 * settle,
      () {
        final silk = Path()
          ..moveTo(-7, 23)
          ..cubicTo(-10, 15, -22, 7, -22, -6)
          ..cubicTo(-22, -32, 22, -32, 22, -6)
          ..cubicTo(22, 7, 10, 15, 7, 23)
          ..close();
        gradient(silk, [ruby, coral, peach, coral, ruby], across: true);
        for (final w in [14.0, 6.0]) {
          final hem = w / 3.0;
          final panel = Path()
            ..moveTo(-hem, 23)
            ..cubicTo(-hem, 17, -w, 4, -w, -7)
            ..cubicTo(-w, -32, w, -32, w, -7)
            ..cubicTo(w, 4, hem, 17, hem, 23)
            ..close();
          gradient(
            panel,
            w == 14 ? [peach, light, gilded] : [ruby, coral, ruby],
            across: true,
          );
        }
        glow(-8, -13, 16, 15, light, .45);
        for (final x in [-5.0, 5.0]) {
          line(
            Path()
              ..moveTo(x, 23)
              ..lineTo(x * .68, 31),
            inkBlue,
            1.1,
          );
        }
        gradient(box(-7, 21, 14, 3, 1), [brass, gold, brass], across: true);
        gradient(box(-4, 30, 8, 6, 1.4), [brass, gold, brass], across: true);
        line(
          Path()
            ..moveTo(-4, 30)
            ..lineTo(4, 30),
          inkBlue,
          1.1,
        );
      },
    );
  }

  void flower(double x, double y, double radius, Color outer, Color inner) {
    local(x, y, .08 * settle, () {
      for (int i = 0; i < 6; i++) {
        local(0, 0, i * math.pi / 3, () {
          gradient(oval(0, -5, 3.8, 5), [inner, outer, _mix(outer, ruby, .42)]);
        });
      }
      dot(0, 0, 3.2, brass);
      dot(-.4, -.5, 2.5, gold);
      dot(-1, -1, .8, light);
    }, scale: radius / 10);
  }

  void bouquet() {
    wash(sea);
    spark(-36, 4, 4.5, dark ? gilded : colors.primary);
    spark(30, 10, 3.4, gold);
    // Cut stems sway from the neck of the vase. The glaze stays still.
    local(0, 5, -.16 * (1 - arrival) + .10 * settle, () {
      for (final (x, y) in [
        (-29.0, -27.0),
        (-6.0, -41.0),
        (20.0, -34.0),
        (37.0, -16.0),
      ]) {
        line(
          Path()
            ..moveTo(0, 5)
            ..quadraticBezierTo(x * .18, y * .61, x, y),
          pine,
          1.3,
        );
      }
      leaf(-8, -12, 24, -1.3, pine);
      leaf(11, -14, 19, .82, sea);
      leaf(0, -13, 17, .27, pine);
      leaf(-18, -21, 17, -.57, sea);
      leaf(15, -28, 20, 1.01, pine);
      leaf(5, -6, 22, 1.6, sea);
      leaf(-1, -25, 20, -1.16, pine);
      flower(-29, -26, 10, gold, gilded);
      flower(37, -16, 7, peach, paper);
      flower(-6, -36, 12, ruby, coral);
      flower(15, -28, 11, peach, light);
    });
    final vase = Path()
      ..moveTo(-11, -6)
      ..cubicTo(-8, 8, -33, 7, -21, 28)
      ..quadraticBezierTo(-18, 34, -12, 35)
      ..lineTo(12, 35)
      ..quadraticBezierTo(18, 34, 21, 28)
      ..cubicTo(33, 7, 8, 8, 11, -6)
      ..close();
    gradient(vase, [
      inkBlue,
      blue,
      _mix(sea, light, .35),
      sea,
      pine,
      inkBlue,
    ], across: true);
    glow(-11, 13, 11, 9, light, .51);
    line(
      Path()
        ..moveTo(-23, 20)
        ..quadraticBezierTo(0, 28, 23, 20),
      gilded,
      1.4,
    );
    line(
      Path()
        ..moveTo(-20, 29)
        ..quadraticBezierTo(0, 34, 20, 29),
      gold,
      .7,
    );
    gradient(box(-12, -6, 24, 3, 1.2), [
      brass,
      gilded,
      gold,
      brass,
    ], across: true);
    gradient(box(-14, 34, 28, 3, 1.3), [
      brass,
      gilded,
      gold,
      brass,
    ], across: true);
  }
}
