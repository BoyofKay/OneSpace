// ignore_for_file: depend_on_referenced_packages
import 'dart:convert';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';
import 'package:onespace/core/current_space_cache.dart';
import 'package:onespace/features/spaces/invitation_link_inbox.dart';
import 'package:onespace/features/spaces/shared_space_screen.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:shared_preferences_platform_interface/in_memory_shared_preferences_async.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_async_platform_interface.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// D227: Today is ready to use on the first opening, with a partner optional.
void main() {
  const me = '11111111-1111-4111-8111-111111111111';
  const own = '22222222-2222-4222-8222-222222222222';
  const theirs = '33333333-3333-4333-8333-333333333333';
  final code = 'ab' * 32;

  // A small stand-in for the server rules in 0363.
  String? space;
  var members = 0;
  var neverHadSpace = true;
  var functionExists = true;
  String? invitation;
  final calls = <String>[];

  Object? answer(String name) {
    calls.add(name);
    switch (name) {
      case 'onespace_today':
        return space == null
            ? null
            : {
                'space_id': space,
                'space_name': 'Our Space',
                'member_count': members,
                'members': [
                  {'user_id': me, 'name': 'Sam', 'is_me': true},
                  if (members > 1)
                    {'user_id': own, 'name': 'Alex', 'is_me': false},
                ],
              };
      case 'open_my_space':
        final opened = space == null && neverHadSpace;
        if (opened) {
          space = own;
          members = 1;
          neverHadSpace = false;
        }
        return {'space_id': space, 'opened': opened};
      case 'qa_find_my_addressed_invitation':
        return invitation == null
            ? {'status': 'none'}
            : {'status': 'ready', 'code': invitation};
      case 'resolve_my_addressed_invitation':
        return {'status': 'ready', 'code': invitation};
      case 'accept_invitation':
        space = theirs;
        members = 2;
        invitation = null;
        return theirs;
      case 'create_space':
        space = own;
        members = 1;
        return own;
    }
    return null;
  }

  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    SharedPreferences.setMockInitialValues({});
    FlutterSecureStorage.setMockInitialValues({});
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
      httpClient: MockClient((request) async {
        final path = request.url.path;
        final rpc = path.contains('/rpc/') ? path.split('/').last : null;
        final missing = rpc == 'open_my_space' && !functionExists;
        final Object? body = missing
            ? {'code': 'PGRST202', 'message': 'not found'}
            : rpc != null
            ? answer(rpc)
            : (request.headers['accept'] ?? '').contains('vnd.pgrst.object')
            ? <String, Object?>{}
            : <Object?>[];
        return http.Response(
          jsonEncode(body),
          missing ? 404 : 200,
          headers: {'content-type': 'application/json; charset=utf-8'},
          request: request,
        );
      }),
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
          'email': 'sam@example.invalid',
          'app_metadata': <String, Object?>{},
          'user_metadata': <String, Object?>{},
          'created_at': '2026-12-24T00:00:00Z',
        },
      }),
    );
  });

  setUp(() async {
    SharedPreferencesAsyncPlatform.instance =
        InMemorySharedPreferencesAsync.empty();
    space = null;
    members = 0;
    neverHadSpace = true;
    functionExists = true;
    invitation = null;
    calls.clear();
    CurrentSpaceCache.instance.clear();
    await InvitationLinkInbox.instance.clear();
  });

  Future<void> open(WidgetTester tester) async {
    tester.view.physicalSize = const Size(400, 3000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      const MaterialApp(home: Scaffold(body: SharedSpaceScreen())),
    );
    for (var i = 0; i < 12; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 10)),
      );
      await tester.pump(const Duration(milliseconds: 50));
    }
  }

  Future<void> settle(WidgetTester tester) async {
    for (var i = 0; i < 12; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 10)),
      );
      await tester.pump(const Duration(milliseconds: 50));
    }
  }

  testWidgets('A new person lands on a Today they can use', (tester) async {
    await open(tester);
    expect(tester.takeException(), isNull);
    expect(CurrentSpaceCache.hasSpace.value, isTrue);
    expect(CurrentSpaceCache.paired.value, isFalse);
    expect(find.text('Your personal OneSpace is ready'), findsNothing);
    expect(find.byKey(const Key('joinSpaceInvitationCode')), findsNothing);
    expect(find.text('Invite my partner'), findsOneWidget);
    expect(calls.where((c) => c == 'open_my_space').length, 1);
  });

  testWidgets('After leaving a space the three choices remain', (tester) async {
    neverHadSpace = false;
    await open(tester);
    expect(CurrentSpaceCache.hasSpace.value, isFalse);
    expect(find.byKey(const Key('joinSpaceInvitationCode')), findsOneWidget);
    expect(find.text('Invite my partner'), findsOneWidget);
    expect(find.text('Create a shared space manually'), findsOneWidget);
  });

  testWidgets('A server without the new function keeps the old start page', (
    tester,
  ) async {
    functionExists = false;
    await open(tester);
    expect(find.byKey(const Key('joinSpaceInvitationCode')), findsOneWidget);
    expect(find.textContaining('not found'), findsNothing);
  });

  testWidgets('Someone invited uses the app at once and can accept', (
    tester,
  ) async {
    invitation = code;
    await open(tester);
    expect(CurrentSpaceCache.hasSpace.value, isTrue);
    expect(find.text('You have an invitation'), findsOneWidget);
    expect(find.text('Your own items stay private to you.'), findsOneWidget);
    expect(calls, isNot(contains('accept_invitation')));

    await tester.tap(find.byKey(const Key('completePendingInvitation')));
    await settle(tester);
    expect(calls, contains('accept_invitation'));
    expect(CurrentSpaceCache.paired.value, isTrue);
    expect(find.text('You have an invitation'), findsNothing);
    expect(find.text('Invite my partner'), findsNothing);
  });

  testWidgets('Not now puts the invitation away and keeps the space', (
    tester,
  ) async {
    invitation = code;
    await open(tester);
    await tester.tap(find.text('Not now'));
    await settle(tester);
    expect(find.text('You have an invitation'), findsNothing);
    expect(calls, isNot(contains('accept_invitation')));
    expect(calls, isNot(contains('decline_my_invitation')));
    expect(CurrentSpaceCache.hasSpace.value, isTrue);
  });

  testWidgets('A code can be typed from an own space', (tester) async {
    await open(tester);
    await tester.tap(find.byKey(const Key('haveInvitationCode')));
    await tester.pump();
    invitation = code;
    await tester.enterText(
      find.byKey(const Key('joinSpaceInvitationCode')),
      code,
    );
    await tester.tap(find.byKey(const Key('joinSpaceSingleAction')));
    await settle(tester);
    expect(calls, contains('accept_invitation'));
    expect(CurrentSpaceCache.paired.value, isTrue);
    expect(find.byKey(const Key('joinSpaceInvitationCode')), findsNothing);
  });
}
