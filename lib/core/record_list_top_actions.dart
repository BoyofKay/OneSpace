import 'package:onespace/theme/space_icon.dart';
import 'package:material_ui/material_ui.dart';

import 'collection_history_screen.dart';

import 'package:onespace/l10n/phrases.dart';

/// One group of filter choices a screen offers (single choice, shown as chips).
/// Screens only describe their groups; the panel draws every screen the same way.
class FilterGroupSpec {
  const FilterGroupSpec({
    required this.id,
    required this.label,
    required this.options,
    required this.selected,
    required this.defaultValue,
  });
  final String id, label;

  /// value -> label, in display order.
  final Map<String, String> options;
  final String selected, defaultValue;

  bool get isActive => selected != defaultValue;
  String get selectedLabel => options[selected] ?? selected;

  /// Labels for the "Showing: …" line, Removed first.
  static List<String> showing(
    List<FilterGroupSpec> groups, {
    bool removed = false,
  }) => [
    if (removed) 'Removed',
    for (final g in groups)
      if (g.isActive) g.selectedLabel,
  ];
}

/// Lists with several actions use one overflow button. A single available
/// action stays one tap away. Filters are applied only after confirmation.
class RecordListTopActions extends StatelessWidget {
  const RecordListTopActions({
    super.key,
    required this.showHistory,
    required this.onToggleHistory,
    this.groups = const [],
    this.onApply,
    this.historyKinds,
    this.historyTitle = 'Change log',
    this.allowRemoved = true,
  });

  /// True while removed items are shown (Status = Removed).
  final bool showHistory;
  final VoidCallback onToggleHistory;
  final List<FilterGroupSpec> groups;

  /// Called on Apply/Clear with the chosen value per group id.
  final ValueChanged<Map<String, String>>? onApply;

  /// Record kinds for the change log page; null hides the clock.
  final List<String>? historyKinds;
  final String historyTitle;

  /// Screens without Remove (nothing to restore) hide the Status group.
  final bool allowRemoved;

  bool get active => showHistory || groups.any((g) => g.isActive);

  @override
  Widget build(BuildContext context) {
    final hasFilters = allowRemoved || groups.isNotEmpty;
    final kinds = historyKinds;
    final filterLabel = active ? tt('Filters (on)') : tt('Filters');

    void history() {
      if (kinds == null) return;
      FocusManager.instance.primaryFocus?.unfocus();
      Navigator.of(context).push<void>(
        MaterialPageRoute<void>(
          builder: (_) =>
              CollectionHistoryScreen(kinds: kinds, title: historyTitle),
        ),
      );
    }

    void filters() => showFilterPanel(
      context,
      removed: showHistory,
      allowRemoved: allowRemoved,
      groups: groups,
      onApply: (removed, values) {
        if (removed != showHistory) onToggleHistory();
        onApply?.call(values);
      },
    );

    if (!hasFilters) {
      return kinds == null
          ? const SizedBox.shrink()
          : IconButton(
              tooltip: tt('Change log'),
              icon: const SpaceIcon(Icons.history_rounded),
              onPressed: history,
            );
    }
    final icon = Badge(
      isLabelVisible: active,
      smallSize: 7,
      backgroundColor: Theme.of(context).colorScheme.primary,
      child: SpaceIcon(kinds == null ? Icons.tune : Icons.more_horiz),
    );
    if (kinds == null) {
      return IconButton(tooltip: filterLabel, icon: icon, onPressed: filters);
    }

    PopupMenuItem<bool> option(bool value, IconData symbol, String label) =>
        PopupMenuItem<bool>(
          value: value,
          child: Row(
            children: [
              SpaceIcon(symbol, size: 20),
              const SizedBox(width: 12),
              Flexible(child: Text(label)),
            ],
          ),
        );
    return PopupMenuButton<bool>(
      tooltip: tt('More'),
      icon: icon,
      position: PopupMenuPosition.under,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
      onOpened: () => FocusManager.instance.primaryFocus?.unfocus(),
      onSelected: (showLog) => showLog ? history() : filters(),
      itemBuilder: (_) => [
        option(false, Icons.tune, filterLabel),
        option(true, Icons.history_rounded, tt('Change log')),
      ],
    );
  }
}

