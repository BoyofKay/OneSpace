import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:onespace/core/partner_clock_strip.dart';
import 'package:onespace/features/spaces/today_journal.dart';
import 'package:onespace/features/spaces/today_scope.dart';
import 'package:onespace/features/spaces/today_attention_section.dart';
import 'package:onespace/features/spaces/today_attention_rules.dart';

void main() {
  testWidgets(
    'A trip and its same-day flight share a row but other trips and dates stay separate',
    (tester) async {
      final day = DateUtils.dateOnly(DateTime.now());
      final next = DateUtils.addDaysToDate(day, 1);
      String? opened;
      TodayCalendarEntry event(
        String id,
        String label,
        String kind,
        DateTime when,
      ) => TodayCalendarEntry(
        title: label,
        tripId: id,
        source: kind,
        kind: kind,
        date: when,
      );
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: TodayCalendarSection(
              entries: [
                event('a', 'PHL → LAX', 'trip_item', day),
                event('a', 'Weekend getaway', 'trip', day),
                event('b', 'Other trip', 'trip_item', day),
                event('a', 'Train', 'trip_item', next),
              ],
              onOpen: () {},
              onOpenTrip: (id) => opened = id,
            ),
          ),
        ),
      );
      final main = find.ancestor(
        of: find.text('Weekend getaway'),
        matching: find.byType(InkWell),
      );
      expect(main, findsOneWidget);
      expect(
        find.descendant(of: main, matching: find.text('PHL → LAX')),
        findsOneWidget,
      );
      expect(find.text('Train'), findsNothing);
      expect(
        tester.widget<Text>(find.text('PHL → LAX')).textDirection,
        TextDirection.ltr,
      );
      await tester.tap(find.text('PHL → LAX'));
      expect(opened, 'a');
      await tester.tap(find.text('Other trip'));
      expect(opened, 'b');
      await tester.tap(find.textContaining('Show all'));
      await tester.pumpAndSettle();
      expect(
        find.descendant(of: main, matching: find.text('Train')),
        findsNothing,
      );
      await tester.tap(find.text('Train'));
      expect(opened, 'a');
    },
  );

  testWidgets('Empty Up next only offers one calendar link', (tester) async {
    int taps = 0;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: TodayCalendarSection(entries: const [], onOpen: () => taps++),
        ),
      ),
    );
    expect(find.byTooltip('Open shared calendar'), findsNothing);
    await tester.tap(find.textContaining('Open calendar'));
    expect(taps, 1);
  });

  testWidgets('Today routes events and tasks and isolates calendar times', (
    tester,
  ) async {
    final now = DateUtils.dateOnly(DateTime.now());
    String? selected;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: TodayCalendarSection(
            entries: [
              TodayCalendarEntry(
                id: '1',
                title: 'Call',
                date: now,
                kind: 'event',
              ),
              TodayCalendarEntry(
                id: '1',
                title: 'Buy milk',
                date: now,
                kind: 'todo',
                source: 'todo',
              ),
              TodayCalendarEntry(
                id: '2',
                title: 'Coffee',
                date: now,
                kind: 'event',
              ),
            ],
            times: {
              '1': now.add(const Duration(hours: 10)),
              '2': now.add(const Duration(hours: 12)),
            },
            onOpen: () {},
            onOpenEvent: (id) => selected = 'event$id',
            onOpenTask: (id) => selected = 'task$id',
          ),
        ),
      ),
    );
    expect(find.text('Coffee'), findsNothing);
    expect(find.text('Today'), findsOneWidget);
    await tester.tap(find.text('Buy milk'));
    expect(selected, 'task1');
    await tester.tap(find.text('Call'));
    expect(selected, 'event1');
    await tester.tap(find.textContaining('Show all'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Coffee'));
    expect(selected, 'event2');
  });
  testWidgets('Today only shows shared cities and supports scope change', (
    tester,
  ) async {
    TodayScope? selected;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Column(
            children: [
              TodayMasthead(
                date: DateTime(2026, 12, 19),
                compact: true,
                greeting: 'Good evening, Ahmed',
                scope: TodayScope.all,
                onChanged: (value) => selected = value,
              ),
              const PartnerClockStrip(
                members: [
                  {
                    'is_me': true,
                    'name': 'Me',
                    'city_weather_shared': true,
                    'city_name': 'Riyadh, SA',
                  },
                  {'is_me': false, 'name': 'You', 'city_name': 'Hidden'},
                ],
                relationshipMode: 'apart_different_tz',
              ),
            ],
          ),
        ),
      ),
    );
    expect(find.text('Riyadh'), findsOneWidget);
    expect(find.textContaining('Hidden'), findsNothing);
    await tester.tap(find.byTooltip('Filter Today'));
    await tester.pumpAndSettle();
    await tester.tap(
      find.widgetWithText(CheckedPopupMenuItem<TodayScope>, 'My space'),
    );
    await tester.pumpAndSettle();
    expect(selected, TodayScope.mine);
    await tester.pumpWidget(const SizedBox());
  });
}
