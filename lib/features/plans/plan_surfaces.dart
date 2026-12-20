import 'package:onespace/theme/space_icon.dart';
import 'package:material_ui/material_ui.dart';
import 'package:onespace/l10n/phrases.dart';

/// One creation action at the lower trailing edge. The list reserves space
/// for the last item to scroll above the button, including the system inset.
class PlanAddAction extends StatelessWidget {
  const PlanAddAction({
    super.key,
    required this.label,
    required this.onPressed,
  });

  final String label;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    final style = Theme.of(context).textTheme.labelLarge;
    final measure = TextPainter(
      text: TextSpan(text: label, style: style),
      textDirection: Directionality.of(context),
      textScaler: MediaQuery.textScalerOf(context),
    )..layout();
    final compact =
        measure.width + 88 > MediaQuery.sizeOf(context).width * .72 ||
        measure.height > 36;
    measure.dispose();
    final icon = SpaceIcon(
      Icons.add,
      color: Theme.of(context).colorScheme.onPrimary,
    );
    final colors = Theme.of(context).colorScheme;
    return Opacity(
      opacity: onPressed == null ? .52 : 1,
      child: compact
          ? FloatingActionButton(
              tooltip: label,
              onPressed: onPressed,
              foregroundColor: colors.onPrimary,
              backgroundColor: colors.primary,
              child: icon,
            )
          : FloatingActionButton.extended(
              tooltip: label,
              onPressed: onPressed,
              foregroundColor: colors.onPrimary,
              backgroundColor: colors.primary,
              icon: icon,
              label: Text(label),
            ),
    );
  }
}

/// The status belongs to this strip. Other criteria live in the filter menu.
/// At large font sizes we wrap into balanced rows instead of hiding a tab,
/// reducing the font size or forcing a horizontal swipe.
class PlanTabs extends StatelessWidget {
  const PlanTabs({
    super.key,
    required this.options,
    required this.value,
    required this.onChanged,
    this.counts = const {},
  });
  final Map<String, String> options;
  final String value;
  final ValueChanged<String> onChanged;
  final Map<String, int> counts;

