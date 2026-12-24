import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// User-scoped, short-lived in-memory lookup of the space I am using: the one I
/// share with a partner or, without one, my own private space (D230).
///
/// Prevents repeating the Seoul round trip each time a new tab opens.
/// Never caches data to disk or skips backend RLS checks for content.
class CurrentSpaceCache {
  CurrentSpaceCache._();
  static final instance = CurrentSpaceCache._();

  /// True only when the current space has both partners. Without a partner
  /// nothing can be shared, so editors offer "Only me" only.
  /// Null while unknown.
  static final ValueNotifier<bool?> paired = ValueNotifier<bool?>(null);

  /// True once my space is known. Every account has a private one, so this does
  /// not say whether I have a partner: see [paired]. Null while unknown.
  static final ValueNotifier<bool?> hasSpace = ValueNotifier<bool?>(null);

  String? _userId;
  String? _spaceId;
  Map<String, String>? _memberNames;
  DateTime? _loadedAt;
  Future<String?>? _pending;
  int _generation = 0;

  void seed(
    String userId,
    String? spaceId, {
    Map<String, String>? memberNames,
  }) {
    _generation++;
    _userId = userId;
    _spaceId = spaceId;
    hasSpace.value = spaceId != null;
    // Only cache names returned by an authenticated, RLS-checked snapshot.
    // They never touch local disk and expire with the membership lookup.
    _memberNames = memberNames == null
        ? null
        : Map<String, String>.unmodifiable(memberNames);
    if (spaceId == null) {
      paired.value = false;
    } else if (memberNames != null) {
      paired.value = memberNames.length >= 2;
    }
    _loadedAt = DateTime.now();
    _pending = null;
  }

  Map<String, String>? memberNamesFor(String spaceId) {
    final userId = Supabase.instance.client.auth.currentUser?.id;
    if (userId == null ||
        _userId != userId ||
        _spaceId != spaceId ||
        _loadedAt == null ||
        DateTime.now().difference(_loadedAt!) >= const Duration(minutes: 2)) {
      return null;
    }
    return _memberNames;
  }

  void clear() {
    _generation++;
    _userId = null;
    _spaceId = null;
    _memberNames = null;
    _loadedAt = null;
    _pending = null;
    paired.value = null;
    hasSpace.value = null;
  }

  /// The shared space new items may go to, or '' when I have no partner. The
  /// editors read '' as "for me only".
  Future<String> sharedOrEmpty() async {
    final id = await get();
    return paired.value == true ? id ?? '' : '';
  }

  Future<String?> get({bool refresh = false}) {
    final client = Supabase.instance.client;
    final id = client.auth.currentUser?.id;
    if (id == null) {
      clear();
      return Future.value(null);
    }
    if (_userId != id) clear();
    if (!refresh &&
        _userId == id &&
        _loadedAt != null &&
        DateTime.now().difference(_loadedAt!) < const Duration(minutes: 2)) {
      return Future.value(_spaceId);
    }
    if (!refresh && _userId == id && _pending != null) return _pending!;
    _userId = id;
    final generation = ++_generation;
    final request = client
        .from('space_members')
        .select('space_id')
        .eq('user_id', id)
        .limit(1)
        .then((rows) async {
          String? spaceId;
          var members = 0;
          if (rows.isEmpty) {
            final own = await client
                .from('spaces')
                .select('id')
                .eq('personal_owner', id)
                .maybeSingle();
            spaceId = own?['id'] as String?;
          } else {
            spaceId = rows.first['space_id'] as String;
            final list = await client
                .from('space_members')
                .select('user_id')
                .eq('space_id', spaceId);
            members = list.length;
          }
          if (_userId == id && _generation == generation) {
            // Names cached before a partner left would show them again.
            if (_memberNames != null && _memberNames!.length != members) {
              _memberNames = null;
            }
            paired.value = members >= 2;
          }
          if (_userId == id && _generation == generation) {
            if (_spaceId != spaceId) _memberNames = null;
            _spaceId = spaceId;
            hasSpace.value = spaceId != null;
            _loadedAt = DateTime.now();
            _pending = null;
          }
          return spaceId;
        })
        .catchError((Object error) {
          if (_userId == id && _generation == generation) {
            _loadedAt = null;
            _pending = null;
          }
          throw error;
        });
    _pending = request;
    return request;
  }
}
