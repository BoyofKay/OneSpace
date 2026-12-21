import 'today_attention_rules.dart';

/// Verified labels on individual agenda entries. Today always shows the
/// complete feed returned under the signed-in account's access policies.
enum TodayScope { mine, together }

typedef TodayRef = ({String table, String id});

TodayRef? _ref(String table, String? id) =>
    id == null || id.isEmpty ? null : (table: table, id: id);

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
