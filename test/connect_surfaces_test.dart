import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:onespace/features/connect/connect_surfaces.dart';
import 'package:onespace/l10n/phrases.dart';

void main() {
  tearDown(() => OneSpacePhrases.lang = 'en');

  testWidgets(
    'feeling editor keeps the one through five mapping and respects read only access',
    (tester) async {
      var chosen = 0;
      Future<void> show(bool enabled) => tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: FeelingScale(
              value: 3,
              onChanged: enabled ? (m) => chosen = m : null,
            ),
          ),
        ),
      );
      await show(true);
      for (final i in [5, 4, 3, 2, 1]) {
        await tester.tap(find.byKey(Key('mood-$i')));
        expect(chosen, i);
      }
      await show(false);
      await tester.tap(find.byKey(const Key('mood-5')));
      expect(chosen, 1);
    },
  );

  testWidgets(
    'dark Arabic small screen supports large text and keeps letter and shelf actions reachable',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(320, 640));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      OneSpacePhrases.lang = 'ar';
      int taps = 0;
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
                ),
                child: SingleChildScrollView(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    children: [
                      ConnectShelf(
                        children: [
                          ConnectTile(
                            title: 'الكتب والمقالات',
                            subtitle: 'أربعة كتب للقراءة',
                            symbol: const Icon(Icons.book),
                            accent: sage,
                            onTap: () => taps++,
                          ),
                        ],
                      ),
                      LetterPaper(
                        onTap: () => taps++,
                        children: const [Text('رسالة إلى شريك حياتي')],
                      ),
                      const FeelingScale(value: 4, onChanged: null),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      );
      expect(tester.takeException(), isNull);
      for (final label in ['الكتب والمقالات', 'رسالة إلى شريك حياتي']) {
        await tester.ensureVisible(find.text(label));
        await tester.pumpAndSettle();
        await tester.tap(find.text(label));
      }
      expect(taps, 2);
      expect(tester.takeException(), isNull);
    },
  );
}
