import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:onespace/features/contacts/saved_contact_editor.dart';
import 'package:onespace/features/counters/counters_screen.dart';
import 'package:onespace/features/notes/library_surfaces.dart';
import 'package:onespace/features/places/places_screen.dart';
import 'package:onespace/l10n/phrases.dart';

void main() {
  test(
    'Contact directory groups grapheme clusters without splitting emoji',
    () {
      expect(contactInitial('   '), '#');
      expect(contactInitial(' alex'), 'A');
      expect(contactInitial('👩🏾‍💻 Aya'), '👩🏾‍💻');
      expect(contactInitial('ليلى'), 'ل');
    },
  );
  testWidgets(
    'Library shelves keep reading order on phones and use extra width on tablets',
    (tester) async {
      addTearDown(() => tester.binding.setSurfaceSize(null));
      for (final width in [330.0, 860.0]) {
        await tester.binding.setSurfaceSize(Size(width, 720));
        await tester.pumpWidget(
          const MaterialApp(
            home: Scaffold(
              body: LibraryShelf(children: [Text('a'), Text('b')]),
            ),
          ),
        );
        final a = tester.getTopLeft(find.text('a'));
        final b = tester.getTopLeft(find.text('b'));
        if (width < 400) {
          expect(b.dy, greaterThan(a.dy));
        } else {
          expect(b.dx, greaterThan(a.dx));
        }
      }
    },
  );
  testWidgets(
    'Arabic library controls and content adapt to 200% type, preserve taps',
    (tester) async {
      OneSpacePhrases.lang = 'ar';
      addTearDown(() {
        OneSpacePhrases.lang = 'en';
        return tester.binding.setSurfaceSize(null);
      });
      await tester.binding.setSurfaceSize(const Size(320, 760));
      var tapped = false;
      await tester.pumpWidget(
        MaterialApp(
          theme: ThemeData.dark(),
          home: Scaffold(
            body: MediaQuery(
              data: const MediaQueryData(
                size: Size(320, 760),
                textScaler: TextScaler.linear(2),
              ),
              child: Directionality(
                textDirection: TextDirection.rtl,
                child: SingleChildScrollView(
                  child: Column(
                    children: [
                      NotePaper(
                        title: 'ملاحظاتي',
                        body: 'موضوع خاص لهذا الأسبوع',
                        scope: 'أنا فقط',
                        pinned: true,
                        menu: const Icon(Icons.more_horiz),
                        onTap: () => tapped = true,
                      ),
                      LibraryFilter(
                        options: const {
                          'all': 'All',
                          'story': 'Story journal',
                          'selfie': 'Daily selfie',
                        },
                        value: 'all',
                        onChanged: (_) {},
                      ),
                      const ContactMonogram(name: 'ليلى'),
                      PlaceAtlas(locations: 'القاهرة · الرياض', onTap: () {}),
                      CounterHeroCard(
                        point: CounterPoint(
                          id: 'a',
                          title: 'ذكرى سعيدة',
                          date: DateTime(2024, 6, 1),
                        ),
                        onTap: () {},
                      ),
                      CounterCard(
                        point: CounterPoint(
                          id: 'b',
                          title: 'موعد السفر',
                          date: DateTime(2028, 6, 1),
                        ),
                        onTap: () {},
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('ملاحظاتي'));
      expect(tapped, isTrue);
      expect(tester.takeException(), isNull);
    },
  );
}
