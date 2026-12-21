import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:onespace/features/coordinate/activity_comparison_matrix.dart';
import 'package:onespace/features/coordinate/activity_comparison_sheet.dart';
import 'package:onespace/l10n/phrases.dart';

void main() {
  final choices = ActivityComparisonMatrix.build([
    for (final name in ['Pottery', 'Painting'])
      {
        'kind': 'option',
        'id': name.toLowerCase(),
        'label': name,
        'payload': {
          'url': 'https://example.org/$name',
          'price': name == 'Pottery' ? '35' : '40',
          'currency': 'USD',
          'note': 'At the studio next to the library',
        },
      },
  ]);

  for (final shared in [true, false]) {
    testWidgets(
      'Review all criteria before choosing a ${shared ? 'shared' : 'private'} option',
      (tester) async {
        final arabic = !shared;
        OneSpacePhrases.lang = arabic ? 'ar' : 'en';
        addTearDown(() => OneSpacePhrases.lang = 'en');
        await tester.binding.setSurfaceSize(Size(arabic ? 320 : 390, 670));
        addTearDown(() => tester.binding.setSurfaceSize(null));
        String? source;
        final selected = <String>[];
        await tester.pumpWidget(
          MaterialApp(
            locale: Locale(OneSpacePhrases.lang),
            localizationsDelegates: GlobalMaterialLocalizations.delegates,
            supportedLocales: const [Locale('en'), Locale('ar')],
            theme: arabic ? ThemeData.dark() : ThemeData.light(),
            builder: (context, child) => MediaQuery(
              data: MediaQuery.of(context)
                  .copyWith(textScaler: TextScaler.linear(arabic ? 1.8 : 1)),
              child: child!,
            ),
            home: Scaffold(
              body: Builder(
                builder: (context) => TextButton(
                  onPressed: () => showModalBottomSheet<void>(
                    context: context,
                    isScrollControlled: true,
                    builder: (_) => ActivityComparisonSheet(
                      matrix: choices,
                      shared: shared,
                      onChoose: selected.add,
                      onOpenSource: (value) => source = value,
                    ),
                  ),
                  child: const Text('Open'),
                ),
              ),
            ),
          ),
        );
        await tester.tap(find.text('Open'));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        expect(find.byType(FilledButton), findsNothing);
        expect(
          find.textContaining(tt('Partner')),
          shared ? findsNWidgets(2) : findsNothing,
        );
        final actions = find.text(tt('Choose'));
        expect(actions, findsNWidgets(2));
        for (int i = 0; i < 2; i++) {
          final action = actions.at(i);
          final detail = find.text('At the studio next to the library').at(i);
          expect(
            tester.getTopLeft(action).dy,
            greaterThan(tester.getBottomLeft(detail).dy),
          );
          final target = find.ancestor(
            of: action,
            matching: find.byType(TextButton),
          );
          expect(tester.getSize(target).height, greaterThanOrEqualTo(48));
        }
        if (!arabic) {
          expect(find.text('USD 35').hitTestable(), findsOneWidget);
          expect(find.text('USD 40').hitTestable(), findsOneWidget);
        }
        expect(find.text('Pottery').hitTestable(), findsOneWidget);
        // Two ordinary options used to compress to the available width, so
        // a sideways drag on a phone had no effect at all.
        final criterion = find.text(tt('Price (observed)'));
        final header = find.text('Pottery');
        final start = tester.getCenter(header);
        final pinned = tester.getCenter(criterion);
        final amount = tester.getCenter(find.text('USD 35'));
        final link = tester.getCenter(actions.first);
        final swipe = Offset(arabic ? 260 : -260, 0);
        await tester.drag(header, swipe);
        await tester.pumpAndSettle();
        final shift = tester.getCenter(header).dx - start.dx;
        expect(shift * swipe.dx.sign, greaterThan(40));
        expect(tester.getCenter(criterion).dx, closeTo(pinned.dx, .01));
        expect(
          tester.getCenter(find.text('USD 35')).dx - amount.dx,
          closeTo(shift, .01),
        );
        expect(
          tester.getCenter(actions.first).dx - link.dx,
          closeTo(shift, .01),
        );
        expect(find.text('Painting').hitTestable(), findsOneWidget);
        await tester.drag(find.text('Painting'), -swipe);
        await tester.pumpAndSettle();
        expect(tester.getCenter(header).dx, closeTo(start.dx, .01));
        expect(selected, isEmpty);
        expect(source, isNull);
        await tester.tap(find.text('Pottery'));
        expect(source, 'https://example.org/Pottery');
        expect(selected, isEmpty);
        await tester.ensureVisible(actions.last);
        await tester.pumpAndSettle();
        await tester.tap(actions.last);
        await tester.pumpAndSettle();
        expect(selected, ['painting']);
        expect(find.byType(ActivityComparisonSheet), findsNothing);
        expect(tester.takeException(), isNull);
      },
    );
  }

  for (final rtl in [false, true]) {
    testWidgets(
      'Wide comparison keeps criteria visible to the last option, RTL=$rtl',
      (tester) async {
        OneSpacePhrases.lang = rtl ? 'ar' : 'en';
        addTearDown(() => OneSpacePhrases.lang = 'en');
        await tester.binding.setSurfaceSize(const Size(900, 720));
        addTearDown(() => tester.binding.setSurfaceSize(null));
        final options = ActivityComparisonMatrix.build([
          for (int i = 1; i <= 7; i++)
            {
              'kind': 'option',
              'id': 'option-$i',
              'label': 'Choice $i',
              'payload': {
                'value': 'Detail $i',
                'url': 'https://example.org/$i',
              },
            },
        ]);
        String? source, selected;
        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: Builder(
                builder: (context) => TextButton(
                  onPressed: () => showModalBottomSheet<void>(
                    context: context,
                    isScrollControlled: true,
                    showDragHandle: true,
                    builder: (_) => Directionality(
                      textDirection: rtl
                          ? TextDirection.rtl
                          : TextDirection.ltr,
                      child: ActivityComparisonSheet(
                        matrix: options,
                        onChoose: (id) => selected = id,
                        onOpenSource: (url) => source = url,
                      ),
                    ),
                  ),
                  child: const Text('Open'),
                ),
              ),
            ),
          ),
        );
        await tester.tap(find.text('Open'));
        await tester.pumpAndSettle();
        final label = find.text(tt('Details'));
        final anchor = tester.getCenter(label).dx;
        expect(
          find.textContaining(tt('Prices are manually recorded, not live.')),
          findsNothing,
        );
        expect(find.text('Choice 7').hitTestable(), findsNothing);
        await tester.drag(find.text('Detail 1'), Offset(rtl ? 1500 : -1500, 0));
        await tester.pumpAndSettle();
        expect(tester.getCenter(label).dx, closeTo(anchor, .01));
        expect(find.text('Choice 7').hitTestable(), findsOneWidget);
        expect(find.text('Detail 7').hitTestable(), findsOneWidget);
        await tester.tap(find.text(tt('Compare by')));
        expect(source, isNull);
        await tester.tap(find.text('Choice 7'));
        expect(source, 'https://example.org/7');
        await tester.tap(find.text(tt('Choose')).last);
        await tester.pumpAndSettle();
        expect(selected, 'option-7');
        expect(tester.takeException(), isNull);
      },
    );
  }
}
