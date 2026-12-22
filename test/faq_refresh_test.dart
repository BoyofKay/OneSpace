import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';
import 'package:onespace/features/support/faq_content.dart';
import 'package:onespace/features/support/faq_refresh.dart';
import 'package:onespace/features/support/support_screens.dart';
import 'package:shared_preferences/shared_preferences.dart';
// ignore: depend_on_referenced_packages
import 'package:shared_preferences_platform_interface/in_memory_shared_preferences_async.dart';
// ignore: depend_on_referenced_packages
import 'package:shared_preferences_platform_interface/shared_preferences_async_platform_interface.dart';

// Equivalent to the bilingual app-faq-v1.json published by the website.
String _fixture() {
  final files =
      Directory('tools/faq/source')
          .listSync()
          .whereType<File>()
          .where((f) => f.path.endsWith('.json'))
          .toList()
        ..sort((a, b) => a.path.compareTo(b.path));
  final groups = <dynamic>[];
  for (final file in files) {
    final group = jsonDecode(
      file.readAsStringSync(),
      reviver: (key, value) {
        if (value is Map && value.containsKey('en')) {
          return {'en': value['en'], 'ar': value['ar']};
        }
        return value;
      },
    );
    (group['items'] as List).removeWhere(
      (i) => !const ['both', 'app'].contains(i['where'] ?? 'both'),
    );
    groups.add(group);
  }
  return jsonEncode({'version': 1, 'groups': groups});
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final source = _fixture();
  const title = 'A refreshed question?';
  const answer = 'The latest information from OneSpace.';
  final refreshed = source
      .replaceFirst(faqEntries.first.qEn, title)
      .replaceFirst(faqEntries.first.blocks.first.en.first, answer);
  const headers = {'content-type': 'application/json; charset=utf-8'};
  http.Response body(String value) =>
      http.Response.bytes(utf8.encode(value), 200, headers: headers);

  setUp(() {
    SharedPreferencesAsyncPlatform.instance =
        InMemorySharedPreferencesAsync.empty();
  });

  test('Version 1 reproduces all bundled bilingual answers, preserving only built-in tutorial actions', () {
    final entries = FaqRefresh.parse(source);
    expect(entries.length, faqEntries.length);
    for (final (i, e) in entries.indexed) {
      expect(e.id, faqEntries[i].id);
      expect(e.tutorial, faqEntries[i].tutorial);
      for (final ar in [false, true]) {
        expect(e.q(ar), faqEntries[i].q(ar));
        expect(e.a(ar), faqEntries[i].a(ar));
      }
    }
    final first = jsonDecode(source);
    first['groups'][0]['items'][0]['tutorial'] = true;
    expect(FaqRefresh.parse(jsonEncode(first)).first.tutorial, isFalse);
  });

  test('Reject unknown versions, markup, URLs, wrong audience, missing languages, duplicate or missing answers', () {
    for (final patch in <void Function(dynamic, dynamic, dynamic)>[
      (d, g, i) => d['version'] = 2,
      (d, g, i) => g['title']['en'] = '<b>HTML</b>',
      (d, g, i) => i['q']['en'] = 'https://other.invalid',
      (d, g, i) => i['href'] = 'other',
      (d, g, i) => i['where'] = 'web',
      (d, g, i) => i['q'].remove('ar'),
      (d, g, i) => i['a'][0][0] = 'image',
      (d, g, i) => g['items'].add(i),
      (d, g, i) => d['groups'].removeLast(),
    ]) {
      final d = jsonDecode(source);
      final g = d['groups'][0];
      patch(d, g, g['items'][0]);
      expect(() => FaqRefresh.parse(jsonEncode(d)), throwsFormatException);
    }
  });

  test('One static request, no account or user input. Fresh cache skips network. Invalid refresh preserves last valid copy.', () async {
    var now = DateTime.utc(2026, 12, 22);
    final requests = <http.Request>[];
    final feed = FaqRefresh(
      clock: () => now,
      client: () => MockClient((request) async {
        requests.add(request);
        return body(requests.length == 1 ? refreshed : '{');
      }),
    );
    expect((await feed.load()).first.qEn, title);
    final request = requests.single;
    expect(
      request.url.toString(),
      'https://onespace.live/assets/app-faq-v1.json',
    );
    expect(request.method, 'GET');
    expect(request.followRedirects, isFalse);
    expect(request.bodyBytes, isEmpty);
    expect(request.headers.keys.map((e) => e.toLowerCase()), ['accept']);
    now = now.add(const Duration(hours: 5));
    expect((await feed.load()).first.qEn, title);
    expect(requests, hasLength(1));
    now = now.add(const Duration(hours: 1));
    expect((await feed.load()).first.qEn, title);
    expect(requests, hasLength(2));
    now = now.add(const Duration(days: 7));
    expect(await feed.load(), same(faqEntries));
  });

  test('Timeout, corrupt cache, redirects, missing JSON headers, oversized chunked payload and invalid UTF-8 fall back safely', () async {
    await SharedPreferencesAsync().setString('onespace.help.faq.v1', '{');
    for (final response in <Future<http.StreamedResponse> Function()>[
      () => Completer<http.StreamedResponse>().future,
      () async => http.StreamedResponse(
        Stream.value(utf8.encode(refreshed)),
        302,
        headers: headers,
      ),
      () async =>
          http.StreamedResponse(Stream.value(utf8.encode(refreshed)), 200),
      () async => http.StreamedResponse(
        Stream.fromIterable([
          List<int>.filled(FaqRefresh.maxBytes, 32),
          utf8.encode(refreshed),
        ]),
        200,
        headers: headers,
      ),
      () async =>
          http.StreamedResponse(Stream.value([255]), 200, headers: headers),
    ]) {
      final feed = FaqRefresh(
        timeout: const Duration(milliseconds: 20),
        client: () => MockClient.streaming((_, _) => response()),
      );
      expect(await feed.load(), same(faqEntries));
    }
  });

  for (final interaction in ['none', 'reading', 'search']) {
    testWidgets(
      'Bundled answers are immediate and updates respect $interaction',
      (tester) async {
        final remote = Completer<http.Response>();
        var requests = 0;
        final feed = FaqRefresh(
          client: () => MockClient((_) {
            requests++;
            return remote.future;
          }),
        );
        await tester.pumpWidget(const MaterialApp(home: Scaffold()));
        expect(requests, 0);
        await tester.pumpWidget(MaterialApp(home: FaqScreen(refresh: feed)));
        await tester.pumpAndSettle();
        expect(requests, 1);
        expect(find.text(faqEntries.first.qEn), findsOneWidget);
        if (interaction == 'reading') {
          await tester.tap(find.text(faqEntries.first.qEn));
          await tester.pumpAndSettle();
        } else if (interaction == 'search') {
          await tester.enterText(find.byType(TextField), 'What is OneSpace?');
          await tester.pumpAndSettle();
        }
        remote.complete(body(refreshed));
        await tester.pumpAndSettle();
        if (interaction == 'none') {
          expect(find.text(title), findsOneWidget);
        } else if (interaction == 'reading') {
          expect(
            find.text(faqEntries.first.blocks.first.en.first),
            findsOneWidget,
          );
          expect(find.text(answer), findsNothing);
        } else {
          expect(
            tester.widget<TextField>(find.byType(TextField)).controller!.text,
            'What is OneSpace?',
          );
          expect(find.text(faqEntries.first.qEn), findsWidgets);
        }
        // A new FAQ route has its own PageStorage bucket for expanded tiles.
        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pumpWidget(MaterialApp(home: FaqScreen(refresh: feed)));
        await tester.pumpAndSettle();
        expect(find.text(title), findsOneWidget);
        expect(requests, 1);
        expect(tester.takeException(), isNull);
      },
    );
  }
}
