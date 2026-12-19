import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:onespace/theme/space_look.dart';
import 'package:onespace/theme/calendar_landscape.dart';
import 'package:onespace/theme/header_art.dart';
import 'package:onespace/theme/look_landscape.dart';

void main() {
  test('Every selectable theme resolves to its own packaged photograph', () {
    final choices = [...SpaceLook.everyday, ...SpaceLook.special];
    final photos = choices.map(headerPhotoFor).toSet();
    expect(photos, hasLength(choices.length));
    for (final frame in photos) {
      expect(frame.index, inInclusiveRange(0, frame.grid * frame.grid - 1));
    }
    expect(
      SpaceLook.automatic(SpaceLook.everyday.first)
          .resolved(DateTime(2026, 5, 8))
          .id,
      'spring',
    );
    expect(
      headerPhotoFor(
        SpaceLook.automatic(SpaceLook.everyday.first)
            .resolved(DateTime(2026, 6, 8)),
      ),
      headerPhotoFor(SpaceLook.everyday.first),
    );
  });
  testWidgets('A refresh cannot paint a hard seam outside the header mask', (
    tester,
  ) async {
    const key = Key('edges');
    for (final direction in TextDirection.values) {
      await tester.pumpWidget(
        Directionality(
          textDirection: direction,
          child: const Center(
            child: RepaintBoundary(
              key: key,
              child: SizedBox(
                width: 320,
                height: 120,
                child: HeaderFade(child: ColoredBox(color: Colors.pink)),
              ),
            ),
          ),
        ),
      );
      await tester.pump();
      final paint = tester.renderObject<RenderRepaintBoundary>(find.byKey(key));
      await tester.runAsync(() async {
        final bitmap = await paint.toImage(pixelRatio: 1.75);
        try {
          final data = (await bitmap.toByteData(
            format: ui.ImageByteFormat.rawRgba,
          ))!;
          int at(int x, int y) => data.getUint8((y * bitmap.width + x) * 4 + 3);
          for (final y in [0, 1, bitmap.height - 2, bitmap.height - 1]) {
            for (int x = 0; x < bitmap.width; x++) {
              expect(at(x, y), 0);
            }
          }
          expect(
            at(
              (bitmap.width * (direction == TextDirection.ltr ? .75 : .25))
                  .round(),
              bitmap.height ~/ 2,
            ),
            255,
          );
        } finally {
          bitmap.dispose();
        }
      });
    }
  });
  testWidgets(
    'Fractional photo and landscape edges stay clear during scrolling',
    (tester) async {
      const key = Key('subpixel-edges');
      for (final offset in [0.0, .33, .75]) {
        for (final ambient in [true, false]) {
          await tester.pumpWidget(
            Directionality(
              textDirection: TextDirection.ltr,
              child: Center(
                child: RepaintBoundary(
                  key: key,
                  child: SizedBox(
                    width: 390,
                    height: 200,
                    child: Stack(
                      children: [
                        Positioned(
                          top: 4 + offset,
                          left: 0,
                          right: 0,
                          height: 390 * 170 / 360,
                          child: ambient
                              ? const LandscapeWash(
                                  ambient: true,
                                  child: LookLandscape(
                                    id: 'olive',
                                    dark: false,
                                  ),
                                )
                              : const HeaderFade(
                                  child: ColoredBox(color: Colors.red),
                                ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          );
          final painting = tester.renderObject<RenderRepaintBoundary>(
            find.byKey(key),
          );
          await tester.runAsync(() async {
            for (final ratio in [1.0, 1.875, 2.625]) {
              final bitmap = await painting.toImage(pixelRatio: ratio);
              try {
                final data = (await bitmap.toByteData(
                  format: ui.ImageByteFormat.rawRgba,
                ))!;
                int alpha(int x, int y) =>
                    data.getUint8((y * bitmap.width + x) * 4 + 3);
                final bottom = ((4 + offset + 390 * 170 / 360) * ratio).floor();
                final top = ((4 + offset) * ratio).floor();
                for (final y in [
                  if (!ambient) top,
                  bottom - 1,
                  bottom,
                  bottom + 1,
                ]) {
                  final solid = <int>[
                    for (int x = 0; x < bitmap.width; x++)
                      if (alpha(x, y) > 0) x,
                  ];
                  expect(
                    solid,
                    isEmpty,
                    reason:
                        'Unexpected ink at y=$y, ratio=$ratio, scroll=$offset, ambient=$ambient',
                  );
                }
                expect(
                  alpha((300 * ratio).floor(), (80 * ratio).floor()),
                  greaterThan(0),
                );
              } finally {
                bitmap.dispose();
              }
            }
          });
        }
      }
    },
  );
  testWidgets('Month changes replace the art and settle in both directions', (
    tester,
  ) async {
    for (final rtl in [false, true]) {
      for (var m = 1; m <= 12; m++) {
        await tester.pumpWidget(
          MaterialApp(
            home: Directionality(
              textDirection: rtl ? TextDirection.rtl : TextDirection.ltr,
              child: SizedBox.expand(child: CalendarLandscape(month: m)),
            ),
          ),
        );
        await tester.pump(const Duration(milliseconds: 480));
        expect(find.byKey(ValueKey(('month-art', m))), findsOneWidget);
        expect(tester.takeException(), isNull);
      }
    }
  });
}
