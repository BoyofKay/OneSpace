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
      padding: const EdgeInsets.only(bottom: 16),
      child: Wrap(
        spacing: 6,
        runSpacing: 6,
        children: [
          for (final entry in options.entries)
            Semantics(
              button: true,
              selected: entry.key == value,
              child: Material(
                color: entry.key == value
                    ? scheme.primary
                    : scheme.surfaceContainerHigh,
                shape: const StadiumBorder(),
                clipBehavior: Clip.antiAlias,
                child: InkWell(
                  onTap: () => onChanged(entry.key),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 12,
                    ),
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
                        fontWeight: FontWeight.w700,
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

/// The primary input is a writing surface. The following fields hold metadata.
class PlanTitleField extends StatelessWidget {
  const PlanTitleField({super.key, required this.icon, required this.child});
  final IconData icon;
  final Widget child;
  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(23),
        gradient: LinearGradient(
          begin: AlignmentDirectional.topStart,
          end: AlignmentDirectional.bottomEnd,
          colors: [
            Color.alphaBlend(
              scheme.primary.withValues(alpha: .11),
              scheme.surface,
            ),
            Color.alphaBlend(
              scheme.tertiary.withValues(alpha: .055),
              scheme.surface,
            ),
          ],
        ),
      ),
      padding: const EdgeInsetsDirectional.fromSTEB(16, 16, 16, 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, color: scheme.primary, size: 26),
          const SizedBox(height: 10),
          child,
        ],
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
    final color = accent ?? theme.colorScheme.tertiary;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: color.withValues(alpha: .105),
        borderRadius: BorderRadius.circular(17),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 8),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              MaterialLocalizations.of(context).formatDecimal(date.day),
              style: theme.textTheme.headlineSmall?.copyWith(
                fontWeight: FontWeight.w800,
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
    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            ?header,
            Padding(
              padding: const EdgeInsetsDirectional.fromSTEB(15, 15, 6, 15),
              child: LayoutBuilder(
                builder: (context, box) {
                  final narrow =
                      box.maxWidth < 245 ||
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
        borderRadius: BorderRadius.circular(16),
      ),
      child: IconTheme.merge(
        data: IconThemeData(color: tone, size: 22),
        child: child,
      ),
    );
  }
}
