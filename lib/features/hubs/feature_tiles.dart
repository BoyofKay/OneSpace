import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:onespace/l10n/phrases.dart';
import 'package:onespace/theme/motion.dart';
import 'package:onespace/theme/space_design.dart';
import 'package:onespace/theme/space_icon.dart';

import '../search/global_search_screen.dart';
import '../settings/onespace_settings_screen.dart';
import '../spaces/my_space_screen.dart';
import '../support/support_screens.dart';

/// Each tab owns one title. Search is global, the overflow can also host
/// actions local to the active tab, such as the Plan agenda filter.
class HubHeader extends StatelessWidget {
  const HubHeader(
    this.title, {
    super.key,
    required this.onOpen,
    this.choices = const [],
  });

  final String title;
  final ValueChanged<Widget> onOpen;
  final List<({String title, bool selected, VoidCallback select})> choices;

  @override
  Widget build(BuildContext context) {
    final design = SpaceDesign.of(context);
    return Row(
      children: [
        const SizedBox(width: 4),
        Expanded(
          child: Semantics(
            header: true,
            child: Text(title, style: design.title(31)),
          ),
        ),
        IconButton(
          tooltip: tt('Search'),
          onPressed: () => onOpen(const GlobalSearchScreen()),
          icon: SpaceIcon(Icons.search_rounded, color: design.ink, size: 24),
        ),
        PopupMenuButton<VoidCallback>(
          tooltip: tt('More options'),
          icon: SpaceIcon(
            Icons.more_horiz_rounded,
            size: 25,
            color: choices.skip(1).any((e) => e.selected)
                ? design.link
                : design.ink,
          ),
          onSelected: (run) => run(),
          itemBuilder: (context) => [
            if (choices.isNotEmpty) ...[
              PopupMenuItem(enabled: false, child: Text(tt('Filter'))),
              for (final choice in choices)
                CheckedPopupMenuItem(
                  checked: choice.selected,
                  value: choice.select,
                  child: Text(choice.title),
                ),
              const PopupMenuDivider(),
            ],
            PopupMenuItem(
              value: () => onOpen(const MySpaceScreen()),
              child: Text(OneSpacePhrases.arabic ? 'مساحتي' : 'My space'),
            ),
            PopupMenuItem(
              value: () => onOpen(const OneSpaceSettingsScreen()),
              child: Text(tt('Settings')),
            ),
            PopupMenuItem(
              value: () => onOpen(const FaqScreen()),
              child: Text(tt('Questions and answers')),
            ),
          ],
        ),
      ],
    );
  }
}

class HubHeading extends StatelessWidget {
  const HubHeading(this.title, {super.key});
  final String title;
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsetsDirectional.only(start: 4),
    child: Semantics(
      header: true,
      child: Text(title, style: SpaceDesign.of(context).title(24)),
    ),
  );
}

typedef HubEntry = ({String title, String art, String tone, VoidCallback open});

enum HubLayout { plan, connect, library }

/// Text is never cropped to a fixed height. The longer translated label
/// determines the height of the row, including at accessibility text sizes.
class HubTiles extends StatelessWidget {
  const HubTiles({super.key, required this.items, required this.layout});
  final List<HubEntry> items;
  final HubLayout layout;

  @override
  Widget build(BuildContext context) {
    final scale = MediaQuery.textScalerOf(context).scale(16) / 16;
    final library = layout == HubLayout.library;
    return LayoutBuilder(
      builder: (context, box) {
        final gap = library ? 9.0 : 10.0;
        final count = library
            ? (box.maxWidth >= 269 && scale <= 1.18
                  ? 3
                  : box.maxWidth >= 226 && scale <= 1.8
                  ? 2
                  : 1)
            : (box.maxWidth >= 252 && scale <= 1.55 ? 2 : 1);
        final width = (box.maxWidth - gap * (count - 1)) / count;
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            for (int start = 0; start < items.length; start += count) ...[
              if (start > 0) SizedBox(height: gap),
              IntrinsicHeight(
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    for (
                      int i = 0;
                      i < count && i + start < items.length;
                      i++
                    ) ...[
                      if (i > 0) SizedBox(width: gap),
                      Expanded(
                        child: _FeatureTile(
                          item: items[i + start],
                          layout: layout,
                          tileWidth: width,
                        ),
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
}

class _FeatureTile extends StatefulWidget {
  const _FeatureTile({
    required this.item,
    required this.layout,
    required this.tileWidth,
  });
  final HubEntry item;
  final HubLayout layout;
  final double tileWidth;

  @override
  State<_FeatureTile> createState() => _FeatureTileState();
}

class _FeatureTileState extends State<_FeatureTile> {
  bool _pressed = false;

  @override
  Widget build(BuildContext context) {
    final item = widget.item;
    final design = SpaceDesign.of(context);
    final library = widget.layout == HubLayout.library;
    final connect = widget.layout == HubLayout.connect;
    final compact = widget.tileWidth < (library ? 101 : 150);
    final artSize = math.max(
      0.0,
      math.min(
        library
            ? 86.0
            : connect
            ? 77.0
            : 72.0,
        widget.tileWidth - (library ? 9.0 : 46.0),
      ),
    );
    final still = SpaceMotion.still(context);
    final titleSize = library
        ? compact
              ? 12.6
              : 14.0
        : compact || item.title.length >= 18
        ? 14.5
        : 16.0;
    const radius = BorderRadius.all(Radius.circular(20));
    return Semantics(
      button: true,
      child: AnimatedScale(
        scale: _pressed && !still ? .973 : 1,
        duration: still ? Duration.zero : SpaceMotion.tap,
        curve: SpaceMotion.settle,
        child: Material(
          borderRadius: radius,
          color: design.tint(item.tone),
          child: InkWell(
            borderRadius: radius,
            onTap: item.open,
            onHighlightChanged: (active) {
              if (mounted && _pressed != active) {
                setState(() => _pressed = active);
              }
            },
            child: Container(
              padding: EdgeInsets.fromLTRB(
                library ? 3 : 8,
                8,
                library ? 3 : 10,
                11,
              ),
              constraints: BoxConstraints(
                minHeight: library
                    ? 115
                    : connect
                    ? 112
                    : 104,
              ),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    mainAxisAlignment: library
                        ? MainAxisAlignment.center
                        : MainAxisAlignment.spaceBetween,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      SizedBox(
                        width: artSize,
                        height: artSize * 104 / 128,
                        child: SpaceArt(item.art, width: artSize),
                      ),
                      if (!library)
                        Padding(
                          padding: const EdgeInsets.only(top: 5),
                          child: SpaceIcon(
                            Icons.arrow_forward_rounded,
                            size: 21,
                            color: design.ink,
                          ),
                        ),
                    ],
                  ),
                  Padding(
                    padding: EdgeInsetsDirectional.only(
                      start: library ? 0 : 6,
                      top: 5,
                      bottom: library ? 2 : 0,
                    ),
                    child: Text(
                      item.title,
                      textAlign: library ? TextAlign.center : TextAlign.start,
                      style: TextStyle(
                        fontSize: titleSize,
                        fontWeight: FontWeight.w700,
                        color: design.ink,
                        height: OneSpacePhrases.arabic ? 1.4 : 1.18,
                        letterSpacing: OneSpacePhrases.arabic ? 0 : -.42,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
