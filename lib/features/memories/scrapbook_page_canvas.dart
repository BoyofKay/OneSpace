import 'package:material_ui/material_ui.dart';
import 'package:onespace/l10n/phrases.dart';
import 'package:onespace/theme/space_design.dart';
import 'package:onespace/theme/space_icon.dart';

import 'scrapbook_templates.dart';

/// The picker, the live page and the exported page all use the same frames.
/// Only the picker supplies example pictures. Layouts never supply printed text.
class ScrapbookPhotoLayout extends StatelessWidget {
  const ScrapbookPhotoLayout({
    super.key,
    required this.design,
    required this.slot,
  });
  final ScrapbookDesign design;
  final Widget Function(int number) slot;

  Widget _frame(int number, {double angle = 0, bool instant = false}) {
    final image = ClipRRect(
      borderRadius: BorderRadius.circular(6),
      child: SizedBox.expand(child: slot(number)),
    );
    return Padding(
      padding: const EdgeInsets.all(3),
      child: instant
          ? Transform.rotate(
              angle: angle,
              child: ColoredBox(
                color: Colors.white,
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(5, 5, 5, 18),
                  child: image,
                ),
              ),
            )
          : image,
    );
  }

  @override
  Widget build(BuildContext context) {
    Widget pair(int start) => Row(
      children: [
        Expanded(child: _frame(start)),
        Expanded(child: _frame(start + 1)),
      ],
    );
    switch (design.layout) {
      case 'pair_tilted':
        return Padding(
          padding: const EdgeInsets.all(7),
          child: Row(
            children: [
              Expanded(child: _frame(1, angle: -.065, instant: true)),
              Expanded(child: _frame(2, angle: .065, instant: true)),
            ],
          ),
        );
      case 'left_three':
        return Row(
          children: [
            Expanded(flex: 5, child: _frame(1)),
            Expanded(
              flex: 4,
              child: Column(
                children: [
                  Expanded(child: _frame(2)),
                  Expanded(child: _frame(3)),
                ],
              ),
            ),
          ],
        );
      case 'two_top_one':
        return Column(
          children: [
            Expanded(flex: 7, child: pair(1)),
            Expanded(flex: 5, child: _frame(3)),
          ],
        );
      case 'hero_three':
        return Column(
          children: [
            Expanded(flex: 6, child: _frame(1)),
            Expanded(flex: 4, child: pair(2)),
          ],
        );
      case 'grid4':
        return Column(
          children: [
            Expanded(child: pair(1)),
            Expanded(child: pair(3)),
          ],
        );
      case 'strip4':
        return ColoredBox(
          color: const Color(0xFF0F0D0C),
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 10),
            child: Row(
              children: [
                for (var n = 1; n <= 4; n++) Expanded(child: _frame(n)),
              ],
            ),
          ),
        );
      case 'single':
        return _frame(1);
      case 'miles_apart':
        return Row(
          children: [
            Expanded(child: _frame(1)),
            SpaceIcon(Icons.flight, color: design.accent, size: 22),
            Expanded(child: _frame(2)),
          ],
        );
      case 'postcard':
        return Stack(
          fit: StackFit.expand,
          children: [
            _frame(1),
            PositionedDirectional(
              end: 14,
              bottom: 14,
              child: IgnorePointer(
                child: Transform.rotate(
                  angle: .08,
                  child: Container(
                    width: 37,
                    height: 44,
                    decoration: BoxDecoration(
                      color: Colors.white,
                      border: Border.all(color: design.accent, width: 2),
                      borderRadius: BorderRadius.circular(3),
                    ),
                    child: SpaceIcon(
                      Icons.favorite,
                      color: design.accent,
                      size: 20,
                    ),
                  ),
                ),
              ),
            ),
          ],
        );
      default: // hero_two
        return Column(
          children: [
            Expanded(flex: 8, child: _frame(1)),
            Expanded(flex: 5, child: _frame(2)),
          ],
        );
    }
  }
}

