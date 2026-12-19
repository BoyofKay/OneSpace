import 'package:material_ui/material_ui.dart';

/// Account and sign-in headings share the same typesetting. Only the welcome
/// and invitation views carry an editorial photograph. Account information
/// and actions always remain on an opaque, contrast-safe surface.
class AccountCover extends StatelessWidget {
  const AccountCover({
    super.key,
    required this.title,
    this.detail,
    this.emblem,
    this.footer,
    this.brand = false,
    this.photograph,
  });
  final String title;
  final String? detail;
  final Widget? emblem, footer;
  final bool brand;
  final String? photograph;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final rtl = Directionality.of(context) == TextDirection.rtl;
    final heading = Semantics(
      header: true,
      child: Text(
        title,
        style: theme.textTheme.headlineMedium?.copyWith(
          fontFamily: rtl ? null : 'Editorial',
          fontSize: brand ? 39 : 31,
          height: 1.14,
          letterSpacing: rtl ? 0 : -.55,
          fontWeight: FontWeight.w600,
          color: colors.onSurface,
        ),
      ),
    );
    final compact =
        MediaQuery.sizeOf(context).height < 680 ||
        MediaQuery.viewInsetsOf(context).bottom > 0;
    return Padding(
      padding: const EdgeInsetsDirectional.fromSTEB(3, 4, 3, 2),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (brand && emblem != null)
            Row(
              children: [
                emblem!,
                const SizedBox(width: 12),
                Expanded(child: heading),
              ],
            )
          else ...[
            if (emblem != null) ...[
              Align(
                alignment: AlignmentDirectional.centerStart,
                child: emblem!,
              ),
              const SizedBox(height: 12),
            ],
            heading,
          ],
          if (detail?.isNotEmpty == true) ...[
            const SizedBox(height: 7),
            Text(
              detail!,
              style: theme.textTheme.bodyMedium?.copyWith(
                color: colors.onSurfaceVariant,
                height: 1.45,
                letterSpacing: brand && !rtl ? .4 : 0,
              ),
            ),
          ],
          if (photograph != null && !compact) ...[
            const SizedBox(height: 16),
            ClipRRect(
              borderRadius: BorderRadius.circular(19),
              child: AspectRatio(
                aspectRatio: brand ? 2.45 : 3.05,
                child: Image.asset(
                  photograph!,
                  fit: BoxFit.cover,
                  alignment: const Alignment(0, .18),
                  excludeFromSemantics: true,
                  errorBuilder: (_, error, stack) => ColoredBox(
                    color: colors.surfaceContainerHigh,
                    child: Icon(Icons.favorite_outline, color: colors.primary),
                  ),
                ),
              ),
            ),
          ],
          if (footer != null) ...[const SizedBox(height: 12), footer!],
        ],
      ),
    );
  }
}

class AccountGlyph extends StatelessWidget {
  const AccountGlyph(this.icon, {super.key, this.inverted = false});
  final IconData icon;
  final bool inverted;
  @override
  Widget build(BuildContext context) {
    final c = Theme.of(context).colorScheme;
    return DecoratedBox(
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: inverted ? c.primaryContainer : Colors.transparent,
        border: inverted
            ? null
            : Border.all(color: c.outlineVariant.withValues(alpha: .8)),
      ),
      child: SizedBox.square(
        dimension: inverted ? 44 : 38,
        child: Icon(
          icon,
          size: 20,
          color: inverted ? c.onPrimaryContainer : c.primary,
        ),
      ),
    );
  }
}

/// A hairline after the text separates groups without a second card outline.
class AccountSectionTitle extends StatelessWidget {
  const AccountSectionTitle(this.title, {super.key});
  final String title;
  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    return Padding(
      padding: const EdgeInsetsDirectional.fromSTEB(2, 12, 2, 8),
      child: Semantics(
        header: true,
        child: Row(
          children: [
            Flexible(
              flex: 4,
              child: Text(
                title,
                style: t.textTheme.titleLarge?.copyWith(
                  fontFamily: Directionality.of(context) == TextDirection.rtl
                      ? null
                      : 'Editorial',
                  fontSize: 24,
                  height: 1.18,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
            const SizedBox(width: 14),
            Expanded(child: Divider(color: t.colorScheme.outlineVariant)),
          ],
        ),
      ),
    );
  }
}

class AccountShortcut extends StatelessWidget {
  const AccountShortcut({
    super.key,
    required this.icon,
    required this.title,
    required this.onTap,
  });
  final IconData icon;
  final String title;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Material(
      color: Color.alphaBlend(
        theme.colorScheme.primary.withValues(alpha: .055),
        theme.colorScheme.surface,
      ),
      borderRadius: BorderRadius.circular(17),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsetsDirectional.fromSTEB(14, 14, 14, 16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Icon(icon, size: 23, color: theme.colorScheme.primary),
                  const Spacer(),
                  Icon(
                    Directionality.of(context) == TextDirection.rtl
                        ? Icons.north_west
                        : Icons.north_east,
                    size: 16,
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Text(
                title,
                style: theme.textTheme.titleSmall?.copyWith(
                  fontWeight: FontWeight.w600,
                  height: 1.25,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
