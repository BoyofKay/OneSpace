import 'package:material_ui/material_ui.dart';
import 'package:onespace/l10n/phrases.dart';

const midnight = Color(0xff25254b);
const violet = Color(0xff7164d5);
const rose = Color(0xffdf8ca2);
const sage = Color(0xff8eada2);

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
    return Container(
      margin: const EdgeInsets.only(bottom: 16),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: AlignmentDirectional.topStart,
          end: AlignmentDirectional.bottomEnd,
          colors: [midnight, Color.lerp(midnight, accent, .34)!],
        ),
        borderRadius: BorderRadius.circular(26),
      ),
      clipBehavior: Clip.antiAlias,
      child: Stack(
        children: [
          PositionedDirectional(
            end: -44,
            top: -62,
            child: Container(
              width: 185,
              height: 185,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: accent.withValues(alpha: .13),
                border: Border.all(color: accent.withValues(alpha: .24)),
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.all(20),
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
                          color: Colors.white,
                          fontWeight: FontWeight.w700,
                          height: 1.16,
                        ),
                      ),
                    ),
                    const SizedBox(width: 12),
                    ExcludeSemantics(
                      child: Transform.rotate(
                        angle: .13,
                        child: Container(
                          padding: const EdgeInsets.all(12),
                          decoration: BoxDecoration(
                            color: Color.lerp(accent, Colors.white, .48),
                            borderRadius: BorderRadius.circular(18),
                          ),
                          child: Icon(icon, size: 30, color: midnight),
                        ),
                      ),
                    ),
                  ],
                ),
                if (caption != null) ...[
                  const SizedBox(height: 12),
                  Text(
                    caption!,
                    maxLines: compactPreview ? 2 : null,
                    overflow: compactPreview ? TextOverflow.ellipsis : null,
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: const Color(0xffefedf9),
                      height: 1.45,
                    ),
                  ),
                ],
                if (child != null) ...[const SizedBox(height: 16), child!],
              ],
            ),
          ),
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
        color: dark ? const Color(0xff28283b) : const Color(0xfffffdf7),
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
                      color: dark ? const Color(0xffdbd4ff) : midnight,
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
    Color(0xffaca3df),
    Color(0xffb7c9e7),
    Color(0xfff0d8ab),
    Color(0xffadd3c6),
    Color(0xfff2b4c7),
  ];
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return ConnectCover(
      title: tt('How do you feel? *'),
      icon: icons[value - 1],
      accent: tones[value - 1],
      child: Column(
        children: [
          Wrap(
            spacing: 3,
            runSpacing: 6,
            alignment: WrapAlignment.center,
            children: [
              for (int i = 0; i < 5; i++)
                Semantics(
                  button: true,
                  selected: value == i + 1,
                  label: tt(words[i]),
                  enabled: onChanged != null,
                  child: Tooltip(
                    excludeFromSemantics: true,
                    message: tt(words[i]),
                    child: Material(
                      color: value == i + 1
                          ? tones[i]
                          : Colors.white.withValues(alpha: .08),
                      shape: const CircleBorder(),
                      child: InkWell(
                        key: Key('mood-${i + 1}'),
                        customBorder: const CircleBorder(),
                        onTap: onChanged == null
                            ? null
                            : () => onChanged!(i + 1),
                        child: SizedBox.square(
                          dimension: 48,
                          child: Icon(
                            icons[i],
                            size: 30,
                            color: value == i + 1 ? midnight : tones[i],
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 10),
          Text(
            tt(words[value - 1]),
            style: theme.textTheme.titleMedium?.copyWith(
              color: Colors.white,
              fontWeight: FontWeight.w700,
            ),
          ),
        ],
      ),
    );
  }
}
