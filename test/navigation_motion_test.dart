import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:onespace/features/hubs/experience.dart';
import 'package:onespace/features/hubs/illustrated_hub.dart';
import 'package:onespace/features/quick_add/quick_add_sheet.dart';
import 'package:onespace/l10n/phrases.dart';
import 'package:onespace/theme/editor_art.dart';

void main() {
  tearDown(() => OneSpacePhrases.lang = 'en');

  testWidgets(
    'Rapid switches keep one selected tab and do not move the create target',
    (tester) async {
      final selected = ValueNotifier(HomeDestination.today);
      addTearDown(selected.dispose);
      var opened = 0;
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            bottomNavigationBar: ValueListenableBuilder(
              valueListenable: selected,
              builder: (context, value, _) => HomeDock(
                current: value,
                create: CreateMark(onPressed: () => opened++),
                onSelect: (next) => selected.value = next,
              ),
            ),
          ),
        ),
      );
      final add = find.byKey(const Key('globalQuickAdd'));
      final location = tester.getCenter(add);
      for (final tab in [
        HomeDestination.plan,
        HomeDestination.connect,
        HomeDestination.today,
        HomeDestination.library,
      ]) {
        await tester.tap(find.byKey(ValueKey(tab)));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 62));
        expect(selected.value, tab);
        expect(
          find.byWidgetPredicate((w) => w is DestinationGlyph && w.active),
          findsOneWidget,
        );
        expect(tester.getCenter(add), location);
        expect(
          tester.getSemantics(find.bySemanticsLabel(tab.title)),
          isSemantics(isButton: true, isSelected: true, hasTapAction: true),
        );
      }
      await tester.pumpAndSettle();
      final pointer = await tester.startGesture(location);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 84));
      expect(tester.getCenter(add), location);
      await pointer.cancel();
      await tester.pumpAndSettle();
      expect(opened, 0);
      await tester.tap(add);
      await tester.pumpAndSettle();
      expect(opened, 1);
      expect(tester.binding.hasScheduledFrame, isFalse);
    },
  );
  testWidgets('Dock responds to accessibility preferences even mid-selection', (
    tester,
  ) async {
    Future<void> show(HomeDestination selected, MediaQueryData query) =>
        tester.pumpWidget(
          MaterialApp(
            home: MediaQuery(
              data: query,
              child: Scaffold(
                bottomNavigationBar: HomeDock(
                  current: selected,
                  create: null,
                  onSelect: (_) {},
                ),
              ),
            ),
          ),
        );
    const query = MediaQueryData();
    await show(HomeDestination.today, query);
    await show(HomeDestination.connect, query);
    await tester.pump(const Duration(milliseconds: 72));
    expect(tester.binding.hasScheduledFrame, isTrue);
    for (final preference in [
      query.copyWith(accessibleNavigation: true),
      query.copyWith(disableAnimations: true),
      query.copyWith(highContrast: true),
    ]) {
      for (final tab in HomeDestination.values) {
        await show(tab, preference);
        await tester.pump();
        expect(tester.binding.hasScheduledFrame, isFalse);
        expect(
          tester.getSemantics(find.bySemanticsLabel(tab.title)),
          isSemantics(isSelected: true),
        );
      }
    }
  });

  testWidgets(
    'Large Arabic navigation labels have the whole width, and actions stay reachable',
    (tester) async {
      OneSpacePhrases.lang = 'ar';
      await tester.binding.setSurfaceSize(const Size(320, 710));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      for (final tab in HomeDestination.values) {
        await tester.pumpWidget(
          MaterialApp(
            home: MediaQuery(
              data: const MediaQueryData(
                textScaler: TextScaler.linear(2),
                accessibleNavigation: true,
              ),
              child: Directionality(
                textDirection: TextDirection.rtl,
                child: Scaffold(
                  bottomNavigationBar: HomeDock(
                    current: tab,
                    create: CreateMark(onPressed: () {}),
                    onSelect: (_) {},
                  ),
                ),
              ),
            ),
          ),
        );
        expect(find.text(tt(tab.title)), findsOneWidget);
        for (final dest in HomeDestination.values) {
          final size = tester.getSize(find.byKey(ValueKey(dest)));
          expect(size.shortestSide, greaterThanOrEqualTo(48));
          expect(find.bySemanticsLabel(tt(dest.title)), findsOneWidget);
        }
        expect(
          tester.getCenter(find.byKey(const Key('globalQuickAdd'))).dx,
          closeTo(160, 1),
        );
        expect(tester.takeException(), isNull);
      }
    },
  );

  testWidgets(
    'Quick add shares each row height, keeps labels clear, and stops on request',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(374, 800));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      Future<void> show(HomeDestination tab, MediaQueryData query) =>
          tester.pumpWidget(
            MaterialApp(
              home: MediaQuery(
                data: query,
                child: Scaffold(body: QuickAddSheet(destination: tab)),
              ),
            ),
          );
      const query = MediaQueryData();
      await show(HomeDestination.plan, query);
      await tester.pump(const Duration(milliseconds: 100));
      expect(tester.binding.hasScheduledFrame, isTrue);
      final first = find.byKey(const ValueKey(QuickAddKind.event));
      expect(
        tester.getSemantics(find.bySemanticsLabel('Event')),
        isSemantics(isButton: true, hasTapAction: true),
      );
      final art = find.descendant(of: first, matching: find.byType(EditorArt));
      expect(
        tester.widget<EditorArt>(art).symbol,
        Icons.edit_calendar_outlined,
      );
      expect(
        tester.getRect(art).bottom,
        lessThanOrEqualTo(tester.getRect(find.text('Event')).top + .1),
      );
      for (final tab in HomeDestination.values) {
        await show(tab, query.copyWith(disableAnimations: true));
        await tester.pump();
        expect(tester.binding.hasScheduledFrame, isFalse);
        final options = quickAddChoices(tab);
        final expected = switch (tab) {
          HomeDestination.today => [
            Icons.alarm_rounded,
            Icons.checklist_rounded,
          ],
          HomeDestination.plan => [
            Icons.edit_calendar_outlined,
            Icons.checklist_rounded,
          ],
          HomeDestination.connect => [
            Icons.mood_outlined,
            Icons.mail_outline_rounded,
          ],
          HomeDestination.library => [
            Icons.edit_note_outlined,
            Icons.photo_album_outlined,
          ],
        };
        expect(
          tester
              .widgetList<EditorArt>(find.byType(EditorArt))
              .map((art) => art.symbol),
          expected,
        );
        for (int i = 0; i < options.length; i += 2) {
          final left = tester.getRect(find.byKey(ValueKey(options[i])));
          final right = tester.getRect(find.byKey(ValueKey(options[i + 1])));
          expect(left.height, greaterThanOrEqualTo(48));
          expect(left.height, right.height);
          expect(left.top, right.top);
        }
      }
      await show(HomeDestination.today, query.copyWith(highContrast: true));
      expect(find.byType(EditorArt), findsNothing);
      expect(tester.takeException(), isNull);
    },
  );
}
