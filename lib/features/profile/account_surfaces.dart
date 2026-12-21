import '../../theme/space_design.dart';

import 'package:onespace/theme/space_icon.dart';
import 'package:material_ui/material_ui.dart';

/// A continuous page pattern replaces the old orbital header decoration.
class AccountOrbit extends StatelessWidget {
  const AccountOrbit({super.key, required this.child, this.accent});
  final Widget child;
  final Color? accent;
  @override
  Widget build(BuildContext context) => child;
}

class AccountCover extends StatelessWidget {
  const AccountCover({
    super.key,
    required this.title,
    this.detail,
    this.emblem,
    this.footer,
    this.brand = false,
    this.illustrated = false,
    this.art,
  });
  final String title;
  final String? detail;
  final Widget? emblem, footer;
  final bool brand;
  final bool illustrated;
  final String? art;
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final c = theme.colorScheme;
    final rtl = Directionality.of(context) == TextDirection.rtl;
    final compact =
        MediaQuery.sizeOf(context).height < 680 ||
        MediaQuery.viewInsetsOf(context).bottom > 0;
    final withArt = art != null || brand || illustrated;
    final wideType = MediaQuery.textScalerOf(context).scale(16) > 21;
    final titleStyle = theme.textTheme.headlineMedium?.copyWith(
      fontFamily: rtl && !brand ? null : 'Editorial',
      fontSize: brand ? (compact ? 30 : 34) : 26,
      letterSpacing: rtl && !brand ? 0 : -.65,
      height: 1.18,
      fontWeight: FontWeight.w700,
      color: c.onSurface,
    );
    final heading = Semantics(
      header: true,
      child: brand
          ? FittedBox(
              fit: BoxFit.scaleDown,
              alignment: AlignmentDirectional.centerStart,
              child: Text(title, style: titleStyle, maxLines: 1),
            )
          : Text(title, style: titleStyle),
    );
    final shortCover = compact && withArt;
    final body = Padding(
      padding: EdgeInsetsDirectional.fromSTEB(
        0,
        compact ? 6 : 16,
        0,
        compact ? 8 : 16,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (shortCover && brand && emblem != null)
            Row(
              children: [
                SizedBox.square(
                  dimension: 32,
                  child: FittedBox(child: emblem!),
                ),
                const SizedBox(width: 8),
                Expanded(child: heading),
              ],
            )
          else ...[
            if (!shortCover && emblem != null) ...[
              emblem!,
              const SizedBox(height: 10),
            ],
            heading,
          ],
          if (detail?.isNotEmpty == true) ...[
            const SizedBox(height: 6),
            Text(
              detail!,
              // The brand tagline stays in English in both locales.
              textDirection: brand ? TextDirection.ltr : null,
              textAlign: brand && rtl ? TextAlign.right : TextAlign.start,
              style: theme.textTheme.bodyMedium?.copyWith(
                color: c.onSurface,
                height: 1.42,
              ),
            ),
          ],
          if (footer != null) ...[const SizedBox(height: 14), footer!],
        ],
      ),
    );
    if (!withArt || wideType || MediaQuery.highContrastOf(context)) {
      return SizedBox(width: double.infinity, child: body);
    }
    return Row(
      children: [
        Expanded(child: body),
        const SizedBox(width: 8),
        SpaceArt(art ?? (brand ? 'lock' : 'profile'), width: compact ? 56 : 78),
      ],
    );
  }
}

class AccountGlyph extends StatelessWidget {
  const AccountGlyph(this.icon, {super.key, this.inverted = false, this.tone});
  final IconData icon;
  final bool inverted;
  final Color? tone;
  @override
  Widget build(BuildContext context) {
    final c = Theme.of(context).colorScheme;
    final color = tone ?? c.primary;
    return DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: const BorderRadiusDirectional.only(
          topStart: Radius.circular(16),
          bottomEnd: Radius.circular(16),
          bottomStart: Radius.circular(9),
          topEnd: Radius.circular(9),
        ),
        color: inverted
            ? c.primary
            : Color.alphaBlend(color.withValues(alpha: .11), c.surface),
      ),
      child: SizedBox.square(
        dimension: inverted ? 44 : 38,
        child: SpaceIcon(
          icon,
          size: inverted ? 24 : 21,
          color: inverted ? c.onPrimary : color,
        ),
      ),
    );
  }
}

