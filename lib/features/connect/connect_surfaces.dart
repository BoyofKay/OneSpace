import 'package:onespace/theme/destination_mark.dart';
import 'package:onespace/theme/space_icon.dart';
import 'package:onespace/theme/scene.dart';

import 'paper_sky.dart';

import 'package:material_ui/material_ui.dart';
import 'package:onespace/l10n/phrases.dart';

const midnight = Color(0xff371824);
const violet = Color(0xff773f65);
const rose = Color(0xffc5848a);
const sage = Color(0xff8c9d86);

/// A high contrast title with a small illustrated vignette. The content
/// determines the height even with larger accessibility text.
class ConnectCover extends StatelessWidget {
  const ConnectCover({
    super.key,
    required this.title,
    required this.icon,
    this.caption,
    this.accent = violet,
    this.child,
    this.compactPreview = false,
  });
  final String title;
  final String? caption;
  final IconData icon;
  final Color accent;
  final Widget? child;
  final bool compactPreview;
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final ar = OneSpacePhrases.arabic;
    if (!compactPreview && child == null) {
      return Padding(
        padding: const EdgeInsets.only(bottom: 16),
        child: SceneHeader(
          title: title,
          icon: icon,
          detail: caption,
          mode: SceneMode.connect,
        ),
      );
    }
    return Padding(
      padding: const EdgeInsets.only(bottom: 16),
      child: PaperSky(
        tint: accent,
        child: Padding(
          padding: EdgeInsets.all(compactPreview ? 15 : 20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Semantics(
                      header: true,
                      child: Text(
                        title,
                        maxLines: compactPreview ? 2 : null,
                        overflow: compactPreview ? TextOverflow.ellipsis : null,
                        style: theme.textTheme.headlineSmall?.copyWith(
                          fontFamily: ar ? null : 'Editorial',
                          fontSize: compactPreview ? 23 : 27,
                          fontWeight: FontWeight.w600,
                          height: 1.15,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  DecoratedBox(
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: scheme.surface.withValues(alpha: .9),
                      boxShadow: [
                        BoxShadow(
                          color: accent.withValues(alpha: .19),
                          blurRadius: 12,
                          offset: const Offset(0, 4),
                        ),
                      ],
                    ),
                    child: Padding(
                      padding: const EdgeInsets.all(12),
                      child: SpaceIcon(icon, color: scheme.onSurface, size: 23),
                    ),
                  ),
                ],
              ),
              if (caption != null) ...[
                const SizedBox(height: 10),
                Text(
                  caption!,
                  maxLines: compactPreview ? 2 : null,
                  overflow: compactPreview ? TextOverflow.ellipsis : null,
                  style: theme.textTheme.bodyMedium?.copyWith(
                    height: 1.42,
                    color: scheme.onSurface,
                  ),
                ),
              ],
              if (child != null) ...[const SizedBox(height: 14), child!],
            ],
          ),
        ),
      ),
    );
  }
}

/// Intrinsic-height layout for long Arabic labels and large type. Entries
/// wrap into one column on compact or highly scaled screens.
class ConnectShelf extends StatelessWidget {
  const ConnectShelf({super.key, required this.children});
  final List<Widget> children;
  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, box) {
      final scale = (MediaQuery.textScalerOf(context).scale(14) / 14).clamp(
        1.0,
        2.0,
      );
      final columns = ((box.maxWidth + 12) / (151 * scale)).floor().clamp(1, 4);
      // Stretch to the tallest label in each row, including translations
      // and subtitles. Leave empty slots on the last row at the same width.
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (var start = 0; start < children.length; start += columns) ...[
            if (start > 0) const SizedBox(height: 12),
            IntrinsicHeight(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  for (var slot = 0; slot < columns; slot++) ...[
                    if (slot > 0) const SizedBox(width: 12),
                    Expanded(
                      child: start + slot < children.length
                          ? children[start + slot]
                          : const SizedBox.shrink(),
                    ),
                  ],
                ],
              ),
            ),
          ],
        ],
      );
    },
  );
}

