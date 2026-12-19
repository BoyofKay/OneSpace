import 'package:onespace/theme/space_icon.dart';
import 'package:material_ui/material_ui.dart';
import 'package:onespace/l10n/phrases.dart';

import 'experience.dart';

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
    return SafeArea(
      top: false,
      minimum: const EdgeInsets.fromLTRB(10, 4, 10, 9),
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: theme.cardTheme.color ?? scheme.surface,
          borderRadius: BorderRadius.circular(34),
          boxShadow: [
            BoxShadow(
              color: scheme.shadow.withValues(alpha: .14),
              blurRadius: 25,
              offset: const Offset(0, 6),
            ),
          ],
        ),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(34),
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 3),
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
                                  duration:
                                      MediaQuery.disableAnimationsOf(context)
                                      ? Duration.zero
                                      : const Duration(milliseconds: 240),
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 10,
                                    vertical: 4,
                                  ),
                                  decoration: BoxDecoration(
                                    color: tab == current
                                        ? scheme.primary.withValues(alpha: .11)
                                        : Colors.transparent,
                                    borderRadius: BorderRadius.circular(18),
                                  ),
                                  child: DestinationGlyph(
                                    tab,
                                    active: tab == current,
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
      ),
    );
  }
}

/// Four hand-inked marks morph from outline to filled print on selection.
/// Each navigation target provides its own localized accessibility label.
class DestinationGlyph extends StatelessWidget {
  const DestinationGlyph(this.tab, {super.key, required this.active});
  final HomeDestination tab;
  final bool active;
  @override
  Widget build(BuildContext context) {
    final c = Theme.of(context).colorScheme;
    final still =
        MediaQuery.disableAnimationsOf(context) ||
        MediaQuery.accessibleNavigationOf(context);
    return TweenAnimationBuilder<double>(
      duration: still ? Duration.zero : const Duration(milliseconds: 290),
      curve: Curves.easeOutCubic,
      tween: Tween(end: active ? 1.0 : 0.0),
      builder: (_, t, _) =>
          CustomPaint(size: const Size(25, 25), painter: _DockMark(tab, c, t)),
    );
  }
}

class _DockMark extends CustomPainter {
  const _DockMark(this.tab, this.c, this.t);
  final HomeDestination tab;
  final ColorScheme c;
  final double t;
  @override
  void paint(Canvas canvas, Size size) {
    final color = Color.lerp(c.onSurfaceVariant, c.primary, t)!;
    final reverse = Color.lerp(color, c.onPrimary, t)!;
    final pen = Paint()
      ..color = color
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round
      ..strokeWidth = 1.65
      ..style = PaintingStyle.stroke;
    final detail = Paint()
      ..color = reverse
      ..strokeCap = StrokeCap.round
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.6;
    void printShape(Path p) {
      canvas.drawPath(p, Paint()..color = color.withValues(alpha: t));
      canvas.drawPath(p, pen);
    }

    void draw(double x, double y, double x2, double y2, [Paint? brush]) =>
        canvas.drawLine(Offset(x, y), Offset(x2, y2), brush ?? pen);
    canvas.save();
    canvas.translate(0, -1.1 * t);
    switch (tab) {
      case HomeDestination.today:
        printShape(
          Path()
            ..moveTo(3.2, 11)
            ..quadraticBezierTo(3, 9.5, 5.5, 8)
            ..lineTo(10, 4.4)
            ..quadraticBezierTo(12.5, 2, 15, 4.4)
            ..lineTo(20, 8.4)
            ..quadraticBezierTo(22, 10, 21.8, 12)
            ..lineTo(21, 19)
            ..quadraticBezierTo(21, 22, 17, 22)
            ..lineTo(8, 22)
            ..quadraticBezierTo(4, 22, 4, 19)
            ..close(),
        );
        canvas.drawArc(
          const Rect.fromLTWH(9, 13, 7, 7),
          3.14,
          3.14,
          false,
          detail,
        );
        draw(7.6, 16.5, 17.4, 16.5, detail);
      case HomeDestination.plan:
        printShape(
          Path()..addRRect(
            RRect.fromRectAndRadius(
              const Rect.fromLTRB(3.2, 5, 21.8, 22),
              const Radius.circular(5),
            ),
          ),
        );
        draw(8, 2.8, 8, 7);
        draw(17, 2.8, 17, 7);
        draw(4.5, 10, 20.5, 10, detail);
        canvas.drawPath(
          Path()
            ..moveTo(9, 16)
            ..lineTo(11.5, 18)
            ..lineTo(16, 13.5),
          detail,
        );
      case HomeDestination.connect:
        printShape(
          Path()
            ..moveTo(5, 18)
            ..cubicTo(-3, 9, 6, -1, 14, 4.6)
            ..cubicTo(24, 1, 27, 17, 14, 20.8)
            ..quadraticBezierTo(11, 22, 8, 20)
            ..lineTo(4, 22)
            ..close(),
        );
        canvas.drawPath(
          Path()
            ..moveTo(12.5, 17)
            ..cubicTo(1, 10, 10, 6, 12.5, 10)
            ..cubicTo(15, 6, 24, 10, 12.5, 17),
          Paint()..color = reverse,
        );
      case HomeDestination.library:
        draw(4, 6, 2, 17);
        draw(2, 17, 4, 18);
        canvas.translate(14, 13);
        canvas.rotate(.1 - .1 * t);
        canvas.translate(-14, -13);
        printShape(
          Path()..addRRect(
            RRect.fromRectAndRadius(
              const Rect.fromLTRB(6.7, 4, 22.5, 21.5),
              const Radius.circular(3.5),
            ),
          ),
        );
        canvas.drawCircle(const Offset(11, 9), 1.6, Paint()..color = reverse);
        canvas.drawPath(
          Path()
            ..moveTo(9.6, 17.2)
            ..lineTo(14, 12)
            ..lineTo(16.5, 14.5)
            ..lineTo(19, 12.5),
          detail,
        );
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(_DockMark old) =>
      old.t != t || old.tab != tab || old.c != c;
}

class CreateMark extends StatelessWidget {
  const CreateMark({super.key, required this.onPressed});
  final VoidCallback onPressed;
  @override
  Widget build(BuildContext context) {
    final c = Theme.of(context).colorScheme;
    return DecoratedBox(
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        boxShadow: [
          BoxShadow(
            color: c.primary.withValues(alpha: .23),
            blurRadius: 12,
            offset: const Offset(0, 4),
          ),
        ],
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            Color.lerp(c.primary, c.tertiary, .52)!,
            c.primary,
            c.primary,
          ],
        ),
      ),
      child: FloatingActionButton(
        key: const Key('globalQuickAdd'),
        heroTag: 'quick-add',
        shape: const CircleBorder(),
        elevation: 0,
        highlightElevation: 0,
        backgroundColor: Colors.transparent,
        foregroundColor: c.onPrimary,
        tooltip: tt('Quick add'),
        onPressed: onPressed,
        child: const SpaceIcon(Icons.add_rounded, size: 33),
      ),
    );
  }
}
