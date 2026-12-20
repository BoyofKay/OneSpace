import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:onespace/core/current_space_cache.dart';
import 'package:onespace/core/editor_scaffold.dart';
import 'package:onespace/features/mentions/inline_mention_field.dart';
import 'package:onespace/theme/header_art.dart';
import 'package:onespace/theme/space_look.dart';

void main() {
  test(
    'Each everyday choice and both sides of every occasion have unique scenes',
    () {
      final frames = <HeaderPhoto>{
        for (final look in SpaceLook.everyday) headerPhotoFor(look),
        for (final look in SpaceLook.special)
          for (final dark in [true, false]) headerPhotoFor(look, dark: dark),
      };
      expect(
        frames,
        hasLength(SpaceLook.everyday.length + SpaceLook.special.length * 2),
      );
      for (final frame in frames) {
        expect(frame.index, inInclusiveRange(0, frame.grid * frame.grid - 1));
      }
    },
  );
  test('Personal and unconfirmed headers never use the portraits sheet', () {
    for (final look in [...SpaceLook.everyday, ...SpaceLook.special]) {
      for (final month in [1, 4, 7, 10]) {
        for (final hour in [0, 5, 6, 12, 17, 18, 23]) {
          final when = DateTime(2026, month, 12, hour);
          final solo = heroFrameFor(look, when, paired: false);
          final pair = heroFrameFor(look, when, paired: true);
          expect(solo.subject, solo.background);
          expect(pair.background, solo.background);
          expect(solo.subject.asset, isNot(contains('portraits')));
          expect(pair.subject.asset, contains('portraits'));
          expect(solo.night, hour >= 18 || hour < 6);
          expect(pair.subject.index % 4 >= 2, solo.night);
          expect(heroFrameFor(look, when, paired: true), pair);
        }
      }
    }
  });
  test('Winter through autumn rotate at local day boundaries without guessing identity', () {
    final look = SpaceLook.everyday.first;
    final seen = <HeaderPhoto>{};
    for (final month in [1, 4, 7, 10]) {
      for (final day in [1, 2]) {
        for (final hour in [12, 22]) {
          final frame = heroFrameFor(
            look,
            DateTime(2026, month, day, hour),
            paired: true,
          );
          seen.add(frame.subject);
          expect(
            frame.subject.asset,
            contains(['winter', 'spring', 'summer', 'autumn'][month ~/ 3]),
          );
        }
      }
    }
    expect(seen, hasLength(16));
  });
  test('An explicit celebration has matching day and night photography', () {
    final frames = <HeaderPhoto>{};
    for (final look in SpaceLook.special.where(
      (l) => !const {'winter', 'spring', 'summer', 'autumn'}.contains(l.id),
    )) {
      for (final mode in [ThemeMode.light, ThemeMode.dark]) {
        final frame = heroFrameFor(
          look,
          DateTime(2026, 7, 15, 12),
          paired: false,
          mode: mode,
        );
        expect(frame.subject.asset, contains('holiday_'));
        expect(frame.night, mode == ThemeMode.dark);
        frames.add(frame.subject);
      }
    }
    expect(frames, hasLength(14));
  });
  test('Default scenery follows the season, explicit everyday photos follow their tile', () {
    final seasons = {
      for (final month in [1, 4, 7, 10])
        heroFrameFor(
          SpaceLook.lightDefault,
          DateTime(2026, month, 1, 12),
          paired: false,
        ).subject.asset,
    };
    expect(seasons, hasLength(4));
    for (final theme in SpaceLook.everyday.where(
      (look) => !{'midnight', 'daybreak'}.contains(look.id),
    )) {
      expect(
        heroFrameFor(theme, DateTime(2026, 12, 20), paired: false).subject,
        headerPhotoFor(theme),
      );
    }
  });
  test('The @ trigger respects words, selections and Arabic', () {
    TextRange? range(String text, String name) =>
        mentionRange(text, TextSelection.collapsed(offset: text.length), name);
    expect(range('someone@', 'Someone'), isNull);
    expect(range(' @x', 'Someone'), isNull);
    expect(range('سؤال @أ', 'أحمد'), const TextRange(start: 5, end: 7));
    expect(
      mentionRange(
        ' @a',
        const TextSelection(baseOffset: 1, extentOffset: 3),
        'Ali',
      ),
      isNull,
    );
  });
  testWidgets(
    'Only shared fields can suggest a name, and insertion keeps the cursor and keyboard',
    (tester) async {
      final c = TextEditingController();
      addTearDown(c.dispose);
      int calls = 0;
      Future<void> show(String? id) async {
        await tester.pumpWidget(
          MaterialApp(
            home: EditorFocusPolicy(
              child: Scaffold(
                body: MentionInput(
                  spaceId: id,
                  controller: c,
                  lookup: (s) async {
                    calls++;
                    return 'Alex Day';
                  },
                  child: TextField(controller: c),
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
      }

      await show(null);
      await tester.enterText(find.byType(TextField), 'Meet @al');
      await tester.pumpAndSettle();
      expect(calls, 0);
      expect(find.byType(ActionChip), findsNothing);
      await show('paired');
      expect(find.text('Alex Day'), findsOneWidget);
      await tester.tap(find.text('Alex Day'));
      await tester.pumpAndSettle();
      expect(c.text, 'Meet @Alex Day ');
      expect(c.selection.baseOffset, c.text.length);
      expect(tester.testTextInput.isVisible, isTrue);
      expect(find.byType(ActionChip), findsNothing);
      await tester.enterText(find.byType(TextField), '@');
      await tester.pumpAndSettle();
      expect(find.text('Alex Day'), findsOneWidget);
      await show(null);
      expect(find.text('Alex Day'), findsNothing);
    },
  );
  testWidgets('Late partner lookups cannot reappear after separation', (
    tester,
  ) async {
    final c = TextEditingController();
    addTearDown(c.dispose);
    addTearDown(() => CurrentSpaceCache.paired.value = null);
    final future = Completer<String?>();
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: MentionInput(
            spaceId: 'shared',
            controller: c,
            lookup: (_) => future.future,
            child: TextField(controller: c),
          ),
        ),
      ),
    );
    await tester.enterText(find.byType(TextField), '@');
    CurrentSpaceCache.paired.value = false;
    future.complete('Partner name');
    await tester.pumpAndSettle();
    expect(find.byType(ActionChip), findsNothing);
    expect(c.text, '@');
  });
}
