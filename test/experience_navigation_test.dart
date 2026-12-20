import 'dart:ui' show DisplayFeature, DisplayFeatureState, DisplayFeatureType;

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:onespace/core/current_space_cache.dart';
import 'package:onespace/core/account_content_scope.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:onespace/features/checkins/checkins_screen.dart';
import 'package:onespace/features/connect/couple_letters_screen.dart';
import 'package:onespace/features/coordinate/coordinate_hub.dart';
import 'package:onespace/features/hubs/experience.dart';
import 'package:onespace/features/hubs/section_hubs.dart';
import 'package:onespace/features/quick_add/quick_add_sheet.dart';
import 'package:onespace/features/remember/remember_rules.dart';
import 'package:onespace/features/remember/remember_screen.dart';
import 'package:onespace/l10n/phrases.dart';
import 'package:onespace/theme/onespace_appearance.dart';

void main() {
  tearDown(() {
    CurrentSpaceCache.paired.value = null;
    OneSpacePhrases.lang = 'en';
  });

  test('four destinations keep their stack slots and usage keys', () {
    expect(HomeDestination.values.map((d) => d.title), [
      'Today',
      'Plan',
      'Connect',
      'Library',
    ]);
    expect(HomeDestination.values.map((d) => d.slot), [0, 2, 3, 1]);
    expect(HomeDestination.values.map((d) => d.event), [
      'today',
      'coordinate',
      'connect',
      'remember',
    ]);
    OneSpacePhrases.lang = 'ar';
    for (final d in HomeDestination.values) {
      expect(tt(d.title), isNot(d.title));
    }
  });

  test('quick add promotes relevant drafts, never removes a draft', () {
    for (final destination in HomeDestination.values) {
      final kinds = quickAddChoices(destination);
      expect(kinds, unorderedEquals(QuickAddKind.values));
    }
    expect(quickAddChoices(HomeDestination.plan).first, QuickAddKind.event);
    expect(quickAddChoices(HomeDestination.library).first, QuickAddKind.note);
    expect(quickAddChoices(HomeDestination.connect).take(2), [
      QuickAddKind.feeling,
      QuickAddKind.letter,
    ]);
  });

  testWidgets(
    'fresh look preserves saved palettes, patterns and seasonal choices',
    (tester) async {
      final appearance = OneSpaceAppearance.instance;
      SharedPreferences.setMockInitialValues({});
      await appearance.load();
      expect(appearance.darkLook.palette, OneSpacePalette.midnightBlue);
      expect(appearance.lightLook.palette, OneSpacePalette.skyBlue);
      expect(appearance.darkLook.background, BackgroundStyle.stars);
      expect(appearance.lightLook.background, BackgroundStyle.waves);
      expect(appearance.season, SeasonChoice.off);
      SharedPreferences.setMockInitialValues({
        'appearance.palette.v1': 'desertSand',
        'appearance.background.v1': 'pattern',
        'appearance.season.v1': 'automatic',
        'appearance.mode.v1': 'dark',
      });
      await appearance.load();
      expect(appearance.lightLook.palette, OneSpacePalette.desertSand);
      expect(appearance.lightLook.background, BackgroundStyle.pattern);
      expect(appearance.season, SeasonChoice.automatic);
      expect(appearance.mode, ThemeMode.light);
    },
  );

  test('solo creation stays personal and pairing changes fail closed', () {
    const solo = AccountContentScope(
      accountOwned: true,
      privateSpaceId: 'me',
      sharedSpaceId: null,
      memberSpaceId: 'space',
    );
    const paired = AccountContentScope(
      accountOwned: true,
      privateSpaceId: 'me',
      sharedSpaceId: 'space',
      memberSpaceId: 'space',
    );
    expect(quickAddEditorSpace(solo, membershipId: 'space'), isEmpty);
    expect(quickAddEditorSpace(paired, membershipId: 'space'), 'space');
    expect(
      () => quickAddEditorSpace(paired, membershipId: 'different'),
      throwsStateError,
    );
    expect(() => quickAddEditorSpace(solo, membershipId: ''), throwsStateError);
  });

  test('event previews preserve source identity and supplied visibility', () {
    final entries = RememberRules.upcomingEvents([
      {
        'title': 'A',
        'visibility': 'private',
        'id': 'a',
        'event_date': '2026-12-20',
      },
      {
        'title': 'B',
        'visibility': 'shared',
        'id': 'b',
        'event_date': '2026-12-21',
      },
      {'title': 'C', 'id': 'c', 'event_date': '2026-12-22'},
    ], DateTime(2026, 12, 19));
    expect(entries.map((e) => e.id), ['a', 'b', 'c']);
    expect(entries.map((e) => e.visibility), ['private', 'shared', null]);
  });

  testWidgets('phone stacks, tablet splits, RTL fold avoids hinge', (
    tester,
  ) async {
    const a = Key('lead');
    const b = Key('support');
    Future<void> layout(double width, {bool fold = false}) async {
      await tester.binding.setSurfaceSize(Size(width, 800));
      await tester.pumpWidget(
        MaterialApp(
          home: Directionality(
            textDirection: fold ? TextDirection.rtl : TextDirection.ltr,
            child: HomeFold(
              startWidth: fold ? 360 : 0,
              gap: fold ? 20 : 0,
              child: const Padding(
                padding: EdgeInsets.all(16),
                child: HomePanes(
                  lead: SizedBox(key: a, height: 80),
                  support: SizedBox(key: b, height: 60),
                ),
              ),
            ),
          ),
        ),
      );
    }

    addTearDown(() => tester.binding.setSurfaceSize(null));
    await layout(340);
    expect(tester.getTopLeft(find.byKey(b)).dy, greaterThan(80));
    await layout(850);
    expect(tester.getTopLeft(find.byKey(b)).dx, greaterThan(400));
    const hinge = Rect.fromLTWH(380, 0, 20, 800);
    expect(
      HomeFold.verticalHinge(
        const MediaQueryData(
          size: Size(760, 800),
          displayFeatures: [
            DisplayFeature(
              bounds: hinge,
              type: DisplayFeatureType.hinge,
              state: DisplayFeatureState.postureFlat,
            ),
          ],
        ),
      ),
      hinge,
    );
    await layout(760, fold: true);
    expect(tester.getRect(find.byKey(a)).left, greaterThan(hinge.right));
    expect(tester.getRect(find.byKey(b)).right, lessThan(hinge.left));
  });

  testWidgets('small dark Arabic sheet scrolls at double text size', (
    tester,
  ) async {
    OneSpacePhrases.lang = 'ar';
    await tester.binding.setSurfaceSize(const Size(320, 480));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(
      MaterialApp(
        theme: OneSpaceTheme.build(
          palette: OneSpacePalette.oneSpaceIndigo,
          brightness: Brightness.dark,
        ),
        home: const Scaffold(
          body: Directionality(
            textDirection: TextDirection.rtl,
            child: MediaQuery(
              data: MediaQueryData(
                size: Size(320, 480),
                textScaler: TextScaler.linear(2),
              ),
              child: QuickAddSheet(destination: HomeDestination.connect),
            ),
          ),
        ),
      ),
    );
    for (final kind in QuickAddKind.values) {
      expect(tt(kind.label), isNot(kind.label));
      expect(find.byKey(ValueKey(kind)), findsOneWidget);
    }
    await tester.ensureVisible(find.byKey(const ValueKey(QuickAddKind.memory)));
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'Connect opens the exact pending request, solo sees no partner data',
    (tester) async {
      Widget? opened;
      CurrentSpaceCache.paired.value = true;
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SectionHub(
              summary: (unread: 2, requestId: 'pending-1'),
              onOpen: (page) => opened = page,
            ),
          ),
        ),
      );
      expect(find.text('2 unread'), findsOneWidget);
      expect(find.text('Letters'), findsOneWidget);
      expect(find.text('Write a letter'), findsNothing);
      expect(find.text('Log a feeling'), findsNothing);
      await tester.tap(find.text('Letters'));
      expect(opened, isA<CoupleLettersScreen>());
      await tester.tap(find.text('Respond'));
      expect((opened as CheckinsScreen).initialRequestId, 'pending-1');
      CurrentSpaceCache.paired.value = false;
      await tester.pump();
      expect(find.text('Respond'), findsNothing);
      expect(find.text('2 unread'), findsNothing);
      expect(find.text('Private drafts'), findsOneWidget);
      expect(find.text('Letters'), findsOneWidget);
      await tester.tap(find.text('Letters'));
      expect(opened, isA<CoupleLettersScreen>());
      for (var value = 1; value <= 5; value++) {
        expect(find.byKey(Key('mood-$value')), findsOneWidget);
      }
    },
  );

  testWidgets('Central + keeps the feeling, letter and story actions', (
    tester,
  ) async {
    for (final kind in [
      QuickAddKind.feeling,
      QuickAddKind.letter,
      QuickAddKind.memory,
    ]) {
      QuickAddKind? selected;
      final tab = kind == QuickAddKind.memory
          ? HomeDestination.library
          : HomeDestination.connect;
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Builder(
              builder: (context) => TextButton(
                onPressed: () async {
                  selected = await showModalBottomSheet<QuickAddKind>(
                    context: context,
                    isScrollControlled: true,
                    builder: (context) => QuickAddSheet(destination: tab),
                  );
                },
                child: const Text('Open'),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('Open'));
      await tester.pumpAndSettle();
      final tile = find.byKey(ValueKey(kind));
      expect(tile, findsOneWidget);
      await tester.ensureVisible(tile);
      await tester.tap(tile);
      await tester.pumpAndSettle();
      expect(selected, kind);
    }
  });

  testWidgets('Plan and Library tools remain usable without preview data', (
    tester,
  ) async {
    Widget? opened;
    void open(Widget page) => opened = page;
    Future<void> expectRoutes(Widget hub, Map<String, String> routes) async {
      await tester.pumpWidget(MaterialApp(home: Scaffold(body: hub)));
      for (final route in routes.entries) {
        final label = find.text(route.key);
        await tester.ensureVisible(label);
        await tester.tap(label);
        expect(opened.runtimeType.toString(), route.value);
      }
    }

    await expectRoutes(
      CoordinateHub(active: false, refreshToken: 0, onOpen: open),
      {
        'Calendar': 'CalendarScreen',
        'To-do lists': 'PlansScreen',
        'Reminders': 'RemindersScreen',
        'Activities': 'CoordinateScreen',
        'Trips': 'TripsScreen',
        'Occasions': 'OccasionsScreen',
      },
    );
    await expectRoutes(
      RememberScreen(active: false, refreshToken: 0, onOpen: open),
      {
        'Notes': 'NotesScreen',
        'Memories': 'MemoriesScreen',
        'Contact cards': 'ContactCardsScreen',
        'Our places': 'PlacesScreen',
        'Counters': 'CountersScreen',
        'Items to sort': 'ItemsToSortScreen',
      },
    );
  });
}
