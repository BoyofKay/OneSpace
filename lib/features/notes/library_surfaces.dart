import 'package:onespace/theme/space_design.dart';
import 'package:onespace/theme/space_icon.dart';

import '../remember/folio.dart';

import 'package:material_ui/material_ui.dart';
import 'package:onespace/l10n/phrases.dart';

/// Cards retain their reading order and natural height at all text scales.
class LibraryShelf extends StatelessWidget {
  const LibraryShelf({super.key, required this.children, this.minWidth = 280});
  final List<Widget> children;
  final double minWidth;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, box) {
      final scale = MediaQuery.textScalerOf(context).scale(16) / 16;
      final columns =
          ((box.maxWidth + 12) / (minWidth * scale.clamp(1, 2) + 12))
              .floor()
              .clamp(1, 3);
      final width = (box.maxWidth - 12 * (columns - 1)) / columns;
      return Wrap(
        spacing: 12,
        runSpacing: 12,
        children: [
          for (final item in children) SizedBox(width: width, child: item),
        ],
      );
    },
  );
}

class LibraryFilter extends StatelessWidget {
  const LibraryFilter({
    super.key,
    required this.options,
    required this.value,
    required this.onChanged,
  });
  final Map<String, String> options;
  final String value;
  final ValueChanged<String> onChanged;
  @override
  Widget build(BuildContext context) {
    final d = SpaceDesign.of(context);
    return Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: Row(
          children: [
            for (final option in options.entries)
              Padding(
                padding: const EdgeInsetsDirectional.only(end: 18),
                child: Semantics(
                  button: true,
                  selected: option.key == value,
                  child: InkWell(
                    borderRadius: BorderRadius.circular(10),
                    onTap: () {
                      FocusManager.instance.primaryFocus?.unfocus();
                      onChanged(option.key);
                    },
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(minHeight: 44),
                      child: Stack(
                        alignment: AlignmentDirectional.centerStart,
                        children: [
                          Padding(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 2,
                              vertical: 9,
                            ),
                            child: Text(
                              tt(option.value),
                              style: TextStyle(
                                fontSize: 13.5,
                                color: option.key == value ? d.link : d.sub,
                                fontWeight: option.key == value
                                    ? FontWeight.w700
                                    : FontWeight.w400,
                              ),
                            ),
                          ),
                          PositionedDirectional(
                            bottom: 0,
                            start: 2,
                            child: AnimatedContainer(
                              duration: folioMotion(context, 165),
                              height: 3,
                              width: option.key == value ? 23 : 0,
                              decoration: BoxDecoration(
                                color: d.link,
                                borderRadius: BorderRadius.circular(6),
                              ),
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
      ),
    );
  }
}

class LibrarySearch extends StatelessWidget {
  const LibrarySearch({
    super.key,
    required this.controller,
    required this.label,
    this.onChanged,
  });
  final TextEditingController controller;
  final String label;
  final ValueChanged<String>? onChanged;

  @override
  Widget build(BuildContext context) {
    final d = SpaceDesign.of(context);
    final border = OutlineInputBorder(
      borderRadius: BorderRadius.circular(14),
      borderSide: BorderSide.none,
    );
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: TextField(
        controller: controller,
        onChanged: onChanged,
        textInputAction: TextInputAction.search,
        onTapOutside: (_) => FocusManager.instance.primaryFocus?.unfocus(),
        style: TextStyle(fontSize: 15, color: d.ink),
        decoration: InputDecoration(
          isDense: true,
          contentPadding: const EdgeInsets.symmetric(vertical: 11),
          prefixIcon: const SpaceIcon(Icons.search, size: 19),
          prefixIconConstraints: const BoxConstraints(
            minWidth: 43,
            minHeight: 44,
          ),
          hintText: label,
          hintStyle: TextStyle(color: d.sub, fontSize: 15),
          filled: true,
          fillColor: d.soft,
          border: border,
          enabledBorder: border,
          focusedBorder: border.copyWith(
            borderSide: BorderSide(color: d.link, width: 1.5),
          ),
          suffixIcon: controller.text.isEmpty
              ? null
              : IconButton(
                  tooltip: tt('Clear search'),
                  onPressed: () {
                    controller.clear();
                    onChanged?.call('');
                  },
                  icon: const SpaceIcon(Icons.clear, size: 18),
                ),
        ),
      ),
    );
  }
}

class NotePaper extends StatelessWidget {
  const NotePaper({
    super.key,
    required this.title,
    required this.body,
    required this.scope,
    required this.pinned,
    required this.onTap,
    required this.menu,
    this.share,
    this.updated,
    this.shared = false,
  });
  final String title, body, scope;
  final bool pinned;
  final bool shared;
  final DateTime? updated;
  final VoidCallback onTap;
  final Widget menu;
  final Widget? share;
  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    final c = t.colorScheme;

    return FolioSheet(
      kind: FolioKind.page,
      emphasis: pinned,
      onTap: onTap,
      padding: const EdgeInsetsDirectional.fromSTEB(16, 6, 12, 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              SpaceIcon(
                shared ? Icons.people_outline : Icons.lock_outline,
                size: 16,
                color: c.onSurfaceVariant,
              ),
              if (pinned) ...[
                const SizedBox(width: 4),
                SpaceIcon(
                  Icons.push_pin_rounded,
                  size: 16,
                  color: c.primary,
                  semanticLabel: tt('Pinned'),
                ),
              ],
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  scope,
                  style: t.textTheme.labelMedium?.copyWith(
                    color: c.onSurfaceVariant,
                  ),
                ),
              ),
              if (updated != null) ...[
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    MaterialLocalizations.of(context)
                        .formatMediumDate(updated!.toLocal()),
                    textAlign: TextAlign.end,
                    style: t.textTheme.labelSmall?.copyWith(
                      color: c.onSurfaceVariant,
                    ),
                  ),
                ),
              ],
              menu,
            ],
          ),
          Text(
            title,
            maxLines: 3,
            overflow: TextOverflow.ellipsis,
            style: t.textTheme.titleLarge?.copyWith(
              fontFamily: 'Editorial',
              fontWeight: FontWeight.w700,
            ),
          ),
          if (body.trim().isNotEmpty) ...[
            const SizedBox(height: 10),
            Text(
              body.trim(),
              maxLines: 3,
              overflow: TextOverflow.ellipsis,
              style: t.textTheme.bodyMedium?.copyWith(
                height: 1.45,
                color: c.onSurfaceVariant,
              ),
            ),
          ],
          if (share != null)
            Align(alignment: AlignmentDirectional.centerEnd, child: share),
        ],
      ),
    );
  }
}

