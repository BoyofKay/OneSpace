import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:onespace/features/connect/connect_surfaces.dart';
import 'package:onespace/features/connect/gesture_experience.dart';
import 'package:onespace/l10n/phrases.dart';
import 'package:onespace/theme/space_design.dart';

void main() {
  tearDown(() => OneSpacePhrases.lang = 'en');

  test('the presentation for a gesture follows its stored type', () {
    expect(gestureArtwork('hug'), 'hug');
    expect(gestureArtwork('kiss'), 'kiss');
    expect(gestureArtwork('morning'), 'morning');
    expect(gestureArtwork('goodnight'), 'night');
    expect(gestureArtwork('call_me'), 'call');
    expect(gestureArtwork('safe_travels'), 'plane');
    expect(gestureArtwork(null), 'heart');
  });

  for (final ar in [false, true]) {
    testWidgets(
      'Connect artwork, filters and a compact heading fit at 320px RTL=$ar',
      (tester) async {
        await tester.binding.setSurfaceSize(const Size(320, 760));
        addTearDown(() => tester.binding.setSurfaceSize(null));
        OneSpacePhrases.lang = ar ? 'ar' : 'en';
        var chosen = 0;
        await tester.pumpWidget(
          MaterialApp(
            theme: ar ? ThemeData.dark() : ThemeData.light(),
            home: MediaQuery(
              data: const MediaQueryData(
                size: Size(320, 760),
                disableAnimations: true,
                textScaler: TextScaler.linear(1.8),
              ),
              child: Directionality(
                textDirection: ar ? TextDirection.rtl : TextDirection.ltr,
                child: Builder(
                  builder: (context) => SpacePaper(
                    'connect',
                    child: Scaffold(
                      appBar: connectBar(
                        context,
                        tt('Feelings journal'),
                        'feelings',
                        actions: [
                          IconButton(
                            onPressed: () {},
                            icon: const Icon(Icons.more_horiz),
                          ),
                        ],
                      ),
                      body: ListView(
                        padding: const EdgeInsets.all(16),
                        children: [
                          MoodFaces(
                            selected: 3,
                            counts: const [1, 2, 3, 4, 5],
                            onChanged: (i) => chosen = i,
                          ),
                          ConnectShelf(
                            children: [
                              for (final kind in ['morning', 'goodnight'])
                                ConnectTile(
                                  title: tt(GestureTheme.forKind(kind).title),
                                  symbol: SpaceArt(
                                    gestureArtwork(kind),
                                    width: 63,
                                  ),
                                  accent: rose,
                                ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        expect(find.text('3'), findsOneWidget);
        await tester.tap(find.byKey(const Key('mood-4')));
        expect(chosen, 4);
        final drawings = tester
            .widgetList<SpaceArt>(find.byType(SpaceArt))
            .map((w) => w.name);
        expect(
          drawings,
          containsAll(['very-low', 'low', 'okay', 'good', 'great']),
        );
        expect(tester.takeException(), isNull);
      },
    );
  }
}
