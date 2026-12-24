import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:onespace/features/auth/session_security.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

String _token(String name, DateTime expires) {
  String part(Object value) =>
      base64Url.encode(utf8.encode(jsonEncode(value))).replaceAll('=', '');
  final claims = {
    'sub': 'user-1',
    'name': name,
    'exp': expires.millisecondsSinceEpoch ~/ 1000,
  };
  return '${part({'alg': 'HS256', 'typ': 'JWT'})}.${part(claims)}.c2ln';
}

const _user = {
  'id': 'user-1',
  'aud': 'authenticated',
  'email': 'a@example.invalid',
  'app_metadata': <String, dynamic>{},
  'user_metadata': <String, dynamic>{},
  'created_at': '2026-12-01T00:00:00Z',
};

Map<String, dynamic> _session(String token) => {
  'access_token': token,
  'token_type': 'bearer',
  'expires_in': 3600,
  'refresh_token': 'refresh-of-${token.hashCode}',
  'user': _user,
};

http.Response _json(int status, Object body) => http.Response(
  jsonEncode(body),
  status,
  headers: {
    'content-type': 'application/json',
    'x-supabase-api-version': '2024-01-01',
  },
);

http.Response _refused(int status, String code) =>
    _json(status, {'code': code, 'message': code});

void main() {
  final old = _token('old', DateTime.now().subtract(const Duration(hours: 2)));
  final fresh = _token('new', DateTime.now().add(const Duration(hours: 1)));

  Future<GoTrueClient> client(
    String saved,
    Future<http.Response> Function(http.Request) answer,
  ) async {
    final auth = GoTrueClient(
      url: 'https://auth.invalid',
      autoRefreshToken: false,
      httpClient: MockClient(answer),
    );
    auth.onAuthStateChange.listen((_) {}, onError: (_) {});
    await auth.setInitialSession(jsonEncode(_session(saved)));
    return auth;
  }

  test(
    'Coming back after the token expired keeps the person signed in',
    () async {
      final asked = <String>[];
      final auth = await client(old, (request) async {
        if (request.url.path == '/token') {
          // Slow renewal: the account must not be checked before it is done.
          await Future<void>.delayed(const Duration(milliseconds: 50));
          asked.add('renew');
          return _json(200, _session(fresh));
        }
        final token = request.headers['Authorization']!.split(' ').last;
        asked.add(token == fresh ? 'check with new' : 'check with old');
        return token == fresh ? _json(200, _user) : _refused(403, 'bad_jwt');
      });
      expect(await accountIsGone(auth), isFalse);
      expect(asked, ['renew', 'check with new']);
      expect(auth.currentSession?.accessToken, fresh);
    },
  );

  for (final code in ['user_not_found', 'session_not_found']) {
    test('A removed account or session is recognised ($code)', () async {
      final auth = await client(fresh, (_) async => _refused(403, code));
      expect(await accountIsGone(auth), isTrue);
    });
  }

  test('Offline and server errors keep the saved session', () async {
    final offline = await client(
      fresh,
      (_) async => throw http.ClientException('offline'),
    );
    expect(await accountIsGone(offline), isFalse);
    expect(offline.currentSession, isNotNull);
    final broken = await client(
      fresh,
      (_) async => _refused(500, 'unexpected'),
    );
    expect(await accountIsGone(broken), isFalse);
    expect(broken.currentSession, isNotNull);
  });

  test('A wrong phone clock renews the token instead of signing out', () async {
    final auth = await client(fresh, (request) async {
      if (request.url.path == '/token') return _json(200, _session(fresh));
      return _refused(403, 'bad_jwt');
    });
    expect(await accountIsGone(auth), isFalse);
    expect(auth.currentSession, isNotNull);
  });

  test('A rejected renewal ends the session once, by Supabase', () async {
    final auth = await client(
      old,
      (_) async => _refused(400, 'refresh_token_not_found'),
    );
    expect(await accountIsGone(auth), isFalse);
    expect(auth.currentSession, isNull);
  });

  group('Password check', () {
    test('accepts the right password and closes its own session', () async {
      final calls = <String>[];
      final auth = GoTrueClient(
        url: 'https://auth.invalid',
        autoRefreshToken: false,
        httpClient: MockClient((request) async {
          calls.add('${request.url.path}?${request.url.query}');
          return request.url.path == '/token'
              ? _json(200, _session(fresh))
              : http.Response('', 204);
        }),
      );
      expect(
        await passwordIsCorrect('a@example.invalid', 'x', client: auth),
        isTrue,
      );
      expect(calls, ['/token?grant_type=password', '/logout?scope=local']);
    });

    test('refuses a wrong password but reports a failed check', () async {
      GoTrueClient answering(int status, String code) => GoTrueClient(
        url: 'https://auth.invalid',
        autoRefreshToken: false,
        httpClient: MockClient((_) async => _refused(status, code)),
      );
      expect(
        await passwordIsCorrect(
          'a@example.invalid',
          'x',
          client: answering(400, 'invalid_credentials'),
        ),
        isFalse,
      );
      expect(
        passwordIsCorrect(
          'a@example.invalid',
          'x',
          client: answering(429, 'over_request_rate_limit'),
        ),
        throwsA(isA<AuthException>()),
      );
    });
  });

  group('Sign out other devices', () {
    Future<SupabaseClient> db(
      Future<http.Response> Function(http.Request) answer,
    ) async {
      final db = SupabaseClient(
        'https://db.invalid',
        'key',
        authOptions: const AuthClientOptions(autoRefreshToken: false),
        httpClient: MockClient(answer),
      );
      await db.auth.setInitialSession(jsonEncode(_session(fresh)));
      return db;
    }

    test('ends the others and stops only their notifications', () async {
      final calls = <String>[];
      final client = await db((request) async {
        final path = request.url.path;
        if (path.endsWith('/logout')) {
          calls.add('logout ${request.url.queryParameters['scope']}');
          return http.Response('', 204);
        }
        calls.add(
          '${path.split('/').last} ${jsonDecode(request.body)['p_keep_device_id']}',
        );
        return http.Response('', 204, request: request);
      });
      await signOutOtherDevices(client, thisDeviceId: 'this');
      expect(calls, ['logout others', 'stop_other_push_devices this']);
      expect(client.auth.currentSession, isNotNull);
    });

    test('never claims success when the server refused', () async {
      final client = await db((_) async => _refused(403, 'bad_jwt'));
      await expectLater(
        signOutOtherDevices(client, thisDeviceId: 'this'),
        throwsA(isA<AuthException>()),
      );
      expect(client.auth.currentSession, isNotNull);
    });
  });
}
