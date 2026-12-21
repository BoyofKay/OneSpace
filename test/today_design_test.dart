import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:onespace/features/spaces/today_attention_rules.dart';
import 'package:onespace/features/spaces/today_attention_section.dart';
import 'package:onespace/features/spaces/today_journal.dart';
import 'package:onespace/features/spaces/today_scope.dart';
import 'package:onespace/l10n/phrases.dart';
import 'package:onespace/theme/space_design.dart';

void main() {
  tearDown(() => OneSpacePhrases.lang = 'en');

  testWidgets(
    'Agenda pictures and confirmed visibility stay on the correct record',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(390, 802));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      final day = DateUtils.dateOnly(DateTime.now());
      String? selected;
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 18),
              child: TodayCalendarSection(
                entries: [
                  TodayCalendarEntry(
                    id: 'x',
                    title: 'Photo session',
                    date: day,
                    kind: 'event',
                  ),
                  TodayCalendarEntry(
                    id: 'x',
                    title: 'Dinner',
                    date: day,
                    kind: 'activity',
                    source: 'activity',
                    activityId: 'x',
                  ),
                ],
                locations: const {'x': 'Studio 4'},
                scopes: const {
                  (table: 'space_events', id: 'x'): TodayScope.mine,
                  (table: 'activities', id: 'x'): TodayScope.together,
                },
                onOpen: () {},
                onOpenActivity: (id) => selected = 'activity:$id',
                onOpenEvent: (id) => selected = 'event:$id',
              ),
            ),
          ),
        ),
      );
      expect(find.text('Studio 4'), findsOneWidget);
      expect(find.text('Shared'), findsOneWidget);
      expect(
        tester.widgetList<SpaceArt>(find.byType(SpaceArt)).map((e) => e.name),
        ['selfie', 'activities'],
      );
      final left = find.ancestor(
        of: find.text('Photo session'),
        matching: find.byType(InkWell),
      );
      final right = find.ancestor(
        of: find.text('Dinner'),
        matching: find.byType(InkWell),
      );
      expect(tester.getRect(left).size, tester.getRect(right).size);
      expect(tester.getRect(left).top, tester.getRect(right).top);
      await tester.tap(find.text('Studio 4'));
      expect(selected, 'event:x');
      await tester.tap(find.text('Dinner'));
      expect(selected, 'activity:x');
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'Together and apart show only current context with no header picture',
    (tester) async {
      for (final days in <int?>[null, 5, -1, 0]) {
        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: TodayConnection(
                partner: 'Maya',
                days: days,
                onConfigure: () {},
              ),
            ),
          ),
        );
        final text = days == 5
            ? '5 days until you see Maya'
            : days == 0
            ? 'You see Maya today'
            : 'Your space with Maya';
        expect(find.text(text, findRichText: true), findsOneWidget);
        expect(find.byType(Image), findsNothing);
      }
    },
  );

  testWidgets(
    'Large RTL content wraps and action and snooze stay independent',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(320, 710));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      OneSpacePhrases.lang = 'ar';
      int? snoozed;
      String? opened;
      await tester.pumpWidget(
        MaterialApp(
          theme: ThemeData(brightness: Brightness.dark),
          home: Directionality(
            textDirection: TextDirection.rtl,
            child: MediaQuery(
              data: const MediaQueryData(
                size: Size(320, 710),
                textScaler: TextScaler.linear(2),
              ),
              child: Scaffold(
                body: SingleChildScrollView(
                  padding: const EdgeInsets.symmetric(horizontal: 18),
                  child: Column(
                    children: [
                      TodayMasthead(
                        date: DateTime(2026, 12, 21),
                        greeting: 'صباح الخير، أحمد',
                      ),
                      TodayAttentionSection(
                        items: const [
                          TodayAttentionItem(
                            id: 'r',
                            activityId: '',
                            title: 'إعادة الكتب',
                            source: 'reminder',
                            kind: 'reminder',
                            priority: 'normal',
                          ),
                        ],
                        onOpenReminder: (id) => opened = id,
                        onOpen: (_) {},
                        onSnooze: (_, days) async {
                          snoozed = days;
                        },
                      ),
                      TodayLetter(sender: 'مايا', unread: 2, onOpen: () {}),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      );
      expect(find.text('صباح الخير، أحمد', findRichText: true), findsOneWidget);
      expect(find.byTooltip('تصفية اليوم'), findsNothing);
      final action = find.text('إعادة الكتب');
      await tester.ensureVisible(action);
      await tester.tap(action);
      expect(opened, 'r');
      opened = null;
      final more = find.byTooltip(tt('Snooze for me'));
      await tester.ensureVisible(more);
      await tester.tap(more);
      await tester.pumpAndSettle();
      await tester.tap(find.text(tt('Until tomorrow')));
      await tester.pumpAndSettle();
      expect(snoozed, 1);
      expect(opened, isNull);
      expect(tester.takeException(), isNull);
    },
  );
}
