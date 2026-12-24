import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:onespace/core/current_space_cache.dart';
import 'package:onespace/core/saved_reads.dart';
import 'package:onespace/core/scoped_stream.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:shared_preferences_platform_interface/in_memory_shared_preferences_async.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_async_platform_interface.dart';
import 'package:supabase/supabase.dart';

typedef Rows = List<Map<String, dynamic>>;

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Directory folder;
  late List<http.Request> sent;
  late Map<String, Object?> answers;
  late SupabaseClient db;
  String? me;

  setUp(() async {
    folder = await Directory.systemTemp.createTemp('saved_reads');
    SavedReads.baseFolder = () async => folder;
    me = 'amal';
    SavedReads.account = () => me;
    sent = [];
    answers = {};
    db = SupabaseClient(
      'http://localhost',
      'key',
      accessToken: () async => null,
      httpClient: SavedReadsClient(
        MockClient((r) async {
          sent.add(r);
          final name = r.url.pathSegments.last;
          if (!answers.containsKey(name)) {
            return http.Response('{"message":"down"}', 500, request: r);
          }
          return http.Response(
            jsonEncode(answers[name]),
            200,
            request: r,
            headers: {'content-type': 'application/json; charset=utf-8'},
          );
        }),
      ),
    );
  });
  tearDown(() async {
    await SavedReads.clear();
    await db.dispose();
    await folder.delete(recursive: true);
  });

  test('a screen shows the last answer first, then the server\'s', () async {
    answers['notes'] = [
      {'id': '1', 'title': 'قهوة'},
    ];
    final seen = <(bool, Object?)>[];
    Future<void> load() async {
      try {
        final rows = await db.from('notes').select();
        seen.add((SavedReads.showing, rows.single['title']));
      } catch (_) {
        if (SavedReads.showing) return;
        rethrow;
      }
    }

    await SavedReads.open(load);
    expect(seen, [(false, 'قهوة')], reason: 'nothing is kept the first time');
    expect(sent, hasLength(1));

    // Also after a restart of the app.
    await SavedReads.restart();
    answers['notes'] = [
      {'id': '1', 'title': 'Tea'},
    ];
    seen.clear();
    await SavedReads.open(load);
    expect(seen, [(true, 'قهوة'), (false, 'Tea')]);
    expect(sent, hasLength(2), reason: 'the first run sends nothing');
  });

  test(
    'nothing that changes data is sent or kept while showing a copy',
    () async {
      answers['notes'] = <Object>[];
      answers['delete_space'] = true;
      await SavedReads.first(() async {
        await expectLater(
          db.from('notes').insert({'title': 'x'}),
          throwsA(isA<PostgrestException>()),
        );
        await expectLater(
          db.rpc('delete_space'),
          throwsA(isA<PostgrestException>()),
        );
      });
      expect(sent, isEmpty);
      await db.rpc('delete_space');
      await SavedReads.first(() async {
        await expectLater(
          db.rpc('delete_space'),
          throwsA(isA<PostgrestException>()),
        );
      });
      expect(sent, hasLength(1));
    },
  );

  test('renewing the sign-in still reaches the server', () async {
    final paths = <String>[];
    final client = SavedReadsClient(
      MockClient((r) async {
        paths.add(r.url.path);
        return http.Response('{}', 200, request: r);
      }),
    );
    late http.Response renewed;
    await SavedReads.first(() async {
      renewed = await client.post(
        Uri.parse('http://localhost/auth/v1/token?grant_type=refresh_token'),
      );
      await client.get(Uri.parse('http://localhost/rest/v1/notes'));
    });
    expect(renewed.statusCode, 200);
    expect(paths, ['/auth/v1/token']);
  });

  test('sign-out and a partner change remove everything kept', () async {
    SharedPreferencesAsyncPlatform.instance =
        InMemorySharedPreferencesAsync.empty();
    FlutterSecureStorage.setMockInitialValues({
      'onespace_gestures_v1_amal': 'x',
      'session': 'kept',
    });
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
          const MethodChannel('plugins.flutter.io/path_provider'),
          (_) async => folder.path,
        );
    final prefs = SharedPreferencesAsync();
    await prefs.setString('onespace_today_v1_amal', 'x');
    await prefs.setString('language', 'ar');
    final photo = File('${folder.path}/onespace_media/photo');
    await photo.create(recursive: true);
    SavedReads.write('k', 'x');
    await SavedReads.clearAll();
    await SavedReads.restart();
    expect(await SavedReads.read('k'), isNull);
    expect(await photo.exists(), isFalse);
    expect(await prefs.getKeys(), {'language'});
    expect(await const FlutterSecureStorage().readAll(), {'session': 'kept'});
  });

  test('copies belong to one account and go on sign-out', () async {
    answers['notes'] = [
      {'id': '1'},
    ];
    await db.from('notes').select();
    Future<Object?> saved() async {
      Object? found;
      await SavedReads.first(() async {
        try {
          found = await db.from('notes').select();
        } catch (_) {}
      });
      return found;
    }

    expect(await saved(), isNotNull);
    me = 'omar';
    expect(await saved(), isNull);
    me = 'amal';
    await SavedReads.clear();
    await SavedReads.restart();
    expect(await saved(), isNull);
    expect(
      await folder.list(recursive: true).where((f) => f is File).length,
      0,
    );
  });

  test('an answer that arrives after a sign-out is not kept', () async {
    final gate = Completer<void>();
    final slow = SavedReadsClient(
      MockClient((r) async {
        await gate.future;
        return http.Response('[]', 200, request: r);
      }),
    );
    final url = Uri.parse('http://localhost/rest/v1/notes');
    final asked = slow.get(url);
    await SavedReads.clear();
    gate.complete();
    await asked;
    await SavedReads.restart();
    expect(await folder.list(recursive: true).isEmpty, isTrue);
  });

  test('another shared space removes what the old one showed', () async {
    answers['notes'] = [
      {'id': 'shared'},
    ];
    answers['my_storage_scopes'] = {'shared_space_id': 'ours'};
    await db.rpc('my_storage_scopes');
    await db.from('notes').select();
    await db.rpc('my_storage_scopes');
    Future<bool> kept() async {
      var found = false;
      await SavedReads.first(() async {
        try {
          await db.from('notes').select();
          found = true;
        } catch (_) {}
      });
      return found;
    }

    expect(await kept(), isTrue);
    answers['my_storage_scopes'] = {'shared_space_id': null};
    await db.rpc('my_storage_scopes');
    expect(await kept(), isFalse);
  });

  test('a stuck copy gives way to the server and cannot come back', () async {
    answers['notes'] = [
      {'id': '1'},
    ];
    await db.from('notes').select();
    final gate = Completer<void>();
    final shown = <bool>[];
    Future<void> load() async {
      final saved = SavedReads.showing;
      if (saved) await gate.future;
      try {
        await db.from('notes').select();
        shown.add(saved);
      } catch (_) {}
    }

    await SavedReads.open(load);
    gate.complete();
    await pumpEventQueue();
    expect(shown, [false]);
  });

  group('live lists', () {
    Rows rows(String id) => [
      {'id': id},
    ];

    test('start with the last rows and keep them when offline', () async {
      final first = StreamController<Rows>();
      final seen = <Object?>[];
      final a = withSavedRows(
        'k',
        () => first.stream,
      ).listen((r) => seen.add(r));
      first.add(rows('1'));
      await pumpEventQueue();
      await a.cancel();
      await SavedReads.restart();

      final again = StreamController<Rows>();
      seen.clear();
      final b = withSavedRows(
        'k',
        () => again.stream,
      ).listen((r) => seen.add(r), onError: (Object e) => seen.add('error'));
      await Future<void>.delayed(const Duration(milliseconds: 100));
      expect(seen, [rows('1')]);
      again.addError('offline');
      await pumpEventQueue();
      expect(seen, [rows('1')]);
      again.add(rows('2'));
      await pumpEventQueue();
      expect(seen, [rows('1'), rows('2')]);
      await b.cancel();
    });

    test('come back by themselves after a failure', () async {
      SavedReads.write('k', jsonEncode(rows('1')));
      var opened = 0;
      final seen = <Object?>[];
      final list = withSavedRows('k', () {
        opened++;
        // As the database client does: an error, then the list is closed.
        return opened < 3
            ? Stream.fromFuture(
                Future<Rows>.delayed(
                  const Duration(milliseconds: 20),
                  () => throw const SocketException('offline'),
                ),
              )
            : Stream<Rows>.multi((c) => c.add(rows('2')));
      }, retryAfter: const Duration(milliseconds: 20));
      final sub = list.listen(
        (r) => seen.add(r),
        onError: (Object e) => seen.add('error'),
      );
      await Future<void>.delayed(const Duration(milliseconds: 300));
      expect(seen, [rows('1'), rows('2')]);
      expect(opened, 3);
      await sub.cancel();
      await Future<void>.delayed(const Duration(milliseconds: 100));
      expect(opened, 3);
    });

    test('can be listened to again, also when merged', () async {
      final parts = [
        for (final id in ['1', '2']) Stream<Rows>.multi((c) => c.add(rows(id))),
      ];
      final list = withSavedRows(
        'merged',
        () => combineScopedRows(parts, orderBy: 'id'),
      );
      expect(await list.first, hasLength(2));
      expect(await list.first, hasLength(2));
    });
  });

  test('learning that I have a partner is not a partner change', () {
    CurrentSpaceCache.paired.value = null;
    var changes = 0;
    final watch = PairingWatch(() => changes++);
    CurrentSpaceCache.paired.value = true;
    expect(changes, 0);
    CurrentSpaceCache.paired.value = false;
    expect(changes, 1);
    CurrentSpaceCache.paired.value = null;
    CurrentSpaceCache.paired.value = true;
    expect(changes, 3);
    watch.dispose();
    CurrentSpaceCache.paired.value = null;
    expect(changes, 3);
  });

  test('connections stay open between screens', () async {
    HttpOverrides.global = null;
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    server.idleTimeout = null;
    final ports = <int>{};
    server.listen((r) {
      ports.add(r.connectionInfo!.remotePort);
      r.response
        ..write('[]')
        ..close();
    });
    final client = SavedReadsClient();
    final url = Uri.parse('http://127.0.0.1:${server.port}/rest/v1/notes');
    await client.get(url);
    await Future<void>.delayed(const Duration(seconds: 17));
    await client.get(url);
    expect(ports, hasLength(1), reason: 'Dart itself closes after 15 seconds');
    client.close();
    await server.close(force: true);
  });
}
