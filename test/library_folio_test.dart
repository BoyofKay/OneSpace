import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:onespace/features/remember/folio.dart';
import 'package:onespace/features/remember/remember_screen.dart';
import 'package:onespace/features/share_in/items_to_sort_screen.dart';
import 'package:onespace/features/notes/notes_screen.dart';
import 'package:onespace/features/places/places_screen.dart';
import 'package:onespace/l10n/phrases.dart';

void main() {
  testWidgets(
    'Library filters previews without losing the six collection shortcuts',
    (tester) async {
      addTearDown(() => tester.binding.setSurfaceSize(null));
      await tester.binding.setSurfaceSize(const Size(970, 1040));
      OneSpacePhrases.lang = 'en';
      Widget? opened;
      var privacy = 0;
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: LibraryJournal(
              entries: [
                LibraryEntry(
                  id: 'a',
                  kind: LibraryView.notes,
                  title: 'Breakfast',
                  date: DateTime(2026, 12, 18),
                ),
                LibraryEntry(
                  id: 'b',
                  kind: LibraryView.places,
                  title: 'The coast',
                  date: DateTime(2026, 12, 17),
                ),
              ],
              onPrivate: () => privacy++,
              onRefresh: () async {},
              onOpen: (page) => opened = page,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Breakfast'), findsOneWidget);
      // A transparent InkWell above the artwork handles the whole entry.
      // Tap at the visible label to check that the correct record opens.
      await tester.tapAt(tester.getCenter(find.text('The coast')));
      expect(opened, isA<PlacesScreen>());
      await tester.tap(find.byType(ChoiceChip).at(LibraryView.notes.index));
      await tester.pumpAndSettle();
      expect(find.text('The coast'), findsNothing);
      await tester.tapAt(tester.getCenter(find.text('Breakfast')));
      expect(opened, isA<NotesScreen>());
      expect((opened as NotesScreen).initialNoteId, 'a');
      await tester.tap(find.byTooltip('Only my private items'));
      expect(privacy, 1);
      expect(find.text('Add a story'), findsNothing);
      expect(find.byTooltip('Search our space'), findsNothing);
      await tester.tap(find.text('Items to sort'));
      expect(opened, isA<ItemsToSortScreen>());
      for (final label in [
        'Notes',
        'Our places',
        'Contact cards',
        'Counters',
        'Items to sort',
        'Memories',
      ]) {
        expect(find.text(label), findsOneWidget);
      }
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'Folio writing panes preserve RTL order at both widths and respect reduced motion',
    (tester) async {
      addTearDown(() => tester.binding.setSurfaceSize(null));
      for (final width in [320.0, 940.0]) {
        await tester.binding.setSurfaceSize(Size(width, 900));
        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: MediaQuery(
                data: MediaQueryData(
                  size: Size(width, 900),
                  disableAnimations: true,
                ),
                child: const Directionality(
                  textDirection: TextDirection.rtl,
                  child: FolioSpread(
                    main: [
                      FolioSection(
                        kind: FolioKind.page,
                        title: 'ملاحظة',
                        children: [Text('التفاصيل')],
                      ),
                    ],
                    side: [
                      FolioSection(
                        kind: FolioKind.map,
                        title: 'المكان',
                        children: [Text('القاهرة')],
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        );
        expect(
          folioMotion(tester.element(find.byType(FolioSpread))),
          Duration.zero,
        );
        final first = tester.getTopLeft(find.text('التفاصيل'));
        final second = tester.getTopLeft(find.text('القاهرة'));
        if (width < 500) {
          expect(first.dy, lessThan(second.dy));
        } else {
          expect(first.dx, greaterThan(second.dx));
        }
        expect(tester.takeException(), isNull);
      }
    },
  );
}
