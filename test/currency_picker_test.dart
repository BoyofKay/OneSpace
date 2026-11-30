import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:onespace/core/form_kit.dart';
import 'package:onespace/core/preferred_currency.dart';

/// D141 (owner, 28 Nov 2026): the Finances currency fields show only the code
/// ("USD"), like the combined-payment field; the list still shows the names.
void main() {
  testWidgets('currency field shows the code only, the list shows names', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: ChoicePickerField<String>(
            label: 'Currency',
            shownAs: (c) => c,
            selected: 'USD',
            onSelected: (_) {},
            options: PreferredCurrency.choices('en'),
          ),
        ),
      ),
    );
    expect(find.text('USD'), findsOneWidget);
    expect(find.textContaining('Dollar'), findsNothing);
    await tester.tap(find.text('USD'));
    await tester.pumpAndSettle();
    expect(find.textContaining(RegExp(r'^[^(]+ \([A-Z]{3}\)$')), findsWidgets);
  });

  testWidgets('without shownAs the field keeps the full name', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: ChoicePickerField<String>(
            label: 'Currency',
            selected: 'USD',
            onSelected: (_) {},
            options: const {'USD': 'US Dollar (USD)'},
          ),
        ),
      ),
    );
    expect(find.text('US Dollar (USD)'), findsOneWidget);
  });
}
