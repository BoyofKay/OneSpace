import 'package:material_ui/material_ui.dart';
import 'package:onespace/l10n/phrases.dart';

import 'experience.dart';

/// The art is drawn locally. It never stands in for a user's photo.
enum CoverKind { agenda, memories, feeling }

class HubCover extends StatelessWidget {
  const HubCover({
    super.key,
    required this.kind,
    required this.title,
    required this.action,
    required this.onTap,
    this.eyebrow,
  });
  final CoverKind kind;
  final String title, action;
  final String? eyebrow;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final base = Color.lerp(const Color(0xff25254b), scheme.primary, .10)!;
    final colors = switch (kind) {
      CoverKind.agenda => [base, const Color(0xff474080)],
      CoverKind.memories => [const Color(0xff193939), const Color(0xff315650)],
      CoverKind.feeling => [const Color(0xff472740), const Color(0xff80415a)],
    };
    return LayoutBuilder(
      builder: (context, box) {
        final wide =
            box.maxWidth >= 300 &&
            MediaQuery.textScalerOf(context).scale(16) < 23;
        return ClipRRect(
          borderRadius: BorderRadius.circular(28),
          child: DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: AlignmentDirectional.centerStart,
                end: AlignmentDirectional.bottomEnd,
                colors: colors,
              ),
            ),
            child: Stack(
              children: [
                if (wide)
                  PositionedDirectional(
                    end: 0,
                    bottom: 0,
                    width: (box.maxWidth * .39).clamp(110.0, 210.0),
                    height: 155,
                    child: IgnorePointer(
                      child: CustomPaint(painter: _CoverArt(kind)),
                    ),
                  ),
                Padding(
                  padding: EdgeInsetsDirectional.fromSTEB(
                    21,
                    21,
                    wide ? box.maxWidth * .36 : 20,
                    18,
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      if (eyebrow != null) ...[
                        Text(
                          eyebrow!,
                          style: const TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w600,
                            color: Color(0xfff3e8ff),
                          ),
                        ),
                        const SizedBox(height: 7),
                      ],
                      Text(
                        title,
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 23,
                          fontWeight: FontWeight.w700,
                          height: 1.18,
                          letterSpacing: -.5,
                        ),
                      ),
                      const SizedBox(height: 18),
                      FilledButton(
                        onPressed: onTap,
                        style: FilledButton.styleFrom(
                          backgroundColor: const Color(0xfff7f6f2),
                          foregroundColor: colors.first,
                          padding: const EdgeInsets.symmetric(
                            horizontal: 16,
                            vertical: 12,
                          ),
                          shape: const StadiumBorder(),
                        ),
                        child: Text(
                          action,
                          style: const TextStyle(fontWeight: FontWeight.w700),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}

class _CoverArt extends CustomPainter {
  const _CoverArt(this.kind);
  final CoverKind kind;
  @override
  void paint(Canvas canvas, Size size) {
    canvas.scale(size.width / 150, size.height / 165);
    void box(
      double x,
      double y,
      double w,
      double h,
      int color, [
      double r = 5,
    ]) => canvas.drawRRect(
      RRect.fromRectAndRadius(Rect.fromLTWH(x, y, w, h), Radius.circular(r)),
      Paint()..color = Color(color),
    );
    void shape(Path path, int c) =>
        canvas.drawPath(path, Paint()..color = Color(c));
    void circle(double x, double y, double radius, int c) =>
        canvas.drawCircle(Offset(x, y), radius, Paint()..color = Color(c));
    void star(double x, double y, double r) {
      shape(
        Path()
          ..moveTo(x, y - r)
          ..quadraticBezierTo(x, y, x + r, y)
          ..quadraticBezierTo(x, y, x, y + r)
          ..quadraticBezierTo(x, y, x - r, y)
          ..quadraticBezierTo(x, y, x, y - r),
        0xffffeacf,
      );
    }

    circle(91, 107, 71, 0x16ffffff);
    star(23, 37, 8);
    star(124, 14, 5);
    star(135, 47, 10);
    canvas.translate(78, 103);
    canvas.rotate(kind == CoverKind.feeling ? .15 : -.14);
    if (kind == CoverKind.agenda) {
      box(-48, -44, 102, 103, 0xff9187d9, 13);
      box(-53, -50, 102, 103, 0xfffff5e8, 13);
      box(-53, -50, 102, 25, 0xffdf8ca2, 11);
      box(-53, -37, 102, 13, 0xffdf8ca2, 0);
      for (final x in [-29.0, 18.0]) {
        box(x, -59, 7, 20, 0xff25254b);
      }
      for (int y = 0; y < 3; y++) {
        for (int x = 0; x < 4; x++) {
          box(
            -40 + x * 22.0,
            -12 + y * 20.0,
            13,
            12,
            x == 2 && y == 1 ? 0xff7164d5 : 0xffded9ed,
            3,
          );
        }
      }
      circle(40, 38, 21, 0xff8eada2);
      canvas.drawPath(
        Path()
          ..moveTo(31, 38)
          ..lineTo(38, 45)
          ..lineTo(50, 31),
        Paint()
          ..color = const Color(0xff172f32)
          ..strokeWidth = 4
          ..style = PaintingStyle.stroke
          ..strokeCap = StrokeCap.round,
      );
    } else if (kind == CoverKind.memories) {
      canvas.save();
      canvas.rotate(.38);
      box(-39, -58, 90, 111, 0xffdf8ca2, 5);
      canvas.restore();
      box(-51, -52, 92, 113, 0xfffff5e8, 4);
      box(-44, -45, 78, 79, 0xffb5cddd, 1);
      circle(7, -23, 13, 0xffffdcaa);
      shape(
        Path()
          ..moveTo(-44, 4)
          ..lineTo(-18, -17)
          ..lineTo(12, 11)
          ..lineTo(34, 1)
          ..lineTo(34, 34)
          ..lineTo(-44, 34),
        0xff8eada2,
      );
      shape(
        Path()
          ..moveTo(-44, 12)
          ..quadraticBezierTo(-21, 29, 34, -4)
          ..lineTo(34, 34)
          ..lineTo(-44, 34),
        0xff38675e,
      );
      box(-23, -60, 42, 15, 0xdde9c595, 1);
    } else {
      box(-55, -23, 110, 76, 0xffdf8ca2, 9);
      shape(
        Path()
          ..moveTo(-54, -21)
          ..lineTo(0, -65)
          ..lineTo(54, -21)
          ..lineTo(0, 22),
        0xffb95a79,
      );
      box(-43, -44, 86, 74, 0xffffeddd);
      shape(
        Path()
          ..moveTo(0, 1)
          ..cubicTo(-43, -26, -9, -41, 0, -23)
          ..cubicTo(12, -41, 39, -25, 0, 1),
        0xffc05272,
      );
      shape(
        Path()
          ..moveTo(-55, -22)
          ..lineTo(0, 13)
          ..lineTo(55, -22)
          ..lineTo(55, 47)
          ..lineTo(-55, 47),
        0xffeba5af,
      );
      shape(
        Path()
          ..moveTo(-54, 49)
          ..lineTo(0, 6)
          ..lineTo(54, 49)
          ..quadraticBezierTo(55, 53, 47, 53)
          ..lineTo(-47, 53)
          ..close(),
        0xffffc7bb,
      );
    }
  }

  @override
  bool shouldRepaint(_CoverArt old) => old.kind != kind;
}

/// Flexible rows grow with translated labels and large text.
class DestinationGrid extends StatelessWidget {
  const DestinationGrid({
    super.key,
    required this.heading,
    required this.children,
  });
  final String heading;
  final List<HomeAction> children;
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Semantics(
          header: true,
          child: Text(
            heading,
            style: theme.textTheme.titleLarge?.copyWith(
              fontWeight: FontWeight.w700,
            ),
          ),
        ),
        const SizedBox(height: 12),
        LayoutBuilder(
          builder: (context, box) {
            final cols =
                (box.maxWidth / MediaQuery.textScalerOf(context).scale(148))
                    .floor()
                    .clamp(1, 3);
            return Column(
              children: [
                for (int i = 0; i < children.length; i += cols)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 12),
                    child: IntrinsicHeight(
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          for (int j = 0; j < cols; j++) ...[
                            if (j > 0) const SizedBox(width: 12),
                            if (i + j < children.length)
                              Expanded(
                                child: _tile(context, children[i + j], i + j),
                              )
                            else
                              const Spacer(),
                          ],
                        ],
                      ),
                    ),
                  ),
              ],
            );
          },
        ),
      ],
    );
  }

  Widget _tile(BuildContext context, HomeAction item, int index) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final accent = [
      const Color(0xff7164d5),
      const Color(0xffdf8ca2),
      const Color(0xff8eada2),
      const Color(0xffe4b77b),
      const Color(0xff829dd5),
      const Color(0xffc296cf),
    ][index % 6];
    final tone = Color.lerp(accent, scheme.onSurface, .55)!;
    return Semantics(
      button: true,
      child: Material(
        color: Color.alphaBlend(
          accent.withValues(
            alpha: theme.brightness == Brightness.dark ? .18 : .145,
          ),
          scheme.surface,
        ),
        borderRadius: BorderRadius.circular(22),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: item.onTap,
          child: Padding(
            padding: const EdgeInsets.all(15),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Icon(item.icon, size: 27, color: tone),
                    const Spacer(),
                    if (item.count != null && item.detail == null)
                      Flexible(
                        child: Text(
                          MaterialLocalizations.of(context)
                              .formatDecimal(item.count!),
                          style: theme.textTheme.labelLarge,
                        ),
                      ),
                    if (item.count == null)
                      Icon(
                        Directionality.of(context) == TextDirection.rtl
                            ? Icons.north_west_rounded
                            : Icons.north_east_rounded,
                        size: 17,
                        color: tone,
                      ),
                  ],
                ),
                const SizedBox(height: 19),
                Text(item.title, style: theme.textTheme.titleMedium),
                if (item.count != null && item.detail != null)
                  Text(item.detail!, style: theme.textTheme.bodyMedium),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class HomeDock extends StatelessWidget {
  const HomeDock({
    super.key,
    required this.current,
    required this.onSelect,
    required this.create,
  });
  final HomeDestination current;
  final ValueChanged<HomeDestination> onSelect;
  final Widget? create;
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final scale = MediaQuery.textScalerOf(context).scale(12);
    return DecoratedBox(
      decoration: BoxDecoration(
        color: theme.cardTheme.color ?? scheme.surface,
        boxShadow: [
          BoxShadow(
            color: scheme.shadow.withValues(alpha: .07),
            blurRadius: 25,
            offset: const Offset(0, -3),
          ),
        ],
      ),
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 6),
          child: Row(
            children: [
              for (final tab in HomeDestination.values) ...[
                if (tab == HomeDestination.connect && create != null)
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 3),
                    child: create,
                  ),
                Expanded(
                  child: Semantics(
                    selected: tab == current,
                    button: true,
                    label: tt(tab.title),
                    excludeSemantics: true,
                    onTap: () => onSelect(tab),
                    child: Material(
                      color: Colors.transparent,
                      child: InkWell(
                        key: ValueKey(tab),
                        onTap: () => onSelect(tab),
                        borderRadius: BorderRadius.circular(20),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(vertical: 5),
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              AnimatedContainer(
                                duration: const Duration(milliseconds: 180),
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 10,
                                  vertical: 4,
                                ),
                                decoration: BoxDecoration(
                                  color: tab == current
                                      ? scheme.primaryContainer
                                      : Colors.transparent,
                                  borderRadius: BorderRadius.circular(18),
                                ),
                                child: Icon(
                                  tab == current ? tab.selectedIcon : tab.icon,
                                  color: tab == current
                                      ? scheme.primary
                                      : scheme.onSurfaceVariant,
                                  size: 22,
                                ),
                              ),
                              if (scale <= 17 || tab == current)
                                Text(
                                  tt(tab.title),
                                  textAlign: TextAlign.center,
                                  style: TextStyle(
                                    fontSize: 11.5,
                                    height: 1.4,
                                    color: tab == current
                                        ? scheme.primary
                                        : scheme.onSurfaceVariant,
                                    fontWeight: tab == current
                                        ? FontWeight.w700
                                        : FontWeight.w500,
                                  ),
                                ),
                            ],
                          ),
                        ),
                      ),
                    ),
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
