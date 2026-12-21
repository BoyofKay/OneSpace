import 'package:onespace/theme/space_design.dart';
import 'package:onespace/theme/motion.dart';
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
    final contrast = MediaQuery.highContrastOf(context);
    final largeType = MediaQuery.textScalerOf(context).scale(12) > 17;
    final design = SpaceDesign.of(context);
    Widget label(HomeDestination tab) {
      final selected = tab == current;
      return Text(
        tt(tab.title),
        textAlign: TextAlign.center,
        style: TextStyle(
          fontSize: 12.6,
          height: 1.4,
          color: contrast
              ? scheme.onSurface
              : selected
              ? design.link
              : design.sub,
          fontWeight: selected ? FontWeight.w700 : FontWeight.w400,
        ),
      );
    }

    Widget item(HomeDestination tab) {
      final selected = tab == current;
      void select() => onSelect(tab);
      return Semantics(
        selected: selected,
        button: true,
        label: tt(tab.title),
        excludeSemantics: true,
        onTap: select,
        child: Material(
          type: MaterialType.transparency,
          child: InkWell(
            key: ValueKey(tab),
            onTap: select,
            borderRadius: BorderRadius.circular(22),
            child: ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 48),
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 5),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    DestinationGlyph._dock(tab, active: selected),
                    if (!largeType) label(tab),
                  ],
                ),
              ),
            ),
          ),
        ),
      );
    }

    return DecoratedBox(
      decoration: BoxDecoration(
        color: contrast ? scheme.surface : design.nav,
        border: Border(
          top: BorderSide(
            color: contrast
                ? scheme.onSurface
                : design.ink.withValues(alpha: .105),
            width: 1,
          ),
        ),
      ),
      child: SafeArea(
        top: false,
        minimum: const EdgeInsets.fromLTRB(5, 4, 5, 10),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(
              children: [
                for (final tab in HomeDestination.values) ...[
                  if (tab == HomeDestination.connect && create != null)
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 11),
                      child: create,
                    ),
                  Expanded(child: item(tab)),
                ],
              ],
            ),
            if (largeType)
              ExcludeSemantics(
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 18),
                  child: label(current),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

/// A brief lift joins the outline and selected states without moving the target.
class DestinationGlyph extends StatelessWidget {
  const DestinationGlyph(this.tab, {super.key, required this.active})
    : _inDock = false;
  const DestinationGlyph._dock(this.tab, {required this.active})
    : _inDock = true;
  final HomeDestination tab;
  final bool active;
  final bool _inDock;
  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final contrast = MediaQuery.highContrastOf(context);
    final value = active ? 1.0 : 0.0;
    Widget glyph(double t) => CustomPaint(
      size: _inDock ? const Size(49, 33) : const Size.square(25),
      painter: _DockMark(tab, colors, t, _inDock, contrast),
    );
    if (SpaceMotion.still(context)) return glyph(value);
    return RepaintBoundary(
      child: TweenAnimationBuilder<double>(
        duration: active ? SpaceMotion.change : SpaceMotion.tap,
        curve: const Cubic(.26, .68, .30, 1),
        tween: Tween(end: value),
        builder: (_, t, _) => glyph(t),
      ),
    );
  }
}

class _DockMark extends CustomPainter {
  const _DockMark(this.tab, this.c, this.t, this.dock, this.contrast);
  final HomeDestination tab;
  final ColorScheme c;
  final double t;
  final bool dock, contrast;
  @override
  void paint(Canvas canvas, Size size) {
    final lift = 4 * t * (1 - t);
    final center = size.center(Offset.zero);
    if (contrast && dock && t > 0) {
      final bounds = Rect.fromCenter(
        center: center,
        width: size.width * (.61 + .39 * t + .08 * lift),
        height: 30 - 3 * lift,
      );
      final shape = RRect.fromRectAndRadius(bounds, const Radius.circular(17));
      canvas.drawRRect(
        shape,
        Paint()
          ..style = PaintingStyle.stroke
          ..color = c.onSurface
          ..strokeWidth = 1.6,
      );
    }
    final color = contrast
        ? c.onSurface
        : Color.lerp(c.onSurfaceVariant, c.primary, t)!;
    final reverse = t >= .5 ? (contrast ? c.surface : c.onPrimary) : color;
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
    canvas.translate(center.dx - 12.5, center.dy - 12.5 - .4 * t - 1.15 * lift);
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
        // The sun rises from the horizon inside the house.
        canvas.save();
        canvas.clipRect(const Rect.fromLTRB(6, 9, 19, 16.5));
        canvas.drawArc(
          Rect.fromLTWH(9, 13 + 2.9 * lift, 7, 7),
          3.14,
          3.14,
          false,
          detail,
        );
        canvas.restore();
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
            ..lineTo(16 - 4 * lift, 13.5 + 4 * lift),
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
        canvas.translate(12.5, 12.5);
        canvas.scale(1 + .2 * lift);
        canvas.translate(-12.5, -12.5);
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
        canvas.rotate(.1 - .1 * t - .08 * lift);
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
      old.t != t ||
      old.tab != tab ||
      old.c != c ||
      old.dock != dock ||
      old.contrast != contrast;
}

/// The touch target and hero identity stay fixed while the ink gives a
/// little under the finger. Quick add itself still owns all navigation.
class CreateMark extends StatefulWidget {
  const CreateMark({super.key, required this.onPressed});
  final VoidCallback onPressed;
  @override
  State<CreateMark> createState() => _CreateMarkState();
}

class _CreateMarkState extends State<CreateMark> {
  int? _pointer;
  void _release(PointerEvent e) {
    if (e.pointer == _pointer) setState(() => _pointer = null);
  }

  @override
  Widget build(BuildContext context) {
    final c = Theme.of(context).colorScheme;
    final still = SpaceMotion.still(context);
    final pressed = !still && _pointer != null;
    final contrast = MediaQuery.highContrastOf(context);
    return Listener(
      onPointerDown: (e) {
        if (!still && _pointer == null) setState(() => _pointer = e.pointer);
      },
      onPointerUp: _release,
      onPointerCancel: _release,
      child: TweenAnimationBuilder<double>(
        duration: still
            ? Duration.zero
            : Duration(milliseconds: pressed ? 85 : 200),
        curve: pressed ? Curves.easeOutCubic : Curves.easeOutBack,
        tween: Tween(end: pressed ? 1.0 : 0.0),
        builder: (context, t, child) => Transform.scale(
          scale: still ? 1 : 1 - t * .073,
          transformHitTests: false,
          child: child,
        ),
        child: SizedBox.square(
          dimension: 58,
          child: FloatingActionButton(
            key: const Key('globalQuickAdd'),
            heroTag: 'quick-add',
            shape: const CircleBorder(),
            elevation: 0,
            highlightElevation: 0,
            backgroundColor: contrast ? c.primary : SpaceDesign.blue,
            foregroundColor: contrast ? c.onPrimary : Colors.white,
            tooltip: tt('Quick add'),
            onPressed: widget.onPressed,
            child: const SpaceIcon(Icons.add_rounded, size: 33),
          ),
        ),
      ),
    );
  }
}
