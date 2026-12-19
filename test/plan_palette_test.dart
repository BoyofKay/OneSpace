import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:onespace/features/coordinate/plan_palette.dart';
import 'package:onespace/features/trips/trip_widgets.dart';

void main() {
  testWidgets('Plan choices and travel controls wrap at large type in RTL', (
    tester,
  ) async {
    var picked = -1;
    var count = 1;
    await tester.pumpWidget(
      MaterialApp(
        theme: ThemeData.dark(),
        home: Scaffold(
          body: Center(
            child: SizedBox(
              width: 270,
              child: MediaQuery(
                data: const MediaQueryData(
                  textScaler: TextScaler.linear(2),
                  disableAnimations: true,
                ),
                child: Directionality(
                  textDirection: TextDirection.rtl,
                  child: SingleChildScrollView(
                    child: Column(
                      children: [
                        PlanPalette(
                          children: [
                            for (var i = 0; i < 2; i++)
                              PaletteTile(
                                icon: Icons.flight,
                                label: i == 0 ? 'رحلة جديدة' : 'خطط السفر',
                                selected: i == 0,
                                onTap: () => picked = i,
                              ),
                          ],
                        ),
                        CountStepper(
                          label: 'الأطفال',
                          value: count,
                          onChanged: (v) => count = v,
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('خطط السفر'));
    expect(picked, 1);
    await tester.ensureVisible(find.byIcon(Icons.add));
    await tester.tap(find.byIcon(Icons.add));
    expect(count, 2);
    expect(tester.takeException(), isNull);
  });
}
