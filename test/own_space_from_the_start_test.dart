// ignore_for_file: depend_on_referenced_packages
import 'dart:async';
import 'dart:convert';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';
import 'package:onespace/core/current_space_cache.dart';
import 'package:onespace/features/hubs/section_hubs.dart';
import 'package:onespace/features/spaces/invitation_link_inbox.dart';
import 'package:onespace/features/spaces/invite_partner_screen.dart';
import 'package:onespace/features/spaces/shared_space_screen.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:shared_preferences_platform_interface/in_memory_shared_preferences_async.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_async_platform_interface.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// D230: the app works from the private space; a partner is optional.
void main() {
  const me = '11111111-1111-4111-8111-111111111111';
  const own = '22222222-2222-4222-8222-222222222222';
  const theirs = '33333333-3333-4333-8333-333333333333';
  final code = 'ab' * 32;

  // A small stand-in for the server rules in 0363.
  String? shared; // the shared space, or null on my own
  var members = 0;
  String? invitation;
  final calls = <String>[];
  Completer<void>? holdLookup;
  var lookupFails = false;

  Object? answer(String name) {
    calls.add(name);
    switch (name) {
      case 'onespace_my_today':
        return {
          'space_id': shared ?? own,
          'space_name': shared == null ? 'My space' : 'Our Space',
          'is_private_space': shared == null,
          'member_count': shared == null ? 1 : members,
          'members': [
            {'user_id': me, 'name': 'Sam', 'is_me': true},
            if (members > 1) {'user_id': own, 'name': 'Alex', 'is_me': false},
          ],
        };
      case 'leave_empty_space':
        shared = null;
        members = 0;
        return true;
      case 'qa_find_my_addressed_invitation':
        return invitation == null
            ? {'status': 'none'}
            : {'status': 'ready', 'code': invitation};
      case 'resolve_my_addressed_invitation':
        return {'status': 'ready', 'code': invitation};
      case 'accept_invitation':
        shared = theirs;
        members = 2;
        invitation = null;
        return theirs;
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
        if (rpc == 'qa_find_my_addressed_invitation') {
          await holdLookup?.future;
          if (lookupFails) return http.Response('{}', 500, request: request);
        }
        final Object? body = rpc != null
            ? answer(rpc)
            : (request.headers['accept'] ?? '').contains('vnd.pgrst.object')
            ? <String, Object?>{}
            : <Object?>[];
        return http.Response(
          jsonEncode(body),
          200,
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
    shared = null;
    members = 0;
    invitation = null;
    calls.clear();
    holdLookup = null;
    lookupFails = false;
    CurrentSpaceCache.instance.clear();
    await InvitationLinkInbox.instance.clear();
  });

  Future<void> settle(WidgetTester tester) async {
    for (var i = 0; i < 14; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 10)),
      );
      await tester.pump(const Duration(milliseconds: 50));
    }
  }

  final firstPage = <bool>[];
  Future<void> open(WidgetTester tester) async {
    firstPage.clear();
    tester.view.physicalSize = const Size(400, 3000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SharedSpaceScreen(key: UniqueKey(), onFirstPage: firstPage.add),
        ),
      ),
    );
    await settle(tester);
  }

  const start = 'Your personal OneSpace is ready';
  final skip = find.byKey(const Key('skipForNow'));

  testWidgets('A new person can skip the first page and use the app', (
    tester,
  ) async {
    await open(tester);
    expect(tester.takeException(), isNull);
    expect(find.text(start), findsOneWidget);
    expect(find.byKey(const Key('joinSpaceInvitationCode')), findsOneWidget);
    expect(find.text('Scan invitation QR code'), findsOneWidget);
    expect(find.text('Invite my partner'), findsOneWidget);
    expect(find.text('Create a shared space manually'), findsNothing);
    expect(firstPage.last, isTrue);

    await tester.tap(skip);
    await settle(tester);
    expect(find.text(start), findsNothing);
    expect(firstPage.last, isFalse);
    expect(CurrentSpaceCache.hasSpace.value, isTrue);
    expect(CurrentSpaceCache.paired.value, isFalse);
    // Inviting and joining live in Connect from here on (D233).
    expect(find.text('Invite my partner'), findsNothing);
    expect(find.byKey(const Key('haveInvitationCode')), findsNothing);
    expect(calls, isNot(contains('create_space')));

    // Remembered the next time the app opens.
    await open(tester);
    expect(find.text(start), findsNothing);
  });

  testWidgets('An invitation shows on the first page', (tester) async {
    invitation = code;
    await open(tester);
    expect(find.text('You have an invitation'), findsOneWidget);
    expect(calls, isNot(contains('accept_invitation')));
    await tester.tap(find.byKey(const Key('completePendingInvitation')));
    await settle(tester);
    expect(calls, contains('accept_invitation'));
    expect(CurrentSpaceCache.paired.value, isTrue);
    expect(find.text('You have an invitation'), findsNothing);
    expect(find.text('Invite my partner'), findsNothing);
    expect(firstPage.last, isFalse);
  });

  testWidgets('The first page does not wait for the invitation check', (
    tester,
  ) async {
    invitation = code;
    holdLookup = Completer<void>();
    await open(tester);
    expect(find.text(start), findsOneWidget);
    expect(skip, findsOneWidget);
    expect(find.text('You have an invitation'), findsNothing);

    holdLookup!.complete();
    for (var i = 0; i < 6; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 10)),
      );
      await tester.pump(const Duration(milliseconds: 10));
    }
    expect(find.text('You have an invitation'), findsOneWidget);
    // A tap meant for the page that was there a moment ago does nothing.
    await tester.tap(find.byKey(const Key('completePendingInvitation')));
    await tester.pump();
    expect(calls, isNot(contains('accept_invitation')));
    await settle(tester);
    await tester.tap(find.byKey(const Key('completePendingInvitation')));
    await settle(tester);
    expect(calls, contains('accept_invitation'));
    expect(
      calls.where((c) => c == 'qa_find_my_addressed_invitation').length,
      1,
    );
  });

  testWidgets('A code being typed is not replaced by a found invitation', (
    tester,
  ) async {
    invitation = code;
    holdLookup = Completer<void>();
    await open(tester);
    final typed = 'b' * 64;
    await tester.enterText(find.byType(TextField).first, typed);
    holdLookup!.complete();
    await settle(tester);
    expect(find.text('You have an invitation'), findsNothing);
    expect(find.text(typed), findsOneWidget);
    expect(find.text(start), findsOneWidget);
  });

  testWidgets('A failed check leaves the first page usable', (tester) async {
    lookupFails = true;
    await open(tester);
    expect(find.text(start), findsOneWidget);
    expect(find.text('Retry invitation lookup'), findsOneWidget);
    await tester.tap(skip);
    await settle(tester);
    expect(find.text(start), findsNothing);
    expect(find.text('Retry invitation lookup'), findsNothing);
  });

  testWidgets('An invitation that comes later shows on Today', (tester) async {
    await open(tester);
    await tester.tap(skip);
    await settle(tester);
    invitation = code;
    await open(tester);
    expect(find.text('You have an invitation'), findsOneWidget);
    expect(find.text('Your own items stay private to you.'), findsOneWidget);
    await tester.tap(find.text('Not now'));
    await settle(tester);
    expect(find.text('You have an invitation'), findsNothing);
    expect(calls, isNot(contains('accept_invitation')));
    expect(calls, isNot(contains('decline_my_invitation')));
  });

  Widget? opened;
  var joined = 0;
  Future<void> openConnect(WidgetTester tester, {DateTime? expiry}) async {
    opened = null;
    joined = 0;
    CurrentSpaceCache.paired.value = false;
    tester.view.physicalSize = const Size(400, 3000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SectionHub(
            key: UniqueKey(),
            summary: null,
            onOpen: (page) => opened = page,
            inviteExpiry: expiry,
            onJoined: () => joined++,
          ),
        ),
      ),
    );
    await settle(tester);
  }

  final header = find.byKey(const Key('partnerSectionHeader'));
  final invite = find.byKey(const Key('connectInvitePartner'));
  final haveCode = find.byKey(const Key('haveInvitationCode'));

  testWidgets('Connect collapses the partner section to its header', (
    tester,
  ) async {
    await openConnect(tester);
    expect(find.text('Better with your partner'), findsOneWidget);
    expect(find.text('Invite my partner'), findsOneWidget);
    expect(haveCode, findsOneWidget);

    await tester.tap(header);
    await settle(tester);
    expect(find.text('Better with your partner'), findsOneWidget);
    expect(invite, findsNothing);
    expect(haveCode, findsNothing);

    // Stays as the person left it.
    await openConnect(tester);
    expect(invite, findsNothing);
    await tester.tap(header);
    await settle(tester);
    expect(invite, findsOneWidget);
    expect(haveCode, findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Connect manages an invitation that is waiting', (tester) async {
    await openConnect(
      tester,
      expiry: DateTime.now().add(const Duration(hours: 40)),
    );
    expect(find.text('Manage invitation'), findsOneWidget);
    expect(find.text('Invite my partner'), findsNothing);
    expect(find.textContaining('Waiting for your partner'), findsOneWidget);
    await tester.tap(invite);
    expect(opened, isA<InvitePartnerScreen>());

    await openConnect(
      tester,
      expiry: DateTime.now().subtract(const Duration(minutes: 1)),
    );
    expect(find.text('Manage invitation'), findsNothing);
    expect(find.text('Invite my partner'), findsOneWidget);
  });

  testWidgets('A code can be typed in Connect', (tester) async {
    await openConnect(tester);
    await tester.tap(haveCode);
    await tester.pump();
    final field = find.byKey(const Key('joinSpaceInvitationCode'));
    final join = find.byKey(const Key('joinSpaceSingleAction'));
    await tester.enterText(field, 'not a code');
    await tester.tap(join);
    await settle(tester);
    expect(calls, isNot(contains('accept_invitation')));
    expect(joined, 0);

    invitation = code;
    await tester.enterText(field, code);
    await tester.tap(join);
    await settle(tester);
    expect(calls, contains('accept_invitation'));
    expect(joined, 1);
    expect(tester.takeException(), isNull);
  });

  testWidgets('The first page comes back when the shared space ends', (
    tester,
  ) async {
    await open(tester);
    await tester.tap(skip);
    await settle(tester);
    shared = theirs;
    members = 2;
    await open(tester);
    expect(find.text(start), findsNothing);
    shared = null;
    members = 0;
    await open(tester);
    expect(find.text(start), findsOneWidget);
    expect(skip, findsOneWidget);
  });

  testWidgets('Someone alone in a shared space moves without noticing', (
    tester,
  ) async {
    shared = theirs;
    members = 1;
    await open(tester);
    expect(calls.where((c) => c == 'leave_empty_space').length, 1);
    expect(find.text(start), findsNothing);
    expect(firstPage, isNot(contains(true)));
    expect(find.text('Invite my partner'), findsNothing);
  });
}