class ConnectTile extends StatelessWidget {
  const ConnectTile({
    super.key,
    required this.title,
    required this.symbol,
    required this.accent,
    this.subtitle,
    this.onTap,
    this.busy = false,
    this.navigate = false,
  });
  final Widget symbol;
  final Color accent;
  final String title;
  final String? subtitle;
  final VoidCallback? onTap;
  final bool busy, navigate;
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    final base = theme.colorScheme.surface;
    final ink = theme.colorScheme.onSurface;
    return Material(
      color: base,
      borderRadius: BorderRadius.circular(23),
      clipBehavior: Clip.antiAlias,
      child: Ink(
        decoration: BoxDecoration(
          gradient: MediaQuery.highContrastOf(context)
              ? null
              : LinearGradient(
                  begin: AlignmentDirectional.topStart,
                  end: AlignmentDirectional.bottomEnd,
                  colors: [
                    Color.alphaBlend(accent.withValues(alpha: .135), base),
                    Color.alphaBlend(accent.withValues(alpha: .04), base),
                  ],
                ),
        ),
        child: InkWell(
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.all(15),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Container(
                      width: 48,
                      height: 48,
                      alignment: Alignment.center,
                      decoration: symbol is DestinationMark
                          ? null
                          : BoxDecoration(
                              borderRadius: BorderRadius.circular(16),
                              color: Color.alphaBlend(
                                accent.withValues(alpha: .14),
                                base,
                              ),
                            ),
                      child: busy
                          ? const SizedBox.square(
                              dimension: 22,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : symbol,
                    ),
                    const Spacer(),
                    SpaceIcon(
                      subtitle == null && !navigate
                          ? Icons.send_rounded
                          : Icons.arrow_forward_rounded,
                      size: 18,
                      color: ink.withValues(alpha: .68),
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                Text(
                  title,
                  style: theme.textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.w700,
                    height: 1.3,
                  ),
                ),
                if (subtitle != null) ...[
                  const SizedBox(height: 4),
                  Text(
                    subtitle!,
                    style: theme.textTheme.bodySmall?.copyWith(color: ink),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class LetterPaper extends StatelessWidget {
  const LetterPaper({
    super.key,
    required this.children,
    this.onTap,
    this.draft = false,
  });
  final List<Widget> children;
  final VoidCallback? onTap;
  final bool draft;
  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: Material(
        color: Color.alphaBlend(
          (draft ? scheme.tertiary : rose).withValues(alpha: .075),
          scheme.surface,
        ),
        shape: RoundedRectangleBorder(
          borderRadius: const BorderRadiusDirectional.only(
            topStart: Radius.circular(6),
            topEnd: Radius.circular(25),
            bottomStart: Radius.circular(25),
            bottomEnd: Radius.circular(25),
          ),
          side: BorderSide(color: scheme.onSurface.withValues(alpha: .12)),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.all(18),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    SpaceIcon(
                      draft
                          ? Icons.draw_outlined
                          : Icons.mark_email_read_outlined,
                      size: 22,
                      color: scheme.primary,
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: CustomPaint(
                        size: const Size.fromHeight(16),
                        painter: _Postmark(
                          scheme.primary,
                          Directionality.of(context) == TextDirection.rtl,
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    ExcludeSemantics(
                      child: Transform.rotate(
                        angle: Directionality.of(context) == TextDirection.rtl
                            ? .12
                            : -.12,
                        child: CustomPaint(
                          painter: _WaxSeal(
                            draft ||
                                    scheme.primary.r == scheme.primary.g &&
                                        scheme.primary.g == scheme.primary.b
                                ? scheme.primary
                                : Color.lerp(
                                    const Color(0xffc52f53),
                                    scheme.tertiary,
                                    .23,
                                  )!,
                          ),
                          child: SizedBox.square(
                            dimension: 34,
                            child: Center(
                              child: SpaceIcon(
                                draft
                                    ? Icons.lock_outline_rounded
                                    : Icons.favorite_rounded,
                                size: 15,
                                color: const Color(0xfffff3d4),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                ...children,
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class FeelingScale extends StatelessWidget {
  const FeelingScale({super.key, required this.value, required this.onChanged});
  final int value;
  final ValueChanged<int>? onChanged;
  static const words = ['Very low', 'Low', 'Okay', 'Good', 'Great'];
  static const icons = [
    Icons.sentiment_very_dissatisfied,
    Icons.sentiment_dissatisfied,
    Icons.sentiment_neutral,
    Icons.sentiment_satisfied,
    Icons.sentiment_very_satisfied,
  ];
  static const tones = [
    Color(0xffa6b7f5),
    Color(0xff8ed2e8),
    Color(0xffdbd8c1),
    Color(0xffffca70),
    Color(0xffff948d),
  ];
  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Text(
        tt('How do you feel? *'),
        style: Theme.of(context).textTheme.titleLarge
            ?.copyWith(fontFamily: OneSpacePhrases.arabic ? null : 'Editorial'),
      ),
      const SizedBox(height: 12),
      MoodFaces(selected: value, onChanged: onChanged),
      const SizedBox(height: 14),
    ],
  );
}

class MoodFaces extends StatelessWidget {
  const MoodFaces({super.key, this.selected, required this.onChanged});
  final int? selected;
  final ValueChanged<int>? onChanged;
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final still =
        MediaQuery.disableAnimationsOf(context) ||
        MediaQuery.accessibleNavigationOf(context) ||
        MediaQuery.highContrastOf(context);
    return LayoutBuilder(
      builder: (context, box) {
        final scale = MediaQuery.textScalerOf(context).scale(12);
        final columns = box.maxWidth >= 260 && scale < 17
            ? 5
            : box.maxWidth >= 210
            ? 3
            : 2;
        return Wrap(
          alignment: WrapAlignment.center,
          runSpacing: 8,
          children: [
            for (int i = 0; i < 5; i++)
              SizedBox(
                width: box.maxWidth / columns,
                child: Semantics(
                  button: true,
                  selected: selected == i + 1,
                  enabled: onChanged != null,
                  child: Material(
                    color: Colors.transparent,
                    child: InkWell(
                      key: Key('mood-${i + 1}'),
                      borderRadius: BorderRadius.circular(16),
                      onTap: onChanged == null ? null : () => onChanged!(i + 1),
                      child: Column(
                        children: [
                          AnimatedContainer(
                            duration: still
                                ? Duration.zero
                                : const Duration(milliseconds: 160),
                            padding: const EdgeInsets.all(3),
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              border: Border.all(
                                width: 1.5,
                                color: selected == i + 1
                                    ? theme.colorScheme.primary
                                    : Colors.transparent,
                              ),
                            ),
                            child: AnimatedScale(
                              scale: selected == i + 1 ? 1 : .92,
                              duration: still
                                  ? Duration.zero
                                  : const Duration(milliseconds: 290),
                              curve: Curves.easeOutBack,
                              child: JournalFace(
                                mood: i + 1,
                                size: (box.maxWidth / columns - 10).clamp(
                                  30.0,
                                  56.0,
                                ),
                              ),
                            ),
                          ),
                          const SizedBox(height: 3),
                          Text(
                            tt(FeelingScale.words[i]),
                            textAlign: TextAlign.center,
                            style: theme.textTheme.labelMedium?.copyWith(
                              fontSize: 12,
                              fontWeight: selected == i + 1
                                  ? FontWeight.bold
                                  : FontWeight.w500,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
          ],
        );
      },
    );
  }
}

class JournalFace extends StatelessWidget {
  const JournalFace({
    super.key,
    required this.mood,
    required this.size,
    this.label,
  });
  final int mood;
  final double size;
  final String? label;
  @override
  Widget build(BuildContext context) => Semantics(
    label: label,
    child: SizedBox.square(
      dimension: size,
      child: CustomPaint(
        painter: _MoodFace(
          mood - 1,
          Theme.of(context).colorScheme,
          MediaQuery.highContrastOf(context),
        ),
      ),
    ),
  );
}

/// The same porcelain face is used in the selector and the journal.
class _MoodFace extends CustomPainter {
  const _MoodFace(this.mood, this.scheme, this.contrast);
  final int mood;
  final ColorScheme scheme;
  final bool contrast;

  @override
  void paint(Canvas canvas, Size size) {
    final primary = scheme.primary;
    final mono = primary.r == primary.g && primary.g == primary.b;
    final base = mono
        ? const Color(0xffd2d4da)
        : Color.lerp(FeelingScale.tones[mood], primary, .06)!;
    final ink = mono || contrast ? Colors.black : const Color(0xff342036);
    const bounds = Rect.fromLTWH(0, 0, 56, 56);
    canvas.save();
    canvas.scale(size.width / 56, size.height / 56);
    final paint = Paint();
    final pen = Paint()
      ..color = ink
      ..style = PaintingStyle.stroke
      ..strokeWidth = contrast ? 3 : 2.35
      ..strokeCap = StrokeCap.round;
    canvas.drawOval(
      bounds,
      paint
        ..shader = RadialGradient(
          center: const Alignment(-.24, -.35),
          radius: .70,
          colors: [
            Color.lerp(base, Colors.white, .58)!,
            base,
            Color.lerp(base, ink, .29)!,
            Color.lerp(base, Colors.white, .32)!,
          ],
          stops: const [0, .63, .91, 1],
        ).createShader(bounds),
    );
    paint.shader = null;
    if (contrast) {
      canvas.drawCircle(
        const Offset(28, 28),
        27,
        Paint()
          ..color = ink
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.9,
      );
    } else {
      canvas.drawPath(
        Path()
          ..moveTo(10, 14)
          ..quadraticBezierTo(15, 6, 26, 5),
        Paint()
          ..style = PaintingStyle.stroke
          ..color = Colors.white54
          ..strokeWidth = 2.6
          ..strokeCap = StrokeCap.round,
      );
    }
    for (final side in [-1.0, 1.0]) {
      final x = 28 + 9.5 * side;
      final cheek = Rect.fromCenter(
        center: Offset(x + 5 * side, 31),
        width: 11,
        height: 7,
      );
      if (!contrast && !mono) {
        canvas.drawOval(
          cheek,
          Paint()
            ..shader = const RadialGradient(
              colors: [Color(0xbaff7677), Color(0x00ff7677)],
              radius: .6,
            ).createShader(cheek),
        );
      }
      if (mood == 1 || mood == 4) {
        canvas.drawPath(
          Path()
            ..moveTo(x - 4, 24)
            ..quadraticBezierTo(x, mood == 1 ? 29 : 16, x + 4, 24),
          pen,
        );
      } else {
        canvas.drawOval(
          Rect.fromCenter(center: Offset(x, 24), width: 4.6, height: 6),
          paint..color = ink,
        );
        canvas.drawCircle(
          Offset(x - .65, 22.85),
          .8,
          paint..color = Colors.white,
        );
      }
      if (mood == 0) {
        canvas.drawPath(
          Path()
            ..moveTo(x - 3 * side, 15)
            ..quadraticBezierTo(x, 18.5, x + 4 * side, 18),
          pen,
        );
      }
    }
    if (mood == 4) {
      final smile = Path()
        ..moveTo(18, 34)
        ..quadraticBezierTo(28, 36, 38, 34)
        ..cubicTo(36, 46, 20, 46, 18, 34)
        ..close();
      canvas.drawPath(smile, paint..color = ink);
      canvas.clipPath(smile);
      canvas.drawOval(
        const Rect.fromLTWH(21, 39, 15, 8),
        paint..color = mono ? Colors.white70 : const Color(0xffff8299),
      );
    } else {
      final span = [8.0, 6.0, 5.0, 8.0][mood];
      canvas.drawPath(
        Path()
          ..moveTo(28 - span, 36)
          ..quadraticBezierTo(
            28,
            [25.0, 31.0, 36.0, 45.0][mood],
            28 + span,
            36,
          ),
        pen,
      );
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(_MoodFace old) =>
      old.mood != mood || old.scheme != scheme || old.contrast != contrast;
}

class _Postmark extends CustomPainter {
  const _Postmark(this.ink, this.rtl);
  final Color ink;
  final bool rtl;
  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;
    canvas.save();
    if (rtl) {
      canvas.translate(size.width, 0);
      canvas.scale(-1, 1);
    }
    final line = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = .9
      ..shader = LinearGradient(
        colors: [ink.withValues(alpha: .04), ink.withValues(alpha: .40)],
      ).createShader(Offset.zero & size);
    final w = size.width;
    final step = w / (w / 49).ceil();
    for (final y in [3.0, 8.0, 13.0]) {
      final wave = Path()..moveTo(0, y);
      for (var x = 0.0; x < w - .01; x += step) {
        wave.relativeCubicTo(.34 * step, -5, .66 * step, 5, step, 0);
      }
      canvas.drawPath(wave, line);
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(_Postmark old) => old.ink != ink || old.rtl != rtl;
}

class _WaxSeal extends CustomPainter {
  const _WaxSeal(this.color);
  final Color color;
  static final _edge = Path()
    ..moveTo(16, 1)
    ..cubicTo(22, -1, 24, 4, 28, 5)
    ..cubicTo(34, 9, 31, 11, 33, 16)
    ..cubicTo(35, 22, 30, 23, 29, 27)
    ..cubicTo(26, 34, 24, 30, 19, 33)
    ..cubicTo(13, 35, 12, 31, 8, 31)
    ..cubicTo(2, 30, 4, 25, 1, 21)
    ..cubicTo(-2, 16, 2, 14, 2, 10)
    ..cubicTo(3, 5, 9, 6, 10, 3)
    ..quadraticBezierTo(12, 1, 16, 1)
    ..close();
  @override
  void paint(Canvas canvas, Size size) {
    final shade = Color.lerp(color, Colors.black, .52)!;
    final glint = Color.lerp(color, Colors.white, .4)!;
    const bounds = Rect.fromLTWH(0, 0, 34, 34);
    const center = Offset(17, 17);
    canvas.drawShadow(_edge, Colors.black54, 2, false);
    canvas.drawPath(
      _edge,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [glint, color, shade, color, shade],
        ).createShader(bounds),
    );
    final inset = Paint()
      ..shader = RadialGradient(
        colors: [Color.lerp(color, Colors.black, .30)!, shade, glint, shade],
        stops: const [0, .55, .62, .72],
        radius: .57,
      ).createShader(bounds);
    canvas.drawCircle(center, 13, inset);
  }

  @override
  bool shouldRepaint(_WaxSeal old) => color != old.color;
}
