import 'dart:ui' as ui;

import 'package:flutter/rendering.dart' show RenderRepaintBoundary;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:onespace/theme/space_design.dart';

void main() {
  for (final brightness in Brightness.values) {
    testWidgets(
      'Experience drawings fill their actual tile in ${brightness.name}',
      (tester) async {
        const names = ['tv', 'game', 'other'];
        await tester.pumpWidget(
          MaterialApp(
            theme: ThemeData(brightness: brightness),
            home: Scaffold(
              body: Row(
                children: [
                  for (final name in names)
                    RepaintBoundary(
                      key: ValueKey(name),
                      child: SpaceArt(name, width: 58, height: 47),
                    ),
                ],
              ),
            ),
          ),
        );
        for (final name in names) {
          final boundary = tester.renderObject<RenderRepaintBoundary>(
            find.byKey(ValueKey(name)),
          );
          final bounds = await tester.runAsync(() async {
            final image = await boundary.toImage();
            try {
              final bytes = await image.toByteData(
                format: ui.ImageByteFormat.rawRgba,
              );
              var left = image.width, top = image.height, right = 0, bottom = 0;
              for (var y = 0; y < image.height; y++) {
                for (var x = 0; x < image.width; x++) {
                  if (bytes!.getUint8(4 * (x + image.width * y) + 3) < 128) {
                    continue;
                  }
                  if (x < left) left = x;
                  if (x > right) right = x;
                  if (y < top) top = y;
                  if (y > bottom) bottom = y;
                }
              }
              return Rect.fromLTRB(
                left.toDouble(),
                top.toDouble(),
                right + 1.0,
                bottom + 1.0,
              );
            } finally {
              image.dispose();
            }
          });
          // Catch tiny art in a correctly sized but mostly transparent canvas.
          expect(bounds!.width, greaterThanOrEqualTo(44), reason: name);
          expect(bounds.height, greaterThanOrEqualTo(34), reason: name);
          expect(bounds.center.dx, closeTo(29, 3), reason: name);
          expect(bounds.center.dy, closeTo(23.5, 3), reason: name);
        }
      },
    );
  }
}
