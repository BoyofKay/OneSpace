import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:onespace/features/coordinate/conversation_scroll.dart';
import 'package:onespace/features/trips/journey_sections.dart';
import 'package:onespace/features/trips/trip_journal.dart';
import 'package:onespace/l10n/phrases.dart';

void main() {
  test(
    'Only explicit reservations or confirmation numbers appear in bookings',
    () {
      const rows = <Map<String, dynamic>>[
        {'kind': 'booking', 'id': 'table'},
        {
          'kind': 'flight',
          'id': 'research',
          'source_url': 'https://example.com',
        },
        {'kind': 'stay', 'id': 'idea', 'booking_reference': '  '},
        {'kind': 'flight', 'id': 'air', 'booking_reference': 'REF'},
        {'kind': 'stay', 'id': 'hotel', 'booking_reference': 'H3'},
        {'kind': 'transport', 'id': 'train'},
        {'kind': 'activity', 'id': 'ticket', 'booking_reference': 'T2'},
        {'kind': 'booking', 'id': 'removed', 'archived_at': '2026-01-01'},
      ];
      expect(rows.where(journeyHasReservation).map((e) => e['id']), [
        'table',
        'air',
        'hotel',
        'ticket',
      ]);
      expect(rows, hasLength(8));
      for (final phase in JourneyPhase.values) {
        expect(
          phase.sections.map((s) => s.name),
          isNot(contains('conversation')),
        );
      }
    },
  );

  testWidgets(
    'A booking exposes the reference, link, and single source editor without itinerary detail',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(320, 850));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      final calls = <String>[];
      await tester.pumpWidget(
        MaterialApp(
          theme: ThemeData.dark(),
          home: Scaffold(
            body: MediaQuery(
              data: const MediaQueryData(textScaler: TextScaler.linear(1.6)),
              child: ListView(
                padding: const EdgeInsets.symmetric(horizontal: 20),
                children: [
                  JourneyReservation(
                    entry: const {
                      'title': 'Long stay',
                      'provider': 'Waterfront rooms',
                      'booking_reference': 'BOOK-102030',
                      'source_url': 'https://example.com',
                      'details': 'Arrive after lunch',
                      'local_date': '2026-06-15',
                      'estimated_cost': 190,
                    },
                    onOpen: () => calls.add('open'),
                    onLink: () => calls.add('link'),
                    onCopy: () => calls.add('copy'),
                  ),
                  const JourneyThreadHeading(personal: false),
                ],
              ),
            ),
          ),
        ),
      );
      expect(find.text('BOOK-102030'), findsOneWidget);
      expect(find.text('Conversation'), findsOneWidget);
      expect(find.text('Arrive after lunch'), findsNothing);
      expect(find.byType(JourneyDay), findsNothing);
      expect(find.byType(JourneyStop), findsNothing);
      await tester.tap(find.byTooltip(tt('Copy booking reference')));
      await tester.tap(find.byTooltip(tt('Open booking link')));
      await tester.tap(find.text('Long stay'));
      expect(calls, ['copy', 'link', 'open']);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'A conversation deep link reaches the end of a variable-height list',
    (tester) async {
      final controller = InlineThreadScroll();
      addTearDown(controller.dispose);
      expect(controller.readingLatest, isFalse);
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: ListView(
              controller: controller,
              children: [
                for (int i = 0; i < 125; i++)
                  SizedBox(
                    height: 80 + (i % 5) * 20,
                    child: Text('Message $i'),
                  ),
                const Text('Latest'),
              ],
            ),
          ),
        ),
      );
      expect(controller.readingLatest, isFalse);
      controller.showLatest();
      await tester.pumpAndSettle();
      expect(controller.readingLatest, isTrue);
      expect(find.text('Latest').hitTestable(), findsOneWidget);
      await tester.drag(find.byType(ListView), const Offset(0, 380));
      await tester.pumpAndSettle();
      expect(controller.readingLatest, isFalse);
      expect(tester.takeException(), isNull);
    },
  );
}
