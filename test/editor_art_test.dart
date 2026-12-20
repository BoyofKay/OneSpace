import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:onespace/core/editor_scaffold.dart';
import 'package:onespace/theme/editor_art.dart';

const _symbols = [
  Icons.checklist_rounded,
  Icons.hourglass_bottom_outlined,
  Icons.explore_outlined,
  Icons.edit_calendar_outlined,
  Icons.alarm_rounded,
  Icons.favorite_border_rounded,
  Icons.mail_outline_rounded,
  Icons.mail_outline,
  Icons.confirmation_number_outlined,
  Icons.card_giftcard_outlined,
  Icons.shopping_bag_outlined,
  Icons.celebration_outlined,
  Icons.route_outlined,
  Icons.flight_takeoff_rounded,
  Icons.photo_camera_front_outlined,
  Icons.photo_album_outlined,
  Icons.chat_bubble_outline,
  Icons.mood_outlined,
  Icons.lock_outline_rounded,
  Icons.inbox_outlined,
];

Widget _header({required MediaQueryData media, bool rtl = false}) =>
    MaterialApp(
      theme: ThemeData(brightness: rtl ? Brightness.dark : Brightness.light),
      home: Directionality(
        textDirection: rtl ? TextDirection.rtl : TextDirection.ltr,
        child: MediaQuery(
          data: media,
          child: Scaffold(
            body: Wrap(
              children: [
                for (final symbol in _symbols)
                  SizedBox(
                    width: 148,
                    height: 56,
                    child: EditorIllustration(symbol),
                  ),
              ],
            ),
          ),
        ),
      ),
    );

void main() {
  testWidgets(
    'Every miniature enters once, settles, and stays still on rebuild',
    (tester) async {
      for (final rtl in [false, true]) {
        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pumpWidget(
          _header(media: const MediaQueryData(), rtl: rtl),
        );
        expect(find.byType(EditorArt), findsNWidgets(_symbols.length));
        await tester.pump(const Duration(milliseconds: 210));
        expect(tester.hasRunningAnimations, isTrue);
        await tester.pump(const Duration(milliseconds: 540));
        expect(tester.hasRunningAnimations, isFalse);
        await tester.pumpWidget(
          _header(media: const MediaQueryData(), rtl: rtl),
        );
        expect(tester.hasRunningAnimations, isFalse);
        expect(tester.takeException(), isNull);
      }
    },
  );
  testWidgets(
    'Reduced motion and accessible navigation use the static frame, high contrast omits art',
    (tester) async {
      for (final data in [
        const MediaQueryData(disableAnimations: true),
        const MediaQueryData(accessibleNavigation: true),
        const MediaQueryData(highContrast: true),
      ]) {
        await tester.pumpWidget(_header(media: data));
        expect(
          find.byType(EditorArt),
          findsNWidgets(data.highContrast ? 0 : _symbols.length),
        );
        expect(tester.hasRunningAnimations, isFalse);
        expect(tester.takeException(), isNull);
      }
    },
  );
  testWidgets(
    'Crowded app bar retains title and tappable controls in both reading directions',
    (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(320, 690);
      addTearDown(tester.view.reset);
      var taps = 0;
      for (final rtl in [true, false]) {
        await tester.pumpWidget(
          MaterialApp(
            home: Directionality(
              textDirection: rtl ? TextDirection.rtl : TextDirection.ltr,
              child: Scaffold(
                appBar: AppBar(
                  title: Text(
                    rtl
                        ? 'عدّل عنوان دفتر الذكريات'
                        : 'Edit my illustrated scrapbook',
                  ),
                  flexibleSpace: const EditorIllustration(
                    Icons.auto_stories_outlined,
                  ),
                  actions: [
                    IconButton(
                      onPressed: () {
                        taps++;
                      },
                      icon: const Icon(Icons.visibility_outlined),
                    ),
                  ],
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        await tester.tap(find.byType(IconButton));
        final image = tester.getRect(find.byType(EditorArt));
        final action = tester.getRect(find.byType(IconButton));
        expect(image.overlaps(action), isFalse);
        expect(tester.takeException(), isNull);
      }
      expect(taps, 2);
    },
  );
}
