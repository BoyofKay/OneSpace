import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:onespace/features/hubs/experience.dart';
import 'package:onespace/features/hubs/illustrated_hub.dart';
import 'package:onespace/features/spaces/today_journal.dart';
import 'package:onespace/features/spaces/today_scope.dart';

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
    expect(const TodayVisibility({}).includes(TodayScope.mine, null), isFalse);
  });
  testWidgets('Scope actions and centered creation remain reachable in RTL', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(320, 720));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    TodayScope? chosen;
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
                  scope: TodayScope.all,
                  onChanged: (s) => chosen = s,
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
    for (final scope in TodayScope.values) {
      await tester.tap(find.byKey(ValueKey(scope)));
      expect(chosen, scope);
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