class AccountPanel extends StatelessWidget {
  const AccountPanel({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(17),
    this.warning = false,
  });
  final Widget child;
  final EdgeInsetsGeometry padding;
  final bool warning;
  @override
  Widget build(BuildContext context) {
    final c = Theme.of(context).colorScheme;
    if (!warning) {
      return Material(
        type: MaterialType.transparency,
        child: Ink(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(23),
            gradient: LinearGradient(
              begin: AlignmentDirectional.topStart,
              end: AlignmentDirectional.bottomEnd,
              colors: [
                c.primary.withValues(alpha: .055),
                c.tertiary.withValues(alpha: .025),
              ],
            ),
          ),
          child: Padding(padding: padding, child: child),
        ),
      );
    }
    return Material(
      color: Color.alphaBlend(c.error.withValues(alpha: .055), c.surface),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(24),
        side: BorderSide(color: c.error.withValues(alpha: .32)),
      ),
      clipBehavior: Clip.antiAlias,
      child: Padding(padding: padding, child: child),
    );
  }
}

class AccountNotice extends StatelessWidget {
  const AccountNotice(this.text, {super.key, this.error = false, this.icon});
  final String text;
  final bool error;
  final IconData? icon;
  @override
  Widget build(BuildContext context) {
    final c = Theme.of(context).colorScheme;
    final ink = error ? c.error : c.primary;
    return Semantics(
      liveRegion: true,
      child: DecoratedBox(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(16),
          color: Color.alphaBlend(ink.withValues(alpha: .08), c.surface),
        ),
        child: Padding(
          padding: const EdgeInsets.all(13),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SpaceIcon(
                icon ??
                    (error
                        ? Icons.error_outline_rounded
                        : Icons.info_outline_rounded),
                color: ink,
                size: 20,
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  text,
                  style: Theme.of(context).textTheme.bodyMedium
                      ?.copyWith(color: c.onSurface, height: 1.45),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class AccountSectionTitle extends StatelessWidget {
  const AccountSectionTitle(this.title, {super.key});
  final String title;
  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    return Padding(
      padding: const EdgeInsetsDirectional.fromSTEB(3, 13, 3, 10),
      child: Semantics(
        header: true,
        child: Text(
          title,
          style: t.textTheme.titleLarge?.copyWith(
            fontFamily: Directionality.of(context) == TextDirection.rtl
                ? null
                : 'Editorial',
            fontSize: 23,
            height: 1.2,
            fontWeight: FontWeight.w600,
          ),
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
    this.subtitle,
  });
  final IconData icon;
  final String title;
  final String? subtitle;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final c = theme.colorScheme;
    final paint = icon == Icons.palette_outlined;
    final d = SpaceDesign.of(context);
    return Material(
      color: d.tint(paint ? 'blue' : 'jade'),
      borderRadius: BorderRadius.circular(22),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(15),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Flexible(
                    child: SpaceArt(paint ? 'display' : 'settings', width: 68),
                  ),
                  const SizedBox(width: 4),
                  SpaceIcon(
                    Directionality.of(context) == TextDirection.rtl
                        ? Icons.north_west
                        : Icons.north_east,
                    size: 17,
                    color: c.onSurfaceVariant,
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Text(
                title,
                style: theme.textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.w600,
                  height: 1.22,
                ),
              ),
              if (subtitle != null) ...[
                const SizedBox(height: 5),
                Text(
                  subtitle!,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: c.onSurfaceVariant,
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
