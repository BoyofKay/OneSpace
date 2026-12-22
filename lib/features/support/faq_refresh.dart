import 'dart:convert';
import 'dart:typed_data';

import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

import 'faq_content.dart';

/// Plain bilingual help only. The terms, acceptance screen, prices used for
/// purchases, links and all navigation remain part of the installed app.
class FaqRefresh {
  const FaqRefresh({
    this.client = http.Client.new,
    this.clock = DateTime.now,
    this.timeout = const Duration(seconds: 6),
  });

  final http.Client Function() client;
  final DateTime Function() clock;
  final Duration timeout;

  static final _url = Uri.https('onespace.live', '/assets/app-faq-v1.json');
  static const _key = 'onespace.help.faq.v1';
  static const _ttl = Duration(hours: 6);
  static const _maxAge = Duration(days: 7);
  static const maxBytes = 256 * 1024;

  /// Called by the FAQ screen only, after its first offline-capable render.
  /// Treat local cache bytes exactly as strictly as a fresh network response.
  Future<List<FaqEntry>> load() async {
    List<FaqEntry>? fallback;
    try {
      final value = await SharedPreferencesAsync().getString(_key);
      if (value != null && value.length <= maxBytes * 2) {
        final saved = jsonDecode(value) as Map<String, dynamic>;
        final time = DateTime.fromMillisecondsSinceEpoch(saved['at'] as int);
        final age = clock().difference(time);
        if (!age.isNegative && age < _maxAge) {
          fallback = parse(saved['body'] as String);
          if (age < _ttl) return fallback;
        }
      }
    } catch (_) {
      // A missing, corrupt or incompatible cache must not block new copy.
    }
    try {
      final transport = client();
      final String body;
      try {
        body = await _download(transport).timeout(timeout);
      } finally {
        transport.close();
      }
      final entries = parse(body);
      try {
        await SharedPreferencesAsync().setString(
          _key,
          jsonEncode({'at': clock().millisecondsSinceEpoch, 'body': body}),
        );
      } catch (_) {
        // A full disk does not prevent displaying a validated download.
      }
      return entries;
    } catch (_) {
      return fallback ?? faqEntries;
    }
  }

  // No app session, installation ID, language, search terms or cookies.
  Future<String> _download(http.Client transport) async {
    final request = http.Request('GET', _url)
      ..followRedirects = false
      ..maxRedirects = 0
      ..headers['Accept'] = 'application/json';
    final response = await transport.send(request);
    final mime = response.headers['content-type']
        ?.split(';')
        .first
        .trim()
        .toLowerCase();
    if (response.statusCode != 200 ||
        response.isRedirect ||
        mime != 'application/json' ||
        (response.contentLength ?? 0) > maxBytes) {
      throw const FormatException('Invalid FAQ response');
    }
    // Check actual bytes too, including chunked and decompressed responses.
    final bytes = BytesBuilder(copy: false);
    await for (final chunk in response.stream) {
      if (bytes.length + chunk.length > maxBytes) {
        throw const FormatException('FAQ response too large');
      }
      bytes.add(chunk);
    }
    return utf8.decode(bytes.takeBytes());
  }

  static final _unsafeText = RegExp(
    r'[<>\x00-\x1f\u202a-\u202e\u2066-\u2069]|://|(?:javascript|file|data|mailto|tel):|\]\(',
    caseSensitive: false,
  );
  static final _id = RegExp(r'^[a-z0-9_-]{1,64}$');

  static List<FaqEntry> parse(String body) {
    void check(bool valid) {
      if (!valid) throw const FormatException('Invalid FAQ content');
    }

    String text(Object? raw, int limit) {
      check(
        raw is String &&
            raw.trim().isNotEmpty &&
            raw.length <= limit &&
            !_unsafeText.hasMatch(raw),
      );
      return raw as String;
    }

    (String, String) pair(dynamic raw, int limit) {
      check(raw is Map && raw.length == 2);
      return (text(raw['en'], limit), text(raw['ar'], limit));
    }

    List list(dynamic raw, int limit) {
      check(raw is List && raw.isNotEmpty && raw.length <= limit);
      return raw as List;
    }

    check(body.length <= maxBytes && utf8.encode(body).length <= maxBytes);
    final doc = jsonDecode(body);
    check(
      doc is Map &&
          doc.length == 2 &&
          doc['version'] is int &&
          doc['version'] == 1,
    );
    final bundled = {for (final item in faqEntries) item.id: item};
    final groups = <String>{};
    final seen = <String>{};
    final entries = <FaqEntry>[];
    for (final group in list(doc['groups'], 24)) {
      check(group is Map && group.length == 3);
      final topic = text(group['id'], 64);
      check(_id.hasMatch(topic) && groups.add(topic));
      final titles = pair(group['title'], 140);
      for (final item in list(group['items'], 100)) {
        check(
          item is Map &&
              item.keys.every(
                (key) =>
                    const {'id', 'where', 'q', 'a', 'tutorial'}.contains(key),
              ),
        );
        check(item['where'] == 'app' || item['where'] == 'both');
        check(!item.containsKey('tutorial') || item['tutorial'] is bool);
        final id = text(item['id'], 64);
        final key = '$topic/$id';
        check(_id.hasMatch(id) && seen.add(key) && seen.length <= 250);
        final q = pair(item['q'], 300);
        final blocks = <FaqBlock>[];
        for (final block in list(item['a'], 24)) {
          check(block is List && block.length == 2);
          final kind = block[0];
          check(kind == 'p' || kind == 'steps' || kind == 'bullets');
          final lines = kind == 'p' ? [block[1]] : list(block[1], 36);
          final en = <String>[], ar = <String>[];
          for (final raw in lines) {
            final line = pair(raw, 2400);
            en.add(line.$1);
            ar.add(line.$2);
          }
          blocks.add(FaqBlock(kind as String, en, ar));
        }
        entries.add(
          FaqEntry(
            key,
            titles.$1,
            titles.$2,
            q.$1,
            q.$2,
            blocks,
            tutorial: bundled[key]?.tutorial ?? false,
          ),
        );
      }
    }
    // A partial publication cannot silently remove a bundled answer.
    check(seen.containsAll(bundled.keys));
    return entries;
  }
}
