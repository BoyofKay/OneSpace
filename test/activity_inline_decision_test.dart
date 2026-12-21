import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:onespace/features/coordinate/activity_detail_screen.dart';
import 'package:onespace/l10n/phrases.dart';
import 'package:onespace/theme/activity_choice_art.dart';
import 'package:onespace/theme/editor_art.dart';
import 'package:onespace/theme/space_design.dart';

void main() {
  testWidgets('Activity options and outcomes get distinct artwork throughout', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Row(
            children: [
              SpaceArt(EditorArt.drawing(Icons.compare_arrows_rounded)),
              SpaceArt(EditorArt.drawing(Icons.fact_check_outlined)),
            ],
          ),
        ),
      ),
    );
    expect(
      tester
          .widgetList<ActivityChoiceArt>(find.byType(ActivityChoiceArt))
          .map((a) => a.decision),
      [false, true],
    );
    expect(find.byType(Image), findsNothing);
  });

  for (final arabic in [false, true]) {
    testWidgets(
      'Outcome stays visible with a long history in ${arabic ? 'Arabic' : 'English'}',
      (tester) async {
        OneSpacePhrases.lang = arabic ? 'ar' : 'en';
        addTearDown(() => OneSpacePhrases.lang = 'en');
        await tester.binding.setSurfaceSize(const Size(320, 780));
        addTearDown(() => tester.binding.setSurfaceSize(null));
        final actions = <String>[];
        await tester.pumpWidget(
          MaterialApp(
            locale: Locale(OneSpacePhrases.lang),
            localizationsDelegates: GlobalMaterialLocalizations.delegates,
            supportedLocales: const [Locale('en'), Locale('ar')],
            theme: arabic ? ThemeData.dark() : ThemeData.light(),
            home: Scaffold(
              body: MediaQuery(
                data: MediaQueryData(
                  textScaler: TextScaler.linear(arabic ? 1.6 : 1),
                ),
                child: ListView(
                  children: [
                    ActivityDecisionPanel(
                      history: [
                        for (int i = 1; i < 11; i++)
                          {
                            'id': 'item-$i',
                            'action': 'postponed',
                            'created_at':
                                '2026-11-${i.toString().padLeft(2, '0')}',
                            'reason': 'Earlier note $i',
                          },
                        {
                          'id': 'last',
                          'action': 'chosen',
                          'created_at': '2026-11-30',
                          'reason': 'The class starts on Saturday.',
                          'component_id': 'class',
                        },
                      ],
                      components: Stream.value([
                        {'id': 'class', 'label': 'Pottery'},
                      ]),
                      byline: (_) => 'You · 30 Nov',
                      onRecord: actions.add,
                    ),
                  ],
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(find.text('Pottery'), findsOneWidget);
        expect(find.text('The class starts on Saturday.'), findsOneWidget);
        expect(find.textContaining('Earlier note'), findsNothing);
        expect(find.text(tt('Decision & outcome')), findsOneWidget);
        await tester.tap(find.byTooltip(tt('Record an outcome')));
        await tester.pumpAndSettle();
        await tester.tap(find.text(tt('Choose an option')));
        await tester.pumpAndSettle();
        expect(actions, ['chosen']);
        await tester.ensureVisible(find.byType(ExpansionTile));
        await tester.tap(find.byType(ExpansionTile));
        await tester.pumpAndSettle();
        expect(find.textContaining('Earlier note'), findsNWidgets(10));
        expect(tester.takeException(), isNull);
      },
    );
  }
}
