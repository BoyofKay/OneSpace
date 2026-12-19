import 'package:material_ui/material_ui.dart';

/// A profile or invitation cover with two abstract, intersecting ribbons.
/// Text scales independently of the illustration and can wrap without clipping.
class AccountCover extends StatelessWidget {
  const AccountCover({
    super.key,
    required this.title,
    this.detail,
    this.emblem,
    this.footer,
    this.brand = false,
  });
  final String title;
  final String? detail;
  final Widget? emblem, footer;
  final bool brand;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(28),
        gradient: const LinearGradient(
          begin: AlignmentDirectional.topStart,
          end: AlignmentDirectional.bottomEnd,
          colors: [Color(0xff25254b), Color(0xff39366e), Color(0xff51468b)],
        ),
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(28),
        child: CustomPaint(
          painter: _Ribbons(Directionality.of(context)),
          child: Padding(
            padding: const EdgeInsets.all(22),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (emblem != null) ...[
                  Align(
                    alignment: AlignmentDirectional.centerStart,
                    child: emblem!,
                  ),
                  const SizedBox(height: 16),
                ],
                Semantics(
                  header: true,
                  child: Text(
                    title,
                    style: (brand ? text.headlineLarge : text.headlineSmall)
                        ?.copyWith(
                          color: Colors.white,
                          fontWeight: FontWeight.w700,
                          height: 1.2,
                          letterSpacing: brand ? -.9 : -.3,
                        ),
                  ),
                ),
                if (detail?.isNotEmpty == true) ...[
                  const SizedBox(height: 6),
                  Text(
                    detail!,
                    style: text.bodyMedium?.copyWith(
                      color: const Color(0xfff1efff),
                      height: 1.4,
                    ),
                  ),
                ],
                if (footer != null) ...[const SizedBox(height: 14), footer!],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _Ribbons extends CustomPainter {
  const _Ribbons(this.direction);
  final TextDirection direction;
  @override
  void paint(Canvas canvas, Size size) {
    canvas.save();
    if (direction == TextDirection.rtl) {
      canvas.translate(size.width, 0);
      canvas.scale(-1, 1);
    }
    canvas.translate(size.width, 0);
    final w = size.width.clamp(160.0, 440.0);
    final h = size.height;
    final line = Paint()..style = PaintingStyle.stroke;
    for (var i = 0; i < 15; i++) {
      final t = i / 14;
      line
        ..strokeWidth = 1.15
        ..color = Color.lerp(
          const Color(0x70df8ca2),
          const Color(0x457164d5),
          t,
        )!;
      canvas.drawPath(
        Path()
          ..moveTo(-w * (.55 - .3 * t), -6)
          ..cubicTo(
            -w * .25,
            h * (.24 + .28 * t),
            -w * (.58 - .4 * t),
            h * (.75 - .5 * t),
            12,
            h * (.28 + .5 * t),
          ),
        line,
      );
    }
    canvas.drawCircle(
      Offset(-w * .19, h * .19),
      5,
      Paint()..color = const Color(0xffdf8ca2),
    );
    canvas.drawCircle(
      Offset(-w * .35, h * .32),
      3,
      Paint()..color = const Color(0xff8eada2),
    );
    canvas.restore();
  }

  @override
  bool shouldRepaint(_Ribbons oldDelegate) =>
      oldDelegate.direction != direction;
}

class AccountGlyph extends StatelessWidget {
  const AccountGlyph(this.icon, {super.key, this.inverted = false});
  final IconData icon;
  final bool inverted;
  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final tone = switch (icon) {
      Icons.favorite_border ||
      Icons.mail_outline ||
      Icons.photo_library_outlined ||
      Icons.bug_report_outlined ||
      Icons.card_giftcard_outlined => scheme.tertiary,
      Icons.shield_outlined ||
      Icons.public_outlined ||
      Icons.cloud_outlined ||
      Icons.translate ||
      Icons.alarm_outlined => scheme.secondary,
      _ => scheme.primary,
    };
    return DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(15),
        color: inverted
            ? Colors.white.withValues(alpha: .14)
            : tone.withValues(alpha: .11),
      ),
      child: SizedBox.square(
        dimension: 42,
        child: Icon(icon, size: 22, color: inverted ? Colors.white : tone),
      ),
    );
  }
}

class AccountSectionTitle extends StatelessWidget {
  const AccountSectionTitle(this.title, {super.key});
  final String title;
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsetsDirectional.fromSTEB(4, 8, 4, 10),
    child: Semantics(
      header: true,
      child: Text(
        title,
        style: Theme.of(context).textTheme.titleLarge
            ?.copyWith(fontWeight: FontWeight.w700),
      ),
    ),
  );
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
      color: theme.cardTheme.color ?? theme.colorScheme.surface,
      borderRadius: BorderRadius.circular(22),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  AccountGlyph(icon),
                  const Spacer(),
                  Icon(
                    Icons.arrow_forward_ios_rounded,
                    size: 15,
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ],
              ),
              const SizedBox(height: 14),
              Text(
                title,
                style: theme.textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
