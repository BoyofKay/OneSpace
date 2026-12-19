import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:onespace/core/editor_scaffold.dart';
import 'package:onespace/core/form_kit.dart';

void main() {
  testWidgets('The extra editor actions clear the software keyboard', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(360, 640);
    tester.view.viewInsets = const FakeViewPadding(bottom: 300);
    addTearDown(tester.view.reset);
    var applied = false;
    await tester.pumpWidget(
      MaterialApp(
        home: EditorPage(
          title: const Text('Travel document'),
          content: const SizedBox(height: 850, child: Text('Document')),
          actions: [
            FilledButton(
              onPressed: () => applied = true,
              child: const Text('Apply'),
            ),
          ],
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(
      tester.getBottomRight(find.byType(FilledButton)).dy,
      lessThanOrEqualTo(340),
    );
    await tester.tap(find.byType(FilledButton));
    expect(applied, isTrue);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Landscape keeps scope, title and save usable in RTL', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(780, 390);
    tester.view.viewInsets = const FakeViewPadding(bottom: 180);
    addTearDown(tester.view.reset);
    var saved = false;
    final controller = TextEditingController();
    addTearDown(controller.dispose);
    await tester.pumpWidget(
      MaterialApp(
        home: Directionality(
          textDirection: TextDirection.rtl,
          child: EditorScaffold(
            title: 'مناسبة جديدة',
            isChanged: () => controller.text.isNotEmpty,
            isComplete: () => controller.text.trim().isNotEmpty,
            listenTo: [controller],
            onSave: () => saved = true,
            meta: const Text('أنا فقط'),
            body: ListView(children: [TextField(controller: controller)]),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    final action = find.byType(FilledButton);
    expect(tester.widget<FilledButton>(action).onPressed, isNull);
    await tester.enterText(find.byType(TextField), 'لقاء');
    await tester.pumpAndSettle();
    expect(
      tester.getCenter(find.text('أنا فقط')).dx,
      greaterThan(tester.getCenter(action).dx),
    );
    expect(tester.getBottomRight(action).dy, lessThanOrEqualTo(210));
    await tester.tap(action);
    expect(saved, isTrue);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'A searchable choice stays above the keyboard and reports empty results',
    (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(360, 650);
      addTearDown(tester.view.reset);
      String? selected;
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: ChoicePickerField<String>(
              label: 'Pick a location',
              selected: '1',
              options: {for (var n = 1; n <= 10; n++) '$n': 'Location $n'},
              onSelected: (s) => selected = s,
            ),
          ),
        ),
      );
      await tester.tap(find.text('Location 1'));
      await tester.pumpAndSettle();
      tester.view.viewInsets = const FakeViewPadding(bottom: 330);
      await tester.enterText(find.byType(TextField), 'no such place');
      await tester.pumpAndSettle();
      expect(find.text('No matches found'), findsOneWidget);
      await tester.enterText(find.byType(TextField), 'Location 8');
      await tester.pumpAndSettle();
      final result = find.widgetWithText(ListTile, 'Location 8');
      expect(result, findsOneWidget);
      expect(tester.getBottomRight(result).dy, lessThanOrEqualTo(320));
      await tester.tap(result);
      await tester.pumpAndSettle();
      expect(selected, '8');
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'An overdue reminder can open a picker without silently changing the date',
    (tester) async {
      final first = DateTime(2026, 12, 20);
      var calls = 0;
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: DateField(
              label: 'Reminder',
              first: first,
              last: DateTime(2030),
              value: DateTime(2024, 4, 4),
              withTime: true,
              required: true,
              onChanged: (_) => calls++,
            ),
          ),
        ),
      );
      await tester.tap(find.byType(DateField));
      await tester.pumpAndSettle();
      final dialog = find.byType(DatePickerDialog);
      expect(tester.widget<DatePickerDialog>(dialog).initialDate, first);
      Navigator.of(tester.element(dialog)).pop(first);
      await tester.pumpAndSettle();
      Navigator.of(tester.element(find.byType(TimePickerDialog))).pop();
      await tester.pumpAndSettle();
      expect(calls, 0);
      expect(tester.takeException(), isNull);
    },
  );
}
