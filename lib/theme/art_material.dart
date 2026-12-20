import 'package:material_ui/material_ui.dart';

/// A consistent light from the upper leading edge on the little objects in
/// Plan, Connect and Library. Drawn in each illustration's own coordinates.
/// No bitmap masks, offscreen layers or blur passes are required.
abstract final class ArtMaterial {
  static const _shade = Color(0xff231b48);
  static const _light = Color(0xfffffcf3);

  static Paint paper(Rect bounds, Color color) =>
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            Color.lerp(color, _light, .36)!,
            color,
            Color.lerp(color, _shade, .21)!,
          ],
          stops: const [0, .52, 1],
        ).createShader(bounds);

  static void panel(Canvas canvas, Rect rect, double radius, Color color) {
    if (rect.shortestSide < 5) {
      canvas.drawRRect(
        RRect.fromRectAndRadius(rect, Radius.circular(radius)),
        Paint()..color = color,
      );
      return;
    }
    final shape = RRect.fromRectAndRadius(rect, Radius.circular(radius));
    canvas.drawRRect(shape, paper(rect, color));
    if (rect.shortestSide >= 14) {
      canvas.drawRRect(
        shape.deflate(.65),
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = .8
          ..shader = const LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [Color(0xabffffff), Color(0x12ffffff), Color(0x48162647)],
          ).createShader(rect),
      );
    }
  }

  static void bead(Canvas canvas, Offset center, double radius, Color color) {
    final brush = Paint()..color = color;
    if (radius >= 3) {
      brush.shader = RadialGradient(
        center: const Alignment(-.37, -.42),
        radius: .82,
        colors: [
          Color.lerp(color, _light, .52)!,
          color,
          Color.lerp(color, _shade, .32)!,
        ],
        stops: const [0, .49, 1],
      ).createShader(Rect.fromCircle(center: center, radius: radius));
    }
    canvas.drawCircle(center, radius, brush);
  }

  static void shadow(Canvas canvas, Rect rect, Color ink) {
    canvas.save();
    canvas.translate(rect.center.dx, rect.center.dy);
    canvas.scale(rect.width / 2, rect.height / 2);
    canvas.drawCircle(
      Offset.zero,
      1,
      Paint()
        ..shader = RadialGradient(
          colors: [
            ink.withValues(alpha: .28),
            ink.withValues(alpha: .12),
            ink.withValues(alpha: 0),
          ],
          stops: const [0, .47, 1],
        ).createShader(const Rect.fromLTWH(-1, -1, 2, 2)),
    );
    canvas.restore();
  }
}
