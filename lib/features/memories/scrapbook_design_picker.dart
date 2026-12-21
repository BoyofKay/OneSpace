import 'package:material_ui/material_ui.dart';
import 'package:onespace/l10n/phrases.dart';
import 'package:onespace/theme/space_design.dart';
import 'package:onespace/theme/space_icon.dart';

import '../connect/connect_surfaces.dart';
import 'scrapbook_page_canvas.dart';
import 'scrapbook_templates.dart';

/// Both the new scrapbook and the in-editor layout switcher use this gallery.
/// Examples are local assets, never taken from the user's photo library.
class ScrapbookDesignPicker extends StatefulWidget {
  const ScrapbookDesignPicker({
    super.key,
    required this.onPick,
    this.selectedKey,
    this.header,
    this.busy = false,
  });

  final ValueChanged<ScrapbookDesign> onPick;
  final String? selectedKey;
  final Widget? header;
  final bool busy;

  @override
  State<ScrapbookDesignPicker> createState() => _ScrapbookDesignPickerState();
}

class _ScrapbookDesignPickerState extends State<ScrapbookDesignPicker> {
  String group = 'All';

  @override
  Widget build(BuildContext context) {
    final scale = MediaQuery.textScalerOf(context).scale(16) / 16;
    final items = ScrapbookTemplates.designs
        .where((d) => group == 'All' || group == d.group)
        .toList();
    return Column(
      children: [
        Padding(
          padding: const EdgeInsetsDirectional.only(start: 18, bottom: 8),
          child: Align(
            alignment: AlignmentDirectional.centerStart,
            child: ConnectTabs(
              options: {
                'All': tt('All'),
                for (final g in ScrapbookTemplates.groups) g: tt(g),
              },
              value: group,
              onChange: (value) => setState(() => group = value),
            ),
          ),
        ),
        if (widget.busy) const LinearProgressIndicator(),
        Expanded(
          child: LayoutBuilder(
            builder: (context, box) {
              final width = box.maxWidth - 32;
              const gap = 12.0;
              final columns = ((width + gap) / (135 * scale.clamp(1, 1.8)))
                  .floor()
                  .clamp(1, 4);
              final cardWidth = (width - gap * (columns - 1)) / columns;
              return ListView(
                key: ValueKey(group),
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 28),
                children: [
                  if (widget.header != null) widget.header!,
                  for (var i = 0; i < items.length; i += columns)
                    Padding(
                      padding: const EdgeInsets.only(bottom: gap),
                      child: IntrinsicHeight(
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            for (
                              var j = i;
                              j < i + columns && j < items.length;
                              j++
                            ) ...[
                              if (j > i) const SizedBox(width: gap),
                              SizedBox(
                                width: cardWidth,
                                child: _LayoutCard(
                                  design: items[j],
                                  selected: items[j].key == widget.selectedKey,
                                  onTap: widget.busy
                                      ? null
                                      : () => widget.onPick(items[j]),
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
          ),
        ),
      ],
    );
  }
}

class _LayoutCard extends StatelessWidget {
  const _LayoutCard({
    required this.design,
    required this.selected,
    required this.onTap,
  });
  final ScrapbookDesign design;
  final bool selected;
  final VoidCallback? onTap;

  // Each design is shown with subject-specific artwork and sample photos.
  static const _samples = {
    'polaroid_letters': ['letter.jpg', 'flower.jpg'],
    'first_date': ['coffee.jpg', 'dinner'],
    'date_night': ['jazz', 'coffee.jpg'],
    'love_note': ['letter.jpg'],
    'anniversary_gold': ['dinner', 'flower.jpg', 'letter.jpg'],
    'wedding_day': ['flower.jpg', 'love', 'coast.jpg'],
    'miles_apart': ['coast.jpg', 'coffee.jpg'],
    'our_adventures': ['coast.jpg', 'plane', 'market'],
    'postcard': ['coast.jpg'],
    'our_home': ['together', 'flower.jpg'],
    'cooked_together': ['dinner'],
    'little_moments': ['coffee.jpg', 'flower.jpg'],
    'film_strip': ['coast.jpg', 'coffee.jpg', 'letter.jpg', 'flower.jpg'],
    'family_day': ['market', 'coffee.jpg', 'together'],
    'little_one': ['hug', 'flower.jpg', 'heart'],
    'graduation': ['medal', 'flower.jpg'],
    'birthday_bash': ['occasions', 'flower.jpg', 'coffee.jpg', 'dinner'],
    'milestone_story': ['flower.jpg', 'letter.jpg', 'medal'],
    'year_in_review': ['coffee.jpg', 'clay', 'trips', 'coast.jpg'],
    'four_seasons': ['flower.jpg', 'coast.jpg', 'market', 'coffee.jpg'],
  };

  Widget _sample(int slot) {
    final example = _samples[design.key]![slot - 1];
    if (example.endsWith('.jpg')) {
      return Image.asset(
        'assets/editorial/$example',
        cacheWidth: 420,
        fit: BoxFit.cover,
      );
    }
    return ColoredBox(
      color: Color.alphaBlend(design.accent.withAlpha(36), design.paper),
      child: Padding(
        padding: const EdgeInsets.all(6),
        child: SpaceArt(example),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final styles = SpaceDesign.of(context);
    final n = design.photoCount;
    final count = OneSpacePhrases.arabic
        ? switch (n) {
            1 => 'صورة واحدة',
            2 => 'صورتان',
            _ => '${MaterialLocalizations.of(context).formatDecimal(n)} صور',
          }
        : n == 1
        ? '1 photo'
        : '$n photos';
    final tint = Color.alphaBlend(
      design.accent.withAlpha(styles.dark ? 40 : 26),
      styles.nav,
    );
    return Semantics(
      button: true,
      selected: selected,
      child: Material(
        clipBehavior: Clip.antiAlias,
        color: tint,
        borderRadius: BorderRadius.circular(20),
        child: InkWell(
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.all(11),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                ExcludeSemantics(
                  child: AspectRatio(
                    aspectRatio: 1.4,
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(10),
                      child: ColoredBox(
                        color: design.paper,
                        child: FittedBox(
                          child: SizedBox(
                            width: 308,
                            height: 220,
                            child: ScrapbookPhotoLayout(
                              design: design,
                              slot: _sample,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 9),
                Text(
                  tt(design.name),
                  style: TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w700,
                    color: styles.ink,
                  ),
                ),
                const Spacer(),
                const SizedBox(height: 4),
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        count,
                        style: TextStyle(fontSize: 13, color: styles.sub),
                      ),
                    ),
                    if (selected)
                      SpaceIcon(
                        Icons.check_circle_rounded,
                        color: styles.link,
                        size: 19,
                      ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