/// The editor, reader and exported PDF use the same user-authored page.
/// Optional empty fields only show prompts while editing.
class ScrapbookPageCanvas extends StatelessWidget {
  const ScrapbookPageCanvas({
    super.key,
    required this.page,
    required this.photos,
    required this.signedUrls,
    this.onPhotoTap,
    this.onTextTap,
  });
  final Map<String, dynamic> page;
  final Map<String, Map<String, dynamic>> photos;
  final Map<String, String> signedUrls;
  final void Function(int slot)? onPhotoTap;
  final void Function(String field)? onTextTap;

  String text(String key) => (page[key] ?? '').toString();

  Widget _photo(int number, ScrapbookDesign design) {
    final id = page['photo_${number}_id']?.toString();
    final url = id == null ? null : signedUrls[id];
    final slot = url == null
        ? ColoredBox(
            color: design.accent.withAlpha(34),
            child: Center(
              child: SpaceIcon(
                onPhotoTap == null
                    ? Icons.image_outlined
                    : Icons.add_photo_alternate_outlined,
                color: design.ink.withAlpha(175),
                size: 28,
              ),
            ),
          )
        : Image.network(
            url,
            fit: BoxFit.cover,
            errorBuilder: (_, _, _) => Center(
              child: SpaceIcon(Icons.broken_image_outlined, color: design.ink),
            ),
            loadingBuilder: (ctx, child, progress) => progress == null
                ? child
                : Center(
                    child: CircularProgressIndicator(
                      color: design.accent,
                      strokeWidth: 2,
                    ),
                  ),
          );
    if (onPhotoTap == null) return slot;
    return Semantics(
      button: true,
      label: '${url == null ? tt('Tap to add a photo') : tt('Edit')} $number',
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () => onPhotoTap!(number),
        child: slot,
      ),
    );
  }

  Widget _field(String field, String hint, TextStyle style) {
    final value = text(field);
    if (onTextTap == null) {
      if (value.isEmpty) return const SizedBox.shrink();
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 4),
        child: Text(value, style: style),
      );
    }
    return Semantics(
      button: true,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () => onTextTap!(field),
        child: Container(
          constraints: const BoxConstraints(minHeight: 44),
          alignment: AlignmentDirectional.centerStart,
          padding: const EdgeInsets.symmetric(vertical: 6),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  value.isEmpty ? tt(hint) : value,
                  style: value.isEmpty
                      ? style.copyWith(color: style.color?.withAlpha(180))
                      : style,
                ),
              ),
              const SizedBox(width: 8),
              SpaceIcon(
                Icons.edit_outlined,
                color: style.color?.withAlpha(180),
                size: 16,
              ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final design = ScrapbookTemplates.get(text('template_key'));
    final type = SpaceDesign.of(context);
    return Container(
      decoration: BoxDecoration(
        color: design.paper,
        borderRadius: BorderRadius.circular(10),
      ),
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 14),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _field(
            'title',
            'Tap to write the title',
            type.title(24).copyWith(color: design.ink),
          ),
          _field(
            'subtitle',
            'Tap to add a subtitle',
            TextStyle(
              fontSize: 14,
              height: 1.35,
              color: design.ink.withAlpha(210),
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 10),
            child: AspectRatio(
              aspectRatio: 1.4,
              child: ScrapbookPhotoLayout(
                design: design,
                slot: (number) => _photo(number, design),
              ),
            ),
          ),
          _field(
            'highlight_text',
            'Tap to add a favourite quote',
            type
                .title(17)
                .copyWith(
                  color: Color.lerp(design.ink, design.accent, .4),
                  fontStyle: FontStyle.italic,
                ),
          ),
          _field(
            'story_text',
            'Tap to write a few words about this day',
            TextStyle(color: design.ink, fontSize: 14, height: 1.5),
          ),
        ],
      ),
    );
  }
}
