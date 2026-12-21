import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:onespace/features/counters/counter_art.dart';
import 'package:onespace/features/counters/counters_screen.dart';
import 'package:onespace/features/notes/library_surfaces.dart';
import 'package:onespace/features/places/places_screen.dart';
import 'package:onespace/features/plans/checklist_art.dart';
import 'package:onespace/features/plans/plans_screen.dart';
import 'package:onespace/l10n/phrases.dart';
import 'package:onespace/theme/onespace_appearance.dart';
import 'package:onespace/theme/space_design.dart';

void main() {
  tearDown(() => OneSpacePhrases.lang = 'en');

  test('List artwork uses a trip link, then whole words, then clipboard', () {
    final linked = SharedTask.fromMap({
      'id': 'list',
      'title': 'Market shopping',
      'trip_id': 'trip',
    });
    expect(ChecklistArt.forList(linked.title, tripId: linked.tripId), 'trips');
    expect(ChecklistArt.forList('Market shopping'), 'market');
    expect(ChecklistArt.forList('Print the photo book'), 'photo');
    expect(ChecklistArt.forList('Dinner!'), 'dinner');
    expect(ChecklistArt.forList('قائمة التّسوّق'), 'market');
    expect(ChecklistArt.forList('تجهيزات للسفر'), 'trips');
    expect(ChecklistArt.forList('ترتيب الصُّوَر'), 'photo');
    expect(ChecklistArt.forList('أفلام الليلة'), 'filmnight');
    expect(ChecklistArt.forList('Before the flight'), 'trips');
    expect(ChecklistArt.forList('Striped wallpaper'), 'tasks');
    expect(ChecklistArt.forList('Marketing'), 'tasks');
    expect(ChecklistArt.forList('Sunday reset'), 'tasks');
    expect(ChecklistArt.forList(''), 'tasks');
  });

  Future<void> phone(
    WidgetTester tester,
    Widget body, {
    bool arabic = false,
  }) async {
    OneSpacePhrases.lang = arabic ? 'ar' : 'en';
    await tester.binding.setSurfaceSize(const Size(320, 810));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(
      MaterialApp(
        locale: Locale(OneSpacePhrases.lang),
        supportedLocales: const [Locale('ar'), Locale('en')],
        localizationsDelegates: GlobalMaterialLocalizations.delegates,
        theme: OneSpaceTheme.app(arabic ? Brightness.dark : Brightness.light),
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context)
              .copyWith(textScaler: TextScaler.linear(arabic ? 1.6 : 1)),
          child: child!,
        ),
        home: body,
      ),
    );
    await tester.pumpAndSettle();
  }

  for (final arabic in [false, true]) {
    final mode = arabic ? 'Arabic, 1.6x, dark' : 'English, light';
    testWidgets('Note date and menu stay on trailing edge • $mode', (
      tester,
    ) async {
      const menu = ValueKey('note-menu');
      await phone(
        tester,
        Scaffold(
          body: NotePaper(
            title: 'Test',
            body: 'Body',
            pinned: true,
            scope: 'Shared',
            updated: DateTime(2026, 12, 20),
            menu: IconButton(
              key: menu,
              onPressed: () {},
              icon: const Icon(Icons.more_vert),
            ),
            onTap: () {},
          ),
        ),
        arabic: arabic,
      );
      final button = tester.getRect(find.byKey(menu));
      expect(arabic ? button.left : 320 - button.right, closeTo(12, 0.1));
      final formattedDate = MaterialLocalizations.of(
        tester.element(find.byKey(menu)),
      ).formatMediumDate(DateTime(2026, 12, 20));
      final date = tester.getRect(find.text(formattedDate));
      expect(
        tester.widget<Text>(find.text(formattedDate)).textAlign,
        TextAlign.end,
      );
      expect(
        arabic ? date.left : date.right,
        closeTo(arabic ? button.right : button.left, 0.1),
      );
      expect(tester.takeException(), isNull);
    });

    testWidgets(
      'Regular and pinned counter times align to the trailing edge • $mode',
      (tester) async {
        final now = DateTime.now();
        final point = CounterPoint(
          id: 'a',
          title: 'A weekend away',
          date: DateTime(now.year, now.month, now.day + 3),
          row: const {'category': 'travel', 'visibility': 'private'},
        );
        await phone(
          tester,
          Scaffold(
            body: Column(
              children: [
                CounterCard(point: point, onTap: () {}),
                CounterHeroCard(point: point, onTap: () {}),
              ],
            ),
          ),
          arabic: arabic,
        );
        final duration = find.text(arabic ? '3 أيام' : '3 days');
        expect(duration, findsNWidgets(2));
        for (final i in [0, 1]) {
          final box = tester.getRect(duration.at(i));
          expect(arabic ? box.left : 320 - box.right, closeTo(14 + i, 0.1));
          expect(tester.widget<Text>(duration.at(i)).textAlign, TextAlign.end);
        }
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets('Plan a trip label fits and remains tappable • $mode', (
      tester,
    ) async {
      var taps = 0;
      await phone(
        tester,
        Scaffold(
          floatingActionButton: PlanTripAction(
            count: 12,
            onPressed: () => taps++,
          ),
        ),
        arabic: arabic,
      );
      final control = find.byWidgetPredicate((w) => w is FilledButton);
      final rect = tester.getRect(control);
      expect(rect.width, greaterThan(rect.height));
      expect(rect.width, lessThanOrEqualTo(280));
      final text = find.textContaining('12');
      expect(rect.contains(tester.getTopLeft(text)), isTrue);
      expect(rect.contains(tester.getBottomRight(text)), isTrue);
      await tester.tap(text);
      expect(taps, 1);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets(
    'A personalized icon overrides its own category. The automatic option restores the mapped drawing.',
    (tester) async {
      String chosen = '🎓';
      await phone(
        tester,
        Scaffold(
          body: StatefulBuilder(
            builder: (context, change) => CounterDatePreview(
              date: null,
              yearly: false,
              emoji: chosen,
              category: 'study',
              onEmoji: (value) => change(() => chosen = value),
              onPickDate: () {},
            ),
          ),
        ),
      );
      expect(find.text('🎓'), findsOneWidget);
      await tester.tap(find.byTooltip('Choose counter icon'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Use category artwork'));
      await tester.pumpAndSettle();
      expect(chosen, isEmpty);
      expect(tester.widget<SpaceArt>(find.byType(SpaceArt)).name, 'book');
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('The same saved icon appears on cards, details and timelines', (
    tester,
  ) async {
    final point = CountersRules.fromRow({
      'id': 'a',
      'title': 'Test',
      'on_date': '2024-01-15',
      'category': 'travel',
      'emoji': '✈️',
    }).single;
    await phone(
      tester,
      Scaffold(
        body: Column(
          children: [
            CounterCard(point: point, onTap: () {}),
            CounterHeroCard(point: point, onTap: () {}),
            CounterTimeline(points: [point], onTap: (_) {}),
            CounterArt.fromRow(point.row!, width: 36),
          ],
        ),
      ),
    );
    expect(find.text('✈️'), findsNWidgets(4));
    expect(tester.takeException(), isNull);
  });
}