/// A compact switch for mutually exclusive views.
class LibrarySegment extends StatelessWidget {
  const LibrarySegment({
    super.key,
    required this.options,
    required this.value,
    required this.onChanged,
  });
  final Map<String, String> options;
  final String value;
  final ValueChanged<String> onChanged;
  @override
  Widget build(BuildContext context) {
    final d = SpaceDesign.of(context);
    return DecoratedBox(
      decoration: BoxDecoration(
        color: d.well,
        borderRadius: BorderRadius.circular(15),
      ),
      child: Padding(
        padding: const EdgeInsets.all(4),
        child: Row(
          children: [
            for (final item in options.entries)
              Expanded(
                child: Semantics(
                  selected: value == item.key,
                  button: true,
                  child: Material(
                    color: value == item.key ? d.base : Colors.transparent,
                    borderRadius: BorderRadius.circular(11),
                    child: InkWell(
                      borderRadius: BorderRadius.circular(11),
                      onTap: () {
                        FocusManager.instance.primaryFocus?.unfocus();
                        if (value != item.key) onChanged(item.key);
                      },
                      child: Container(
                        constraints: const BoxConstraints(minHeight: 38),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 5,
                          vertical: 5,
                        ),
                        alignment: Alignment.center,
                        child: Text(
                          item.value,
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            fontSize: 13,
                            color: value == item.key ? d.link : d.sub,
                            fontWeight: value == item.key
                                ? FontWeight.w700
                                : FontWeight.w400,
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}
