import 'dart:async';
import 'dart:collection';
import 'dart:io';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:http/http.dart' as http;
import 'package:path_provider/path_provider.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// D142 (system audit, 29 Nov 2026): private photos were shown from signed
/// links that live 90–120 seconds, so every view downloaded the full image
/// again (the image cache is keyed by the link, and each link is new). This
/// keeps the bytes of a stored file, keyed by account + bucket + object path:
///
/// * memory: the most recent files, up to [memoryBytes];
/// * disk: the app's private cache folder (never backed up; Android backup is
///   off), up to [diskBytes], oldest removed first;
/// * cleared when the person signs out or another account signs in.
///
/// Who may see a file is still decided by the server: a file is only asked
/// for when the screen lists it from a row-security-filtered row, and the
/// first download needs a signed link the server grants. Stored files are
/// immutable (a new upload gets a new path), so a cached copy never goes stale.
class MediaCache {
  MediaCache._();
  static final MediaCache instance = MediaCache._();

  static const memoryBytes = 24 * 1024 * 1024;
  static const diskBytes = 150 * 1024 * 1024;

  /// Files not opened for this long are removed (photos deleted or no
  /// longer shared on the other phone cannot be seen from here).
  static const maxAge = Duration(days: 30);

  final LinkedHashMap<String, Uint8List> _memory = LinkedHashMap();
  int _memorySize = 0;
  final Map<String, Future<Uint8List>> _inFlight = {};
  String? _account;
  StreamSubscription<AuthState>? _auth;
  Directory? _dir;

  /// Bumped by [clear]: a download that started before a sign-out is not
  /// kept when it finishes.
  int _generation = 0;

  /// Clears everything when the signed-in account changes or signs out.
  void start() {
    unawaited(_trimDisk());
    _auth ??= Supabase.instance.client.auth.onAuthStateChange.listen((s) {
      final id = s.session?.user.id;
      if (s.event == AuthChangeEvent.signedOut ||
          (id != null && _account != null && id != _account)) {
        unawaited(clear());
      }
      _account = id;
    });
  }

  Future<Directory> _folder() async {
    final d = _dir;
    if (d != null) return d;
    final base = await getApplicationCacheDirectory();
    final dir = Directory('${base.path}/onespace_media');
    if (!await dir.exists()) await dir.create(recursive: true);
    return _dir = dir;
  }

  static String keyFor(String bucket, String path) {
    final account = Supabase.instance.client.auth.currentUser?.id ?? 'none';
    return sha256.convert('$account|$bucket|$path'.codeUnits).toString();
  }

  /// The bytes of [bucket]/[path]; [signedUrl] is only called on a miss.
  Future<Uint8List> bytes(
    String bucket,
    String path,
    Future<String> Function() signedUrl,
  ) {
    final key = keyFor(bucket, path);
    final hit = _memory.remove(key);
    if (hit != null) {
      _memory[key] = hit; // most recent last
      return Future.value(hit);
    }
    final running = _inFlight[key];
    if (running != null) return running;
    late final Future<Uint8List> load;
    load = _load(key, signedUrl).whenComplete(() {
      if (identical(_inFlight[key], load)) _inFlight.remove(key);
    });
    return _inFlight[key] = load;
  }

  Future<Uint8List> _load(
    String key,
    Future<String> Function() signedUrl,
  ) async {
    final generation = _generation;
    File? file;
    try {
      file = File('${(await _folder()).path}/$key');
      if (await file.exists()) {
        final data = await file.readAsBytes();
        unawaited(file.setLastModified(DateTime.now()).catchError((_) {}));
        if (generation == _generation) _remember(key, data);
        return data;
      }
    } catch (_) {
      file = null; // no disk cache on this device: fall back to the network
    }
    final url = await signedUrl();
    final response = await http
        .get(Uri.parse(url))
        .timeout(const Duration(seconds: 30));
    if (response.statusCode != 200) {
      throw HttpException('Could not load the file (${response.statusCode}).');
    }
    final data = response.bodyBytes;
    // Signed out (or another account) while downloading: show it once, keep nothing.
    if (generation != _generation) return data;
    _remember(key, data);
    if (file != null) {
      try {
        // Write beside it, then rename: a phone switched off mid-write never
        // leaves a cut-off photo that would be served from then on.
        final part = File('${file.path}.part');
        await part.writeAsBytes(data, flush: true);
        if (generation != _generation) {
          await part.delete();
        } else {
          await part.rename(file.path);
          unawaited(_trimDisk());
        }
      } catch (_) {}
    }
    return data;
  }

  void _remember(String key, Uint8List data) {
    if (data.length > memoryBytes ~/ 4) return;
    _memory[key] = data;
    _memorySize += data.length;
    while (_memorySize > memoryBytes && _memory.isNotEmpty) {
      final first = _memory.keys.first;
      _memorySize -= _memory.remove(first)!.length;
    }
  }

  bool _trimming = false;
  Future<void> _trimDisk() async {
    if (_trimming) return;
    _trimming = true;
    try {
      final files = (await (await _folder()).list().toList())
          .whereType<File>()
          .toList();
      final stats = <(File, FileStat)>[];
      final now = DateTime.now();
      for (final f in files) {
        final st = await f.stat();
        // Leftover partial writes and files not opened for [maxAge] go.
        if (f.path.endsWith('.part') || now.difference(st.modified) > maxAge) {
          try {
            await f.delete();
          } catch (_) {}
        } else {
          stats.add((f, st));
        }
      }
      var total = stats.fold<int>(0, (a, e) => a + e.$2.size);
      if (total <= diskBytes) return;
      stats.sort((a, b) => a.$2.modified.compareTo(b.$2.modified));
      for (final (f, st) in stats) {
        if (total <= diskBytes * 0.8) break;
        try {
          await f.delete();
          total -= st.size;
        } catch (_) {}
      }
    } catch (_) {
      // Trimming is best effort.
    } finally {
      _trimming = false;
    }
  }

  /// Forgets one file (for example after it was archived or replaced).
  Future<void> forget(String bucket, String path) async {
    final key = keyFor(bucket, path);
    final data = _memory.remove(key);
    if (data != null) _memorySize -= data.length;
    try {
      final f = File('${(await _folder()).path}/$key');
      if (await f.exists()) await f.delete();
    } catch (_) {}
  }

  /// Removes every cached file (sign-out, account change).
  Future<void> clear() async {
    _generation++;
    _inFlight.clear();
    _memory.clear();
    _memorySize = 0;
    final dir = _dir;
    _dir = null;
    try {
      final target =
          dir ??
          Directory(
            '${(await getApplicationCacheDirectory()).path}/onespace_media',
          );
      if (await target.exists()) await target.delete(recursive: true);
    } catch (_) {}
  }
}
