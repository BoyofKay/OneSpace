import 'dart:async';
import 'dart:convert';

import 'package:supabase_flutter/supabase_flutter.dart';

import 'saved_reads.dart';

/// D147 (load test, 29 Nov 2026): a live list listens only to this person's
/// own rows — the couple space they belong to and their personal rows —
/// instead of every change in the whole table. With thousands of couples an
/// unfiltered live list made the server check every couple's change against
/// every open screen. The rows shown are the same: row security already
/// limits a person to exactly these two scopes.
///
/// The last list is kept on the phone and shown until the server answers
/// (D232). Pass [showSaved] false when only changes matter, not the rows.
Stream<List<Map<String, dynamic>>> scopedTableStream(
  SupabaseClient db,
  String table, {
  required String? memberSpaceId,
  required String? privateSpaceId,
  required String orderBy,
  bool ascending = false,
  int? limit,
  bool showSaved = true,
}) {
  if (memberSpaceId == null && privateSpaceId == null) {
    return Stream.value(const []);
  }
  Stream<List<Map<String, dynamic>>> live() {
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
    return parts.length == 1
        ? parts.single
        : combineScopedRows(
            parts,
            orderBy: orderBy,
            ascending: ascending,
            limit: limit,
          );
  }

  if (!showSaved) return live();
  return withSavedRows(
    'live $table $memberSpaceId $privateSpaceId $orderBy $ascending $limit',
    live,
  );
}

/// The list [live] opens, preceded by the rows it delivered last time (kept
/// under [key]). Once rows are on screen, a failing connection does not replace
/// them with an error message; the list is opened again until it is back. (The
/// database client closes a live list whose first request failed.)
Stream<List<Map<String, dynamic>>> withSavedRows(
  String key,
  Stream<List<Map<String, dynamic>>> Function() live, {
  Duration retryAfter = const Duration(seconds: 5),
}) {
  // Several widgets may listen, and a widget may come back to the same list.
  return Stream.multi((out) {
    var answered = false, shown = false, failed = false;
    final generation = SavedReads.generation;
    final owner = SavedReads.account();
    StreamSubscription<List<Map<String, dynamic>>>? sub;
    Timer? retry;
    var wait = retryAfter;

    void listen() {
      var broken = false;
      void again() {
        if (retry?.isActive ?? false) return;
        retry = Timer(wait, () {
          unawaited(sub?.cancel());
          listen();
        });
        if (wait < const Duration(minutes: 1)) wait *= 2;
      }

      sub = live().listen(
        (rows) {
          answered = shown = true;
          broken = false;
          retry?.cancel();
          wait = retryAfter;
          out.add(rows);
          try {
            SavedReads.write(
              key,
              jsonEncode(rows),
              owner: owner,
              generation: generation,
            );
          } catch (_) {
            // Rows that cannot be kept are still shown.
          }
        },
        onError: (Object error, StackTrace stack) {
          failed = broken = true;
          if (shown) {
            again();
          } else {
            out.addError(error, stack);
          }
        },
        onDone: () {
          if (broken && shown) {
            again();
          } else {
            out.close();
          }
        },
      );
    }

    listen();
    out
      ..onPause = (() => sub?.pause())
      ..onResume = (() => sub?.resume())
      ..onCancel = () {
        retry?.cancel();
        return sub?.cancel();
      };
    unawaited(
      SavedReads.read(key)
          .then((raw) {
            // An error already on screen says more than an old list.
            if (raw == null || answered || failed || !out.hasListener) return;
            final rows = [
              for (final row in jsonDecode(raw) as List)
                Map<String, dynamic>.from(row as Map),
            ];
            shown = true;
            out.add(rows);
          })
          .catchError((Object _) {}),
    );
  });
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
  return Stream.multi((out) {
    final latest = List<List<Map<String, dynamic>>?>.filled(parts.length, null);
    final subs = [
      for (final (i, part) in parts.indexed)
        part.listen((rows) {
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
    ];
    out
      ..onPause = () {
        for (final s in subs) {
          s.pause();
        }
      }
      ..onResume = () {
        for (final s in subs) {
          s.resume();
        }
      }
      ..onCancel = () => Future.wait(subs.map((s) => s.cancel()));
  });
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
