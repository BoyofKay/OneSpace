import 'package:supabase_flutter/supabase_flutter.dart';

import 'today_attention_rules.dart';

/// A read filter for Today, never a default for creating or editing records.
enum TodayScope { mine, all, together }

typedef TodayRef = ({String table, String id});

TodayRef? _ref(String table, String? id) =>
    id == null || id.isEmpty ? null : (table: table, id: id);

TodayRef? attentionRef(TodayAttentionItem item) => switch (item.source) {
  'task' => _ref('tasks', item.id),
  'reminder' => _ref('reminders', item.id),
  'activity' => _ref(
    'activities',
    item.activityId.isEmpty ? item.id : item.activityId,
  ),
  'checkin' => _ref('partner_checkin_requests', item.id),
  _ => null,
};

TodayRef? calendarRef(TodayCalendarEntry item) => switch (item.source) {
  'calendar' => _ref('space_events', item.id),
  'todo' => _ref('tasks', item.id),
  'reminder' => _ref('reminders', item.reminderId),
  'activity' || 'component' => _ref('activities', item.activityId),
  'trip' || 'trip_item' => _ref('shared_trips', item.tripId),
  'experience' => _ref('shared_experiences', item.experienceId),
  final source when source.startsWith('occasion') => _ref(
    'occasion_plans',
    item.occasionId,
  ),
  _ => null,
};

/// A private row the partner granted access to is not "My space". A partner
/// request has a recipient and a space instead of a visibility column.
TodayScope? verifiedScope(
  Map<String, dynamic> row, {
  required String account,
  required String space,
  required bool paired,
  bool request = false,
}) {
  if (request) {
    return paired && row['recipient_id'] == account && row['space_id'] == space
        ? TodayScope.together
        : null;
  }
  if (row['visibility'] == 'private' && row['created_by'] == account) {
    return TodayScope.mine;
  }
  if (row['visibility'] == 'shared' && paired && row['space_id'] == space) {
    return TodayScope.together;
  }
  return null;
}

class TodayVisibility {
  const TodayVisibility(this.byRef, {this.incomplete = false});
  final Map<TodayRef, TodayScope> byRef;
  final bool incomplete;

  bool includes(TodayScope scope, TodayRef? ref) =>
      scope == TodayScope.all || (ref != null && byRef[ref] == scope);

  /// The Today functions return source IDs only. Resolve metadata lazily on
  /// filter selection, in parallel, using the caller's normal RLS policies.
  /// Nothing from this secondary read is persisted or treated as permission.
  static Future<TodayVisibility> resolve(
    SupabaseClient client, {
    required String account,
    required String space,
    required bool paired,
    required Iterable<TodayRef?> refs,
  }) async {
    final grouped = <String, Set<String>>{};
    var partial = false;
    for (final ref in refs) {
      if (ref == null) {
        partial = true;
        continue;
      }
      grouped.putIfAbsent(ref.table, () => <String>{}).add(ref.id);
    }
    final result = <TodayRef, TodayScope>{};
    await Future.wait(
      grouped.entries.map((batch) async {
        final request = batch.key == 'partner_checkin_requests';
        try {
          final rows = await client
              .from(batch.key)
              .select(
                request
                    ? 'id,space_id,recipient_id'
                    : 'id,space_id,visibility,created_by',
              )
              .inFilter('id', batch.value.toList())
              .timeout(const Duration(seconds: 10));
          if (rows.length != batch.value.length) partial = true;
          for (final row in rows) {
            final scope = verifiedScope(
              row,
              account: account,
              space: space,
              paired: paired,
              request: request,
            );
            final id = row['id']?.toString();
            if (scope != null && id != null && batch.value.contains(id)) {
              result[(table: batch.key, id: id)] = scope;
            } else {
              partial = true;
            }
          }
        } catch (_) {
          partial = true;
        }
      }),
    );
    return TodayVisibility(result, incomplete: partial);
  }
}
