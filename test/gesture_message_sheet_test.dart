import 'dart:async';
import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:onespace/core/voice_commands.dart';
import 'package:onespace/features/connect/gesture_experience.dart';
import 'package:onespace/features/connect/gesture_illustrations.dart';
import 'package:onespace/features/connect/gesture_message_sheet.dart';
import 'package:onespace/features/connect/gesture_pool_rules.dart';
import 'package:onespace/l10n/phrases.dart';

void main() {
  tearDown(() => OneSpacePhrases.lang = 'en');

  test('English and Arabic voice requests preview the requested kind', () {
    for (final text in [
      'send my partner a kiss',
      'send a kiss to my partner',
      'أرسل لها قبلة',
      'ابعث بوسة',
    ]) {
      final command = VoiceCommandRules.parse(text, DateTime(2026));
      expect(command.action, VoiceAction.gesture, reason: text);
      expect(command.target, 'kiss', reason: text);
    }
  });

  test(
    'shuffle visits all messages, never repeating the last sent or seen',
    () {
      final deck = GestureMessageDeck(
        ['a', 'a', 'b', 'c'],
        previous: 'a',
        random: Random(4),
      );
      String? previous = 'a';
      for (var round = 0; round < 15; round++) {
        final seen = <String?>{};
        for (var i = 0; i < 3; i++) {
          expect(deck.current, isNot(previous));
          seen.add(deck.current);
          previous = deck.current;
          deck.next();
        }
        expect(seen, {'a', 'b', 'c'});
      }
    },
  );

  test('relationship and hidden filters run before translation, personal words stay literal', () {
    final pool = GesturePoolRules.activeMessages(
      kind: 'hug',
      builtIn: ['from miles away', 'as usual', 'hidden', 'edited'],
      custom: [
        {'kind': 'hug', 'message': 'Hello'},
      ],
      overrides: [
        {'kind': 'hug', 'message_index': 2, 'disabled': true},
        {'kind': 'hug', 'message_index': 3, 'message': 'Good morning'},
      ],
      together: true,
      localizePreset: (s) => 'translated $s',
    );
    expect(pool, ['translated as usual', 'Good morning', 'Hello']);
  });

  testWidgets('the thirteen gestures have dedicated scalable illustrations', (
    t,
  ) async {
    const kinds = [
      'thinking',
      'smile',
      'lucky',
      'thanks',
      'support',
      'sorry',
      'celebrate',
      'date_night',
      'safe_travels',
      'miss_together',
      'miss_home',
      'miss_kids',
      'miss_pets',
    ];
    await t.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Wrap(
            children: [
              for (final kind in kinds) GestureKindSymbol(kind: kind, size: 78),
            ],
          ),
        ),
      ),
    );
    final paintings = t
        .widgetList<CustomPaint>(find.byType(CustomPaint))
        .map((w) => w.painter)
        .whereType<GestureIllustration>();
    expect(paintings.map((p) => p.kind), orderedEquals(kinds));
    expect(t.takeException(), isNull);
  });

  const message = Key('gesture-message');
  const send = Key('gesture-send');
  const shuffle = Key('gesture-shuffle');

  Future<void> open(
    WidgetTester t,
    List<String> items,
    Future<void> Function(String) onSend, {
    bool arabic = false,
  }) async {
    OneSpacePhrases.lang = arabic ? 'ar' : 'en';
    await t.binding.setSurfaceSize(const Size(320, 660));
    addTearDown(() => t.binding.setSurfaceSize(null));
    await t.pumpWidget(
      MaterialApp(
        theme: arabic ? ThemeData.dark() : ThemeData.light(),
        home: Scaffold(
          body: Builder(
            builder: (context) => TextButton(
              onPressed: () {
                showModalBottomSheet<GesturePreviewResult>(
                  context: context,
                  isScrollControlled: true,
                  useSafeArea: true,
                  enableDrag: false,
                  builder: (context) => MediaQuery(
                    data: MediaQuery.of(
                      context,
                    ).copyWith(textScaler: TextScaler.linear(arabic ? 1.8 : 1)),
                    child: Directionality(
                      textDirection: arabic
                          ? TextDirection.rtl
                          : TextDirection.ltr,
                      child: GestureMessageSheet(
                        kind: 'smile',
                        title: tt('You made me smile'),
                        recipient: arabic ? 'نور' : 'Finn',
                        messages: items,
                        onSend: onSend,
                      ),
                    ),
                  ),
                );
              },
              child: const Text('preview'),
            ),
          ),
        ),
      ),
    );
    await t.tap(find.text('preview'));
    await t.pumpAndSettle();
  }

  String selected(WidgetTester t) => t.widget<Text>(find.byKey(message)).data!;

  testWidgets(
    'Arabic presets localize once, while personal text keeps its language',
    (t) async {
      OneSpacePhrases.lang = 'ar';
      final pool = GesturePoolRules.activeMessages(
        kind: 'morning',
        builtIn: ['Good morning'],
        custom: [
          {'kind': 'morning', 'message': 'Good morning'},
        ],
        overrides: [],
        localizePreset: tt,
      );
      expect(pool, ['صباح الخير', 'Good morning']);
      final sent = <String>[];
      await open(t, [pool.last], (text) async => sent.add(text), arabic: true);
      expect(selected(t), 'Good morning');
      await t.ensureVisible(find.byKey(send));
      await t.pumpAndSettle();
      await t.tap(find.byKey(send));
      await t.pumpAndSettle();
      expect(sent, ['Good morning']);
    },
  );

  testWidgets('nothing is sent on preview, shuffle or cancel', (t) async {
    final sent = <String>[];
    await open(t, ['first', 'second'], (text) async => sent.add(text));
    final initial = selected(t);
    await t.tap(find.byKey(shuffle));
    await t.pumpAndSettle();
    expect(selected(t), isNot(initial));
    await t.tap(find.byTooltip('Cancel'));
    await t.pumpAndSettle();
    expect(find.byKey(message), findsNothing);
    expect(sent, isEmpty);
  });

  testWidgets(
    'send exactly the preview, lock rapid taps and prevent duplicates',
    (t) async {
      final sent = <String>[];
      final pending = Completer<void>();
      await open(t, ['One', 'Two', 'Three'], (text) async {
        sent.add(text);
        await pending.future;
      });
      await t.tap(find.byKey(shuffle));
      await t.pumpAndSettle();
      final choice = selected(t);
      await t.tap(find.byKey(send));
      await t.tap(find.byKey(send));
      await t.pump();
      expect(sent, [choice]);
      expect(t.widget<TextButton>(find.byKey(shuffle)).onPressed, isNull);
      pending.complete();
      await t.pumpAndSettle();
      expect(find.byKey(message), findsNothing);
    },
  );

  testWidgets('empty pools offer editing only', (t) async {
    await open(t, [], (text) async => fail('sent'));
    expect(find.byKey(shuffle), findsNothing);
    expect(find.byKey(send), findsNothing);
    expect(find.text('Edit messages'), findsOneWidget);
    await t.tap(find.text('Edit messages'));
    await t.pumpAndSettle();
    expect(find.byType(GestureMessageSheet), findsNothing);
  });

  testWidgets('one message, large Arabic, retry keeps the same visible words', (
    t,
  ) async {
    final sent = <String>[];
    final phrase = List.filled(11, 'أنت أجمل ما في يومي.').join(' ');
    await open(t, [phrase], (text) async {
      sent.add(text);
      if (sent.length == 1) throw StateError('offline');
    }, arabic: true);
    expect(find.byKey(shuffle), findsNothing);
    for (final attempt in [1, 2]) {
      expect(selected(t), phrase);
      await t.ensureVisible(find.byKey(send));
      await t.pumpAndSettle();
      await t.tap(find.byKey(send));
      await t.pumpAndSettle();
      expect(sent, List.filled(attempt, phrase));
    }
    expect(t.takeException(), isNull);
    expect(find.byType(GestureMessageSheet), findsNothing);
  });
}
