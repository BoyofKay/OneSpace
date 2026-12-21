// Regenerate with "flutter test tools/branding/render_qa_icons.dart".
// Only QA resources can be written. The in-app mark never carries a QA badge.
import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter_test/flutter_test.dart';
// The PNG encoder is already locked by the app's PDF dependency.
// ignore: depend_on_referenced_packages
import 'package:image/image.dart' as png;
import 'package:material_ui/material_ui.dart';
import 'package:onespace/theme/space_design.dart';
import 'package:onespace/theme/space_wordmark.dart';

enum _Layer { mark, flat, background, foreground, monochrome }

void _badge(Canvas canvas, bool mono) {
  final plate = Paint()..color = mono ? Colors.white : const Color(0xffffcf62);
  canvas.drawRRect(
    RRect.fromRectAndRadius(
      const Rect.fromLTWH(41, 73.5, 26, 11),
      const Radius.circular(4.5),
    ),
    plate,
  );
  final ink = Paint()
    ..color = const Color(0xff111932)
    ..blendMode = mono ? BlendMode.clear : BlendMode.srcOver
    ..style = PaintingStyle.stroke
    ..strokeJoin = StrokeJoin.round
    ..strokeCap = StrokeCap.round
    ..strokeWidth = 1.55;
  canvas.drawOval(const Rect.fromLTWH(46.9, 76.1, 5.7, 5.55), ink);
  canvas.drawLine(const Offset(50.6, 79.9), const Offset(52.95, 82.3), ink);
  canvas.drawPath(
    Path()
      ..moveTo(55.1, 81.7)
      ..lineTo(57.65, 76.2)
      ..lineTo(58.4, 76.2)
      ..lineTo(60.95, 81.7)
      ..moveTo(56.3, 80)
      ..lineTo(59.8, 80),
    ink,
  );
}

Future<void> _write(String path, int pixels, _Layer layer) async {
  final recorder = ui.PictureRecorder();
  final canvas = Canvas(recorder);
  final opaque = layer == _Layer.flat || layer == _Layer.background;
  final mono = layer == _Layer.monochrome;
  if (opaque) canvas.drawColor(Colors.white, BlendMode.src);
  if (layer != _Layer.background) {
    if (layer == _Layer.mark) {
      const OneSpaceMarkPainter(SpaceDesign.blue)
          .paint(canvas, Size.square(pixels.toDouble()));
    } else {
      // Keep the entire badge and logo inside Android's central 66dp circle.
      final side = layer == _Layer.flat ? 82.0 : 108.0;
      canvas.scale(pixels / side);
      canvas.translate((side - 108) / 2, (side - 108) / 2);
      canvas.save();
      canvas.translate(28.5, 21.5);
      OneSpaceMarkPainter(
        mono ? Colors.white : SpaceDesign.blue,
        accent: mono ? Colors.white : SpaceDesign.orange,
      ).paint(canvas, const Size.square(51));
      canvas.restore();
      _badge(canvas, mono);
    }
  }
  final picture = recorder.endRecording();
  final raster = await picture.toImage(pixels, pixels);
  final rgba = await raster.toByteData(
    format: ui.ImageByteFormat.rawStraightRgba,
  );
  final image = png.Image.fromBytes(
    width: pixels,
    height: pixels,
    bytes: rgba!.buffer,
    bytesOffset: rgba.offsetInBytes,
    numChannels: 4,
  );
  // App Store icon files require RGB, including fully opaque backgrounds.
  File(path).writeAsBytesSync(
    png.encodePng(opaque ? image.convert(numChannels: 3) : image),
  );
  raster.dispose();
  picture.dispose();
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  test('export QA icons from the same drawing as the app wordmark', () async {
    await _write('assets/branding/mark_new.png', 512, _Layer.mark);
    const densities = {
      'mdpi': 1.0,
      'hdpi': 1.5,
      'xhdpi': 2.0,
      'xxhdpi': 3.0,
      'xxxhdpi': 4.0,
    };
    for (final entry in densities.entries) {
      final prefix = 'android/app/src/qa/res/mipmap-${entry.key}/ic_launcher';
      await _write('$prefix.png', (48 * entry.value).round(), _Layer.flat);
      for (final layer in [
        _Layer.background,
        _Layer.foreground,
        _Layer.monochrome,
      ]) {
        await _write(
          '${prefix}_${layer.name}_qa.png',
          (108 * entry.value).round(),
          layer,
        );
      }
    }
    const catalog = 'ios/Runner/Assets.xcassets/AppIconQA.appiconset';
    final entries =
        jsonDecode(File('$catalog/Contents.json').readAsStringSync())['images']
            as List;
    final written = <String>{};
    for (final entry in entries) {
      final name = entry['filename'] as String;
      if (!written.add(name)) continue;
      final size = double.parse((entry['size'] as String).split('x').first);
      final scale = int.parse((entry['scale'] as String).split('x').first);
      await _write('$catalog/$name', (size * scale).round(), _Layer.flat);
    }
  });
}
