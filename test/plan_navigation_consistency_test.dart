import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:onespace/features/calendar/calendar_screen.dart';
import 'package:onespace/features/coordinate/coordinate_hub.dart';
import 'package:onespace/features/plans/plan_surfaces.dart';
import 'package:onespace/l10n/phrases.dart';
import 'package:onespace/theme/calendar_landscape.dart';
import 'package:onespace/theme/space_icon.dart';

void main() {
  setUp(() {
    final prior = OneSpacePhrases.lang;
    OneSpacePhrases.lang = 'en';
    addTearDown(() => OneSpacePhrases.lang = prior);
  });

  test('Month paging always has a valid local selection in the new month', () {
    expect(
      CalendarScreen.adjacentMonth(DateTime(2028, 1, 31), 1),
      DateTime(2028, 2, 29),
    );
    expect(
      CalendarScreen.adjacentMonth(DateTime(2027, 3, 31), -1),
      DateTime(2027, 2, 28),
    );
    expect(
      CalendarScreen.adjacentMonth(DateTime(2026, 12, 17), 1),
      DateTime(2027, 1, 17),
    );
    expect(
      CalendarScreen.adjacentMonth(DateTime(2027, 1, 17), -1),
      DateTime(2026, 12, 17),
    );
  });

  testWidgets(
    'Plan has one masthead and one calendar destination for its selected date',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(390, 932));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      Widget? opened;
      final plan = GlobalKey<CoordinateHubState>();
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: CoordinateHub(
              key: plan,
              active: false,
              refreshToken: 0,
              onOpen: (screen) => opened = screen,
            ),
          ),
        ),
      );
      expect(find.text('Plan'), findsOneWidget);
      expect(find.text('Calendar'), findsOneWidget);
      expect(find.text('New event'), findsNothing);
      expect(find.text('New to-do'), findsNothing);
      expect(find.text('View in calendar'), findsNothing);
      final initial = plan.currentState!.selected;
      for (int i = 0; i < 5; i++) {
        await tester.tap(find.byTooltip('Next week'));
        await tester.pumpAndSettle();
      }
      final chosen = plan.currentState!.selected;
      expect(chosen, DateTime(initial.year, initial.month, initial.day + 35));
      expect(
        tester.widget<CalendarLandscape>(find.byType(CalendarLandscape)).month,
        chosen.month,
      );
      await tester.ensureVisible(find.text('Calendar'));
      await tester.tap(find.text('Calendar'));
      expect((opened as CalendarScreen).initialDay, chosen);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'Status choices stay available in narrow RTL layouts at larger type',
    (tester) async {
      OneSpacePhrases.lang = 'ar';
      String? status;
      await tester.binding.setSurfaceSize(const Size(320, 900));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      await tester.pumpWidget(
        MaterialApp(
          theme: ThemeData.dark(),
          home: Scaffold(
            body: MediaQuery(
              data: const MediaQueryData(
                size: Size(320, 900),
                textScaler: TextScaler.linear(1.8),
                disableAnimations: true,
              ),
              child: Directionality(
                textDirection: TextDirection.rtl,
                child: ListView(
                  padding: const EdgeInsets.all(16),
                  children: [
                    PlanTabs(
                      options: const {
                        'open': 'مفتوحة',
                        'done': 'Completed',
                        'cancelled': 'Cancelled',
                        'all': 'All',
                      },
                      value: 'open',
                      onChanged: (value) => status = value,
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      );
      for (final label in ['مفتوحة', 'مكتملة', 'ملغاة', 'الكل']) {
        expect(find.text(label), findsOneWidget);
        expect(
          tester
              .getSize(
                find.ancestor(
                  of: find.text(label),
                  matching: find.byType(InkWell),
                ),
              )
              .height,
          greaterThanOrEqualTo(48),
        );
      }
      await tester.tap(find.text('مكتملة'));
      expect(status, 'done');
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('One floating add action can be disabled while saving', (
    tester,
  ) async {
    var count = 0;
    Widget host(bool busy) => MaterialApp(
      home: Scaffold(
        appBar: AppBar(title: const Text('Calendar')),
        floatingActionButton: PlanAddAction(
          label: 'Add event',
          onPressed: busy ? null : () => count++,
        ),
      ),
    );
    await tester.pumpWidget(host(false));
    expect(tester.getTopLeft(find.byType(PlanAddAction)).dy, greaterThan(450));
    expect(
      find.descendant(
        of: find.byType(AppBar),
        matching: find.byType(PlanAddAction),
      ),
      findsNothing,
    );
    expect(find.byTooltip('Add event'), findsOneWidget);
    final glyph = find.descendant(
      of: find.byType(PlanAddAction),
      matching: find.byType(SpaceIcon),
    );
    expect(
      tester.widget<SpaceIcon>(glyph).color,
      Theme.of(tester.element(glyph)).colorScheme.onPrimary,
    );
    await tester.tap(find.byTooltip('Add event'));
    expect(count, 1);
    await tester.pumpWidget(host(true));
    await tester.pumpAndSettle();
    final icon = find.descendant(
      of: find.byType(PlanAddAction),
      matching: find.byType(FloatingActionButton),
    );
    expect(tester.widget<FloatingActionButton>(icon).onPressed, isNull);
  });
}
