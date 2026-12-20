import 'dart:ui' as ui;

import 'package:flutter/foundation.dart' show listEquals;
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:onespace/theme/onespace_appearance.dart';
import 'package:onespace/theme/scene.dart';

void main() {
  const canvasKey = Key('scenePixels');
  Widget sample(
    SceneMode mode, {
    MediaQueryData media = const MediaQueryData(),
    TextDirection direction = TextDirection.ltr,
    bool isolated = false,
    bool enabled = true,
  }) => Directionality(
    textDirection: direction,
    child: MediaQuery(
      data: media,
      child: TickerMode(
        enabled: enabled,
        child: Center(
          child: RepaintBoundary(
            key: canvasKey,
            child: SizedBox(
              width: isolated ? 76 : 352,
              height: isolated ? 70 : 122,
              child: SceneArt(mode: mode, isolated: isolated),
            ),
          ),
        ),
      ),
    ),
  );

  Future<List<int>> pixels(WidgetTester tester) async {
    final boundary = tester.renderObject<RenderRepaintBoundary>(
      find.byKey(canvasKey),
    );
    return (await tester.runAsync(() async {
      final bitmap = await boundary.toImage();
      try {
        final data = await bitmap.toByteData(
          format: ui.ImageByteFormat.rawRgba,
        );
        return data!.buffer.asUint8List();
      } finally {
        bitmap.dispose();
      }
    }))!;
  }

  testWidgets('Quick add vignettes keep transparent edges during motion', (
    tester,
  ) async {
    for (final scene in SceneMode.values) {
      await tester.pumpWidget(sample(scene, isolated: true));
      for (final milliseconds in [0, 200, 550]) {
        await tester.pump(Duration(milliseconds: milliseconds));
        final data = await pixels(tester);
        final edges = [
          for (int x = 0; x < 76; x++) ...[x, 69 * 76 + x],
          for (int y = 0; y < 70; y++) ...[76 * y, 76 * y + 75],
        ];
        expect(
          edges.where((i) => data[4 * i + 3] != 0),
          isEmpty,
          reason: '${scene.name}, ${milliseconds}ms',
        );
      }
    }
  });

  testWidgets('Graphite keeps the entire illustration neutral', (tester) async {
    final theme = OneSpaceTheme.build(
      palette: OneSpacePalette.monochrome,
      brightness: Brightness.dark,
    );
    for (final mode in SceneMode.values) {
      await tester.pumpWidget(
        Theme(data: theme, child: sample(mode, enabled: false)),
      );
      final data = await pixels(tester);
      var worst = 0;
      for (var i = 0; i < data.length; i += 4) {
        for (final channel in [1, 2]) {
          final delta = (data[i] - data[i + channel]).abs();
          if (delta > worst) worst = delta;
        }
      }
      expect(worst, lessThanOrEqualTo(1), reason: mode.name);
    }
  });

  testWidgets('An entrance settles once and remains still on a rebuild', (
    tester,
  ) async {
    for (final scene in SceneMode.values) {
      await tester.pumpWidget(sample(scene));
      await tester.pump(const Duration(milliseconds: 215));
      final midway = await pixels(tester);
      await tester.pump(const Duration(milliseconds: 550));
      final end = await pixels(tester);
      expect(listEquals(midway, end), isFalse, reason: scene.name);
      expect(tester.binding.hasScheduledFrame, isFalse);
      await tester.pumpWidget(sample(scene));
      expect(listEquals(await pixels(tester), end), isTrue);
      expect(tester.binding.hasScheduledFrame, isFalse);
      await tester.pumpWidget(
        sample(scene, media: const MediaQueryData(disableAnimations: true)),
      );
      expect(listEquals(await pixels(tester), end), isTrue);
    }
  });

  testWidgets(
    'High contrast removes ornament and accessible navigation skips motion',
    (tester) async {
      await tester.pumpWidget(
        sample(
          SceneMode.connect,
          media: const MediaQueryData(highContrast: true),
        ),
      );
      expect((await pixels(tester)).every((v) => v == 0), isTrue);
      await tester.pumpWidget(
        sample(
          SceneMode.connect,
          media: const MediaQueryData(accessibleNavigation: true),
        ),
      );
      final still = await pixels(tester);
      expect(tester.binding.hasScheduledFrame, isFalse);
      await tester.pumpWidget(sample(SceneMode.connect, enabled: false));
      expect(listEquals(await pixels(tester), still), isTrue);
      expect(tester.binding.hasScheduledFrame, isFalse);
    },
  );

  testWidgets(
    'Illustrations follow the trailing edge and center in dedicated add slots',
    (tester) async {
      for (final direction in TextDirection.values) {
        for (final isolated in [false, true]) {
          await tester.pumpWidget(
            sample(
              SceneMode.travel,
              enabled: false,
              direction: direction,
              isolated: isolated,
            ),
          );
          final data = await pixels(tester);
          final width = isolated ? 76 : 352;
          final midpoint = width ~/ 2;
          var left = 0, right = 0;
          for (int i = 3; i < data.length; i += 4) {
            if (data[i] < 64) continue;
            if ((i ~/ 4) % width < midpoint) {
              left++;
            } else {
              right++;
            }
          }
          if (isolated) {
            expect(left, greaterThan(50));
            expect(right, greaterThan(50));
          } else {
            expect(direction == TextDirection.rtl ? right : left, 0);
            expect(left + right, greaterThan(600));
          }
        }
      }
    },
  );
}
