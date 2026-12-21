import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:onespace/features/coordinate/conversation_surfaces.dart';
import 'package:onespace/features/trips/journey_sections.dart';
import 'package:onespace/features/trips/trip_journal.dart';
import 'package:onespace/l10n/phrases.dart';

void main() {
  const trip = {'start_on': '2026-12-30', 'end_on': '2027-01-02'};

  test(
    'Travel day phases change at local midnight, including year boundaries',
    () {
      for (final (day, phase) in [
        (DateTime(2026, 12, 29, 23, 59), JourneyPhase.preparing),
        (DateTime(2026, 12, 30), JourneyPhase.departure),
        (DateTime(2027, 1, 1, 12), JourneyPhase.away),
        (DateTime(2027, 1, 2, 23, 59), JourneyPhase.returning),
        (DateTime(2027, 1, 3), JourneyPhase.past),
      ]) {
        expect(JourneyPhase.forTrip(trip, day), phase);
      }
      expect(JourneyPhase.forTrip({}, DateTime(2026)), JourneyPhase.preparing);
      expect(
        JourneyPhase.forTrip({
          ...trip,
          'status': 'cancelled',
        }, DateTime(2026, 12, 30)),
        JourneyPhase.past,
      );
      expect(
        JourneyPhase.forTrip({
          ...trip,
          'archived_at': 'removed',
        }, DateTime(2026, 12, 30)),
        JourneyPhase.past,
      );
      expect(
        JourneyPhase.forTrip({
          ...trip,
          'trip_type': 'one_way',
        }, DateTime(2027, 1, 2)),
        JourneyPhase.past,
      );
      expect(
        JourneyPhase.forTrip({
          ...trip,
          'end_on': '2026-12-30',
        }, DateTime(2026, 12, 30)),
        JourneyPhase.sameDay,
      );
    },
  );

  test(
    'Every phase keeps each destination once and preserves the core sequence',
    () {
      for (final phase in JourneyPhase.values) {
        final order = phase.sections;
        final itinerary = order.indexOf(JourneySection.itinerary);
        expect(order, unorderedEquals(JourneySection.values));
        expect(order[itinerary + 1], JourneySection.documents);
        expect(order[itinerary + 2], JourneySection.plans);
      }
      expect(JourneyPhase.preparing.sections.first, JourneySection.itinerary);
      expect(JourneyPhase.departure.sections.first, JourneySection.bookings);
      expect(JourneyPhase.departure.initialSection, JourneySection.documents);
      expect(JourneyPhase.away.sections.first, JourneySection.places);
      expect(JourneyPhase.returning.initialSection, JourneySection.documents);
      expect(JourneyPhase.sameDay.initialSection, JourneySection.documents);
    },
  );

  test('Return documents move ahead of older files without surfacing removed files', () {
    final docs = [
      {'id': 'receipt'},
      {'id': 'old', 'item_id': 'out'},
      {'id': 'cancelled', 'item_id': 'unused'},
      {'id': 'removed', 'item_id': 'back', 'archived_at': '2026-12-25'},
      {'id': 'boarding', 'item_id': 'back'},
      {'id': 'ticket', 'item_id': 'back'},
    ];
    List<Object?> ordered(bool showRemoved) => journeyDocuments(
      documents: docs,
      stops: [
        {'id': 'out', 'local_date': '2026-12-30'},
        {
          'id': 'unused',
          'local_date': '2027-01-02',
          'archived_at': '2026-12-25',
        },
        {'id': 'back', 'local_date': '2027-01-01', 'end_date': '2027-01-02'},
      ],
      now: DateTime(2027, 1, 2, 12),
      showRemoved: showRemoved,
    ).map((row) => row['id']).toList();
    const expected = ['boarding', 'ticket', 'receipt', 'old', 'cancelled'];
    expect(ordered(false), expected);
    expect(ordered(true), [...expected, 'removed']);
    expect(docs.first['id'], 'receipt');
  });

  testWidgets(
    'Trip plans stay switchable and notes are inline at large Arabic text sizes',
    (tester) async {
      final old = OneSpacePhrases.lang;
      OneSpacePhrases.lang = 'ar';
      addTearDown(() => OneSpacePhrases.lang = old);
      await tester.binding.setSurfaceSize(const Size(320, 1100));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      JourneySection? selection;
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: MediaQuery(
              data: const MediaQueryData(
                size: Size(320, 1100),
                textScaler: TextScaler.linear(1.8),
              ),
              child: Directionality(
                textDirection: TextDirection.rtl,
                child: ListView(
                  padding: const EdgeInsets.symmetric(horizontal: 20),
                  children: [
                    JourneyTabs(
                      phase: JourneyPhase.away,
                      selected: JourneySection.itinerary,
                      itineraryCount: 15,
                      onChanged: (tab) => selection = tab,
                    ),
                    const JourneyThreadHeading(personal: true),
                  ],
                ),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('مستندات السفر'));
      expect(selection, JourneySection.documents);
      await tester.tap(find.text('خطط الرحلة'));
      expect(selection, JourneySection.plans);
      final notes = find.text('ملاحظاتي عن الرحلة');
      expect(notes, findsOneWidget);
      expect(
        find.descendant(of: find.byType(JourneyTabs), matching: notes),
        findsNothing,
      );
      expect(
        tester.getTopLeft(notes).dy,
        greaterThanOrEqualTo(tester.getBottomLeft(find.byType(JourneyTabs)).dy),
      );
      await tester.tap(notes);
      expect(selection, JourneySection.plans);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'Trip bubbles restrict retraction to the author and retain original text',
    (tester) async {
      var retracted = 0;
      ConversationBubble bubble(String sender) => ConversationBubble(
        author: sender,
        me: 'me',
        memberNames: const {'me': 'Lena B', 'other': 'Joe A'},
        body: sender == 'me' ? 'Our trip' : 'Meet me outside',
        createdAt: '2026-12-24T17:23:00Z',
        onRetract: () => retracted++,
      );
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Column(children: [bubble('me'), bubble('other')]),
          ),
        ),
      );
      expect(find.text('LB'), findsOneWidget);
      expect(find.text('JA'), findsOneWidget);
      await tester.longPress(find.text('Meet me outside'));
      await tester.pumpAndSettle();
      expect(find.text('Copy message'), findsOneWidget);
      expect(find.text('Retract my message'), findsNothing);
      Navigator.of(tester.element(find.text('Copy message'))).pop();
      await tester.pumpAndSettle();
      await tester.longPress(find.text('Our trip'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Retract my message'));
      await tester.pumpAndSettle();
      expect(retracted, 1);
    },
  );

  testWidgets('Activity reply gestures and quotes still work', (tester) async {
    var replies = 0;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: ConversationBubble(
            author: 'other',
            me: 'me',
            memberNames: null,
            body: 'Friday!',
            createdAt: null,
            target: 'Visit',
            replyQuote: 'When?',
            onReply: () => replies++,
          ),
        ),
      ),
    );
    expect(find.text('When?'), findsOneWidget);
    expect(find.textContaining('Visit'), findsOneWidget);
    await tester.tap(find.text('Friday!'));
    expect(replies, 1);
    await tester.longPress(find.text('Friday!'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Reply'));
    await tester.pumpAndSettle();
    expect(replies, 2);
  });

  testWidgets(
    'Pinned composer clears the FAB and stays usable on a short screen',
    (tester) async {
      final controller = TextEditingController();
      addTearDown(controller.dispose);
      var sent = '';
      var added = 0;
      await tester.binding.setSurfaceSize(const Size(320, 265));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: ConversationBody(
              onAdd: () => added++,
              content: const SizedBox(),
              composer: ConversationComposer(
                spaceId: null,
                controller: controller,
                maxLength: 3000,
                hint: 'Add my note',
                onSend: () => sent = controller.text,
              ),
            ),
          ),
        ),
      );
      final fab = find.byType(FloatingActionButton);
      final input = find.byType(TextField);
      expect(
        tester.getBottomLeft(fab).dy,
        lessThan(tester.getTopLeft(input).dy),
      );
      await tester.tap(fab);
      expect(added, 1);
      await tester.enterText(input, 'Look for the blue door');
      await tester.pump();
      await tester.tap(find.byTooltip('Send message'));
      expect(sent, 'Look for the blue door');
      tester.view.viewInsets = FakeViewPadding(
        bottom: 110 * tester.view.devicePixelRatio,
      );
      addTearDown(tester.view.resetViewInsets);
      await tester.pump();
      expect(fab, findsNothing);
      expect(input, findsOneWidget);
      expect(find.byTooltip('Record voice message'), findsNothing);
      expect(tester.getBottomLeft(input).dy, lessThanOrEqualTo(155));
      expect(tester.takeException(), isNull);
    },
  );
}
