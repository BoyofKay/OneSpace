import 'package:onespace/theme/space_icon.dart';
import 'package:material_ui/material_ui.dart';
import 'package:onespace/l10n/phrases.dart';

/// Immediate shortcuts for the collection's existing top-bar filter.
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
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Wrap(
        spacing: 5,
        runSpacing: 5,
        children: [
          for (final entry in options.entries)
            Semantics(
              button: true,
              selected: entry.key == value,
              child: AnimatedContainer(
                duration: _timing(context),
                curve: Curves.easeOutCubic,
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(24),
                  color: entry.key == value
                      ? scheme.primary
                      : scheme.surfaceContainerLow,
                ),
                child: Material(
                  color: Colors.transparent,
                  child: InkWell(
                    borderRadius: BorderRadius.circular(24),
                    onTap: () => onChanged(entry.key),
                    child: Container(
                      constraints: const BoxConstraints(minHeight: 48),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 13,
                        vertical: 10,
                      ),
                      child: Center(
                        widthFactor: 1,
                        heightFactor: 1,
                        child: Text(
                          [
                            tt(entry.value),
                            if (counts[entry.key] != null)
                              MaterialLocalizations.of(context)
                                  .formatDecimal(counts[entry.key]!),
                          ].join('  '),
                          style: theme.textTheme.labelLarge?.copyWith(
                            color: entry.key == value
                                ? scheme.onPrimary
                                : scheme.onSurfaceVariant,
                            fontWeight: entry.key == value
                                ? FontWeight.w800
                                : FontWeight.w500,
                          ),
                        ),
                      ),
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

Duration _timing(BuildContext context) =>
    MediaQuery.disableAnimationsOf(context) ||
        MediaQuery.accessibleNavigationOf(context)
    ? Duration.zero
    : const Duration(milliseconds: 240);

/// The plane lifts when the title receives focus, without intercepting
/// the title's own focus, keyboard actions or form validation.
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
    return Focus(
      canRequestFocus: false,
      onFocusChange: (focused) {
        if (mounted && active != focused) setState(() => active = focused);
      },
      child: AnimatedContainer(
        duration: _timing(context),
        margin: const EdgeInsets.only(bottom: 14),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(24),
          border: Border.all(
            color: scheme.primary.withValues(alpha: active ? .62 : .14),
          ),
          gradient: LinearGradient(
            begin: AlignmentDirectional.topStart,
            end: AlignmentDirectional.bottomEnd,
            colors: [
              Color.alphaBlend(
                scheme.primary.withValues(alpha: active ? .105 : .055),
                scheme.surface,
              ),
              scheme.surface,
            ],
          ),
        ),
        padding: const EdgeInsetsDirectional.fromSTEB(16, 12, 16, 10),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            SizedBox(
              height: 32,
              child: TweenAnimationBuilder<double>(
                duration: _timing(context),
                tween: Tween(end: active ? 1.0 : 0.0),
                curve: Curves.easeOutCubic,
                builder: (context, t, child) => CustomPaint(
                  painter: _PaperTrail(
                    scheme.primary,
                    scheme.tertiary,
                    t,
                    Directionality.of(context) == TextDirection.rtl,
                  ),
                  child: child,
                ),
                child: Align(
                  alignment: AlignmentDirectional.centerStart,
                  child: SpaceIcon(
                    widget.icon,
                    color: scheme.primary,
                    size: 24,
                  ),
                ),
              ),
            ),
            const SizedBox(height: 8),
            widget.child,
          ],
        ),
      ),
    );
  }
}

/// Hand-drawn loop ending in a folded paper plane, mirrored with the page.
class _PaperTrail extends CustomPainter {
  const _PaperTrail(this.ink, this.fold, this.t, this.rtl);
  final Color ink, fold;
  final double t;
  final bool rtl;
  @override
  void paint(Canvas canvas, Size size) {
    if (size.width < 105) return;
    if (rtl) {
      canvas.translate(size.width, 0);
      canvas.scale(-1, 1);
    }
    canvas.translate(size.width - 98, 2);
    canvas.scale(.9);
    final path = Path()
      ..moveTo(0, 23)
      ..cubicTo(26, 30, 56, 2, 40, 7)
      ..cubicTo(24, 12, 47, 41, 73 + 10 * t, 17 - 6 * t);
    canvas.drawPath(
      path,
      Paint()
        ..color = ink.withValues(alpha: .38)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.4
        ..strokeCap = StrokeCap.round,
    );
    canvas.translate(72 + 10 * t, 16 - 6 * t);
    canvas.rotate(-.15 * t);
    canvas.drawPath(
      Path()
        ..moveTo(-2, 1)
        ..lineTo(23, -7)
        ..lineTo(14, 14)
        ..lineTo(7, 5)
        ..close(),
      Paint()..color = ink,
    );
    canvas.drawPath(
      Path()
        ..moveTo(7, 5)
        ..lineTo(23, -7)
        ..lineTo(8, 9)
        ..lineTo(5, 13)
        ..close(),
      Paint()..color = fold,
    );
    canvas.drawCircle(const Offset(-17, -6), 2.5, Paint()..color = fold);
  }

  @override
  bool shouldRepaint(_PaperTrail old) =>
      old.ink != ink || old.fold != fold || old.t != t || old.rtl != rtl;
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
        fillColor: scheme.surface,
        enabledBorder: OutlineInputBorder(
          borderSide: BorderSide(color: scheme.outlineVariant),
          borderRadius: BorderRadius.circular(24),
        ),
        focusedBorder: OutlineInputBorder(
          borderSide: BorderSide(color: scheme.primary, width: 1.6),
          borderRadius: BorderRadius.circular(24),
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
  Widget build(BuildContext context) => PlanPanel(
    child: Padding(
      padding: const EdgeInsets.all(24),
      child: Column(
        children: [
          PlanSymbol(child: SpaceIcon(icon)),
          const SizedBox(height: 12),
          Text(
            message,
            textAlign: TextAlign.center,
            style: Theme.of(context).textTheme.bodyLarge,
          ),
        ],
      ),
    ),
  );
}
