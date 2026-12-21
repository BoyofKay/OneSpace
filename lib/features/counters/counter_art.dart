import 'package:material_ui/material_ui.dart';
import 'package:onespace/theme/space_design.dart';

/// A saved emoji always wins, including one chosen from a source date.
/// Leaving it blank keeps the artwork in sync with edits to the category.
class CounterArt extends StatelessWidget {
  const CounterArt({
    super.key,
    required this.category,
    this.emoji = '',
    required this.width,
  });

  factory CounterArt.fromRow(
    Map<String, dynamic> row, {
    required double width,
  }) => CounterArt(
    category: row['category']?.toString(),
    emoji: row['emoji']?.toString() ?? '',
    width: width,
  );

  final String? category;
  final String emoji;
  final double width;

  @override
  Widget build(BuildContext context) {
    if (emoji.trim().isNotEmpty) {
      return SizedBox(
        width: width,
        height: width * .85,
        child: FittedBox(
          fit: BoxFit.scaleDown,
          child: Text(
            emoji,
            style: TextStyle(fontSize: width * .64, height: 1.1),
          ),
        ),
      );
    }
    final art = switch (category) {
      'travel' => 'trips',
      'study' => 'book',
      'love' => 'heart',
      'life' => 'medal',
      'work' || 'family' || 'home' || 'health' => null,
      _ => 'counters',
    };
    if (art != null) return SpaceArt(art, width: width);
    return CustomPaint(
      size: Size(width, width * 104 / 128),
      painter: _CategoryDrawing(category!),
    );
  }
}

/// Use the same 128 × 104 artboard as the other illustrations. Draw the
/// silhouettes at their final resolution, including the small timeline marks.
class _CategoryDrawing extends CustomPainter {
  const _CategoryDrawing(this.category);
  final String category;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.save();
    canvas.scale(size.width / 128, size.height / 104);
    const navy = Color(0xff111932);
    const cream = Color(0xfffffcf4);
    const blue = SpaceDesign.blue;
    const red = SpaceDesign.rose;
    const gold = SpaceDesign.orange;
    const jade = SpaceDesign.jade;
    final fill = Paint();
    void panel(double x, double y, double w, double h, double r, Color c) =>
        canvas.drawRRect(
          RRect.fromRectAndRadius(
            Rect.fromLTWH(x, y, w, h),
            Radius.circular(r),
          ),
          fill..color = c,
        );
    void disc(double x, double y, double r, Color c) =>
        canvas.drawCircle(Offset(x, y), r, fill..color = c);

    switch (category) {
      case 'family':
        disc(36, 23, 17, gold);
        disc(92, 23, 17, red);
        panel(6, 44, 61, 47, 23, blue);
        panel(61, 44, 61, 47, 23, jade);
        disc(64, 47, 17, cream);
        disc(64, 47, 13, gold);
        panel(39, 61, 50, 41, 21, cream);
        panel(43, 65, 42, 34, 17, red);
      case 'home':
        panel(87, 13, 15, 28, 3, navy);
        panel(22, 45, 86, 53, 7, blue);
        canvas.drawPath(
          Path()
            ..moveTo(22, 45)
            ..lineTo(64, 12)
            ..lineTo(108, 45)
            ..close(),
          fill..color = blue,
        );
        canvas.drawPath(
          Path()
            ..moveTo(10, 46)
            ..lineTo(64, 4)
            ..lineTo(118, 46)
            ..lineTo(110, 56)
            ..lineTo(64, 21)
            ..lineTo(18, 56)
            ..close(),
          fill..color = gold,
        );
        panel(38, 56, 28, 42, 5, cream);
        panel(38, 87, 28, 11, 0, cream);
        disc(59, 78, 3, navy);
        panel(77, 56, 18, 18, 4, gold);
        disc(103, 85, 16, jade);
        disc(88, 90, 11, jade);
      case 'work':
        canvas.translate(0, 9);
        canvas.rotate(-.09);
        panel(39, 5, 43, 33, 10, navy);
        panel(46, 12, 29, 24, 4, cream);
        panel(8, 23, 106, 69, 11, blue);
        panel(8, 23, 106, 36, 11, navy);
        panel(46, 46, 30, 24, 6, gold);
        panel(53, 54, 16, 5, 2, cream);
      case 'health':
        canvas.drawPath(
          Path()
            ..moveTo(64, 99)
            ..cubicTo(44, 81, 6, 60, 6, 34)
            ..cubicTo(6, 4, 43, -7, 64, 19)
            ..cubicTo(85, -7, 122, 4, 122, 34)
            ..cubicTo(122, 60, 84, 81, 64, 99)
            ..close(),
          fill..color = jade,
        );
        canvas.drawPath(
          Path()
            ..moveTo(23, 48)
            ..lineTo(44, 48)
            ..lineTo(54, 28)
            ..lineTo(68, 67)
            ..lineTo(79, 40)
            ..lineTo(85, 48)
            ..lineTo(105, 48),
          Paint()
            ..color = cream
            ..style = PaintingStyle.stroke
            ..strokeWidth = 7
            ..strokeJoin = StrokeJoin.round
            ..strokeCap = StrokeCap.round,
        );
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(_CategoryDrawing oldDelegate) =>
      oldDelegate.category != category;
}
