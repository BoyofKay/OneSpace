import 'package:flutter_test/flutter_test.dart';
import 'package:onespace/features/occasions/occasion_rules.dart';

void main() {
  final today = DateTime(2026, 12, 19);
  const base = <String, dynamic>{
    'id': 'occasion',
    'status': 'planning',
    'occasion_on': '2026-12-20',
    'created_by': 'me',
    'visibility': 'private',
    'private_space_id': 'me',
  };
  final shared = <String, dynamic>{
    ...base,
    'created_by': 'partner',
    'visibility': 'shared',
    'private_space_id': null,
    'space_id': 'ours',
  };
  bool eligible(Map<String, dynamic> p, {String? sharedSpace = 'ours'}) =>
      OccasionRules.canAddGift(
        p,
        user: 'me',
        sharedSpace: sharedSpace,
        today: today,
      );
  test('A gift inherits the chosen personal or paired scope', () {
    expect(eligible(base, sharedSpace: null), isTrue);
    expect(eligible(shared), isTrue);
    expect(eligible(shared, sharedSpace: null), isFalse);
    expect(eligible({...base, 'private_space_id': 'partner'}), isFalse);
    expect(eligible({...base, 'created_by': 'partner'}), isFalse);
    expect(eligible({...shared, 'space_id': 'previous'}), isFalse);
    expect(eligible({...shared, 'private_space_id': 'me'}), isFalse);
    expect(eligible({...shared, 'visibility': 'unknown'}), isFalse);
  });
  test('Removed, closed or stale occasions never receive a quick gift', () {
    for (final patch in [
      {'id': ''},
      {'status': 'cancelled'},
      {'status': 'celebrated'},
      {'archived_at': '2026-12-01'},
      {'occasion_on': 'invalid'},
      {'occasion_on': '2026-12-18'},
    ]) {
      expect(eligible({...base, ...patch}), isFalse);
    }
    expect(
      eligible({...base, 'annual': true, 'occasion_on': '2019-12-18'}),
      isTrue,
    );
  });
}
