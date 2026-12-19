import 'header_art.dart';

import 'package:onespace/theme/space_icon.dart';

import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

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

class SceneArt extends StatelessWidget {
  const SceneArt({super.key, required this.mode});
  final SceneMode mode;
  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final rtl = Directionality.of(context) == TextDirection.rtl;
    final still =
        MediaQuery.disableAnimationsOf(context) ||
        MediaQuery.accessibleNavigationOf(context);
    final quiet = MediaQuery.textScalerOf(context).scale(16) > 21;
    return IgnorePointer(
      child: RepaintBoundary(
        child: TweenAnimationBuilder<double>(
          key: ValueKey(mode),
          duration: still ? Duration.zero : const Duration(milliseconds: 1150),
          tween: Tween(begin: still ? 1.0 : 0.0, end: 1),
          curve: Curves.easeOutCubic,
          builder: (_, t, _) => CustomPaint(
            painter: _Miniature(scheme, mode, rtl, quiet, t),
            size: Size.infinite,
          ),
        ),
      ),
    );
  }
}

class _Miniature extends CustomPainter {
  const _Miniature(this.c, this.mode, this.rtl, this.quiet, this.t);
  final ColorScheme c;
  final SceneMode mode;
  final bool rtl, quiet;
  final double t;
  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width, h = size.height;
    if (w == 0 || h == 0) return;
    final dark = c.brightness == Brightness.dark;
    final (sky, far, near) = switch (mode) {
      SceneMode.plan => (0xfff8be85, 0xffd36d57, 0xff963e58),
      SceneMode.travel => (0xff91ced1, 0xff39898c, 0xff134759),
      SceneMode.library => (0xffa5c4ef, 0xff6172ab, 0xff34336b),
      SceneMode.connect => (0xffffafaa, 0xffcd5072, 0xff852e58),
      SceneMode.personal => (0xffc1aadf, 0xff8967ad, 0xff463268),
    };
    final mono = c.primary.r == c.primary.g && c.primary.g == c.primary.b;
    Color pigment(int value, double amount) =>
        Color.lerp(Color(value), c.primary, mono ? 1 : amount)!;
    final horizon = pigment(sky, .35),
        rock = pigment(far, .42),
        ink = pigment(near, dark ? .52 : .46);
    final paper = Color.alphaBlend(
      horizon.withValues(alpha: dark ? .13 : .21),
      c.surface,
    );
    final bounds = Offset.zero & size;
    canvas.save();
    canvas.clipRect(bounds);
    if (rtl) {
      canvas.translate(w, 0);
      canvas.scale(-1, 1);
    }
    canvas.drawRect(
      bounds,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.bottomLeft,
          end: Alignment.topRight,
          colors: [
            paper,
            c.surface,
            Color.alphaBlend(
              horizon.withValues(alpha: dark ? .38 : .73),
              paper,
            ),
          ],
          stops: const [0, .31, 1],
        ).createShader(bounds),
    );
    canvas.save();
    final scale = math.min(h / 120, w / 275);
    canvas.translate(w, h);
    canvas.scale(scale);
    canvas.translate(-180, -120);
    final warm = mono ? c.onSurface : const Color(0xffffda96);
    final light = mono ? c.surface : const Color(0xfffff5dd);
    void line(Path path, Color color, [double weight = 1]) => canvas.drawPath(
      path,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeCap = StrokeCap.round
        ..strokeWidth = weight
        ..color = color,
    );
    void fill(Path path, Color color) =>
        canvas.drawPath(path, Paint()..color = color);
    void disc(double x, double y, double r, Color color) =>
        canvas.drawCircle(Offset(x, y), r, Paint()..color = color);
    void star(double x, double y, double r) {
      fill(
        Path()
          ..moveTo(x, y - r)
          ..quadraticBezierTo(x, y, x + r * .72, y)
          ..quadraticBezierTo(x, y, x, y + r)
          ..quadraticBezierTo(x, y, x - r * .72, y)
          ..quadraticBezierTo(x, y, x, y - r),
        light,
      );
    }

    final y = 43 + 14 * (1 - t);
    disc(121, y, 38, light.withValues(alpha: .15));
    disc(121, y, 30, light.withValues(alpha: .23));
    disc(121, y, 23, warm);
    disc(121, y - 1, 21, light.withValues(alpha: .70));
    if (mode == SceneMode.personal || mode == SceneMode.library) {
      disc(128, y - 7, 19, Color.lerp(horizon, paper, .23)!);
    }
    for (int i = 0; i < 14; i++) {
      star(
        55 + (i * 71 % 121).toDouble(),
        7 + (i * 13 % 56).toDouble(),
        (i % 3 + 1) * (1 + t) * .75,
      );
    }
    for (int i = 0; i < 3; i++) {
      final dx = (1 - t) * (9 + i * 6);
      final dy = i * 14.0;
      final ridge = Path()
        ..moveTo(-70, 125)
        ..cubicTo(16, 129, 25, 62 + dy, 80 + dx, 70 + dy)
        ..cubicTo(
          127 + dx,
          82 + dy,
          137 - dx,
          28 + dy * 1.7,
          192,
          47 + dy * 1.4,
        )
        ..lineTo(192, 130)
        ..close();
      fill(ridge, [rock.withValues(alpha: .42), rock, ink][i]);
      line(ridge, light.withValues(alpha: .6), .65);
    }
    switch (mode) {
      case SceneMode.travel:
        for (int j = 0; j < 6; j++) {
          final r = 72 + j * 10.0;
          fill(
            Path()
              ..moveTo(12, r + 29)
              ..quadraticBezierTo(77, r - 13, 115, r)
              ..quadraticBezierTo(138, r + 6, 188, r - 8)
              ..lineTo(188, 125)
              ..lineTo(12, 125),
            Color.lerp(horizon, ink, j / 5)!,
          );
          line(
            Path()
              ..moveTo(110 + (j % 2) * 8, r + 4)
              ..relativeLineTo(21, 0),
            light,
            .85,
          );
        }
        canvas.translate((1 - t) * 14, 0);
        fill(
          Path()
            ..moveTo(131, 42)
            ..lineTo(131, 81)
            ..lineTo(107, 81)
            ..close(),
          light,
        );
        fill(
          Path()
            ..moveTo(134, 52)
            ..lineTo(152, 81)
            ..lineTo(134, 81)
            ..close(),
          warm,
        );
        fill(
          Path()
            ..moveTo(104, 84)
            ..lineTo(157, 84)
            ..lineTo(148, 91)
            ..lineTo(113, 91)
            ..close(),
          ink,
        );
      case SceneMode.plan:
        for (int i = 0; i < 4; i++) {
          final x = 81.0 + i * 21, yy = 35.0 + (i % 2) * 11;
          line(
            Path()
              ..moveTo(x - 6, yy - 2)
              ..quadraticBezierTo(x - 1, yy - 2, x, yy + 2)
              ..quadraticBezierTo(x + 1, yy - 3, x + 6, yy - 4),
            ink,
            1.35,
          );
        }
        for (int j = 0; j < 4; j++) {
          final x = 117 + j * 17.0, b = 106 - (j % 2) * 12.0;
          final len = 23 + j * 6.0;
          line(
            Path()
              ..moveTo(x, b)
              ..relativeLineTo(0, -len),
            ink,
            1.7,
          );
          for (int i = 1; i < 6; i++) {
            final a = b - len + i * len / 7;
            fill(
              Path()
                ..moveTo(x, a - 9)
                ..lineTo(x + i * 2, a + 5)
                ..lineTo(x - i * 2, a + 5)
                ..close(),
              ink,
            );
          }
        }
      case SceneMode.connect:
      case SceneMode.library:
        canvas.translate(123, 76 + 10 * (1 - t));
        canvas.rotate(-.14);
        final mail = mode == SceneMode.connect;
        final rect = Rect.fromCenter(
          center: Offset.zero,
          width: 68,
          height: mail ? 46 : 64,
        );
        final shadow = RRect.fromRectAndRadius(rect, const Radius.circular(5));
        canvas.drawRRect(
          shadow.shift(const Offset(0, 4)),
          Paint()..color = ink.withValues(alpha: .36),
        );
        canvas.drawRRect(shadow, Paint()..color = light);
        if (mail) {
          fill(
            Path()
              ..moveTo(-33, -19)
              ..lineTo(0, 7)
              ..lineTo(33, -19)
              ..lineTo(33, 18)
              ..lineTo(-33, 18)
              ..close(),
            warm,
          );
          fill(
            Path()
              ..moveTo(-33, 20)
              ..lineTo(0, -5)
              ..lineTo(33, 20)
              ..close(),
            light,
          );
          line(
            Path()
              ..moveTo(-32, -20)
              ..lineTo(0, 6)
              ..lineTo(32, -20),
            rock,
            .85,
          );
          disc(0, 4, 8, rock);
          fill(
            Path()
              ..moveTo(0, 8)
              ..cubicTo(-10, 1, -2, -2, 0, 2)
              ..cubicTo(2, -2, 10, 1, 0, 8),
            light,
          );
        } else {
          canvas.drawRect(
            const Rect.fromLTRB(-29, -27, 29, 16),
            Paint()..color = horizon,
          );
          disc(13, -13, 7, light);
          fill(
            Path()
              ..moveTo(-29, 4)
              ..lineTo(-12, -15)
              ..lineTo(9, 16)
              ..lineTo(-29, 16)
              ..close(),
            rock,
          );
          fill(
            Path()
              ..moveTo(-29, 16)
              ..lineTo(12, -5)
              ..lineTo(29, 7)
              ..lineTo(29, 16)
              ..close(),
            ink,
          );
          line(
            Path()
              ..moveTo(-16, 24)
              ..lineTo(16, 24),
            rock,
            .85,
          );
        }
      case SceneMode.personal:
        for (int j = 0; j < 2; j++) {
          canvas.save();
          canvas.translate(139 + j * 19.0, 124);
          canvas.rotate(-.48 + j * .68 + (1 - t) * .13);
          line(
            Path()
              ..moveTo(0, 0)
              ..lineTo(0, -72),
            light,
            .9,
          );
          for (int i = 0; i < 8; i++) {
            final s = i.isEven ? 1.0 : -1.0, v = -12.0 - i * 8;
            fill(
              Path()
                ..moveTo(0, v)
                ..quadraticBezierTo(s * 17, v - 6, s * 18, v - 21)
                ..quadraticBezierTo(s * 2, v - 16, 0, v),
              i.isEven ? warm : light,
            );
          }
          canvas.restore();
        }
    }
    canvas.restore();
    final fade = quiet || w < 310;
    canvas.drawRect(
      bounds,
      Paint()
        ..shader = LinearGradient(
          colors: [
            paper,
            paper.withValues(alpha: .92),
            paper.withValues(alpha: fade ? .8 : 0),
          ],
          stops: const [0, .56, .78],
        ).createShader(bounds),
    );
    canvas.restore();
  }

  @override
  bool shouldRepaint(_Miniature old) =>
      c != old.c ||
      mode != old.mode ||
      rtl != old.rtl ||
      quiet != old.quiet ||
      t != old.t;
}
