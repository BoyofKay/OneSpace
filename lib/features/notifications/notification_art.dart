import 'package:material_ui/material_ui.dart';
import 'package:onespace/theme/space_design.dart';

/// The notification centre has two states. Reminders keep their alarm clock.
class NotificationArt extends StatelessWidget {
  const NotificationArt({super.key, required this.unread});
  final bool unread;

  @override
  Widget build(BuildContext context) => FittedBox(
    child: CustomPaint(
      size: const Size(100, 84),
      painter: _Bell(unread, SpaceDesign.of(context).dark),
    ),
  );
}

class _Bell extends CustomPainter {
  const _Bell(this.unread, this.dark);
  final bool unread, dark;

  @override
  void paint(Canvas canvas, Size size) {
    final ink = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 5
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round
      ..color = dark ? const Color(0xff91b8ff) : const Color(0xff111932);
    final fill = Paint()..color = SpaceDesign.orange;
    canvas.drawCircle(const Offset(45, 65), 10, fill);
    canvas.drawCircle(const Offset(45, 65), 10, ink);
    canvas.drawLine(const Offset(45, 8), const Offset(45, 15), ink);
    final bell = Path()
      ..moveTo(19, 61)
      ..quadraticBezierTo(12, 61, 17, 54)
      ..cubicTo(29, 42, 14, 15, 45, 15)
      ..cubicTo(76, 15, 61, 42, 73, 54)
      ..quadraticBezierTo(78, 61, 71, 61)
      ..close();
    canvas.drawPath(bell, fill..color = SpaceDesign.blue);
    canvas.drawPath(bell, ink);
    canvas.drawPath(
      Path()
        ..moveTo(34, 37)
        ..quadraticBezierTo(34, 28, 41, 26),
      ink
        ..color = Colors.white
        ..strokeWidth = 4,
    );
    canvas.drawCircle(const Offset(71, 22), 15, fill..color = Colors.white);
    canvas.drawCircle(
      const Offset(71, 22),
      12,
      fill..color = unread ? SpaceDesign.rose : const Color(0xff007756),
    );
    if (!unread) {
      canvas.drawPath(
        Path()
          ..moveTo(65, 22)
          ..lineTo(69, 26)
          ..lineTo(77, 18),
        ink,
      );
    }
  }

  @override
  bool shouldRepaint(_Bell oldDelegate) =>
      unread != oldDelegate.unread || dark != oldDelegate.dark;
}
