import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:onespace/core/scoped_stream.dart';

/// D147: live lists listen to the couple space and the personal rows
/// separately; the screen gets one list, each row once, in order.
void main() {
  test('merges both scopes, newest first, each row once', () {
    final merged = mergeScopedRows([
      [
        {'id': 'a', 'updated_at': '2026-11-29T10:00:00Z'},
        {'id': 'b', 'updated_at': '2026-11-27T10:00:00Z'},
      ],
      [
        {'id': 'c', 'updated_at': '2026-11-28T10:00:00Z'},
        {'id': 'a', 'updated_at': '2026-11-29T10:00:00Z'},
      ],
    ], orderBy: 'updated_at');
    expect(merged.map((r) => r['id']), ['a', 'c', 'b']);
  });

  test('ascending order puts empty values last and respects the limit', () {
    final merged = mergeScopedRows(
      [
        [
          {'id': 'x', 'due_at': null},
          {'id': 'y', 'due_at': '2026-12-02'},
        ],
        [
          {'id': 'z', 'due_at': '2026-12-01'},
        ],
      ],
      orderBy: 'due_at',
      ascending: true,
      limit: 2,
    );
    expect(merged.map((r) => r['id']), ['z', 'y']);
  });

  test('waits for both scopes, then follows changes in either', () async {
    final shared = StreamController<List<Map<String, dynamic>>>();
    final personal = StreamController<List<Map<String, dynamic>>>();
    final seen = <List<String>>[];
    final sub = combineScopedRows(
      [shared.stream, personal.stream],
      orderBy: 'd',
    ).listen((rows) => seen.add([for (final r in rows) r['id'].toString()]));

    shared.add([
      {'id': 's1', 'd': '2'},
    ]);
    await pumpEventQueue();
    expect(seen, isEmpty, reason: 'personal rows not loaded yet');

    personal.add([
      {'id': 'p1', 'd': '1'},
    ]);
    await pumpEventQueue();
    expect(seen.last, ['s1', 'p1']);

    personal.add([
      {'id': 'p1', 'd': '1'},
      {'id': 'p2', 'd': '3'},
    ]);
    await pumpEventQueue();
    expect(seen.last, ['p2', 's1', 'p1']);

    await sub.cancel();
    expect(shared.hasListener, isFalse);
    expect(personal.hasListener, isFalse);
  });

  test('an error in one scope reaches the screen', () async {
    final shared = StreamController<List<Map<String, dynamic>>>();
    final personal = StreamController<List<Map<String, dynamic>>>();
    final errors = <Object>[];
    final sub = combineScopedRows([
      shared.stream,
      personal.stream,
    ], orderBy: 'd').listen((_) {}, onError: errors.add);
    shared.addError(StateError('offline'));
    await pumpEventQueue();
    expect(errors, hasLength(1));
    await sub.cancel();
  });
}
