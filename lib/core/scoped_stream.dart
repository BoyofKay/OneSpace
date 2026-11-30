import 'dart:async';

import 'package:supabase_flutter/supabase_flutter.dart';

/// D147 (load test, 29 Nov 2026): a live list listens only to this person's
/// own rows — the couple space they belong to and their personal rows —
/// instead of every change in the whole table. With thousands of couples an
/// unfiltered live list made the server check every couple's change against
/// every open screen. The rows shown are the same: row security already
/// limits a person to exactly these two scopes.
Stream<List<Map<String, dynamic>>> scopedTableStream(
  SupabaseClient db,
  String table, {
  required String? memberSpaceId,
  required String? privateSpaceId,
  required String orderBy,
  bool ascending = false,
  int? limit,
}) {
  SupabaseStreamFilterBuilder base() =>
      db.from(table).stream(primaryKey: ['id']);
  final parts = <Stream<List<Map<String, dynamic>>>>[
    if (memberSpaceId != null)
      _limited(
        base()
            .eq('space_id', memberSpaceId)
            .order(orderBy, ascending: ascending),
        limit,
      ),
    if (privateSpaceId != null)
      _limited(
        base()
            .eq('private_space_id', privateSpaceId)
            .order(orderBy, ascending: ascending),
        limit,
      ),
  ];
  if (parts.isEmpty) return Stream.value(const []);
  if (parts.length == 1) return parts.single;
  return combineScopedRows(
    parts,
    orderBy: orderBy,
    ascending: ascending,
    limit: limit,
  );
}

Stream<List<Map<String, dynamic>>> _limited(
  SupabaseStreamBuilder s,
  int? limit,
) => limit == null ? s : s.limit(limit);

/// Emits the merged latest lists of [parts] once every part has delivered.
Stream<List<Map<String, dynamic>>> combineScopedRows(
  List<Stream<List<Map<String, dynamic>>>> parts, {
  required String orderBy,
  bool ascending = false,
  int? limit,
}) {
  late StreamController<List<Map<String, dynamic>>> out;
  final latest = List<List<Map<String, dynamic>>?>.filled(parts.length, null);
  final subs = <StreamSubscription<List<Map<String, dynamic>>>>[];
  out = StreamController<List<Map<String, dynamic>>>(
    onListen: () {
      for (var i = 0; i < parts.length; i++) {
        subs.add(
          parts[i].listen((rows) {
            latest[i] = rows;
            if (latest.every((l) => l != null)) {
              out.add(
                mergeScopedRows(
                  latest.cast<List<Map<String, dynamic>>>(),
                  orderBy: orderBy,
                  ascending: ascending,
                  limit: limit,
                ),
              );
            }
          }, onError: out.addError),
        );
      }
    },
    onPause: () {
      for (final s in subs) {
        s.pause();
      }
    },
    onResume: () {
      for (final s in subs) {
        s.resume();
      }
    },
    onCancel: () async {
      await Future.wait(subs.map((s) => s.cancel()));
      subs.clear();
    },
  );
  return out.stream;
}

/// One list, each row once (by id), in [orderBy] order (empty values last),
/// cut to [limit].
List<Map<String, dynamic>> mergeScopedRows(
  List<List<Map<String, dynamic>>> parts, {
  required String orderBy,
  bool ascending = false,
  int? limit,
}) {
  final byId = <String, Map<String, dynamic>>{};
  for (final part in parts) {
    for (final row in part) {
      byId[row['id'].toString()] = row;
    }
  }
  final rows = byId.values.toList();
  int cmp(Map<String, dynamic> a, Map<String, dynamic> b) {
    final x = a[orderBy]?.toString();
    final y = b[orderBy]?.toString();
    if (x == null && y == null) {
      return a['id'].toString().compareTo(b['id'].toString());
    }
    if (x == null) {
      return 1;
    }
    if (y == null) {
      return -1;
    }
    final c = ascending ? x.compareTo(y) : y.compareTo(x);
    return c != 0 ? c : a['id'].toString().compareTo(b['id'].toString());
  }

  rows.sort(cmp);
  return limit == null || rows.length <= limit ? rows : rows.sublist(0, limit);
}
