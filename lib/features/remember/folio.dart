import 'package:material_ui/material_ui.dart';
import 'package:onespace/theme/motion.dart';
import 'package:onespace/theme/space_design.dart';

enum FolioKind { story, page, map, people, time, inbox }

Duration folioMotion(BuildContext context, [int milliseconds = 230]) =>
    SpaceMotion.still(context)
    ? Duration.zero
    : Duration(milliseconds: milliseconds);

String folioArt(FolioKind kind) => switch (kind) {
  FolioKind.story => 'memories',
  FolioKind.page => 'notes',
  FolioKind.map => 'places',
  FolioKind.people => 'contacts',
  FolioKind.time => 'counters',
  FolioKind.inbox => 'inbox',
};

Color folioAccent(ColorScheme c, FolioKind kind) => switch (kind) {
  FolioKind.story || FolioKind.inbox => c.primary,
  FolioKind.page => SpaceDesign.orange,
  FolioKind.map || FolioKind.time => SpaceDesign.jade,
  FolioKind.people => SpaceDesign.rose,
};

/// A continuous illustrated surface behind content and its toolbar.
Widget folioPage({
  required PreferredSizeWidget appBar,
  required Widget body,
  String pillar = 'library',
  Widget? bottomNavigationBar,
  Widget? floatingActionButton,
}) => SpacePaper(
  pillar,
  child: Scaffold(
    backgroundColor: Colors.transparent,
    appBar: appBar,
    body: body,
    bottomNavigationBar: bottomNavigationBar,
    floatingActionButton: floatingActionButton,
  ),
);

/// Let the title keep its reading space when the type scale increases.
PreferredSizeWidget folioBar(
  BuildContext context, {
  required String art,
  required Widget title,
  List<Widget>? actions,
  PreferredSizeWidget? bottom,
  String? subtitle,
}) {
  final design = SpaceDesign.of(context);
  final scale = MediaQuery.textScalerOf(context).scale(16) / 16;
  final height = (subtitle == null ? 80.0 : 88.0) * scale.clamp(1.0, 1.55);
  return AppBar(
    toolbarHeight: height,
    backgroundColor: Colors.transparent,
    scrolledUnderElevation: 0,
    centerTitle: false,
    titleSpacing: 4,
    leadingWidth: 48,
    actions: actions,
    bottom: bottom,
    title: MediaQuery.withClampedTextScaling(
      maxScaleFactor: 1.65,
      child: LayoutBuilder(
        builder: (context, box) {
          final available = box.maxWidth;
          final width = ((available - 142 * scale) * .82).clamp(0.0, 80.0);
          final small = (available - width) / scale < 155;
          return Row(
            children: [
              Expanded(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    DefaultTextStyle(
                      style: design.title(small ? 22 : 27),
                      overflow: TextOverflow.ellipsis,
                      maxLines: 2,
                      softWrap: true,
                      child: title,
                    ),
                    if (subtitle != null) ...[
                      const SizedBox(height: 3),
                      Text(
                        subtitle,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(color: design.sub, fontSize: 12),
                      ),
                    ],
                  ],
                ),
              ),
              if (width >= 38) ...[
                SpaceArt(art, width: width),
                if (actions == null) const SizedBox(width: 10),
              ],
            ],
          );
        },
      ),
    ),
  );
}

class FolioMark extends StatelessWidget {
  const FolioMark(this.kind, {super.key, this.size = 68});
  final FolioKind kind;
  final double size;
  @override
  Widget build(BuildContext context) => SpaceArt(folioArt(kind), width: size);
}

/// Editorial paper, with a tint only where the content needs emphasis.
class FolioSheet extends StatelessWidget {
  const FolioSheet({
    super.key,
    required this.kind,
    required this.child,
    this.onTap,
    this.onLongPress,
    this.emphasis = false,
    this.margin = EdgeInsets.zero,
    this.padding = const EdgeInsets.all(15),
    this.tone,
  });
  final FolioKind kind;
  final Widget child;
  final bool emphasis;
  final String? tone;
  final VoidCallback? onTap, onLongPress;
  final EdgeInsetsGeometry padding, margin;
  @override
  Widget build(BuildContext context) {
    final d = SpaceDesign.of(context);
    final fill =
        tone ??
        (!emphasis
            ? 'plain'
            : switch (kind) {
                FolioKind.page => 'amber',
                FolioKind.story || FolioKind.time => 'jade',
                FolioKind.people => 'rose',
                FolioKind.map || FolioKind.inbox => 'blue',
              });
    return Padding(
      padding: margin,
      child: Material(
        borderRadius: BorderRadius.circular(20),
        clipBehavior: Clip.antiAlias,
        color: fill == 'clear' ? Colors.transparent : d.tint(fill),
        child: InkWell(
          onTap: onTap,
          onLongPress: onLongPress,
          child: Padding(padding: padding, child: child),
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
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 16),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (title != null || intro != null)
          Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child:
                intro ?? Text(title!, style: SpaceDesign.of(context).title(21)),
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
