import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:onespace/features/plans/plan_surfaces.dart';

void main() {
  testWidgets('Planning search clears both the field and collection query', (
    tester,
  ) async {
    final changes = <String>[];
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: PlanSearch(label: 'Search lists', onChanged: changes.add),
        ),
      ),
    );
    await tester.enterText(find.byType(TextField), 'tickets');
    await tester.pump();
    await tester.tap(find.byIcon(Icons.close_rounded));
    await tester.pumpAndSettle();
    expect(changes, ['tickets', '']);
    expect(
      tester.widget<TextField>(find.byType(TextField)).controller!.text,
      isEmpty,
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('Gift fields stack at large scale and keep their draft in RTL', (
    tester,
  ) async {
    final price = TextEditingController();
    addTearDown(price.dispose);
    await tester.binding.setSurfaceSize(const Size(320, 920));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(
      MaterialApp(
        theme: ThemeData.dark(),
        home: Scaffold(
          body: Directionality(
            textDirection: TextDirection.rtl,
            child: MediaQuery(
              data: const MediaQueryData(
                size: Size(320, 920),
                textScaler: TextScaler.linear(1.8),
                disableAnimations: true,
              ),
              child: ListView(
                padding: const EdgeInsets.all(18),
                children: [
                  const PlanTitleField(
                    icon: Icons.card_giftcard_outlined,
                    child: TextField(
                      decoration: InputDecoration(labelText: 'هدية'),
                    ),
                  ),
                  PlanFields(
                    children: [
                      const TextField(
                        key: Key('qty'),
                        decoration: InputDecoration(labelText: 'الكمية'),
                      ),
                      TextField(
                        key: const Key('price'),
                        controller: price,
                        decoration: const InputDecoration(labelText: 'السعر'),
                      ),
                      const TextField(
                        key: Key('currency'),
                        decoration: InputDecoration(labelText: 'العملة'),
                      ),
                    ],
                  ),
                  const PlanProgress(.4),
                ],
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    final quantity = find.byKey(const Key('qty'));
    final cost = find.byKey(const Key('price'));
    expect(
      tester.getTopLeft(cost).dy,
      greaterThan(tester.getBottomLeft(quantity).dy),
    );
    await tester.enterText(cost, '85');
    await tester.tap(quantity);
    await tester.pumpAndSettle();
    expect(price.text, '85');
    expect(
      tester
          .widget<LinearProgressIndicator>(find.byType(LinearProgressIndicator))
          .value,
      .4,
    );
    expect(tester.takeException(), isNull);
  });
}
