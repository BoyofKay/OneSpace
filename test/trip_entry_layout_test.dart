import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:onespace/features/trips/journey_route.dart';
import 'package:onespace/features/trips/trip_journal.dart';
import 'package:onespace/l10n/phrases.dart';

void main() {
  const sample = <String, dynamic>{
    'title': 'The winter visit',
    'origin': 'PHL · Philadelphia',
    'destination': 'LAX · Los Angeles',
    'start_on': '2026-12-24',
    'end_on': '2027-01-02',
    'trip_type': 'round',
    'travel_mode': 'flight',
    'visibility': 'private',
  };

  testWidgets(
    'A trip opens from its route and title while its menu stays independent',
    (tester) async {
      var opened = 0;
      var menus = 0;
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: ListView(
              children: [
                TripEntry(
                  trip: sample,
                  status: 'booked',
                  onOpen: () => opened++,
                  menu: IconButton(
                    onPressed: () => menus++,
                    icon: const Icon(Icons.more_vert),
                  ),
                ),
              ],
            ),
          ),
        ),
      );
      expect(find.byType(JourneyRoute), findsOneWidget);
      for (final text in [
        'PHL',
        'Philadelphia',
        'LAX',
        'Los Angeles',
        'Booked',
        'Only me',
      ]) {
        expect(find.text(text), findsOneWidget);
      }
      final title = find.text('The winter visit');
      expect(
        tester.widget<Text>(title).style?.decoration,
        isNot(TextDecoration.lineThrough),
      );
      expect(find.textContaining('2026'), findsOneWidget);
      expect(find.textContaining('2027'), findsOneWidget);
      await tester.tap(find.byIcon(Icons.more_vert));
      expect(menus, 1);
      expect(opened, 0);
      await tester.tap(find.text('Philadelphia'));
      await tester.tap(title);
      expect(opened, 2);
      expect(menus, 1);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'Narrow Arabic view moves endpoints onto separate rows without hiding names',
    (tester) async {
      final old = OneSpacePhrases.lang;
      OneSpacePhrases.lang = 'ar';
      addTearDown(() => OneSpacePhrases.lang = old);
      await tester.binding.setSurfaceSize(const Size(320, 1000));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      await tester.pumpWidget(
        MaterialApp(
          theme: ThemeData.dark(),
          home: Scaffold(
            body: Directionality(
              textDirection: TextDirection.rtl,
              child: MediaQuery(
                data: const MediaQueryData(
                  size: Size(320, 1000),
                  textScaler: TextScaler.linear(1.65),
                ),
                child: ListView(
                  children: [
                    TripEntry(
                      trip: sample,
                      status: 'cancelled',
                      onOpen: () {},
                      menu: IconButton(
                        onPressed: () {},
                        icon: const Icon(Icons.more_vert),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      );
      expect(find.text('أنا فقط'), findsOneWidget);
      expect(find.text('من'), findsOneWidget);
      expect(find.text('إلى'), findsOneWidget);
      expect(
        tester.getTopLeft(find.text('LAX')).dy,
        greaterThan(tester.getBottomLeft(find.text('Philadelphia')).dy),
      );
      expect(find.text('Los Angeles'), findsOneWidget);
      expect(
        tester.widget<Text>(find.text('The winter visit')).style?.decoration,
        TextDecoration.lineThrough,
      );
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'One-way trips show only the supplied endpoint and departure date',
    (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: ListView(
              children: [
                JourneyMasthead(
                  menu: const Icon(Icons.more_vert),
                  overview: TripOverview(
                    trip: {...sample, 'trip_type': 'one_way', 'origin': null},
                    status: 'planning',
                  ),
                ),
              ],
            ),
          ),
        ),
      );
      expect(find.text('From'), findsNothing);
      expect(find.text('To'), findsOneWidget);
      expect(find.text('LAX'), findsOneWidget);
      expect(find.textContaining('2027'), findsNothing);
      expect(find.textContaining('2026'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );
}
