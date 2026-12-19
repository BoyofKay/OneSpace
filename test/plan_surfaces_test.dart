import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:onespace/features/plans/plan_surfaces.dart';
import 'package:onespace/features/trips/journey_route.dart';
import 'package:onespace/l10n/phrases.dart';

void main() {
  testWidgets(
    'Plan views emit the original filter key and route cards keep independent actions',
    (tester) async {
      var selected = 'open';
      var menu = false;
      var opened = false;
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: ListView(
              children: [
                PlanTabs(
                  options: const {'open': 'Open', 'done': 'Completed'},
                  value: selected,
                  onChanged: (v) => selected = v,
                ),
                PlanEntry(
                  header: const JourneyRoute(
                    origin: 'Riyadh',
                    destination: 'Cairo',
                    mode: Icons.flight,
                    oneWay: true,
                  ),
                  leading: PlanDateStamp(DateTime(2026, 12, 19)),
                  title: const Text('Winter break'),
                  subtitle: const Text('Planning'),
                  trailing: IconButton(
                    onPressed: () => menu = true,
                    icon: const Icon(Icons.more_vert),
                  ),
                  onTap: () => opened = true,
                ),
              ],
            ),
          ),
        ),
      );
      await tester.tap(find.text('Completed'));
      expect(selected, 'done');
      await tester.tap(find.byIcon(Icons.more_vert));
      expect(menu, isTrue);
      expect(opened, isFalse);
      await tester.tap(find.text('Riyadh'));
      expect(opened, isTrue);
      expect(tester.takeException(), isNull);
    },
  );
  testWidgets(
    'Arabic route card and date remain readable on a narrow phone with large text',
    (tester) async {
      final old = OneSpacePhrases.lang;
      OneSpacePhrases.lang = 'ar';
      addTearDown(() {
        OneSpacePhrases.lang = old;
      });
      await tester.binding.setSurfaceSize(const Size(320, 850));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      await tester.pumpWidget(
        MaterialApp(
          theme: ThemeData.dark(),
          home: Scaffold(
            body: Directionality(
              textDirection: TextDirection.rtl,
              child: MediaQuery(
                data: const MediaQueryData(
                  size: Size(320, 850),
                  textScaler: TextScaler.linear(2),
                ),
                child: ListView(
                  children: [
                    PlanEntry(
                      header: const JourneyRoute(
                        origin: 'الرياض',
                        destination: 'القاهرة',
                        mode: Icons.flight,
                        oneWay: false,
                      ),
                      leading: PlanDateStamp(DateTime(2026, 12, 19)),
                      title: const Text('رحلة عائلية'),
                      subtitle: const Text('الخطط القادمة'),
                      trailing: IconButton(
                        onPressed: () {},
                        icon: const Icon(Icons.more_vert),
                      ),
                      onTap: () {},
                    ),
                    PlanTabs(
                      options: const {'open': 'Open', 'done': 'Completed'},
                      value: 'open',
                      onChanged: (_) {},
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      );
      expect(find.text('من'), findsOneWidget);
      expect(find.text('إلى'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );
}
