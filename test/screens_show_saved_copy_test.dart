import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';
import 'package:onespace/core/current_space_cache.dart';
import 'package:onespace/core/saved_reads.dart';
import 'package:onespace/core/storage_scopes_cache.dart';
import 'package:onespace/features/calendar/calendar_rules.dart';
import 'package:onespace/features/calendar/calendar_screen.dart';
import 'package:onespace/features/memories/selfie_calendar_screen.dart';
import 'package:onespace/features/plans/plans_screen.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// How long a screen takes to show its contents when every request takes
/// 0.4 seconds, as measured from Riyadh to the QA server on 24 Dec 2026.
void main() {
  const me = '11111111-1111-4111-8111-111111111111';
  const trip = Duration(milliseconds: 400);
  final today = CalendarRules.sqlDate(DateTime.now());
  var requests = 0;
  var offline = false;
  var title = 'Dentist';

  Object? answer(http.Request r) => switch (r.url.pathSegments.last) {
    'my_storage_scopes' => {'private_space_id': me, 'shared_space_id': null},
    'spaces' => [
      {'id': me},
    ],
    'space_events' => [
      {
        'id': 'e1',
        'private_space_id': me,
        'created_by': me,
        'title': title,
        'event_date': today,
        'kind': 'event',
        'recurrence': 'none',
        'visibility': 'private',
      },
    ],
    'tasks' when !r.url.query.contains('target_date%2C') => [
      {
        'id': 't1',
        'private_space_id': me,
        'created_by': me,
        'title': 'Buy milk',
        'status': 'open',
        'visibility': 'private',
        'created_at': '2026-12-24T10:00:00Z',
        'updated_at': '2026-12-24T10:00:00Z',
      },
    ],
    _ => <Object?>[],
  };

  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    SharedPreferences.setMockInitialValues({
      'qa_holiday_default_done_$me': true,
    });
    FlutterSecureStorage.setMockInitialValues({});
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
          const MethodChannel('flutter_timezone'),
          (_) async => null,
        );
    // Files cannot be read in a widget test; the copies stay in memory.
    SavedReads.baseFolder = () async => throw const FileSystemException();
    final payload = base64Url
        .encode(utf8.encode(jsonEncode({'sub': me, 'exp': 4102444800})))
        .replaceAll('=', '');
    await Supabase.initialize(
      url: 'https://example.invalid',
      publishableKey: 'test',
      authOptions: const FlutterAuthClientOptions(
        localStorage: EmptyLocalStorage(),
        autoRefreshToken: false,
        detectSessionInUri: false,
      ),
      httpClient: SavedReadsClient(
        MockClient((r) async {
          requests++;
          final body = jsonEncode(answer(r));
          await Future<void>.delayed(trip);
          if (offline) return http.Response('{}', 500, request: r);
          return http.Response(
            body,
            200,
            headers: {'content-type': 'application/json; charset=utf-8'},
            request: r,
          );
        }),
      ),
    );
    await Supabase.instance.client.auth.recoverSession(
      jsonEncode({
        'access_token': 'e30.$payload.c2ln',
        'token_type': 'bearer',
        'expires_in': 3600,
        'expires_at': 4102444800,
        'refresh_token': 'r',
        'user': {
          'id': me,
          'aud': 'authenticated',
          'created_at': '2026-01-01T00:00:00Z',
          'app_metadata': <String, Object?>{},
          'user_metadata': <String, Object?>{},
        },
      }),
    );
  });

  Future<int> open(WidgetTester tester, Widget screen, Finder content) async {
    // Two minutes after the last screen: nothing is remembered but the copies.
    CurrentSpaceCache.instance.clear();
    StorageScopesCache.clear();
    requests = 0;
    await tester.pumpWidget(MaterialApp(home: screen));
    var waited = 0;
    while (content.evaluate().isEmpty && waited < 5000) {
      await tester.pump(const Duration(milliseconds: 50));
      waited += 50;
    }
    return waited;
  }

  Future<void> close(WidgetTester tester) async {
    await tester.pump(const Duration(seconds: 5));
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 60));
  }

  for (final (name, screen, content) in [
    ('calendar', () => const CalendarScreen(), () => find.text(title)),
    ('to-do list', () => const PlansScreen(), () => find.text('Buy milk')),
    (
      'selfie calendar',
      () => const SelfieCalendarScreen(spaceId: ''),
      () => find.byType(SelfieMonthGrid),
    ),
  ]) {
    testWidgets('$name opens with its last contents', (tester) async {
      tester.view.physicalSize = const Size(1200, 4000);
      addTearDown(tester.view.reset);
      final first = await open(tester, screen(), content());
      await close(tester);
      final again = await open(tester, screen(), content());
      final asked = requests;
      await close(tester);
      debugPrint('$name: first $first ms, again $again ms, $asked requests');
      expect(first, lessThan(5000));
      expect(again, lessThanOrEqualTo(100));
    });
  }

  testWidgets('offline, the last contents stay beside the message', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1200, 4000);
    addTearDown(tester.view.reset);
    Widget screen() => const SelfieCalendarScreen(spaceId: '');
    await open(tester, screen(), find.byType(SelfieMonthGrid));
    await close(tester);
    offline = true;
    addTearDown(() => offline = false);
    await open(tester, screen(), find.byType(SelfieMonthGrid));
    await tester.pump(const Duration(seconds: 5));
    expect(find.textContaining('Could not load your selfies'), findsOneWidget);
    expect(find.byType(SelfieMonthGrid), findsOneWidget);
    await close(tester);
  });

  testWidgets('a change on the server replaces the saved copy', (tester) async {
    tester.view.physicalSize = const Size(1200, 4000);
    addTearDown(tester.view.reset);
    title = 'Dentist';
    await open(tester, const CalendarScreen(), find.text('Dentist'));
    await close(tester);
    title = 'Dentist moved';
    await open(tester, const CalendarScreen(), find.text('Dentist'));
    await tester.pump(const Duration(seconds: 3));
    expect(find.text('Dentist'), findsNothing);
    expect(find.text('Dentist moved'), findsWidgets);
    await close(tester);
  });
}
