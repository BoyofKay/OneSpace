import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:onespace/features/hubs/experience.dart';
import 'package:onespace/features/hubs/illustrated_hub.dart';
import 'package:onespace/features/spaces/today_journal.dart';
import 'package:onespace/features/spaces/today_scope.dart';
import 'package:onespace/l10n/phrases.dart';

void main() {
  test('Today separates owned private rows and current shared rows', () {
    TodayScope? read(
      Map<String, dynamic> row, {
      bool paired = true,
      bool request = false,
    }) => verifiedScope(
      row,
      account: 'me',
      space: 'ours',
      paired: paired,
      request: request,
    );
    expect(
      read({'visibility': 'private', 'created_by': 'me'}),
      TodayScope.mine,
    );
    expect(read({'visibility': 'private', 'created_by': 'partner'}), isNull);
    expect(
      read({'visibility': 'shared', 'space_id': 'ours'}),
      TodayScope.together,
    );
    expect(read({'visibility': 'shared', 'space_id': 'former'}), isNull);
    expect(
      read({'visibility': 'shared', 'space_id': 'ours'}, paired: false),
      isNull,
    );
    expect(
      read({'space_id': 'ours', 'recipient_id': 'me'}, request: true),
      TodayScope.together,
    );
    expect(
      read({'space_id': 'ours', 'recipient_id': 'partner'}, request: true),
      isNull,
    );
    expect(
      read({'space_id': 'former', 'recipient_id': 'me'}, request: true),
      isNull,
    );
    expect(
      read(
        {'space_id': 'ours', 'recipient_id': 'me'},
        paired: false,
        request: true,
      ),
      isNull,
    );
    expect(read({}), isNull);
    expect(read({'visibility': 'private'}), isNull);
    expect(read({'visibility': 'shared'}), isNull);
    expect(
      read({'visibility': 'private', 'created_by': 'me'}, paired: false),
      TodayScope.mine,
    );
  });
  for (final arabic in [false, true]) {
    for (final width in [320.0, 900.0]) {
      testWidgets(
        'Today keeps the date and greeting without filters at width $width, Arabic=$arabic',
        (tester) async {
          OneSpacePhrases.lang = arabic ? 'ar' : 'en';
          addTearDown(() => OneSpacePhrases.lang = 'en');
          await tester.binding.setSurfaceSize(Size(width, 720));
          addTearDown(() => tester.binding.setSurfaceSize(null));
          final date = DateTime(2026, 12, 21);
          final greeting = arabic ? 'صباح الخير، أحمد' : 'Good morning, Ahmed';
          await tester.pumpWidget(
            MaterialApp(
              home: Directionality(
                textDirection: arabic ? TextDirection.rtl : TextDirection.ltr,
                child: Scaffold(
                  body: TodayMasthead(date: date, greeting: greeting),
                ),
              ),
            ),
          );
          expect(find.text(todayDate(date)), findsOneWidget);
          expect(find.text(greeting, findRichText: true), findsOneWidget);
          for (final label in [
            'All',
            'My space',
            'Together',
            'الكل',
            'مساحتي',
            'معًا',
          ]) {
            expect(find.text(label, findRichText: true), findsNothing);
          }
          expect(find.byTooltip('Filter Today'), findsNothing);
          expect(find.byTooltip('تصفية اليوم'), findsNothing);
          expect(
            find.byWidgetPredicate((w) => w is PopupMenuButton<Object?>),
            findsNothing,
          );
          expect(find.byType(TextButton), findsNothing);
          expect(tester.takeException(), isNull);
        },
      );
    }
  }
  testWidgets('Tab navigation and centered creation remain reachable in RTL', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(320, 720));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    HomeDestination? tab;
    bool added = false;
    await tester.pumpWidget(
      MaterialApp(
        home: Directionality(
          textDirection: TextDirection.rtl,
          child: Scaffold(
            body: ListView(
              children: [
                TodayMasthead(
                  date: DateTime(2026, 12, 19),
                  greeting: 'Good afternoon, Ahmed',
                ),
              ],
            ),
            bottomNavigationBar: HomeDock(
              current: HomeDestination.today,
              onSelect: (v) => tab = v,
              create: IconButton(
                icon: const Icon(Icons.add),
                onPressed: () => added = true,
              ),
            ),
          ),
        ),
      ),
    );
    expect(
      find.text('Good afternoon, Ahmed', findRichText: true),
      findsOneWidget,
    );
    for (final scope in TodayScope.values) {
      expect(find.byKey(ValueKey(scope)), findsNothing);
    }
    for (final d in HomeDestination.values) {
      await tester.tap(find.byKey(ValueKey(d)));
      expect(tab, d);
    }
    await tester.tap(find.byIcon(Icons.add));
    expect(added, isTrue);
    expect(tester.getCenter(find.byIcon(Icons.add)).dx, closeTo(160, 1));
  });
}
