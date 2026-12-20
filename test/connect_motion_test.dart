import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:onespace/features/connect/connect_surfaces.dart';
import 'package:onespace/features/connect/gesture_preview.dart';
import 'package:onespace/features/connect/paper_sky.dart';
import 'package:onespace/l10n/phrases.dart';

void main() {
  tearDown(() => OneSpacePhrases.lang = 'en');
  Widget samples({
    required MediaQueryData media,
    required VoidCallback open,
    int selected = 2,
    bool paired = true,
  }) => MaterialApp(
    theme: ThemeData.dark(),
    home: Scaffold(
      body: Directionality(
        textDirection: TextDirection.rtl,
        child: MediaQuery(
          data: media,
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(16),
            child: Column(
              children: [
                const PaperSky(
                  post: true,
                  child: SizedBox(width: 320, height: 136),
                ),
                GesturePreview(paired: paired, onTap: open),
                MoodFaces(selected: selected, onChanged: null),
                const LetterPaper(draft: true, children: [Text('مسودة')]),
                const LetterPaper(children: [Text('رسالة')]),
              ],
            ),
          ),
        ),
      ),
    ),
  );

  testWidgets(
    'Decorations settle, respond to press, and never open the picker before release',
    (tester) async {
      var taps = 0;
      await tester.pumpWidget(
        samples(media: const MediaQueryData(), open: () => taps++),
      );
      final gesture = find.byType(GesturePreview);
      final artScale = find.descendant(
        of: gesture,
        matching: find.byType(AnimatedScale),
      );
      expect(tester.widget<AnimatedScale>(artScale).scale, 1);
      await tester.pump(const Duration(milliseconds: 160));
      final down = await tester.startGesture(tester.getCenter(gesture));
      await tester.pump(const Duration(milliseconds: 150));
      await tester.pump();
      expect(tester.widget<AnimatedScale>(artScale).scale, lessThan(1));
      expect(taps, 0);
      await down.up();
      expect(taps, 1);
      await tester.pumpAndSettle();
      expect(tester.widget<AnimatedScale>(artScale).scale, 1);
      expect(tester.binding.hasScheduledFrame, isFalse);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'Reduced motion, accessible navigation and high contrast keep all artwork still',
    (tester) async {
      OneSpacePhrases.lang = 'ar';
      await tester.binding.setSurfaceSize(const Size(320, 720));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      for (final media in const [
        MediaQueryData(disableAnimations: true),
        MediaQueryData(accessibleNavigation: true),
        MediaQueryData(highContrast: true),
      ]) {
        await tester.pumpWidget(
          samples(
            media: media.copyWith(textScaler: const TextScaler.linear(2)),
            open: () {},
            paired: false,
          ),
        );
        await tester.pumpAndSettle();
        for (final type in [GesturePreview, PaperSky]) {
          final tween = tester.widget<TweenAnimationBuilder<double>>(
            find
                .descendant(
                  of: find.byType(type),
                  matching: find.byType(TweenAnimationBuilder<double>),
                )
                .first,
          );
          expect(tween.duration, Duration.zero);
          expect(tween.tween.begin, 1);
        }
        expect(
          tester
              .widgetList<AnimatedScale>(find.byType(AnimatedScale))
              .every((w) => w.duration == Duration.zero),
          isTrue,
        );
        expect(tester.binding.hasScheduledFrame, isFalse);
        expect(tester.takeException(), isNull);
      }
    },
  );

  testWidgets(
    'Gesture lift stops immediately when the phone changes to reduced motion',
    (tester) async {
      await tester.pumpWidget(
        samples(media: const MediaQueryData(), open: () {}),
      );
      await tester.pump(const Duration(milliseconds: 112));
      await tester.pumpWidget(
        samples(
          media: const MediaQueryData(disableAnimations: true),
          selected: 4,
          open: () {},
        ),
      );
      await tester.pump();
      expect(tester.binding.hasScheduledFrame, isFalse);
      expect(tester.takeException(), isNull);
    },
  );
}
