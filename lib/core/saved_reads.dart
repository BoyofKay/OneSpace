import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart' show AppLifecycleListener;
import 'package:http/http.dart' as http;
import 'package:http/io_client.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'current_space_cache.dart';
import 'media_cache.dart';

/// D232 (speed, 24 Dec 2026): every screen shows its last copy at once and asks
/// the server in the background (the rule of D149, now in one place).
///
/// The app's requests go through [SavedReadsClient], which keeps the last
/// answer of each read. A screen opens with
///
/// ```dart
/// unawaited(SavedReads.open(_load));
/// ```
///
/// which runs `_load` twice: first answered only from the phone, then from the
/// server. In the first run nothing is sent, and a missing answer is an error;
/// `_load` must then return quietly (`if (SavedReads.showing) return;`), start
/// no live subscription and open no linked item.
///
/// Copies live in the app's private cache folder, next to the photos of
/// `MediaCache`: never backed up, keyed by account, removed on sign-out, on an
/// account change and when the person's shared space changes. The server still
/// decides who may read or change anything.
class SavedReads {
  SavedReads._();

  /// The largest answer kept, the total kept and for how long.
  static const maxEntryBytes = 512 * 1024;
  static const maxTotalBytes = 8 * 1024 * 1024;
  static const maxAge = Duration(days: 30);

  /// Longest wait for the phone before the server is asked as usual.
  static const patience = Duration(milliseconds: 800);

  /// Server functions that only read. Everything else sent with POST may
  /// change something and is never kept or answered from the phone.
  static const readFunctions = {
    'my_storage_scopes',
    'sealed_letters',
    'get_remember_overview',
  };

  static final Object _zoneKey = Object();
  static _Pass? get _pass => Zone.current[_zoneKey] as _Pass?;

  /// True while a screen is being filled from the phone.
  static bool get showing => _pass?.answersFromPhone ?? false;

  /// Runs [load] with the saved answers, then again with the server's.
  static Future<void> open(Future<void> Function() load) async {
    await first(load);
    await load();
  }

  /// Runs [load] with the saved answers only.
  static Future<void> first(Future<void> Function() load) async {
    if (account() == null) return;
    final pass = _Pass();
    try {
      await runZoned(load, zoneValues: {_zoneKey: pass}).timeout(patience);
      pass.finished = true;
    } on TimeoutException {
      // Whatever still runs may not put an old copy over the live answer.
      pass.cancelled = true;
    } catch (_) {
      pass.finished = true;
    }
  }

  /// The signed-in account; replaced in tests.
  static String? Function() account = _signedIn;
  static String? _signedIn() {
    try {
      return Supabase.instance.client.auth.currentUser?.id;
    } catch (_) {
      return null;
    }
  }

  /// Where copies are kept; replaced in tests.
  @visibleForTesting
  static Future<Directory> Function() baseFolder = getApplicationCacheDirectory;

  static final Map<String, String> _memory = {};
  static int _memorySize = 0;
  static int _generation = 0;
  static Future<void> _writes = Future.value();
  static StreamSubscription<AuthState>? _auth;
  static String? _lastAccount;
  static PairingWatch? _pairing;

  /// Forgets everything when the person signs out or another account signs in.
  static void start() {
    unawaited(_trim());
    _pairing ??= PairingWatch(clearAll);
    _auth ??= Supabase.instance.client.auth.onAuthStateChange.listen((s) {
      final id = s.session?.user.id;
      if (s.event == AuthChangeEvent.signedOut ||
          (id != null && _lastAccount != null && id != _lastAccount)) {
        unawaited(clearAll());
      }
      _lastAccount = id;
    }, onError: (Object _) {});
  }

  static Future<Directory> _folder() async =>
      Directory('${(await baseFolder()).path}/onespace_reads');

  static String _fileName(String me, String key) =>
      sha256.convert(utf8.encode('$me|$key')).toString();

