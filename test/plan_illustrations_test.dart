import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:onespace/features/plans/plan_surfaces.dart';
import 'package:onespace/theme/space_design.dart';

class _PlanHost extends StatefulWidget {
  const _PlanHost();
  @override
  State<_PlanHost> createState() => _PlanHostState();
}

class _PlanHostState extends State<_PlanHost> with PlanRecordView<_PlanHost> {
  @override
  Widget build(BuildContext context) => SpacePaper(
    'plan',
    child: Scaffold(
      backgroundColor: Colors.transparent,
      appBar: planBar(
        context,
        title: recordId == null ? 'Activities' : 'Options',
        art: recordId == null ? 'activities' : 'compare',
        actions: [
          IconButton(icon: const Icon(Icons.more_horiz), onPressed: () {}),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.symmetric(horizontal: 16),
        children: [
          if (recordId == null) ...[
            PlanTabs(
              options: const {'open': 'Open', 'done': 'Completed'},
              segmented: true,
              value: 'open',
              onChanged: (_) {},
            ),
            PlanSearch(label: 'Search activities', onChanged: (_) {}),
            const SizedBox(height: 14),
            PlanEntry(
              leading: const SpaceArt('activities', width: 52),
              title: const Text('A weekend workshop'),
              subtitle: const Text('Exploring'),
              trailing: const Icon(Icons.chevron_right),
              onTap: () => showRecord('record'),
            ),
          ] else
            const Text('Compare options'),
        ],
      ),
    ),
  );
}

void main() {
  testWidgets(
    'A planning detail opens in place and the phone back gesture restores its collection',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(320, 760));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      for (final rtl in [false, true]) {
        await tester.pumpWidget(
          MaterialApp(
            theme: rtl ? ThemeData.dark() : ThemeData.light(),
            home: Builder(
              builder: (context) => MediaQuery(
                data: MediaQuery.of(context)
                    .copyWith(textScaler: TextScaler.linear(rtl ? 1.8 : 1)),
                child: Directionality(
                  textDirection: rtl ? TextDirection.rtl : TextDirection.ltr,
                  child: const _PlanHost(),
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(find.text('Activities'), findsOneWidget);
        final headerArt = find.descendant(
          of: find.byType(AppBar),
          matching: find.byType(SpaceArt),
        );
        expect(tester.widget<SpaceArt>(headerArt).name, 'activities');
        await tester.tap(find.text('A weekend workshop'));
        await tester.pumpAndSettle();
        expect(find.text('Compare options'), findsOneWidget);
        expect(tester.widget<SpaceArt>(headerArt).name, 'compare');
        await tester.binding.handlePopRoute();
        await tester.pumpAndSettle();
        expect(find.text('A weekend workshop'), findsOneWidget);
        expect(tester.takeException(), isNull);
      }
    },
  );
}
