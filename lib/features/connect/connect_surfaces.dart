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
    return Container(
      margin: const EdgeInsets.only(bottom: 16),
      padding: const EdgeInsetsDirectional.fromSTEB(0, 8, 0, 16),
      decoration: BoxDecoration(
        border: Border(
          bottom: BorderSide(
            color: scheme.onSurface.withValues(alpha: .17),
            width: .7,
          ),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  title,
                  maxLines: compactPreview ? 2 : null,
                  overflow: compactPreview ? TextOverflow.ellipsis : null,
                  style: theme.textTheme.headlineSmall?.copyWith(
                    fontFamily: ar ? null : 'Editorial',
                    fontSize: compactPreview ? 23 : 27,
                    fontWeight: FontWeight.w600,
                    height: 1.18,
                  ),
                ),
              ),
              const SizedBox(width: 10),
              CircleAvatar(
                radius: 22,
                backgroundColor: accent.withValues(alpha: .16),
                child: Icon(icon, color: scheme.onSurface, size: 20),
              ),
            ],
          ),
          if (caption != null) ...[
            const SizedBox(height: 9),
            Text(
              caption!,
              maxLines: compactPreview ? 2 : null,
              overflow: compactPreview ? TextOverflow.ellipsis : null,
              style: theme.textTheme.bodyMedium?.copyWith(
                height: 1.4,
                color: scheme.onSurfaceVariant,
              ),
            ),
          ],
          if (child != null) ...[const SizedBox(height: 16), child!],
        ],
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
      final width = (box.maxWidth - 12 * (columns - 1)) / columns;
      return Wrap(
        spacing: 12,
        runSpacing: 12,
        children: [
          for (final child in children) SizedBox(width: width, child: child),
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
  });
  final Widget symbol;
  final Color accent;
  final String title;
  final String? subtitle;
  final VoidCallback? onTap;
  final bool busy;
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final dark = theme.brightness == Brightness.dark;
    final base = theme.colorScheme.surface;
    final ink = theme.colorScheme.onSurface;
    return Material(
      color: Color.alphaBlend(accent.withValues(alpha: dark ? .18 : .12), base),
      borderRadius: BorderRadius.circular(23),
      clipBehavior: Clip.antiAlias,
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
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: base.withValues(alpha: .85),
                    ),
                    child: busy
                        ? const SizedBox.square(
                            dimension: 22,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : symbol,
                  ),
                  const Spacer(),
                  Icon(
                    subtitle == null
                        ? Icons.send_rounded
                        : Icons.arrow_forward_rounded,
                    size: 18,
                    color: ink.withValues(alpha: .68),
                  ),
                ],
              ),
              const SizedBox(height: 18),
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
    final dark = Theme.of(context).brightness == Brightness.dark;
    return Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: Material(
        color: dark ? const Color(0xff30252a) : const Color(0xfffff9f4),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(20),
          side: BorderSide(
            color: (dark ? Colors.white : midnight).withValues(alpha: .10),
          ),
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
                    Icon(
                      draft
                          ? Icons.draw_outlined
                          : Icons.mark_email_read_outlined,
                      color: dark ? const Color(0xffeec1c8) : midnight,
                      size: 22,
                    ),
                    const SizedBox(width: 12),
                    Expanded(child: Divider(color: rose.withValues(alpha: .6))),
                    const SizedBox(width: 12),
                    const Icon(Icons.favorite_rounded, color: rose, size: 17),
                  ],
                ),
                const SizedBox(height: 14),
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
    Color(0xffe8d5d9),
    Color(0xffedd3c9),
    Color(0xfff4dcc5),
    Color(0xffe2dcca),
    Color(0xfff1c7bf),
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
                            duration: const Duration(milliseconds: 180),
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
                            child: Container(
                              width: (box.maxWidth / columns - 10).clamp(
                                30.0,
                                56.0,
                              ),
                              height: (box.maxWidth / columns - 10).clamp(
                                30.0,
                                56.0,
                              ),
                              decoration: BoxDecoration(
                                shape: BoxShape.circle,
                                color: FeelingScale.tones[i],
                              ),
                              child: CustomPaint(painter: _MoodFace(i)),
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

class _MoodFace extends CustomPainter {
  const _MoodFace(this.mood);
  final int mood;
  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = midnight
      ..strokeWidth = 1.65
      ..strokeCap = StrokeCap.round
      ..style = PaintingStyle.stroke;
    canvas.scale(size.width / 56, size.height / 56);
    for (final x in [19.0, 37.0]) {
      if (mood == 1 || mood == 4) {
        canvas.drawPath(
          Path()
            ..moveTo(x - 4, 23)
            ..quadraticBezierTo(x, mood == 1 ? 27 : 16, x + 4, 23),
          paint,
        );
      } else {
        canvas.drawCircle(Offset(x, 23), 1, paint);
      }
      if (mood == 0) {
        canvas.drawLine(
          Offset(x - 3, x == 19 ? 17 : 14),
          Offset(x + 3, x == 19 ? 14 : 17),
          paint,
        );
      }
    }
    final extent = mood == 4 ? 11.0 : 8.0;
    canvas.drawPath(
      Path()
        ..moveTo(28 - extent, 35)
        ..quadraticBezierTo(
          28,
          [24.0, 31.0, 35.0, 43.0, 49.0][mood],
          28 + extent,
          35,
        ),
      paint,
    );
  }

  @override
  bool shouldRepaint(_MoodFace old) => old.mood != mood;
}