/// Opens the drop-down filter panel under [anchor] (spec 2.3).
Future<void> showFilterPanel(
  BuildContext anchor, {
  required bool removed,
  required List<FilterGroupSpec> groups,
  required void Function(bool removed, Map<String, String> values) onApply,
  bool allowRemoved = true,
}) {
  FocusManager.instance.primaryFocus?.unfocus();
  final box = anchor.findRenderObject() as RenderBox?;
  final media = MediaQuery.of(anchor);
  final top = box == null
      ? media.padding.top + kToolbarHeight
      : box.localToGlobal(Offset.zero).dy + box.size.height;
  return showGeneralDialog<void>(
    context: anchor,
    barrierDismissible: true,
    barrierLabel: tt('Close filters'),
    barrierColor: Theme.of(anchor).colorScheme.scrim.withValues(alpha: .19),
    transitionDuration: media.disableAnimations || media.accessibleNavigation
        ? Duration.zero
        : const Duration(milliseconds: 200),
    transitionBuilder: (context, animation, secondaryAnimation, child) {
      final eased = animation.drive(CurveTween(curve: Curves.easeOutCubic));
      return FadeTransition(
        opacity: eased,
        child: SlideTransition(
          position: Tween<Offset>(
            begin: const Offset(0, -.022),
            end: Offset.zero,
          ).animate(eased),
          child: child,
        ),
      );
    },
    pageBuilder: (context, animation, secondaryAnimation) {
      var pendingRemoved = removed;
      final pending = {for (final g in groups) g.id: g.selected};
      final width = (media.size.width - media.padding.horizontal - 24)
          .clamp(0.0, 400.0)
          .toDouble();
      final freeHeight = (media.size.height - top - media.padding.bottom - 12)
          .clamp(0.0, media.size.height * .78)
          .toDouble();
      final compact = freeHeight < media.textScaler.scale(216);
      final c = Theme.of(context).colorScheme;
      return Stack(
        children: [
          PositionedDirectional(
            top: top,
            end:
                12 +
                (Directionality.of(context) == TextDirection.rtl
                    ? media.padding.left
                    : media.padding.right),
            width: width,
            child: Material(
              elevation: 0,
              color: c.surface,
              borderRadius: BorderRadius.circular(22),
              clipBehavior: Clip.antiAlias,
              child: ConstrainedBox(
                constraints: BoxConstraints(maxHeight: freeHeight),
                child: StatefulBuilder(
                  builder: (context, refresh) {
                    final theme = Theme.of(context);
                    Widget group(
                      String label,
                      Map<String, String> options,
                      String value,
                      ValueChanged<String> pick,
                    ) => Padding(
                      padding: const EdgeInsetsDirectional.fromSTEB(
                        16,
                        10,
                        16,
                        6,
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            tt(label),
                            style: theme.textTheme.labelLarge?.copyWith(
                              color: c.onSurfaceVariant,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          const SizedBox(height: 8),
                          Wrap(
                            spacing: 8,
                            runSpacing: 8,
                            children: [
                              for (final o in options.entries)
                                ChoiceChip(
                                  label: Text(tt(o.value)),
                                  selected: value == o.key,
                                  showCheckmark: true,
                                  checkmarkColor: c.onPrimary,
                                  shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(12),
                                  ),
                                  selectedColor: c.primary,
                                  backgroundColor: c.surfaceContainerLow,
                                  side: BorderSide.none,
                                  labelStyle: theme.textTheme.labelLarge
                                      ?.copyWith(
                                        color: value == o.key
                                            ? c.onPrimary
                                            : c.onSurfaceVariant,
                                        fontWeight: value == o.key
                                            ? FontWeight.w700
                                            : FontWeight.w500,
                                      ),
                                  onSelected: (_) => refresh(() => pick(o.key)),
                                ),
                            ],
                          ),
                        ],
                      ),
                    );
                    final controls = Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        if (allowRemoved)
                          group(
                            'Status',
                            const {'active': 'Active', 'removed': 'Removed'},
                            pendingRemoved ? 'removed' : 'active',
                            (v) => pendingRemoved = v == 'removed',
                          ),
                        for (var i = 0; i < groups.length; i++) ...[
                          if (allowRemoved || i > 0)
                            const Divider(height: 1, indent: 16, endIndent: 16),
                          group(
                            groups[i].label,
                            groups[i].options,
                            pending[groups[i].id]!,
                            (v) => pending[groups[i].id] = v,
                          ),
                        ],
                      ],
                    );
                    final panel = Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Container(
                          padding: const EdgeInsetsDirectional.fromSTEB(
                            16,
                            6,
                            6,
                            6,
                          ),
                          child: Row(
                            children: [
                              SpaceIcon(
                                Icons.tune_rounded,
                                color: c.primary,
                                size: 21,
                              ),
                              const SizedBox(width: 10),
                              Expanded(
                                child: Text(
                                  tt('Filter'),
                                  style: theme.textTheme.titleLarge?.copyWith(
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ),
                              IconButton(
                                tooltip: tt('Close'),
                                icon: const SpaceIcon(Icons.close, size: 20),
                                onPressed: () => Navigator.of(context).pop(),
                              ),
                            ],
                          ),
                        ),
                        if (compact)
                          controls
                        else
                          Flexible(
                            child: SingleChildScrollView(
                              padding: const EdgeInsets.only(bottom: 8),
                              child: controls,
                            ),
                          ),
                        const Divider(height: 1),
                        Padding(
                          padding: const EdgeInsetsDirectional.fromSTEB(
                            16,
                            10,
                            16,
                            12,
                          ),
                          child: Row(
                            children: [
                              Expanded(
                                child: OutlinedButton(
                                  style: OutlinedButton.styleFrom(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 8,
                                      vertical: 10,
                                    ),
                                  ),
                                  onPressed: () {
                                    Navigator.of(context).pop();
                                    onApply(false, {
                                      for (final g in groups)
                                        g.id: g.defaultValue,
                                    });
                                  },
                                  child: Text(tt('Clear')),
                                ),
                              ),
                              const SizedBox(width: 12),
                              Expanded(
                                child: FilledButton(
                                  style: FilledButton.styleFrom(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 8,
                                      vertical: 10,
                                    ),
                                  ),
                                  onPressed: () {
                                    Navigator.of(context).pop();
                                    onApply(pendingRemoved, pending);
                                  },
                                  child: Text(tt('Apply')),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    );
                    return compact
                        ? SingleChildScrollView(child: panel)
                        : panel;
                  },
                ),
              ),
            ),
          ),
        ],
      );
    },
  );
}

/// "Showing: Removed · Only me ✕" under a screen title while filtered.
class FilterShowingLine extends StatelessWidget {
  const FilterShowingLine({
    super.key,
    required this.labels,
    required this.onClear,
  });
  final List<String> labels;
  final VoidCallback onClear;
  @override
  Widget build(BuildContext context) {
    if (labels.isEmpty) return const SizedBox.shrink();
    final theme = Theme.of(context);
    final c = theme.colorScheme;
    return Container(
      height: 44,
      margin: const EdgeInsetsDirectional.fromSTEB(14, 0, 14, 4),
      padding: const EdgeInsetsDirectional.only(start: 12),
      decoration: BoxDecoration(
        color: c.secondaryContainer.withValues(alpha: .52),
        borderRadius: BorderRadius.circular(18),
      ),
      child: Row(
        children: [
          SpaceIcon(
            Icons.filter_list_rounded,
            size: 18,
            color: c.onSurfaceVariant,
          ),
          const SizedBox(width: 8),
          Expanded(
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Text(
                '${tt('Showing')}: ${labels.map(tt).join(' · ')}',
                style: theme.textTheme.labelMedium?.copyWith(
                  color: c.onSurface,
                ),
              ),
            ),
          ),
          IconButton(
            tooltip: tt('Clear filters'),
            icon: const SpaceIcon(Icons.close, size: 18),
            onPressed: onClear,
          ),
        ],
      ),
    );
  }
}

/// AppBar.bottom "Showing" line for a list screen; null when no filter is on.
PreferredSizeWidget? filterShowingBar(
  List<FilterGroupSpec> groups, {
  required bool removed,
  required VoidCallback onClear,
}) {
  final labels = FilterGroupSpec.showing(groups, removed: removed);
  if (labels.isEmpty) return null;
  return PreferredSize(
    preferredSize: const Size.fromHeight(48),
    child: FilterShowingLine(labels: labels, onClear: onClear),
  );
}
