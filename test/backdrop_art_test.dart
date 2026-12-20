import 'package:flutter/foundation.dart' show listEquals;

import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:onespace/theme/onespace_appearance.dart';
import 'package:onespace/theme/onespace_canvas.dart';
import 'package:onespace/theme/space_look.dart';

const _frame = ValueKey('art');
Widget scene(
  SpaceLook look, {
  bool rtl = false,
  bool dark = false,
  MediaQueryData media = const MediaQueryData(),
}) => MediaQuery(
  data: media,
  child: Directionality(
    textDirection: rtl ? TextDirection.rtl : TextDirection.ltr,
    child: Theme(
      data: OneSpaceTheme.build(
        palette: look.palette,
        season: look.season,
        brightness: dark ? Brightness.dark : Brightness.light,
      ),
      child: Center(
        child: RepaintBoundary(
          key: _frame,
          child: SizedBox(
            width: 320,
            height: 562,
            child: OneSpaceCanvas(
              season: look.season,
              style: look.background,
              landscape: look.id,
              child: const SizedBox.expand(key: Key('draft')),
            ),
          ),
        ),
      ),
    ),
  ),
);

Future<Uint8List> rgba(WidgetTester tester) async {
  final frame = tester.renderObject<RenderRepaintBoundary>(find.byKey(_frame));
  return (await tester.runAsync(() async {
    final image = await frame.toImage(pixelRatio: .5);
    try {
      return (await image.toByteData(format: ui.ImageByteFormat.rawRgba))!
          .buffer
          .asUint8List();
    } finally {
      image.dispose();
    }
  }))!;
}

void main() {
  final blue = SpaceLook.lightDefault;
  final summer = SpaceLook.special.firstWhere((s) => s.id == 'summer');
  final autumn = SpaceLook.special.firstWhere((s) => s.id == 'autumn');

  testWidgets(
    'Changing the look twice keeps the page mounted and fully opaque throughout',
    (tester) async {
      await tester.pumpWidget(scene(blue));
      final page = tester.element(find.byKey(const Key('draft')));
      for (final look in [summer, autumn, blue]) {
        await tester.pumpWidget(scene(look));
        await tester.pump(const Duration(milliseconds: 147));
        final bytes = await rgba(tester);
        expect(tester.element(find.byKey(const Key('draft'))), same(page));
        for (int i = 3; i < bytes.length; i += 4) {
          if (bytes[i] != 255) {
            fail('Transparent pixel in ${look.id} transition at ${i ~/ 4}');
          }
        }
      }
      await tester.pump(const Duration(milliseconds: 960));
      await tester.pump();
      expect(tester.binding.transientCallbackCount, 0);
    },
  );

  testWidgets(
    'Contrast mode immediately clears pigment without a transient ghost',
    (tester) async {
      await tester.pumpWidget(scene(blue));
      await tester.pump(const Duration(milliseconds: 145));
      await tester.pumpWidget(
        scene(
          summer,
          rtl: true,
          media: const MediaQueryData(highContrast: true),
        ),
      );
      final bytes = await rgba(tester);
      for (int i = 4; i < bytes.length; i++) {
        if (bytes[i] != bytes[i % 4]) {
          fail('Decoration visible in high contrast mode at ${i ~/ 4}');
        }
      }
      expect(tester.binding.transientCallbackCount, 0);
    },
  );

  testWidgets(
    'Motion preferences settle on the very first frame, including an RTL holiday',
    (tester) async {
      const reduced = MediaQueryData(disableAnimations: true);
      const reader = MediaQueryData(accessibleNavigation: true);
      for (final media in [reduced, reader]) {
        for (final look in [blue, SpaceLook.darkDefault, summer, autumn]) {
          await tester.pumpWidget(
            scene(look, rtl: true, dark: look != blue, media: media),
          );
          expect(tester.binding.transientCallbackCount, 0, reason: look.id);
          final frame = await rgba(tester);
          await tester.pump(const Duration(seconds: 1));
          expect(
            listEquals(frame, await rgba(tester)),
            isTrue,
            reason: look.id,
          );
        }
      }
    },
  );
}
