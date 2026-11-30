import 'package:supabase_flutter/supabase_flutter.dart';

import 'current_space_cache.dart';

/// D149 (speed, 29 Nov 2026): "which couple space and personal space are
/// mine" (`my_storage_scopes`), asked by almost every screen before its own
/// data — one extra round trip to the QA server each time. Remembered for two
/// minutes per account; screens opened together share one request. A pairing
/// change on this phone clears it at once. Saving new items that must land in
/// the current space still asks fresh (see share intake).
class StorageScopesCache {
  StorageScopesCache._();

  static const maxAge = Duration(minutes: 2);
  static Object? _value;
  static DateTime? _at;
  static String? _user;
  static Future<Object?>? _pending;
  static bool _watching = false;

  static Future<dynamic> get(SupabaseClient db, {bool refresh = false}) {
    if (!_watching) {
      _watching = true;
      CurrentSpaceCache.paired.addListener(clear);
    }
    final me = db.auth.currentUser?.id;
    if (me != _user) {
      clear();
      _user = me;
    }
    if (!refresh &&
        _value != null &&
        _at != null &&
        DateTime.now().difference(_at!) < maxAge) {
      return Future.value(_value);
    }
    if (!refresh && _pending != null) return _pending!;
    final request = db
        .rpc('my_storage_scopes')
        .then<Object?>((v) {
          if (db.auth.currentUser?.id == me) {
            _value = v;
            _at = DateTime.now();
          }
          return v;
        })
        .whenComplete(() => _pending = null);
    return _pending = request;
  }

  static void clear() {
    _value = null;
    _at = null;
    _pending = null;
  }
}