  static Future<String?> read(String key) async {
    final me = account();
    if (me == null) return null;
    final name = _fileName(me, key);
    final hit = _memory[name];
    if (hit != null) return hit;
    final generation = _generation;
    try {
      final file = File('${(await _folder()).path}/$name');
      if (!await file.exists()) return null;
      if (DateTime.now().difference(await file.lastModified()) > maxAge) {
        return null;
      }
      final text = await file.readAsString();
      if (generation != _generation) return null;
      _remember(name, text);
      return text;
    } catch (_) {
      return null; // a damaged or missing copy is ignored
    }
  }

  /// A copy belongs to [owner], who asked for it; [generation] is the moment
  /// of asking, so an answer that arrives after a sign-out is not kept.
  static void write(String key, String text, {String? owner, int? generation}) {
    final me = account();
    if (me == null || (owner != null && owner != me)) return;
    if (generation != null && generation != _generation) return;
    final started = _generation;
    final name = _fileName(me, key);
    if (text.length > maxEntryBytes) {
      _forget(name);
      _queue(() async {
        final file = File('${(await _folder()).path}/$name');
        if (await file.exists()) await file.delete();
      });
      return;
    }
    if (_memory[name] == text) return;
    _remember(name, text);
    _queue(() async {
      if (started != _generation) return;
      final folder = await _folder();
      await folder.create(recursive: true);
      // Write beside it, then rename: never leaves half a copy.
      final part = File('${folder.path}/$name.part');
      await part.writeAsString(text, flush: true);
      if (started != _generation) {
        await part.delete();
      } else {
        await part.rename('${folder.path}/$name');
      }
    });
  }

  static void _queue(Future<void> Function() work) {
    _writes = _writes.then((_) => work()).catchError((Object _) {});
  }

  static void _remember(String name, String text) {
    _forget(name);
    _memory[name] = text;
    _memorySize += text.length;
    while (_memorySize > maxTotalBytes && _memory.isNotEmpty) {
      _forget(_memory.keys.first);
    }
  }

  static void _forget(String name) {
    _memorySize -= _memory.remove(name)?.length ?? 0;
  }

  static int get generation => _generation;

  /// Removes every copy (sign-out, account change, partner change).
  static Future<void> clear() {
    _generation++;
    _memory.clear();
    _memorySize = 0;
    _queue(() async {
      final folder = await _folder();
      if (await folder.exists()) await folder.delete(recursive: true);
    });
    return _writes;
  }

  /// Removes everything the person can see that is kept on this phone: these
  /// copies, the photos, and the older separate copies of Today and Gestures.
  static Future<void> clearAll() => Future.wait([
    clear(),
    MediaCache.instance.clear(),
    _removeToday(),
    _removeGestures(),
  ]);

  static const _todayCopy = 'onespace_today_v1_';
  static Future<void> _removeToday() async {
    try {
      final prefs = SharedPreferencesAsync();
      for (final key in await prefs.getKeys()) {
        if (key.startsWith(_todayCopy)) await prefs.remove(key);
      }
    } catch (_) {
      // No storage on this device: there is no copy either.
    }
  }

  static const _gesturesCopy = 'onespace_gestures_v1_';
  static Future<void> _removeGestures() async {
    try {
      const store = FlutterSecureStorage();
      for (final key in (await store.readAll()).keys) {
        if (key.startsWith(_gesturesCopy)) await store.delete(key: key);
      }
    } catch (_) {
      // No storage on this device: there is no copy either.
    }
  }

  static Future<void> _trim() async {
    try {
      final folder = await _folder();
      if (!await folder.exists()) return;
      final kept = <(File, FileStat)>[];
      final now = DateTime.now();
      for (final f in (await folder.list().toList()).whereType<File>()) {
        final stat = await f.stat();
        if (f.path.endsWith('.part') ||
            now.difference(stat.modified) > maxAge) {
          await f.delete();
        } else {
          kept.add((f, stat));
        }
      }
      kept.sort((a, b) => b.$2.modified.compareTo(a.$2.modified));
      var total = 0;
      for (final (f, stat) in kept) {
        total += stat.size;
        if (total > maxTotalBytes) await f.delete();
      }
    } catch (_) {
      // Trimming is best effort.
    }
  }

  /// Starts again as after a restart of the app, keeping the files.
  @visibleForTesting
  static Future<void> restart() async {
    await _writes;
    _memory.clear();
    _memorySize = 0;
  }
}

