import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:onespace/features/notifications/announcement_settings.dart';
import 'package:onespace/features/notifications/notification_context.dart';
import 'package:onespace/features/notifications/notifications_screen.dart';
import 'package:onespace/l10n/phrases.dart';
import 'package:onespace/main.dart' show OneSpaceApp;

void main() {
  tearDown(() => OneSpacePhrases.lang = 'en');
  Future<void> open(WidgetTester tester, Widget body, {bool ar = false}) async {
    OneSpacePhrases.lang = ar ? 'ar' : 'en';
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(320, 700);
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        locale: Locale(OneSpacePhrases.lang),
        localizationsDelegates: OneSpaceApp.localizationDelegates,
        supportedLocales: const [Locale('en'), Locale('ar')],
        home: Scaffold(body: SingleChildScrollView(child: body)),
      ),
    );
    await tester.pumpAndSettle();
  }

  for (final ar in [false, true]) {
    testWidgets(
      'Opt-in is explicit and opt-out can be saved in ${ar ? "Arabic" : "English"}',
      (tester) async {
        final choices = <bool>[];
        await open(
          tester,
          AnnouncementPreference(
            currentUser: () => 'one',
            read: () async => false,
            write: (next) async {
              choices.add(next);
              return next;
            },
          ),
          ar: ar,
        );
        expect(
          find.text(ar ? 'أخبار OneSpace' : 'OneSpace announcements'),
          findsOneWidget,
        );
        final toggle = find.byType(SwitchListTile);
        expect(tester.widget<SwitchListTile>(toggle).value, isFalse);
        expect(choices, isEmpty);
        for (final next in [true, false]) {
          await tester.tap(toggle);
          await tester.pumpAndSettle();
          expect(tester.widget<SwitchListTile>(toggle).value, next);
        }
        expect(choices, [true, false]);
        expect(tester.takeException(), isNull);
      },
    );
  }

  testWidgets(
    'After an uncertain save, Retry reads the server instead of opting in again',
    (tester) async {
      int writes = 0;
      await open(
        tester,
        AnnouncementPreference(
          currentUser: () => 'one',
          read: () async => writes == 1,
          write: (next) async {
            writes++;
            throw TimeoutException('Lost response');
          },
        ),
      );
      await tester.tap(find.byType(SwitchListTile));
      await tester.pumpAndSettle();
      expect(find.byType(SwitchListTile), findsNothing);
      await tester.tap(find.text('Retry'));
      await tester.pumpAndSettle();
      expect(writes, 1);
      expect(
        tester.widget<SwitchListTile>(find.byType(SwitchListTile)).value,
        isTrue,
      );
    },
  );

  testWidgets('An account switch does not apply consent to the next user', (
    tester,
  ) async {
    String user = 'one';
    int writes = 0;
    await open(
      tester,
      AnnouncementPreference(
        currentUser: () => user,
        read: () async => true,
        write: (next) async {
          writes++;
          return next;
        },
      ),
    );
    user = 'two';
    await tester.tap(find.byType(SwitchListTile));
    await tester.pumpAndSettle();
    expect(writes, 0);
    expect(find.byType(SwitchListTile), findsNothing);
  });

  testWidgets(
    'A tapped announcement shows the full exact message as plain text',
    (tester) async {
      const message = {
        'kind': 'announcement',
        'push_title': 'Calendar',
        'push_body': 'Enjoy your day.',
        'read_at': null,
      };
      expect(
        NotificationCategories.matches(message, NotificationCategories.unread),
        isTrue,
      );
      expect(
        NotificationCategories.matches(message, NotificationCategories.plans),
        isFalse,
      );
      expect(
        NotificationCategories.matches(
          message,
          NotificationCategories.announcements,
        ),
        isTrue,
      );
      await open(tester, const AnnouncementDialog(item: message), ar: true);
      expect(find.text('Calendar'), findsOneWidget);
      expect(find.text('Enjoy your day.'), findsOneWidget);
      expect(find.text('إغلاق'), findsOneWidget);
    },
  );
}
