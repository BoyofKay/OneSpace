import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:onespace/features/memories/scrapbook_design_picker.dart';
import 'package:onespace/features/memories/scrapbook_page_canvas.dart';
import 'package:onespace/features/memories/scrapbook_templates.dart';
import 'package:onespace/features/memories/selfie_calendar_screen.dart';
import 'package:onespace/l10n/phrases.dart';

void main() {
  tearDown(() => OneSpacePhrases.lang = 'en');

  for (final arabic in [false, true]) {
    Widget phone(Widget child, {double scale = 1}) => MaterialApp(
      theme: ThemeData(brightness: arabic ? Brightness.dark : Brightness.light),
      locale: Locale(arabic ? 'ar' : 'en'),
      supportedLocales: const [Locale('en'), Locale('ar')],
      localizationsDelegates: GlobalMaterialLocalizations.delegates,
      home: Scaffold(
        body: MediaQuery(
          data: MediaQueryData(textScaler: TextScaler.linear(scale)),
          child: child,
        ),
      ),
    );

    testWidgets(
      'Scrapbook gallery filters, selects and previews all available layouts, Arabic=$arabic',
      (tester) async {
        OneSpacePhrases.lang = arabic ? 'ar' : 'en';
        await tester.binding.setSurfaceSize(const Size(320, 740));
        addTearDown(() => tester.binding.setSurfaceSize(null));
        String? chosen;
        await tester.pumpWidget(
          phone(
            ScrapbookDesignPicker(
              selectedKey: 'first_date',
              onPick: (d) => chosen = d.key,
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        final a = find.text(tt('Love Letters')),
            b = find.text(tt('Our First Date'));
        expect(tester.getTopLeft(a).dy, closeTo(tester.getTopLeft(b).dy, .01));
        await tester.tap(b);
        expect(chosen, 'first_date');
        await tester.tap(find.text(tt('Travel & life')));
        await tester.pumpAndSettle();
        expect(b, findsNothing);
        await tester.tap(find.text(tt('Our Adventures')));
        expect(chosen, 'our_adventures');
        await tester.tap(find.text(tt('All')));
        await tester.pumpAndSettle();
        final layouts = <String>{};
        for (var i = 0; i < 16; i++) {
          layouts.addAll(
            tester
                .widgetList<ScrapbookPhotoLayout>(
                  find.byType(ScrapbookPhotoLayout),
                )
                .map((w) => w.design.key),
          );
          if (layouts.length == ScrapbookTemplates.designs.length) break;
          await tester.drag(find.byType(ListView), const Offset(0, -330));
          await tester.pumpAndSettle();
        }
        expect(
          layouts,
          unorderedEquals(ScrapbookTemplates.designs.map((x) => x.key)),
        );
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets(
      'The editor, reader and export only print editable text for every layout, Arabic=$arabic',
      (tester) async {
        OneSpacePhrases.lang = arabic ? 'ar' : 'en';
        await tester.binding.setSurfaceSize(const Size(320, 800));
        addTearDown(() => tester.binding.setSurfaceSize(null));
        final content = {
          'title': arabic ? 'العودة إلى البحر' : 'Back by the sea',
          'subtitle': arabic ? 'الخميس' : 'Thursday',
          'highlight_text': arabic ? 'صباح مشمس' : 'Catch the sun',
          'story_text': arabic ? 'ذكريات على الشاطئ' : 'Sand in every pocket.',
        };
        for (final design in [
          ...ScrapbookTemplates.designs,
          ...ScrapbookTemplates.retiredDesigns,
        ]) {
          final updates = <String>[];
          final slots = <int>[];
          Future<void> render(bool edit) async {
            await tester.pumpWidget(
              phone(
                SingleChildScrollView(
                  child: ScrapbookPageCanvas(
                    page: {'template_key': design.key, ...content},
                    photos: const {},
                    photoPaths: const {},
                    onPhotoTap: edit ? slots.add : null,
                    onTextTap: edit ? updates.add : null,
                  ),
                ),
                scale: 1.3,
              ),
            );
            await tester.pumpAndSettle();
            expect(
              find.text(tt(design.name)),
              findsNothing,
              reason: design.key,
            );
            expect(find.text(tt(design.name).toUpperCase()), findsNothing);
            for (final entry in content.entries) {
              final label = find.text(entry.value);
              expect(label, findsOneWidget);
              if (edit) await tester.tap(label);
            }
            expect(tester.takeException(), isNull);
          }

          await render(true);
          expect(updates, content.keys.toList());
          final photos = find.byIcon(Icons.add_photo_alternate_outlined);
          expect(photos, findsNWidgets(design.photoCount));
          for (var n = 0; n < design.photoCount; n++) {
            await tester.tap(photos.at(n));
          }
          expect(slots, List.generate(design.photoCount, (i) => i + 1));
          await render(false);
          expect(find.text(tt('ONE SPACE · OUR STORY')), findsNothing);
        }
      },
    );

    testWidgets(
      'Calendar portraits stay square for solo and paired photos, Arabic=$arabic',
      (tester) async {
        const a = ValueKey('my-selfie');
        const b = ValueKey('partner-selfie');
        for (final paired in [true, false]) {
          await tester.pumpWidget(
            phone(
              SizedBox(
                width: 44,
                height: 60,
                child: SelfieFrame(
                  first: const SizedBox.expand(key: a),
                  second: paired ? const SizedBox.expand(key: b) : null,
                ),
              ),
            ),
          );
          await tester.pumpAndSettle();
          final mine = tester.getRect(find.byKey(a));
          expect(mine.width, mine.height);
          if (paired) {
            final other = tester.getRect(find.byKey(b));
            expect(mine.size, other.size);
            expect(other.top, greaterThan(mine.top));
            expect(other.left > mine.left, !arabic);
            expect(other.contains(mine.center), isFalse);
            expect(mine.contains(other.center), isFalse);
          } else {
            expect(mine.width, 44);
          }
        }
      },
    );
  }
}