  @override
  Widget build(BuildContext context) {
    if (options.isEmpty) return const SizedBox.shrink();
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final style =
        (theme.textTheme.labelLarge ?? DefaultTextStyle.of(context).style)
            .copyWith(fontWeight: FontWeight.w600);
    final labels = {
      for (final entry in options.entries)
        entry.key: [
          tt(entry.value),
          if (counts[entry.key] != null)
            MaterialLocalizations.of(context).formatDecimal(counts[entry.key]!),
        ].join('  '),
    };
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: LayoutBuilder(
        builder: (context, bounds) {
          // Use natural text widths for a single row. This leaves more room
          // for "Completed" and "Cancelled" than for "All".
          final measure = TextPainter(
            textDirection: Directionality.of(context),
            textScaler: MediaQuery.textScalerOf(context),
            locale: Localizations.maybeLocaleOf(context),
          );
          final widths = <String, double>{};
          for (final entry in labels.entries) {
            measure.text = TextSpan(text: entry.value, style: style);
            measure.layout();
            widths[entry.key] = (measure.width.ceilToDouble() + 14)
                .clamp(48.0, double.infinity)
                .toDouble();
          }
          measure.dispose();
          final natural = widths.values.reduce((a, b) => a + b);
          final available = bounds.maxWidth;
          final balanced = natural > available;
          final columns =
              available < MediaQuery.textScalerOf(context).scale(120) * 2
              ? 1
              : 2;
          final extra = bounds.hasBoundedWidth && !balanced
              ? ((available - natural) / options.length)
                    .clamp(0.0, 22.0)
                    .toDouble()
              : 0.0;
          Widget tab(String id, String label) {
            final active = id == value;
            return SizedBox(
              width: balanced ? available / columns : widths[id]! + extra,
              child: Semantics(
                button: true,
                selected: active,
                child: Material(
                  type: MaterialType.transparency,
                  child: InkWell(
                    borderRadius: BorderRadius.circular(10),
                    onTap: () => onChanged(id),
                    child: AnimatedContainer(
                      duration: _timing(context),
                      curve: Curves.easeOutCubic,
                      alignment: Alignment.center,
                      constraints: const BoxConstraints(minHeight: 48),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 4,
                        vertical: 8,
                      ),
                      decoration: BoxDecoration(
                        border: Border(
                          bottom: BorderSide(
                            width: active ? 2.5 : 1,
                            color: active
                                ? scheme.primary
                                : scheme.outlineVariant.withValues(alpha: .5),
                          ),
                        ),
                      ),
                      child: Text(
                        label,
                        textAlign: TextAlign.center,
                        style: style.copyWith(
                          color: active
                              ? scheme.primary
                              : scheme.onSurfaceVariant,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            );
          }

          return Wrap(
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              for (final entry in labels.entries) tab(entry.key, entry.value),
            ],
          );
        },
      ),
    );
  }
}

Duration _timing(BuildContext context) =>
    MediaQuery.disableAnimationsOf(context) ||
        MediaQuery.accessibleNavigationOf(context)
    ? Duration.zero
    : const Duration(milliseconds: 240);

/// A leading glyph and one directional focus line let the title sit on the
/// page itself. Keep the original field in place when focus or theme changes.
class PlanTitleField extends StatefulWidget {
  const PlanTitleField({super.key, required this.icon, required this.child});
  final IconData icon;
  final Widget child;
  @override
  State<PlanTitleField> createState() => _PlanTitleFieldState();
}

class _PlanTitleFieldState extends State<PlanTitleField> {
  bool active = false;
  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final motion = _timing(context);
    return Focus(
      canRequestFocus: false,
      onFocusChange: (focused) {
        if (mounted && active != focused) setState(() => active = focused);
      },
      child: Padding(
        padding: const EdgeInsets.only(top: 4, bottom: 12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Padding(
                  padding: const EdgeInsetsDirectional.only(top: 7, end: 11),
                  child: AnimatedScale(
                    duration: motion,
                    scale: active ? 1 : .9,
                    child: SpaceIcon(
                      widget.icon,
                      color: active ? scheme.primary : scheme.onSurfaceVariant,
                      size: 23,
                    ),
                  ),
                ),
                Expanded(child: widget.child),
              ],
            ),
            const SizedBox(height: 5),
            Stack(
              alignment: AlignmentDirectional.centerStart,
              children: [
                ColoredBox(
                  color: scheme.outlineVariant.withValues(alpha: .65),
                  child: const SizedBox(height: 1, width: double.infinity),
                ),
                AnimatedFractionallySizedBox(
                  widthFactor: active ? 1 : .1,
                  duration: motion,
                  curve: Curves.easeOutCubic,
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(2),
                      gradient: LinearGradient(
                        begin: AlignmentDirectional.centerStart,
                        end: AlignmentDirectional.centerEnd,
                        colors: [scheme.primary, scheme.tertiary],
                      ),
                    ),
                    child: const SizedBox(height: 2),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

/// A surface whose tint conveys selection, urgency or state. The Material
/// remains above the gradient so taps are visible even over calendar cells.
class PlanPanel extends StatelessWidget {
  const PlanPanel({
    super.key,
    required this.child,
    this.color,
    this.accent,
    this.margin = const EdgeInsets.only(bottom: 12),
  });
  final Widget child;
  final Color? color, accent;
  final EdgeInsetsGeometry margin;
  @override
  Widget build(BuildContext context) {
    final c = Theme.of(context).colorScheme;
    final tone = accent ?? c.primary;
    final bg = color ?? c.primaryContainer.withValues(alpha: .22);
    return AnimatedContainer(
      duration: _timing(context),
      margin: margin,
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: AlignmentDirectional.topStart,
          end: AlignmentDirectional.bottomEnd,
          colors: [
            Color.alphaBlend(
              tone.withValues(alpha: accent == null ? .04 : .095),
              bg,
            ),
            bg,
          ],
        ),

        borderRadius: BorderRadius.circular(24),
      ),
      child: Material(
        color: Colors.transparent,
        borderRadius: BorderRadius.circular(23),
        clipBehavior: Clip.antiAlias,
        child: child,
      ),
    );
  }
}

/// A section of related controls. Each original control retains its own
/// controller, disabled state, focus order and action.
class PlanChapter extends StatelessWidget {
  const PlanChapter(this.icon, this.label, {super.key});
  final IconData icon;
  final String label;
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Semantics(
      header: true,
      child: Padding(
        padding: const EdgeInsetsDirectional.fromSTEB(0, 12, 0, 12),
        child: Row(
          children: [
            SpaceIcon(icon, color: theme.colorScheme.primary, size: 20),
            const SizedBox(width: 9),
            Flexible(
              flex: 4,
              child: Text(
                label,
                style: theme.textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(child: Divider(color: theme.colorScheme.outlineVariant)),
          ],
        ),
      ),
    );
  }
}

/// Animated completion for a finite sequence. Avoid a pulse on empty lists.
class PlanProgress extends StatelessWidget {
  const PlanProgress(
    this.value, {
    super.key,
    this.color,
    this.transparentTrack = false,
  });
  final bool transparentTrack;
  final double value;
  final Color? color;
  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 10),
      child: TweenAnimationBuilder<double>(
        duration: _timing(context),
        tween: Tween(begin: 0, end: value.clamp(0, 1).toDouble()),
        curve: Curves.easeOutCubic,
        builder: (context, v, _) => LinearProgressIndicator(
          value: v,
          minHeight: 7,
          borderRadius: BorderRadius.circular(12),
          color: color ?? scheme.primary,
          backgroundColor: transparentTrack
              ? Colors.transparent
              : scheme.surfaceContainerHighest,
        ),
      ),
    );
  }
}

class PlanDateStamp extends StatelessWidget {
  const PlanDateStamp(this.date, {super.key, this.accent});
  final DateTime date;
  final Color? accent;
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final color = accent ?? theme.colorScheme.primary;
    return DecoratedBox(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [color.withValues(alpha: .18), color.withValues(alpha: .06)],
        ),
        borderRadius: BorderRadius.circular(17),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 12),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              MaterialLocalizations.of(context).formatDecimal(date.day),
              style: theme.textTheme.headlineSmall?.copyWith(
                fontFamily: OneSpacePhrases.arabic ? null : 'Editorial',
                fontWeight: FontWeight.w700,
                color: color,
                height: 1.1,
              ),
            ),
            const SizedBox(height: 3),
            Text(
              OneSpacePhrases.monthsShort[date.month - 1].toUpperCase(),
              style: theme.textTheme.labelMedium?.copyWith(
                fontWeight: FontWeight.w700,
                color: color,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Use the same tappable surface and overflow menu even when text wraps.
class PlanEntry extends StatelessWidget {
  const PlanEntry({
    super.key,
    required this.leading,
    required this.title,
    required this.subtitle,
    required this.trailing,
    required this.onTap,
    this.header,
    this.footer,
  });
  final Widget leading, title, subtitle, trailing;
  final Widget? header, footer;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return PlanPanel(
      child: InkWell(
        onTap: onTap,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            ?header,
            Padding(
              padding: const EdgeInsetsDirectional.fromSTEB(14, 16, 4, 16),
              child: LayoutBuilder(
                builder: (context, box) {
                  final narrow =
                      box.maxWidth < 285 ||
                      MediaQuery.textScalerOf(context).scale(16) > 23;
                  final body = Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      DefaultTextStyle(
                        style: theme.textTheme.titleMedium!.copyWith(
                          fontWeight: FontWeight.w700,
                        ),
                        child: title,
                      ),
                      const SizedBox(height: 6),
                      DefaultTextStyle(
                        style: theme.textTheme.bodyMedium!.copyWith(
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                        child: subtitle,
                      ),
                      if (footer != null) ...[
                        const SizedBox(height: 9),
                        footer!,
                      ],
                    ],
                  );
                  if (narrow) {
                    return Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Row(
                          children: [
                            Flexible(child: leading),
                            const Spacer(),
                            trailing,
                          ],
                        ),
                        const SizedBox(height: 8),
                        body,
                      ],
                    );
                  }
                  return Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      ConstrainedBox(
                        constraints: BoxConstraints(
                          maxWidth: box.maxWidth * .26,
                        ),
                        child: leading,
                      ),
                      const SizedBox(width: 13),
                      Expanded(child: body),
                      trailing,
                    ],
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class PlanSymbol extends StatelessWidget {
  const PlanSymbol({super.key, required this.child, this.color});
  final Widget child;
  final Color? color;
  @override
  Widget build(BuildContext context) {
    final tone = color ?? Theme.of(context).colorScheme.primary;
    return Container(
      width: 44,
      height: 44,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: tone.withValues(alpha: .11),
        borderRadius: const BorderRadiusDirectional.only(
          topStart: Radius.circular(18),
          topEnd: Radius.circular(18),
          bottomStart: Radius.circular(6),
          bottomEnd: Radius.circular(18),
        ),
      ),
      child: IconTheme.merge(
        data: IconThemeData(color: tone, size: 22),
        child: child,
      ),
    );
  }
}

/// Kept outside the list data streams. A background refresh cannot erase a
/// half-typed search, including while switching the active archive filter.
class PlanSearch extends StatefulWidget {
  const PlanSearch({
    super.key,
    required this.label,
    this.hint,
    required this.onChanged,
  });
  final String label;
  final String? hint;
  final ValueChanged<String> onChanged;
  @override
  State<PlanSearch> createState() => _PlanSearchState();
}

class _PlanSearchState extends State<PlanSearch> {
  final _controller = TextEditingController();
  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return TextField(
      controller: _controller,
      textInputAction: TextInputAction.search,
      onChanged: widget.onChanged,
      decoration: InputDecoration(
        prefixIcon: SpaceIcon(Icons.search_rounded, color: scheme.primary),
        suffixIcon: ValueListenableBuilder<TextEditingValue>(
          valueListenable: _controller,
          builder: (context, value, _) => value.text.isEmpty
              ? const SizedBox.shrink()
              : IconButton(
                  tooltip: tt('Clear search'),
                  onPressed: () {
                    _controller.clear();
                    widget.onChanged('');
                  },
                  icon: const SpaceIcon(Icons.close_rounded),
                ),
        ),
        labelText: widget.label,
        hintText: widget.hint,
        filled: true,
        fillColor: scheme.surfaceContainerLow.withValues(alpha: .82),
        enabledBorder: OutlineInputBorder(
          borderSide: BorderSide.none,
          borderRadius: BorderRadius.circular(18),
        ),
        focusedBorder: OutlineInputBorder(
          borderSide: BorderSide(color: scheme.primary, width: 1.6),
          borderRadius: BorderRadius.circular(18),
        ),
      ),
    );
  }
}

/// At larger text sizes, let currency and quantity fields keep enough room
/// for their labels and typed values, in the same reading order.
class PlanFields extends StatelessWidget {
  const PlanFields({super.key, required this.children});
  final List<Widget> children;
  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, box) {
      final n = children.length;
      final minimum = MediaQuery.textScalerOf(context).scale(121);
      final slots = ((box.maxWidth + 10) / (minimum + 10)).floor().clamp(1, n);
      return Wrap(
        spacing: 10,
        runSpacing: 10,
        children: [
          for (var i = 0; i < n; i++)
            SizedBox(
              width: (i == n - 1 && n % slots == 1)
                  ? box.maxWidth
                  : (box.maxWidth - 10 * (slots - 1)) / slots,
              child: children[i],
            ),
        ],
      );
    },
  );
}

class PlanEmpty extends StatelessWidget {
  const PlanEmpty(this.icon, this.message, {super.key});
  final IconData icon;
  final String message;
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 28),
    child: Column(
      children: [
        SpaceIcon(icon, size: 36, color: Theme.of(context).colorScheme.primary),
        const SizedBox(height: 12),
        Text(
          message,
          textAlign: TextAlign.center,
          style: Theme.of(context).textTheme.bodyLarge
              ?.copyWith(color: Theme.of(context).colorScheme.onSurfaceVariant),
        ),
      ],
    ),
  );
}
