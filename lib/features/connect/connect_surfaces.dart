import 'package:onespace/theme/space_design.dart';
import 'package:onespace/theme/space_icon.dart';
import 'package:material_ui/material_ui.dart';
import 'package:onespace/l10n/phrases.dart';

const midnight = Color(0xff111932);
const violet = SpaceDesign.blue;
const rose = SpaceDesign.rose;
const sage = SpaceDesign.jade;

String connectText(String en, String ar) => OneSpacePhrases.arabic ? ar : en;

PreferredSizeWidget connectBar(
  BuildContext context,
  String title,
  String art, {
  String? sub,
  Widget? illustration,
  List<Widget> actions = const [],
  PreferredSizeWidget? bottom,
}) {
  final d = SpaceDesign.of(context);
  final wide = MediaQuery.sizeOf(context).width >= 360;
  final large = MediaQuery.textScalerOf(context).scale(16) > 20;
  final small = title.length > 14 || !wide || large;
  final size = small ? 23.0 : 28.0;
  final line =
      MediaQuery.textScalerOf(context).scale(size) * (d.rtl ? 1.4 : 1.2);
  final withSub = sub != null && !large;
  final height = 2 * line + (withSub ? 24 : 6);

  return AppBar(
    toolbarHeight: height > 82 ? height : 82,
    titleSpacing: 0,
    centerTitle: false,
    scrolledUnderElevation: 0,
    title: Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          title,
          style: d.title(size),
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
        ),
        if (sub != null && !large) ...[
          const SizedBox(height: 4),
          Text(
            sub,
            style: TextStyle(
              color: d.sub,
              fontSize: 12,
              fontWeight: FontWeight.w400,
            ),
            overflow: TextOverflow.ellipsis,
          ),
        ],
      ],
    ),
    actions: [
      if (!large || actions.isEmpty)
        Padding(
          padding: EdgeInsetsDirectional.only(end: actions.isEmpty ? 16 : 1),
          child: SizedBox(
            width: wide && !large ? 76 : 52,
            height: wide && !large ? 62 : 42,
            child: illustration ?? SpaceArt(art),
          ),
        ),
      ...actions,
    ],
    bottom: bottom,
  );
}

/// Horizontally scrollable, including when system type is enlarged or mirrored.
class ConnectTabs extends StatelessWidget {
  const ConnectTabs({
    super.key,
    required this.options,
    required this.value,
    required this.onChange,
  });
  final Map<String, String> options;
  final String value;
  final ValueChanged<String> onChange;
  @override
  Widget build(BuildContext context) {
    final d = SpaceDesign.of(context);
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Row(
        children: [
          for (final e in options.entries)
            Padding(
              padding: const EdgeInsetsDirectional.only(end: 20),
              child: Semantics(
                selected: value == e.key,
                button: true,
                child: InkWell(
                  onTap: () => onChange(e.key),
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(minHeight: 44),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.end,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          e.value,
                          style: TextStyle(
                            color: value == e.key ? d.link : d.sub,
                            fontSize: 14,
                            fontWeight: value == e.key
                                ? FontWeight.w700
                                : FontWeight.w400,
                          ),
                        ),
                        const SizedBox(height: 9),
                        Container(
                          width: 26,
                          height: 3,
                          decoration: BoxDecoration(
                            color: value == e.key ? d.link : Colors.transparent,
                            borderRadius: BorderRadius.circular(5),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// Compact contextual information, including dynamic editor previews.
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
    final d = SpaceDesign.of(context);
    return Container(
      margin: const EdgeInsets.only(bottom: 14),
      padding: const EdgeInsets.all(15),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(20),
        color: Color.alphaBlend(accent.withValues(alpha: .09), d.nav),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(title, style: d.title(compactPreview ? 19 : 22)),
              ),
              const SizedBox(width: 10),
              SpaceIcon(icon, size: 22, color: d.link),
            ],
          ),
          if (caption != null && caption!.isNotEmpty) ...[
            const SizedBox(height: 6),
            Text(
              caption!,
              style: TextStyle(fontSize: 14, height: 1.42, color: d.sub),
            ),
          ],
          if (child != null) ...[const SizedBox(height: 10), child!],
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
      final columns = ((box.maxWidth + 12) / (143 * scale)).floor().clamp(1, 4);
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
                    if (slot > 0) const SizedBox(width: 10),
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
    final d = SpaceDesign.of(context);
    final tone = accent == rose
        ? 'rose'
        : accent == sage
        ? 'jade'
        : accent == SpaceDesign.orange
        ? 'amber'
        : 'blue';
    return Material(
      color: d.tint(tone),
      borderRadius: BorderRadius.circular(20),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsetsDirectional.fromSTEB(14, 11, 14, 13),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Flexible(
                    flex: 4,
                    child: SizedBox(
                      width: 63,
                      height: 51,
                      child: Align(
                        alignment: AlignmentDirectional.centerStart,
                        child: busy
                            ? const SizedBox.square(
                                dimension: 22,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                ),
                              )
                            : symbol,
                      ),
                    ),
                  ),
                  const Spacer(),
                  SpaceIcon(
                    subtitle == null && !navigate
                        ? Icons.send_rounded
                        : Icons.north_east_rounded,
                    size: 17,
                    color: d.ink,
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: TextStyle(
                      color: d.ink,
                      fontSize: 15,
                      letterSpacing: -.34,
                      fontWeight: FontWeight.w700,
                      height: 1.25,
                    ),
                  ),
                  if (subtitle != null) ...[
                    const SizedBox(height: 4),
                    Text(
                      subtitle!,
                      style: TextStyle(
                        fontSize: 12,
                        color: d.sub,
                        height: 1.35,
                      ),
                    ),
                  ],
                ],
              ),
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
    final d = SpaceDesign.of(context);
    return Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: Material(
        color: Color.alphaBlend(
          rose.withValues(alpha: draft ? .05 : .09),
          d.nav,
        ),
        borderRadius: BorderRadius.circular(21),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.all(18),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: children,
            ),
          ),
        ),
      ),
    );
  }
}

class ConnectStamp extends StatelessWidget {
  const ConnectStamp({super.key});
  @override
  Widget build(BuildContext context) => Transform.rotate(
    angle: .14,
    child: const SpaceArt('stamp', width: 69, height: 50),
  );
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
    SpaceDesign.blue,
    SpaceDesign.blue,
    SpaceDesign.orange,
    SpaceDesign.jade,
    SpaceDesign.jade,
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
  const MoodFaces({
    super.key,
    this.selected,
    this.counts,
    required this.onChanged,
  });
  final List<int>? counts;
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
                              borderRadius: BorderRadius.circular(13),
                              color: selected == i + 1
                                  ? SpaceDesign.of(context)
                                        .tint(i == 4 ? 'jade' : 'rose')
                                  : Colors.transparent,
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
                          if (counts != null)
                            Text(
                              MaterialLocalizations.of(context)
                                  .formatDecimal(counts![i]),
                              style: const TextStyle(
                                fontWeight: FontWeight.bold,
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
    child: SpaceArt(
      const ['very-low', 'low', 'okay', 'good', 'great'][(mood - 1).clamp(
        0,
        4,
      )],
      width: size,
      height: size * .82,
    ),
  );
}
