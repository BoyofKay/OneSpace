import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:onespace/core/app_env.dart';
import 'package:onespace/features/notifications/announcement_settings.dart';
import 'package:onespace/features/notifications/promo_message.dart';
import 'package:onespace/features/notifications/promo_prompts.dart';
import 'package:onespace/features/subscriptions/subscription_screen.dart';
import 'package:onespace/l10n/phrases.dart';
import 'package:onespace/main.dart' show OneSpaceApp;

void main() {
  tearDown(() => OneSpacePhrases.lang = 'en');

  final now = DateTime.utc(2027, 1, 1, 9);
  Map<String, dynamic> message({String until = '2027-01-01T21:00:00Z'}) => {
    'id': 'n1',
    'kind': 'announcement',
    'push_title': 'Happy New Year',
    'push_body': 'Start a counter for it.',
    'promo': {
      'art': 'photo:new_year',
      'target': 'today',
      'cta': 'Start a counter',
      'popup_until': until,
    },
  };

  /// Opens Today and returns what the prompts wrote.
  Future<List<String>> openApp(
    WidgetTester tester, {
    AnnouncementChoice choice = const AnnouncementChoice(
      enabled: true,
      popup: true,
    ),
    Map<String, dynamic>? unread,
    bool asked = false,
    bool covered = false,
    bool ar = false,
    bool saveFails = false,
    Size size = const Size(320, 640),
    double textScale = 1,
  }) async {
    OneSpacePhrases.lang = ar ? 'ar' : 'en';
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = size;
    addTearDown(tester.view.reset);
    final log = <String>[];
    var isAsked = asked;
    final prompts = PromoPrompts(
      currentUser: () => 'one',
      choice: () async => choice,
      answer: (on) async {
        log.add('answer $on');
        return saveFails ? !on : on;
      },
      unread: (_, _) async => unread,
      markRead: (_, id) async => log.add('read $id'),
      asked: (_) async => isAsked,
      setAsked: (_) async {
        isAsked = true;
        log.add('asked');
      },
      opened: () async {},
      settle: Duration.zero,
      now: () => now,
    );
    late BuildContext home;
    await tester.pumpWidget(
      MaterialApp(
        locale: Locale(OneSpacePhrases.lang),
        localizationsDelegates: OneSpaceApp.localizationDelegates,
        supportedLocales: const [Locale('en'), Locale('ar')],
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context)
              .copyWith(textScaler: TextScaler.linear(textScale)),
          child: child!,
        ),
        home: Scaffold(
          body: Builder(
            builder: (context) {
              home = context;
              return const Text('Today page');
            },
          ),
        ),
      ),
    );
    if (covered) {
      Navigator.of(home).push(
        MaterialPageRoute<void>(builder: (_) => const Text('Tapped item')),
      );
      await tester.pumpAndSettle();
    }
    prompts.maybeShow(home);
    prompts.maybeShow(home);
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    return log;
  }

  for (final ar in [false, true]) {
    for (final on in [true, false]) {
      testWidgets(
        'The question fits a small phone, ${ar ? "Arabic" : "English"}, '
        '${on ? "Android" : "iPhone"}',
        (tester) async {
          final log = await openApp(
            tester,
            choice: AnnouncementChoice(enabled: on, ask: true),
            unread: message(),
            ar: ar,
            textScale: 1.6,
          );
          expect(find.byType(PromoDialog), findsOneWidget);
          expect(find.text('Happy New Year'), findsNothing);
          expect(log, ['asked']);
          final yes = find.byType(FilledButton);
          await tester.ensureVisible(yes);
          await tester.pumpAndSettle();
          await tester.tap(yes);
          await tester.pumpAndSettle();
          expect(log, ['asked', 'answer true']);
          expect(find.byType(PromoDialog), findsNothing);
        },
      );
    }
  }

  testWidgets('No saves a no, and closing saves nothing', (tester) async {
    var log = await openApp(
      tester,
      choice: const AnnouncementChoice(enabled: true, ask: true),
      size: const Size(400, 900),
    );
    await tester.tap(find.text('Turn them off'));
    await tester.pumpAndSettle();
    expect(log, ['asked', 'answer false']);

    log = await openApp(
      tester,
      choice: const AnnouncementChoice(enabled: false, ask: true),
      size: const Size(400, 900),
    );
    await tester.tap(find.byTooltip('Close'));
    await tester.pumpAndSettle();
    expect(log, ['asked']);
  });

  testWidgets('A choice that was not saved is not hidden', (tester) async {
    await openApp(
      tester,
      choice: const AnnouncementChoice(enabled: true, ask: true),
      saveFails: true,
      size: const Size(400, 900),
    );
    await tester.tap(find.text('Turn them off'));
    await tester.pumpAndSettle();
    expect(
      find.text(
        'Your choice was not saved. Set it in Me → Your data and account.',
      ),
      findsOneWidget,
    );
  });

  testWidgets('An unread message pops up once and is then read', (
    tester,
  ) async {
    final log = await openApp(tester, unread: message(), asked: true);
    expect(find.text('Happy New Year'), findsOneWidget);
    expect(find.text('Start a counter'), findsOneWidget);
    // Leaving the app now must not lose it: it is read once it is closed.
    expect(log, isEmpty);
    await tester.tap(find.text('Not now'));
    await tester.pumpAndSettle();
    expect(log, ['read n1']);
  });

  testWidgets('A tapped notification is not shown a second time by the app', (
    tester,
  ) async {
    PromoPopup.tapped('n1');
    addTearDown(() => PromoPopup.tapped(''));
    final log = await openApp(tester, unread: message(), asked: true);
    expect(find.byType(PromoDialog), findsNothing);
    expect(log, isEmpty);
  });

  testWidgets('One pop-up per message, and the phone button closes it', (
    tester,
  ) async {
    final log = await openApp(tester, unread: message(), asked: true);
    final context = tester.element(find.text('Today page'));
    unawaited(
      PromoPopup.show(
        context,
        message(),
        PromoMessage.of(message())!,
        markRead: () async {},
      ),
    );
    await tester.pumpAndSettle();
    expect(find.byType(PromoDialog), findsOneWidget);
    PromoPopup.close();
    await tester.pumpAndSettle();
    expect(find.byType(PromoDialog), findsNothing);
    expect(find.text('Today page'), findsOneWidget);
    // Not an answer, so it is not read here, and the next message can show.
    expect(log, isEmpty);
    var ended = false;
    for (final id in ['n2', 'n3']) {
      unawaited(
        PromoPopup.show(
          context,
          {...message(), 'id': id},
          PromoMessage.of(message())!,
          markRead: () async => log.add('read $id'),
        ).then((_) => ended = true),
      );
      await tester.pumpAndSettle();
      expect(find.byType(PromoDialog), findsOneWidget);
    }
    expect(ended, isTrue);
    await tester.tap(find.text('Not now'));
    await tester.pumpAndSettle();
    expect(log, ['read n3']);
  });

  testWidgets('After a no, an unread message does not pop up', (tester) async {
    final log = await openApp(
      tester,
      choice: const AnnouncementChoice(enabled: false),
      unread: message(),
      asked: true,
    );
    expect(find.byType(PromoDialog), findsNothing);
    expect(log, isEmpty);
  });

  testWidgets('An old holiday, or a tapped notification, shows no pop-up', (
    tester,
  ) async {
    var log = await openApp(
      tester,
      unread: message(until: '2027-01-01T08:59:00Z'),
      asked: true,
    );
    expect(find.byType(PromoDialog), findsNothing);
    expect(log, isEmpty);

    log = await openApp(tester, unread: message(), covered: true);
    expect(find.byType(PromoDialog), findsNothing);
    expect(log, isEmpty);
  });

  test('Every message leads to a screen and has a picture in the app', () {
    final sql = File('supabase/schema/0356_promotional_messages.sql')
        .readAsStringSync();
    final rows = RegExp(
      r"^ \('[a-z0-9_]+','(?:comeback|idea|holiday)',(?:\d+|null),'[a-z]+','([a-z]+)','([a-z_:]+)',",
      multiLine: true,
    ).allMatches(sql).toList();
    expect(rows, hasLength(43));
    for (final row in rows) {
      final target = row.group(1)!, art = row.group(2)!;
      expect(
        target == 'today' || PromoMessage.screen(target) != null,
        isTrue,
        reason: target,
      );
      final file = PromoArt.photo(art) ?? 'assets/space/$art.png';
      expect(File(file).existsSync(), isTrue, reason: file);
    }
  });

  test('Subscription notices open the subscription page', () {
    final sql = File('supabase/schema/0359_subscription_notices.sql')
        .readAsStringSync();
    final rows = RegExp(
      r"^ \('sub_[a-z0-9_]+','subscription','all','([a-z]+)','([a-z]+)',",
      multiLine: true,
    ).allMatches(sql).toList();
    expect(rows, hasLength(7));
    for (final row in rows) {
      expect(PromoMessage.screen(row.group(1)!), isA<SubscriptionScreen>());
      expect(File('assets/space/${row.group(2)}.png').existsSync(), isTrue);
    }
  });

  test('A photo from the Command Center comes only from our own storage', () {
    const id = '0f0e8a3c-1b2d-4c5e-8f90-a1b2c3d4e5f6';
    expect(
      PromoArt.uploaded('upload:$id'),
      '${OneSpaceEnv.supabaseUrl}/storage/v1/object/public/onespace-promo/$id.jpg',
    );
    for (final name in [
      'trips',
      'photo:spring',
      'upload:https://x.y',
      'upload:../$id',
    ]) {
      expect(PromoArt.uploaded(name), isNull);
    }
  });

  test('Only automatic announcements count, and only phones receive them', () {
    expect(PromoMessage.of({'kind': 'announcement'}), isNull);
    expect(PromoMessage.of({...message(), 'kind': 'letter'}), isNull);
    expect(PromoArt.photo('photo:../secret'), isNull);
    debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
    expect(promoPlatform, 'ios');
    debugDefaultTargetPlatformOverride = null;
  });

  test('Arabic has every new phrase', () {
    OneSpacePhrases.lang = 'ar';
    for (final on in [true, false]) {
      final q = promoQuestion(startsOn: on);
      for (final s in [q.title, q.body, q.button, q.quiet, q.note!]) {
        expect(s, matches(RegExp('[\u0600-\u06ff]')));
      }
    }
  });
}
