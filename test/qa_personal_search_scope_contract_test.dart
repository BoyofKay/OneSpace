import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// QA: personal Activities, Memories, Activity tags and Calendar events must be
/// searchable, including by a solo account. Couple-only sections are skipped
/// without a relationship instead of failing the whole search.
///
/// D142 (29 Nov 2026): search is one server call (`search_everything`, 0337);
/// the same contract is checked where the queries now live, and the screen
/// must use that call and pass the current couple space.
void main() {
  final screen = File('lib/features/search/global_search_screen.dart')
      .readAsStringSync();
  final sql = File('supabase/schema/0337_qa_system_audit_resources.sql')
      .readAsStringSync();
  String branch(String table) {
    final i = sql.indexOf('from public.$table ');
    expect(i, greaterThan(0), reason: table);
    final end = sql.indexOf('limit 12', i);
    return sql.substring(i, end);
  }

  test('the screen uses one search call with the couple space', () {
    // dart format splits the call over lines (30 Nov 2026); still one search_everything call on db.
    expect(screen, matches(RegExp(r"db\s*\.rpc\(\s*'search_everything'")));
    expect(screen, contains("'p_couple': id"));
    expect(
      screen,
      isNot(contains("throw StateError('No current shared space')")),
    );
    expect(sql, contains('security invoker'));
  });
  test('personal-capable sections are not filtered by couple space in QA', () {
    for (final table in [
      'activities',
      'memories',
      'space_events',
      'saved_contacts',
      'notes',
      'reminders',
      'tasks',
    ]) {
      expect(branch(table), isNot(contains('p_couple')), reason: table);
    }
    // Tags of personal activities: the join checks the activity is live only.
    expect(sql, contains('join public.activities a on a.id = c.activity_id'));
  });
  test('couple-only sections are skipped when there is no relationship', () {
    for (final table in [
      'couple_letters',
      'shared_trips',
      'shared_experiences',
      'trip_items',
      'trip_attachments',
      'occasion_plans',
      'items_to_sort',
    ]) {
      expect(branch(table), contains('p_couple is not null'), reason: table);
    }
  });
}
