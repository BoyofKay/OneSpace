import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:onespace/theme/petal_canvas.dart';
import 'package:onespace/core/editor_scaffold.dart';

void main() {
  testWidgets('Arrival preserves drafts and honors reduced motion', (
    tester,
  ) async {
    Widget screen(int id, bool still) => MaterialApp(
      home: MediaQuery(
        data: MediaQueryData(disableAnimations: still),
        child: Scaffold(
          body: Stack(
            fit: StackFit.expand,
            children: [
              const PetalCanvas(paper: Colors.white, ink: Colors.purple),
              PageArrival(destination: id, child: const TextField()),
            ],
          ),
        ),
      ),
    );
    await tester.pumpWidget(screen(1, false));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'Dinner');
    await tester.pumpWidget(screen(2, false));
    final opacity = find
        .descendant(
          of: find.byType(PageArrival),
          matching: find.byType(Opacity),
        )
        .first;
    expect(tester.widget<Opacity>(opacity).opacity, lessThan(1));
    await tester.pumpWidget(screen(3, true));
    expect(tester.widget<Opacity>(opacity).opacity, 1);
    expect(find.text('Dinner'), findsOneWidget);
  });
  testWidgets('Editor action stays reachable above a compact keyboard', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(320, 568);
    tester.view.viewInsets = const FakeViewPadding(bottom: 260);
    addTearDown(tester.view.reset);
    var saved = false;
    await tester.pumpWidget(
      MaterialApp(
        home: EditorScaffold(
          title: 'Add event',
          body: ListView(children: const [TextField()]),
          isChanged: () => true,
          isComplete: () => true,
          onSave: () {
            saved = true;
          },
          meta: const SizedBox(height: 120),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(
      tester.getBottomRight(find.byType(FilledButton)).dy,
      lessThanOrEqualTo(308),
    );
    await tester.tap(find.byType(FilledButton));
    expect(saved, true);
  });
}
