import 'package:material_ui/material_ui.dart';

import '../../core/status_look.dart';
import '../../l10n/phrases.dart';
import '../../theme/space_design.dart';
import 'activity_purpose.dart';

/// Keep the selected plan recognizable as the activity progresses. A finished
/// or archived activity keeps its usual status mark as a small corner badge.
class ActivityCardArt extends StatelessWidget {
  const ActivityCardArt({
    super.key,
    required this.purpose,
    required this.stage,
    required this.archived,
  });

  final ActivityPurpose? purpose;
  final String stage;
  final bool archived;

  @override
  Widget build(BuildContext context) {
    final plan = purpose;
    final status = archived
        ? const SpaceArt('folder', width: 50)
        : StatusLook.mark(stage);
    if (plan == null || plan == ActivityPurpose.note) {
      return status ??
          SpaceArt(switch (stage) {
            'comparing' => 'compare',
            'decided' => 'decision',
            _ => 'activities',
          }, width: 52);
    }
    final design = SpaceDesign.of(context);
    return Semantics(
      label: tt(plan.label),
      image: true,
      child: SizedBox(
        width: 52,
        height: 44,
        child: Stack(
          fit: StackFit.expand,
          children: [
            if (plan == ActivityPurpose.planEvent)
              const SpaceArt('event', width: 52)
            else
              FittedBox(
                child: CustomPaint(
                  size: const Size(128, 104),
                  painter: _StarterArt(plan, design.dark),
                ),
              ),
            if (status != null)
              PositionedDirectional(
                bottom: 0,
                end: 0,
                child: Container(
                  width: 21,
                  height: 21,
                  padding: const EdgeInsets.all(1.5),
                  decoration: const BoxDecoration(
                    shape: BoxShape.circle,
                    color: Colors.white,
                  ),
                  child: FittedBox(child: status),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _StarterArt extends CustomPainter {
  const _StarterArt(this.purpose, this.dark);

  final ActivityPurpose purpose;
  final bool dark;
  static const _navy = Color(0xff1036a6);
  static const _gold = Color(0xffffcf42);
  static const _paper = Color(0xfffffcf6);

  Paint _fill(Color c) => Paint()..color = c;
  Paint _line(Color c, double w) => _fill(c)
    ..style = PaintingStyle.stroke
    ..strokeWidth = w
    ..strokeCap = StrokeCap.round
    ..strokeJoin = StrokeJoin.round;

  @override
  void paint(Canvas c, Size size) {
    final ink = dark ? const Color(0xffcadcff) : const Color(0xff111932);
    switch (purpose) {
      case ActivityPurpose.buy:
        // Shopping bag with a contrasting price tag.
        c.save();
        c.translate(58, 55);
        c.rotate(-.12);
        c.drawPath(
          Path()
            ..moveTo(-20, -17)
            ..lineTo(-20, -26)
            ..cubicTo(-20, -54, 20, -54, 20, -26)
            ..lineTo(20, -17),
          _line(ink, 8),
        );
        c.drawPath(
          Path()
            ..moveTo(-37, -22)
            ..lineTo(39, -22)
            ..lineTo(46, 42)
            ..lineTo(-44, 42)
            ..close(),
          _fill(SpaceDesign.blue),
        );
        c.drawPath(
          Path()
            ..moveTo(25, -22)
            ..lineTo(39, -22)
            ..lineTo(46, 42)
            ..lineTo(29, 42)
            ..close(),
          _fill(_navy),
        );
        c.drawArc(
          const Rect.fromLTWH(-27, -24, 39, 42),
          0,
          3.14159,
          false,
          _line(_paper, 6),
        );
        c.restore();
        c.save();
        c.translate(94, 37);
        c.rotate(-.55);
        c.drawPath(
          Path()
            ..moveTo(-17, -9)
            ..lineTo(-4, -25)
            ..lineTo(4, -25)
            ..lineTo(17, -9)
            ..lineTo(17, 22)
            ..lineTo(-17, 22)
            ..close(),
          _fill(_gold),
        );
        c.drawCircle(const Offset(0, -11), 4.5, _fill(_navy));
        c.drawLine(
          const Offset(-7, 7),
          const Offset(7, 7),
          _line(SpaceDesign.rose, 5),
        );
        c.restore();
      case ActivityPurpose.findService:
        // A person in the search lens.
        c.drawLine(
          const Offset(75, 66),
          const Offset(109, 94),
          _line(SpaceDesign.orange, 17),
        );
        c.drawLine(const Offset(75, 66), const Offset(87, 76), _line(ink, 13));
        const center = Offset(50, 43);
        c.drawCircle(center, 34, _fill(_paper));
        c.drawCircle(const Offset(50, 34), 12, _fill(_navy));
        c.drawPath(
          Path()
            ..moveTo(26, 65)
            ..cubicTo(33, 42, 67, 42, 74, 65)
            ..quadraticBezierTo(50, 91, 26, 65),
          _fill(SpaceDesign.jade),
        );
        c.drawCircle(center, 35.5, _line(SpaceDesign.blue, 10));
        for (final (start, end) in const [
          (Offset(94, 21), Offset(102, 10)),
          (Offset(99, 36), Offset(114, 33)),
        ]) {
          c.drawLine(start, end, _line(SpaceDesign.orange, 6));
        }
      case ActivityPurpose.decide:
        // A pair of scales for weighing alternatives.
        c.drawLine(
          const Offset(64, 14),
          const Offset(64, 87),
          _line(SpaceDesign.blue, 10),
        );
        c.drawLine(
          const Offset(40, 92),
          const Offset(88, 92),
          _line(SpaceDesign.blue, 12),
        );
        for (final (x, y, color) in const [
          (25.0, 32.0, SpaceDesign.orange),
          (103.0, 18.0, SpaceDesign.jade),
        ]) {
          c.drawPath(
            Path()
              ..moveTo(x - 17, y + 35)
              ..lineTo(x, y)
              ..lineTo(x + 17, y + 35),
            _line(ink, 4),
          );
          c.drawPath(
            Path()
              ..moveTo(x - 22, y + 33)
              ..lineTo(x + 22, y + 33)
              ..cubicTo(x + 21, y + 58, x - 21, y + 58, x - 22, y + 33),
            _fill(color),
          );
        }
        c.drawLine(
          const Offset(17, 33),
          const Offset(111, 17),
          _line(SpaceDesign.blue, 9),
        );
        c.drawCircle(const Offset(64, 25), 11, _fill(_gold));
        c.drawCircle(const Offset(64, 25), 4.5, _fill(_navy));
      case ActivityPurpose.planEvent:
      case ActivityPurpose.note:
        break;
    }
  }

  @override
  bool shouldRepaint(_StarterArt oldDelegate) =>
      purpose != oldDelegate.purpose || dark != oldDelegate.dark;
}
