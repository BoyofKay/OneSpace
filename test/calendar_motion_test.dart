import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:onespace/theme/calendar_landscape.dart';

const _sample = Key('calendar-paint');

Widget _scene(
  int month, {
  MediaQueryData data = const MediaQueryData(),
  bool rtl = false,
  bool dark = false,
}) {
  return Directionality(
    textDirection: rtl ? TextDirection.rtl : TextDirection.ltr,
    child: MediaQuery(
      data: data,
      child: Theme(
        data: dark ? ThemeData.dark() : ThemeData.light(),
        child: Center(
          child: RepaintBoundary(
            key: _sample,
            child: SizedBox(
              width: 320,
              height: 88,
              child: CalendarLandscape(month: month),
            ),
          ),
        ),
      ),
    ),
  );
}

Future<int> _frame(WidgetTester tester) async {
  final boundary = tester.renderObject<RenderRepaintBoundary>(
    find.byKey(_sample),
  );
  return (await tester.runAsync(() async {
    final image = await boundary.toImage();
    try {
      final rgba = (await image.toByteData(
        format: ui.ImageByteFormat.rawRgba,
      ))!;
      return Object.hashAll(rgba.buffer.asUint32List());
    } finally {
      image.dispose();
    }
  }))!;
}

void main() {
  testWidgets('All twelve months differ in daylight and in dark RTL', (
    tester,
  ) async {
    for (final night in [false, true]) {
      final frames = <int>{};
      for (var month = 1; month <= 12; month++) {
        await tester.pumpWidget(_scene(month, rtl: night, dark: night));
        await tester.pumpAndSettle();
        frames.add(await _frame(tester));
      }
      expect(frames, hasLength(12));
    }
  });

  testWidgets(
    'Sailboat moves after the dissolve, then stays still on a refresh',
    (tester) async {
      await tester.pumpWidget(_scene(5));
      await tester.pumpAndSettle();
      await tester.pumpWidget(_scene(6));
      await tester.pump(const Duration(milliseconds: 210));
      expect(find.byKey(const ValueKey(('month-art', 5))), findsNothing);
      final moving = await _frame(tester);
      await tester.pumpAndSettle();
      final settled = await _frame(tester);
      expect(settled, isNot(moving));
      await tester.pumpWidget(_scene(6));
      await tester.pump(const Duration(milliseconds: 120));
      expect(await _frame(tester), settled);
      expect(tester.binding.transientCallbackCount, 0);
    },
  );

  testWidgets('Accessibility changes cancel moving layers immediately', (
    tester,
  ) async {
    for (final data in const [
      MediaQueryData(disableAnimations: true),
      MediaQueryData(accessibleNavigation: true),
      MediaQueryData(highContrast: true),
    ]) {
      await tester.pumpWidget(_scene(10));
      await tester.pump(const Duration(milliseconds: 100));
      await tester.pumpWidget(_scene(11));
      await tester.pump(const Duration(milliseconds: 40));
      await tester.pumpWidget(_scene(11, data: data));
      expect(find.byKey(const ValueKey(('month-art', 10))), findsNothing);
      expect(tester.binding.transientCallbackCount, 0);
      final instant = await _frame(tester);
      await tester.pump(const Duration(milliseconds: 700));
      expect(await _frame(tester), instant);
    }
  });
}
