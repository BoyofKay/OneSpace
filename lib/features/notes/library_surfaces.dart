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
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 12),
      child: Wrap(
        spacing: 6,
        runSpacing: 4,
        children: [
          for (final option in options.entries)
            ChoiceChip(
              showCheckmark: false,
              label: Text(tt(option.value)),
              selected: value == option.key,
              labelStyle: theme.textTheme.labelLarge?.copyWith(
                color: value == option.key
                    ? theme.colorScheme.onPrimary
                    : theme.colorScheme.onSurface,
              ),
              shape: const StadiumBorder(),
              side: BorderSide.none,
              selectedColor: theme.colorScheme.primary,
              backgroundColor: theme.colorScheme.surfaceContainerHigh,
              onSelected: (_) => onChanged(option.key),
            ),
        ],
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
  });
  final String title, body, scope;
  final bool pinned;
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
              if (pinned)
                SpaceIcon(
                  Icons.push_pin_rounded,
                  size: 20,
                  color: c.primary,
                  semanticLabel: tt('Pinned'),
                )
              else
                const FolioMark(FolioKind.page, size: 34),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  scope,
                  style: t.textTheme.labelMedium?.copyWith(
                    color: c.onSurfaceVariant,
                  ),
                ),
              ),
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
              maxLines: 5,
              overflow: TextOverflow.ellipsis,
              style: t.textTheme.bodyMedium?.copyWith(
                height: 1.45,
                color: c.onSurfaceVariant,
              ),
            ),
          ],
          if (updated != null) ...[
            Divider(height: 24, color: c.outlineVariant),
            Text(
              MaterialLocalizations.of(context)
                  .formatMediumDate(updated!.toLocal()),
              style: t.textTheme.labelSmall?.copyWith(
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