class _Pass {
  bool finished = false;
  bool cancelled = false;

  /// A subscription or timer started by mistake during the pass inherits it;
  /// once the pass is over they reach the server again.
  bool get answersFromPhone => cancelled || !finished;
}

/// Keeps the last answer of every read and answers from them while a screen is
/// being filled from the phone ([SavedReads.showing]).
class SavedReadsClient extends http.BaseClient {
  SavedReadsClient([http.Client? inner]) : _inner = inner ?? _keepOpen();

  final http.Client _inner;

  /// How long an unused connection stays open. Dart closes it after 15 seconds,
  /// so nearly every screen paid for a new secure connection to a far server
  /// (three trips before the first answer).
  static const idle = Duration(seconds: 90);

  static http.Client _keepOpen() {
    final client = HttpClient()..idleTimeout = idle;
    // The phone may drop connections of an app in the background without
    // telling it, so none is kept there.
    AppLifecycleListener(
      onHide: () => client.idleTimeout = Duration.zero,
      onShow: () => client.idleTimeout = idle,
    );
    return IOClient(client);
  }

  static bool _isData(http.BaseRequest r) => r.url.path.contains('/rest/v1/');

  static bool _isRead(http.BaseRequest r) {
    final path = r.url.path;
    if (!_isData(r)) return false;
    if (r.method == 'GET') return true;
    return r.method == 'POST' &&
        path.contains('/rest/v1/rpc/') &&
        SavedReads.readFunctions.contains(path.split('/').last);
  }

  static String _key(http.BaseRequest r) =>
      '${r.method} ${r.url} ${r.headers['Accept'] ?? ''} '
      '${r.headers['Prefer'] ?? ''} ${r is http.Request ? r.body : ''}';

  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) async {
    // Renewing the sign-in or fetching a photo is never answered from here: a
    // made-up refusal would sign the person out.
    if (!_isData(request)) return _inner.send(request);
    final read = _isRead(request);
    if (SavedReads.showing) {
      final saved = read ? await SavedReads.read(_key(request)) : null;
      return _answer(request, SavedReads._pass!.cancelled ? null : saved);
    }
    if (!read) return _inner.send(request);
    final key = _key(request);
    final owner = SavedReads.account();
    var generation = SavedReads.generation;
    final response = await _inner.send(request);
    if (response.statusCode != 200 || owner == null) return response;
    final bytes = await response.stream.toBytes();
    try {
      final text = jsonEncode({
        'range': response.headers['content-range'],
        'body': utf8.decode(bytes),
      });
      if (request.url.path.endsWith('/rpc/my_storage_scopes')) {
        // Another shared space, or none: what the old one showed must go.
        final before = await SavedReads.read(key);
        if (before != null &&
            before != text &&
            generation == SavedReads.generation &&
            owner == SavedReads.account()) {
          unawaited(SavedReads.clearAll());
          generation = SavedReads.generation;
        }
      }
      SavedReads.write(key, text, owner: owner, generation: generation);
    } catch (_) {
      // Keeping a copy never gets in the way of the answer itself.
    }
    return http.StreamedResponse(
      Stream.value(bytes),
      response.statusCode,
      contentLength: bytes.length,
      request: response.request,
      headers: response.headers,
      isRedirect: response.isRedirect,
      persistentConnection: response.persistentConnection,
      reasonPhrase: response.reasonPhrase,
    );
  }

  static http.StreamedResponse _answer(http.BaseRequest request, String? raw) {
    String? body, range;
    try {
      if (raw != null) {
        final saved = jsonDecode(raw) as Map;
        body = saved['body'] as String;
        range = saved['range'] as String?;
      }
    } catch (_) {
      body = null;
    }
    // 424 is not retried by the database client; the screen's own error
    // handling ends this pass.
    final bytes = utf8.encode(body ?? '{"message":"No saved copy"}');
    return http.StreamedResponse(
      Stream.value(bytes),
      body == null ? 424 : 200,
      contentLength: bytes.length,
      request: request,
      headers: {
        'content-type': 'application/json; charset=utf-8',
        'content-range': ?range,
      },
    );
  }

  @override
  void close() => _inner.close();
}
