import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'app_env.dart';
import 'saved_reads.dart';
import 'storage_scopes_cache.dart';

/// Tells when a partner joined or left. Learning at start-up whether I have a
/// partner is not a change, so it does not make screens load twice.
class PairingWatch {
  PairingWatch(this._onChange) {
    CurrentSpaceCache.paired.addListener(_check);
  }
  final VoidCallback _onChange;
  bool _starting = CurrentSpaceCache.paired.value == null;

  void _check() {
    final learned = _starting && CurrentSpaceCache.paired.value != null;
    _starting = false;
    if (!learned) _onChange();
  }

  void dispose() => CurrentSpaceCache.paired.removeListener(_check);
}

/// User-scoped, short-lived in-memory lookup of the space I am using: the one I
/// share with a partner or, without one, my own private space (D230).
///
/// Prevents repeating the Seoul round trip each time a new tab opens.
/// Keeps nothing on disk itself (the answers it asks for are kept, and removed,
/// by [SavedReads]) and never skips backend RLS checks for content.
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
    // They expire with the membership lookup.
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

  /// My shared space and how many people are in it or, without one, my own
  /// private space. One round of requests (D232; was two or three).
  static Future<(String?, int)> _ask(SupabaseClient client, String me) async {
    final own = client
        .from('spaces')
        .select('id')
        .eq('personal_owner', me)
        .maybeSingle();
    final ownId = own.then((row) => row?['id'] as String?)..ignore();
    // Row security returns the members of my own spaces only.
    final rows = await client.from('space_members').select('space_id,user_id');
    final mine = rows.where((r) => r['user_id'] == me).firstOrNull;
    if (mine == null) return (await ownId, 0);
    final spaceId = mine['space_id'] as String;
    return (spaceId, rows.where((r) => r['space_id'] == spaceId).length);
  }

  Future<String?> get({bool refresh = false}) {
    final client = Supabase.instance.client;
    final id = client.auth.currentUser?.id;
    if (id == null) {
      clear();
      return Future.value(null);
    }
    if (SavedReads.showing) {
      // Filling a screen from the phone: the last answer will do, and an old
      // one must not count as a fresh one afterwards.
      if (_userId == id && _loadedAt != null) return Future.value(_spaceId);
      return _ask(client, id).then((found) => found.$1);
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
    // Most screens need this answer next: ask for both in the same round.
    if (!OneSpaceEnv.usesLegacyBackend) {
      StorageScopesCache.get(client).ignore();
    }
    final request = _ask(client, id)
        .then((found) {
          final (spaceId, members) = found;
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
