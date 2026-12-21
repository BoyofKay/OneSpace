import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:onespace/core/usage_events.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:onespace/features/settings/account_data_screen.dart';

void main() {
  testWidgets(
    'Compact usage switch and its label update the same preference once per tap',
    (tester) async {
      SharedPreferences.setMockInitialValues({});
      final usage = UsageEvents.instance;
      final before = usage.enabled.value;
      usage.enabled.value = false;
      addTearDown(() => usage.enabled.value = before);
      await tester.pumpWidget(
        const MaterialApp(home: Scaffold(body: UsageSharingPanel())),
      );
      final prefs = await SharedPreferences.getInstance();
      final toggle = find.byType(Switch);
      expect(tester.widget<Switch>(toggle).value, isFalse);
      await tester.tap(toggle);
      await tester.pumpAndSettle();
      expect(prefs.getBool('onespace.usage_events.enabled'), isTrue);
      expect(tester.widget<Switch>(toggle).value, isTrue);
      await tester.tap(find.text('Share usage statistics'));
      await tester.pumpAndSettle();
      expect(prefs.getBool('onespace.usage_events.enabled'), isFalse);
      expect(tester.widget<Switch>(toggle).value, isFalse);
    },
  );

  test('account deletion request is offered in QA only', () {
    expect(
      AccountDataRules.qaDeletionControlsApproved,
      isTrue,
    ); // test build = QA
  });
  test('deletion needs the typed word', () {
    expect(AccountDataRules.confirmed('delete'), isTrue);
    expect(AccountDataRules.confirmed(' DELETE '), isTrue);
    expect(AccountDataRules.confirmed('del'), isFalse);
  });
  test('export file name carries the date', () {
    expect(
      AccountDataRules.fileName(DateTime(2026, 11, 5)),
      'OneSpace-my-data-2026-11-05.json',
    );
  });
  test('pending only when not cancelled or completed', () {
    expect(AccountDataRules.pending(null), isFalse);
    expect(
      AccountDataRules.pending({'cancelled_at': null, 'completed_at': null}),
      isTrue,
    );
    expect(
      AccountDataRules.pending({
        'cancelled_at': '2026-11-15',
        'completed_at': null,
      }),
      isFalse,
    );
  });
}
