import 'package:onespace/theme/space_icon.dart';
import 'package:material_ui/material_ui.dart';

/// A double orbit that settles over each account cover once. No continuous
/// ticker and no change to the position of interactive content.
class AccountOrbit extends StatelessWidget {
  const AccountOrbit({
    super.key,
    required this.child,
    this.photograph,
    this.accent,
  });
  final Widget child;
  final String? photograph;
  final Color? accent;
  @override
  Widget build(BuildContext context) {
    final c = Theme.of(context).colorScheme;
    final ink = accent ?? c.primary;
    final reduce =
        MediaQuery.disableAnimationsOf(context) ||
        MediaQuery.accessibleNavigationOf(context);
    final image = photograph;
    return ClipRRect(
      borderRadius: BorderRadius.circular(27),
      child: Stack(
        children: [
          Positioned.fill(
            child: ExcludeSemantics(
              child: RepaintBoundary(
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: AlignmentDirectional.topStart,
                      end: AlignmentDirectional.bottomEnd,
                      colors: [
                        Color.alphaBlend(
                          ink.withValues(alpha: .055),
                          c.surface,
                        ),
                        Color.alphaBlend(
                          c.tertiary.withValues(alpha: .17),
                          c.surface,
                        ),
                      ],
                    ),
                  ),
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      if (image != null) ...[
                        Image.asset(
                          image,
                          fit: BoxFit.cover,
                          alignment: const Alignment(0, .18),
                          errorBuilder: (_, error, stack) =>
                              const ColoredBox(color: Color(0xff2a2645)),
                        ),
                        const DecoratedBox(
                          decoration: BoxDecoration(
                            gradient: LinearGradient(
                              begin: Alignment.topCenter,
                              end: Alignment.bottomCenter,
                              colors: [
                                Color(0x63211734),
                                Color(0xd9191731),
                                Color(0xee151429),
                              ],
                              stops: [0, .64, 1],
                            ),
                          ),
                        ),
                      ],
                      TweenAnimationBuilder<double>(
                        tween: Tween(begin: reduce ? 1.0 : 0.0, end: 1.0),
                        duration: reduce
                            ? Duration.zero
                            : const Duration(milliseconds: 850),
                        curve: Curves.easeOutCubic,
                        builder: (context, t, _) => CustomPaint(
                          painter: _OrbitPainter(
                            image == null ? ink : Colors.white,
                            Directionality.of(context) == TextDirection.rtl,
                            t,
                            image != null,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
          child,
        ],
      ),
    );
  }
}

class _OrbitPainter extends CustomPainter {
  const _OrbitPainter(this.ink, this.rtl, this.progress, this.overPhoto);
  final Color ink;
  final bool rtl, overPhoto;
  final double progress;
  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width, h = size.height;
    if (rtl) {
      canvas.translate(w, 0);
      canvas.scale(-1, 1);
    }
    final center = Offset(w - 31, h * .22);
    final brush = Paint();
    canvas.translate(center.dx, center.dy);
    canvas.rotate(.55 + .34 * progress);
    for (final sign in [-1.0, 1.0]) {
      final oval = Rect.fromCenter(
        center: Offset(sign * 24, 0),
        width: 110,
        height: 217,
      );
      brush
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1
        ..color = ink.withValues(alpha: overPhoto ? 0.35 : .20);
      canvas.drawOval(oval, brush);
      brush
        ..style = PaintingStyle.fill
        ..color = ink.withValues(alpha: overPhoto ? 0.04 : .045);
      canvas.drawOval(oval, brush);
    }
    brush.color = ink.withValues(alpha: overPhoto ? 0.92 : .48);
    canvas.drawCircle(const Offset(-79, 0), 3.5, brush);
    canvas.drawCircle(const Offset(-31, 0), 2, brush);
    canvas.translate(-66, 12);
    canvas.rotate(-.55 - .34 * progress);
    final glint = Path()
      ..moveTo(0, -11)
      ..quadraticBezierTo(1, -1, 9, 0)
      ..quadraticBezierTo(1, 1, 0, 11)
      ..quadraticBezierTo(-1, 1, -9, 0)
      ..quadraticBezierTo(-1, -1, 0, -11)
      ..close();
    canvas.drawPath(glint, brush);
  }

  @override
  bool shouldRepaint(_OrbitPainter old) =>
      old.progress != progress ||
      old.ink != ink ||
      old.rtl != rtl ||
      old.overPhoto != overPhoto;
}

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
    final c = theme.colorScheme;
    final rtl = Directionality.of(context) == TextDirection.rtl;
    final compact =
        MediaQuery.sizeOf(context).height < 680 ||
        MediaQuery.viewInsetsOf(context).bottom > 0;
    final image = photograph != null;
    final heading = Semantics(
      header: true,
      child: Text(
        title,
        style: theme.textTheme.headlineMedium?.copyWith(
          fontFamily: rtl ? null : 'Editorial',
          fontSize: brand ? 36 : 27,
          height: 1.13,
          letterSpacing: rtl ? 0 : -.5,
          fontWeight: FontWeight.w600,
          color: image ? Colors.white : c.onSurface,
        ),
      ),
    );
    return AccountOrbit(
      photograph: photograph,
      child: Padding(
        padding: EdgeInsetsDirectional.fromSTEB(
          19,
          image && !compact ? 54 : 16,
          19,
          18,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (brand && emblem != null)
              LayoutBuilder(
                builder: (context, box) {
                  if (box.maxWidth <
                      MediaQuery.textScalerOf(context).scale(36) * 6.75) {
                    return Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [emblem!, const SizedBox(height: 10), heading],
                    );
                  }
                  return Row(
                    children: [
                      emblem!,
                      const SizedBox(width: 11),
                      Expanded(child: heading),
                    ],
                  );
                },
              )
            else ...[
              if (emblem != null) ...[
                Align(
                  alignment: AlignmentDirectional.centerStart,
                  child: emblem!,
                ),
                const SizedBox(height: 10),
              ],
              heading,
            ],
            if (detail?.isNotEmpty == true) ...[
              const SizedBox(height: 7),
              Text(
                detail!,
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: image ? Colors.white : c.onSurface,
                  height: 1.44,
                ),
              ),
            ],
            if (footer != null) ...[const SizedBox(height: 14), footer!],
          ],
        ),
      ),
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
    final color = paint ? c.tertiary : c.primary;
    return Material(
      color: Color.alphaBlend(color.withValues(alpha: .10), c.surface),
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
                  SpaceIcon(icon, size: 25, color: color),
                  const Spacer(),
                  if (paint)
                    for (final ink in [c.primary, c.secondary, c.tertiary])
                      Container(
                        width: 13,
                        height: 13,
                        decoration: BoxDecoration(
                          color: ink,
                          shape: BoxShape.circle,
                          border: Border.all(color: c.surface),
                        ),
                      )
                  else
                    SpaceIcon(
                      Directionality.of(context) == TextDirection.rtl
                          ? Icons.north_west
                          : Icons.north_east,
                      size: 17,
                      color: c.onSurfaceVariant,
                    ),
                ],
              ),
              const SizedBox(height: 17),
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
