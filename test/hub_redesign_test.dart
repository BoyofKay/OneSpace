import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:onespace/core/current_space_cache.dart';
import 'package:onespace/features/checkins/checkins_screen.dart';
import 'package:onespace/features/coordinate/coordinate_hub.dart';
import 'package:onespace/features/hubs/feature_tiles.dart';
import 'package:onespace/features/hubs/section_hubs.dart';
import 'package:onespace/features/remember/remember_screen.dart';
import 'package:onespace/l10n/phrases.dart';
import 'package:onespace/theme/space_design.dart';

Widget _host(Widget page, {bool rtl = false}) => MaterialApp(
  theme: rtl ? ThemeData.dark() : ThemeData.light(),
  home: MediaQuery(
    data: MediaQueryData(
      size: Size(rtl ? 320 : 390, 900),
      textScaler: TextScaler.linear(rtl ? 1.8 : 1),
      disableAnimations: true,
    ),
    child: Directionality(
      textDirection: rtl ? TextDirection.rtl : TextDirection.ltr,
      child: Scaffold(body: page),
    ),
  ),
);

void main() {
  setUp(() {
    OneSpacePhrases.lang = 'en';
    addTearDown(() {
      CurrentSpaceCache.paired.value = null;
      OneSpacePhrases.lang = 'en';
    });
  });

  testWidgets('Connect keeps journal and daily check-ins separate', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(390, 900));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    Widget? opened;
    CurrentSpaceCache.paired.value = true;
    await tester.pumpWidget(
      _host(
        SectionHub(
          summary: (unread: 1, requestId: null),
          onOpen: (page) => opened = page,
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('A little love'), findsOneWidget);
    await tester.tap(find.text('Journal'));
    expect((opened as CheckinsScreen).journal, isTrue);
    await tester.ensureVisible(find.text('Daily check-ins'));
    await tester.tap(find.text('Daily check-ins'));
    expect((opened as CheckinsScreen).journal, isFalse);

    CurrentSpaceCache.paired.value = false;
    await tester.pumpAndSettle();
    expect(find.text('Daily check-ins'), findsNothing);
    expect(find.text('A little love'), findsNothing);
    expect(find.text('1 unread'), findsNothing);
    expect(find.text('Private drafts'), findsOneWidget);
    expect(find.text('Journal'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  for (final rtl in [false, true]) {
    testWidgets(
      'Plan and Library use the approved artwork and stay readable in ${rtl ? 'large dark RTL' : 'light LTR'}',
      (tester) async {
        OneSpacePhrases.lang = rtl ? 'ar' : 'en';
        await tester.binding.setSurfaceSize(Size(rtl ? 320 : 390, 900));
        addTearDown(() => tester.binding.setSurfaceSize(null));
        void open(Widget page) {}
        for (final (page, tab, art) in [
          (
            CoordinateHub(active: false, refreshToken: 0, onOpen: open),
            'plan',
            ['event', 'tasks', 'reminders', 'activities', 'trips', 'occasions'],
          ),
          (
            RememberScreen(active: false, refreshToken: 0, onOpen: open),
            'library',
            ['memories', 'notes', 'places', 'contacts', 'counters', 'inbox'],
          ),
        ]) {
          await tester.pumpWidget(_host(page, rtl: rtl));
          await tester.pumpAndSettle();
          expect(
            tester.widget<SpacePaper>(find.byType(SpacePaper)).pillar,
            tab,
          );
          final tiles = find.descendant(
            of: find.byType(HubTiles),
            matching: find.byType(SpaceArt),
          );
          expect(
            tester.widgetList<SpaceArt>(tiles).map((a) => a.name),
            orderedEquals(art),
          );
          if (!rtl) {
            final columns = tab == 'plan' ? 2 : 3;
            final first = tester.getTopLeft(tiles.first).dy;
            for (var i = 1; i < columns; i++) {
              expect(tester.getTopLeft(tiles.at(i)).dy, first);
            }
            expect(tester.getTopLeft(tiles.at(columns)).dy, greaterThan(first));
          }
          await tester.ensureVisible(tiles.last);
          await tester.pumpAndSettle();
          expect(tester.takeException(), isNull);
        }
      },
    );
  }
}
