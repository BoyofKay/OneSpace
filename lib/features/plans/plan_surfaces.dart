import 'package:onespace/features/subscriptions/subscription_access.dart';
import 'package:onespace/theme/space_design.dart';
import 'package:onespace/theme/space_icon.dart';
import 'package:material_ui/material_ui.dart';
import 'package:onespace/l10n/phrases.dart';

/// A single title with feature art and the original actions.
AppBar planBar(
  BuildContext context, {
  required String title,
  required String art,
  List<Widget> actions = const [],
  PreferredSizeWidget? bottom,
}) {
  final d = SpaceDesign.of(context);
  final media = MediaQuery.of(context);
  final h = media.textScaler.scale(28);
  final compact = media.size.width < 360 || h > 36;
  return AppBar(
    toolbarHeight: (h * 2.45 + 8).clamp(82.0, 160.0).toDouble(),
    titleSpacing: 2,
    leadingWidth: 48,
    title: Text(
      title,
      maxLines: 2,
      overflow: TextOverflow.ellipsis,
      style: d.title(compact || title.length > 18 ? 23 : 28),
    ),
    centerTitle: false,
    backgroundColor: Colors.transparent,
    surfaceTintColor: Colors.transparent,
    elevation: 0,
    scrolledUnderElevation: 0,
    actions: [
      ExcludeSemantics(child: SpaceArt(art, width: compact ? 56 : 80)),
      ...actions,
      SizedBox(width: actions.isEmpty ? 16 : 4),
    ],
    bottom: bottom,
  );
}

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
    final colors = Theme.of(context).colorScheme;
    return Opacity(
      opacity: onPressed == null ? .52 : 1,
      child: FloatingActionButton(
        heroTag: null,
        shape: CircleBorder(
          side: BorderSide(
            color: SpaceDesign.of(context).paper,
            width: 3,
            strokeAlign: BorderSide.strokeAlignOutside,
          ),
        ),
        elevation: 0,
        highlightElevation: 0,
        tooltip: label,
        onPressed: onPressed == null
            ? null
            : () {
                if (SubscriptionScope.allowNew(context)) onPressed!();
              },
        foregroundColor: colors.onPrimary,
        backgroundColor: SpaceDesign.blue,
        child: SpaceIcon(Icons.add, color: colors.onPrimary, size: 29),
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
    this.segmented = false,
  });
  final Map<String, String> options;
  final String value;
  final ValueChanged<String> onChanged;
  final Map<String, int> counts;
  final bool segmented;

  @override
  Widget build(BuildContext context) {
    if (options.isEmpty) return const SizedBox.shrink();
    final d = SpaceDesign.of(context);
    final labels = {for (final e in options.entries) e.key: tt(e.value)};
    final style = Theme.of(context).textTheme.labelLarge!.copyWith(
      fontSize: 13.5,
      letterSpacing: OneSpacePhrases.arabic ? 0 : -.27,
    );
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: segmented ? d.well : Colors.transparent,
          borderRadius: BorderRadius.circular(15),
        ),
        child: Padding(
          padding: EdgeInsets.all(segmented ? 4 : 0),
          child: LayoutBuilder(
            builder: (context, box) {
              final scaler = MediaQuery.textScalerOf(context);
              final direction = Directionality.of(context);
              final widths = <String, double>{
                for (final e in labels.entries)
                  e.key:
                      (TextPainter.computeWidth(
                                text: TextSpan(
                                  text: e.value,
                                  style: style.copyWith(
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                                textDirection: direction,
                                textScaler: scaler,
                                maxLines: 1,
                              ) +
                              14)
                          .clamp(48.0, double.infinity)
                          .toDouble(),
              };
              final natural = widths.values.reduce((a, b) => a + b);
              final n = widths.length;
              final room = box.hasBoundedWidth ? box.maxWidth : natural;
              final balanced = natural > room;
              final cols = scaler.scale(110) * 2 > room ? 1 : 2;
              final extra = segmented
                  ? (room - natural) / n
                  : ((room - natural) / n).clamp(0.0, 9.0).toDouble();
              Widget tab(String id, String label) {
                final active = id == value;
                final count = counts[id];
                return SizedBox(
                  width: balanced ? room / cols : widths[id]! + extra,
                  child: Semantics(
                    button: true,
                    selected: active,
                    value: count == null
                        ? null
                        : MaterialLocalizations.of(context)
                              .formatDecimal(count),
                    child: Material(
                      color: Colors.transparent,
                      child: InkWell(
                        borderRadius: BorderRadius.circular(11),
                        onTap: () {
                          FocusManager.instance.primaryFocus?.unfocus();
                          onChanged(id);
                        },
                        child: AnimatedContainer(
                          constraints: BoxConstraints(
                            minHeight: scaler.scale(14) > 17
                                ? 48
                                : segmented
                                ? 36
                                : 40,
                          ),
                          duration: _timing(context),
                          padding: const EdgeInsets.symmetric(
                            horizontal: 4,
                            vertical: 6,
                          ),
                          alignment: Alignment.center,
                          decoration: BoxDecoration(
                            color: active && segmented
                                ? d.nav
                                : Colors.transparent,
                            borderRadius: BorderRadius.circular(11),
                          ),
                          child: Stack(
                            clipBehavior: Clip.none,
                            alignment: AlignmentDirectional.centerStart,
                            children: [
                              Text(
                                label,
                                textAlign: TextAlign.center,
                                style: style.copyWith(
                                  color: active ? d.link : d.sub,
                                  fontWeight: active
                                      ? FontWeight.w700
                                      : FontWeight.w400,
                                ),
                              ),
                              if (active && !segmented)
                                PositionedDirectional(
                                  start: 0,
                                  end: 0,
                                  bottom: -8,
                                  child: Align(
                                    alignment: AlignmentDirectional.centerStart,
                                    child: FractionallySizedBox(
                                      widthFactor: .56,
                                      child: Container(
                                        height: 3,
                                        decoration: BoxDecoration(
                                          color: d.link,
                                          borderRadius: BorderRadius.circular(
                                            8,
                                          ),
                                        ),
                                      ),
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

              return Wrap(
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [for (final e in labels.entries) tab(e.key, e.value)],
              );
            },
          ),
        ),
      ),
    );
  }
}

Duration _timing(BuildContext context) =>
    MediaQuery.disableAnimationsOf(context) ||
        MediaQuery.accessibleNavigationOf(context)
    ? Duration.zero
    : const Duration(milliseconds: 240);

/// Soft, tinted writing surface around the original title input.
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
    final d = SpaceDesign.of(context);
    return Focus(
      canRequestFocus: false,
      onFocusChange: (focused) {
        if (mounted && active != focused) setState(() => active = focused);
      },
      child: AnimatedContainer(
        duration: _timing(context),
        margin: const EdgeInsets.only(top: 4, bottom: 12),
        padding: const EdgeInsetsDirectional.fromSTEB(16, 14, 16, 12),
        decoration: BoxDecoration(
          color: d.tint('blue'),
          border: Border.all(
            width: 1.5,
            color: active ? d.link : Colors.transparent,
          ),
          borderRadius: BorderRadius.circular(20),
        ),
        child: widget.child,
      ),
    );
  }
}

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
    final d = SpaceDesign.of(context);
    final tone = accent;
    return AnimatedContainer(
      margin: margin,
      duration: _timing(context),
      decoration: BoxDecoration(
        color:
            color ??
            (tone == null
                ? d.soft
                : Color.alphaBlend(
                    tone.withValues(alpha: d.dark ? .16 : .09),
                    d.soft,
                  )),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Material(
        color: Colors.transparent,
        borderRadius: BorderRadius.circular(20),
        clipBehavior: Clip.antiAlias,
        child: child,
      ),
    );
  }
}

class PlanChapter extends StatelessWidget {
  const PlanChapter(this.icon, this.label, {super.key});
  final IconData icon;
  final String label;
  @override
  Widget build(BuildContext context) {
    final d = SpaceDesign.of(context);
    return Semantics(
      header: true,
      child: Padding(
        padding: const EdgeInsetsDirectional.fromSTEB(0, 12, 0, 12),
        child: Text(label, style: d.title(20)),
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
        color: color.withValues(alpha: .12),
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
    this.color,
    this.footer,
  });
  final Widget leading, title, subtitle, trailing;
  final Widget? header, footer;
  final Color? color;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return PlanPanel(
      color: color,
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
                        style: SpaceDesign.of(context).title(19),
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
    this.initialQuery = '',
    required this.onChanged,
  });
  final String label;
  final String? hint;
  final String initialQuery;
  final ValueChanged<String> onChanged;
  @override
  State<PlanSearch> createState() => _PlanSearchState();
}

class _PlanSearchState extends State<PlanSearch> {
  late final _controller = TextEditingController(text: widget.initialQuery);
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
      style: TextStyle(color: scheme.onSurface, fontSize: 15),
      onTapOutside: (_) => FocusManager.instance.primaryFocus?.unfocus(),
      onChanged: widget.onChanged,
      decoration: InputDecoration(
        contentPadding: const EdgeInsets.symmetric(
          vertical: 11,
          horizontal: 12,
        ),
        isDense: true,
        prefixIconConstraints: const BoxConstraints(
          minWidth: 42,
          minHeight: 42,
        ),
        prefixIcon: SpaceIcon(
          Icons.search_rounded,
          color: scheme.onSurfaceVariant,
          size: 19,
        ),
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
        hintText: widget.hint ?? widget.label,
        filled: true,
        fillColor: SpaceDesign.of(context).soft,
        enabledBorder: OutlineInputBorder(
          borderSide: BorderSide.none,
          borderRadius: BorderRadius.circular(14),
        ),
        focusedBorder: OutlineInputBorder(
          borderSide: BorderSide(color: scheme.primary, width: 1.6),
          borderRadius: BorderRadius.circular(14),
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
        SpaceArt(switch (icon) {
          Icons.hub_outlined => 'activities',
          Icons.checklist_rounded => 'tasks',
          Icons.notifications_none_rounded => 'reminders',
          Icons.celebration_outlined ||
          Icons.card_giftcard_outlined => 'occasions',
          _ => 'event',
        }, width: 82),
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

/// Display a record using the same scoped stream as its parent list.
/// The system back gesture closes the record before leaving the list.
mixin PlanRecordView<T extends StatefulWidget> on State<T> {
  String? recordId;
  void showRecord(String id) {
    if (!mounted || id == recordId) return;
    FocusManager.instance.primaryFocus?.unfocus();
    ModalRoute.of(context)?.addLocalHistoryEntry(
      LocalHistoryEntry(
        onRemove: () {
          if (mounted) setState(() => recordId = null);
        },
      ),
    );
    setState(() => recordId = id);
  }
}
