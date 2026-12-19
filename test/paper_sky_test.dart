import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:onespace/features/connect/connect_surfaces.dart';
import 'package:onespace/features/connect/paper_sky.dart';

void main() {
  testWidgets('origami motion settles and leaves the action tappable', (
    tester,
  ) async {
    var opened = 0;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: PaperSky(
            post: true,
            child: Material(
              color: Colors.transparent,
              child: InkWell(
                onTap: () => opened++,
                child: const SizedBox(
                  width: 360,
                  height: 160,
                  child: Center(child: Text('Open')),
                ),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 150));
    await tester.tap(find.text('Open'));
    await tester.pumpAndSettle();
    expect(opened, 1);
    expect(tester.binding.hasScheduledFrame, isFalse);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'the photo journal and editor reflow with large RTL text and reduced motion',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(320, 640));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      await tester.pumpWidget(
        MaterialApp(
          theme: ThemeData.dark(),
          home: Scaffold(
            body: Directionality(
              textDirection: TextDirection.rtl,
              child: MediaQuery(
                data: const MediaQueryData(
                  size: Size(320, 640),
                  textScaler: TextScaler.linear(2),
                  disableAnimations: true,
                ),
                child: const SingleChildScrollView(
                  padding: EdgeInsets.all(16),
                  child: Column(
                    children: [
                      PhotoCaption(
                        title: 'لحظات تستحق أن تبقى',
                        detail: 'ذكريات اليوم',
                      ),
                      WritingSheet(
                        children: [
                          Center(
                            child: JournalFace(mood: 4, size: 40, label: 'جيد'),
                          ),
                          TextField(
                            readOnly: true,
                            decoration: InputDecoration(labelText: 'الذكريات'),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      );
      final tween = tester.widget<TweenAnimationBuilder<double>>(
        find
            .descendant(
              of: find.byType(PaperSky),
              matching: find.byType(TweenAnimationBuilder<double>),
            )
            .first,
      );
      expect(tween.duration, Duration.zero);
      expect(tester.widget<TextField>(find.byType(TextField)).readOnly, isTrue);
      expect(tester.takeException(), isNull);
    },
  );
}
