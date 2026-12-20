import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:onespace/features/connect/connect_surfaces.dart';
import 'package:onespace/features/connect/gesture_preview.dart';
import 'package:onespace/features/memories/memory_cover.dart';
import 'package:onespace/features/memories/selfie_calendar_screen.dart';
import 'package:onespace/features/memories/selfie_studio_screen.dart';
import 'package:onespace/l10n/phrases.dart';
import 'package:onespace/theme/calendar_landscape.dart';

void main() {
  tearDown(() => OneSpacePhrases.lang = 'en');

  test('A shared selfie shows each partner once and ignores removed or foreign photos', () {
    const memory = <String, dynamic>{
      'id': 'duo',
      'visibility': 'shared',
      'memory_type': 'daily_selfie',
    };
    const photos = <Map<String, dynamic>>[
      {'memory_id': 'another', 'created_by': 'b', 'object_path': 'other'},
      {
        'memory_id': 'duo',
        'created_by': 'a',
        'object_path': 'gone',
        'archived_at': 'then',
      },
      {'memory_id': 'duo', 'created_by': 'b', 'object_path': 'b1'},
      {
        'memory_id': 'duo',
        'created_by': 'a',
        'object_path': 'a2',
        'display_order': 1,
      },
      {'memory_id': 'duo', 'created_by': 'a', 'object_path': 'a1'},
    ];
    MemoryCover? cover(Map<String, dynamic> row) =>
        memoryCover(memory: {...memory, ...row}, photos: photos, viewer: 'a');
    expect(cover({}), (path: 'a1', otherPath: 'b1'));
    expect(cover({'visibility': 'private'})?.otherPath, isNull);
    expect(cover({'memory_type': 'story'}), (path: 'b1', otherPath: null));
    expect(cover({'archived_at': 'then'}), isNull);
    expect(memoryCover(memory: memory, photos: photos.skip(3), viewer: 'a'), (
      path: 'a1',
      otherPath: null,
    ));
    expect(
      memoryCover(memory: memory, photos: photos.take(2), viewer: 'a'),
      isNull,
    );
  });

  test('The daily limit counts a contribution on a partner’s selfie', () {
    const joined = <String, dynamic>{
      'created_by': 'b',
      'memory_photos': [
        {'created_by': 'a'},
        {'created_by': 'other', 'archived_at': 'then'},
      ],
    };
    expect(selfieHasAuthor(joined, 'a'), isTrue);
    expect(selfieHasAuthor(joined, 'b'), isTrue);
    expect(selfieHasAuthor(joined, 'other'), isFalse);
  });

  test('Only join an active shared selfie in the current shared space', () {
    const shared = <String, dynamic>{
      'id': 'active',
      'created_by': 'b',
      'space_id': 'our-space',
      'visibility': 'shared',
    };
    final stale = [
      {...shared, 'id': 'old', 'space_id': 'old-space'},
      {...shared, 'id': 'deleted', 'archived_at': 'then'},
      {...shared, 'id': 'mine', 'created_by': 'a'},
      {...shared, 'id': 'grant', 'visibility': 'private'},
      {
        ...shared,
        'id': 'already',
        'memory_photos': [
          {'created_by': 'a'},
        ],
      },
    ];
    expect(joinableSelfie(stale, 'a', 'our-space'), isNull);
    expect(joinableSelfie([shared], 'a', ''), isNull);
    expect(joinableSelfie([...stale, shared], 'a', 'our-space'), 'active');
  });

  for (final ar in [false, true]) {
    testWidgets(
      'Gesture, Connect and experiences keep their actions and equal row heights, Arabic=$ar',
      (tester) async {
        OneSpacePhrases.lang = ar ? 'ar' : 'en';
        await tester.binding.setSurfaceSize(const Size(375, 800));
        addTearDown(() => tester.binding.setSurfaceSize(null));
        var opens = 0;
        await tester.pumpWidget(
          MaterialApp(
            locale: Locale(OneSpacePhrases.lang),
            localizationsDelegates: GlobalMaterialLocalizations.delegates,
            supportedLocales: const [Locale('en'), Locale('ar')],
            home: Scaffold(
              body: Directionality(
                textDirection: ar ? TextDirection.rtl : TextDirection.ltr,
                child: Column(
                  children: [
                    GesturePreview(paired: true, onTap: () => opens++),
                    ConnectShelf(
                      children: [
                        for (final title in [
                          'A',
                          'Two\nlines',
                          'A long\nexperience\ntitle',
                          'B',
                          'C',
                        ])
                          ConnectTile(
                            title: title,
                            accent: sage,
                            symbol: const Icon(Icons.bolt),
                          ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        final tile = find.byType(ConnectTile);
        for (final row in [0, 2]) {
          expect(
            tester.getSize(tile.at(row)),
            tester.getSize(tile.at(row + 1)),
          );
        }
        expect(
          tester.getSize(tile.at(4)).width,
          tester.getSize(tile.at(0)).width,
        );
        expect(
          tester.getSize(tile.at(0)).height,
          lessThan(tester.getSize(tile.at(2)).height),
        );
        await tester.tap(find.byType(GesturePreview));
        expect(opens, 1);
      },
    );

    testWidgets(
      'Calendar follows month art and creation is today only, Arabic=$ar',
      (tester) async {
        OneSpacePhrases.lang = ar ? 'ar' : 'en';
        await tester.binding.setSurfaceSize(const Size(320, 760));
        addTearDown(() => tester.binding.setSurfaceSize(null));
        var adds = 0;
        final opens = <String>[];
        Future<void> show(DateTime month) => tester.pumpWidget(
          MaterialApp(
            locale: Locale(OneSpacePhrases.lang),
            localizationsDelegates: GlobalMaterialLocalizations.delegates,
            supportedLocales: const [Locale('en'), Locale('ar')],
            home: Scaffold(
              body: Directionality(
                textDirection: ar ? TextDirection.rtl : TextDirection.ltr,
                child: MediaQuery(
                  data: const MediaQueryData(
                    textScaler: TextScaler.linear(1.6),
                  ),
                  child: ListView(
                    children: [
                      SelfieMonthHeading(
                        month: month,
                        previous: () {},
                        next: null,
                      ),
                      SelfieMonthGrid(
                        now: DateTime(2028, 2, 13),
                        month: month,
                        days: const {
                          5: [SelfieDay('our-id', 'partner', null)],
                        },
                        onOpen: (d) => opens.add(d.first.memoryId),
                        onAdd: () => adds++,
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        );
        await show(DateTime(2028, 2));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        expect(
          tester
              .widget<CalendarLandscape>(find.byType(CalendarLandscape))
              .month,
          2,
        );
        expect(find.byKey(const ValueKey('selfie-day-29')), findsOneWidget);
        expect(find.byKey(const ValueKey('selfie-day-30')), findsNothing);
        Future<void> day(int i) =>
            tester.tap(find.byKey(ValueKey('selfie-day-$i')));
        await day(5);
        await day(12);
        await day(13);
        await day(14);
        expect(opens, ['our-id']);
        expect(adds, 1);
        await show(DateTime(2028, 1));
        await tester.pumpAndSettle();
        expect(
          tester
              .widget<CalendarLandscape>(find.byType(CalendarLandscape))
              .month,
          1,
        );
        await day(13);
        expect(adds, 1);
        expect(tester.takeException(), isNull);
      },
    );
  }
}
