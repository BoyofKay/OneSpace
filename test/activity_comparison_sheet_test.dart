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
        await tester.ensureVisible(find.text('Pottery'));
        await tester.pumpAndSettle();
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
}
