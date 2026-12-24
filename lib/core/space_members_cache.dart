import 'package:supabase_flutter/supabase_flutter.dart';

import 'current_space_cache.dart';
import 'saved_reads.dart';

/// D148 (speed, 29 Nov 2026): who is in a couple space, remembered for two
/// minutes per space. Many screens asked the server this on every open (54
/// times in 6.5 minutes on the owner's phone), each a round trip to Seoul.
/// A pairing change on this phone clears it at once; the server still checks
/// every shared action, so a stale answer can only affect what is shown.
class SpaceMembersCache {
  SpaceMembersCache._();

  static const maxAge = Duration(minutes: 2);
  static final Map<String, (DateTime, List<Map<String, dynamic>>)> _rows = {};
  static String? _user;
  static PairingWatch? _watching;

  static Future<List<Map<String, dynamic>>> of(
    SupabaseClient db,
    String spaceId,
  ) async {
    _watching ??= PairingWatch(clear);
    final me = db.auth.currentUser?.id;
    if (me != _user) {
      _rows.clear();
      _user = me;
    }
    final hit = _rows[spaceId];
    if (hit != null &&
        (SavedReads.showing || DateTime.now().difference(hit.$1) < maxAge)) {
      return hit.$2;
    }
    final rows = List<Map<String, dynamic>>.from(
      await db.from('space_members').select('user_id').eq('space_id', spaceId),
    );
    if (!SavedReads.showing) _rows[spaceId] = (DateTime.now(), rows);
    return rows;
  }

  static void clear() => _rows.clear();
}
