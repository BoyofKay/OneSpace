import 'package:local_auth/local_auth.dart';
import 'package:local_auth_android/local_auth_android.dart';
import 'package:flutter/foundation.dart';
import 'package:onespace/l10n/phrases.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Android's OS, not OneSpace, verifies fingerprint or device PIN.
/// Authentication only unlocks the one already-restored Supabase session.
class DeviceUnlock {
  const DeviceUnlock._();
  static const _prefix = 'onespace_app_lock_v2_';
  static final _prefs = SharedPreferencesAsync();

  /// App lock is off until the person turns it on for this phone.
  static Future<bool> isEnabled(String userId) async {
    try {
      return await _prefs.getBool('$_prefix$userId') ?? false;
    } catch (_) {
      return false;
    }
  }

  static Future<void> setEnabled(String userId, bool enabled) async {
    await _prefs.setBool('$_prefix$userId', enabled);
  }

  /// Widget tests answer for the phone here; null in the real app.
  @visibleForTesting
  static ({bool available, Future<bool> Function() authenticate})? fake;

  static Future<bool> isAvailable() async {
    if (fake case final phone?) return phone.available;
    try {
      return await LocalAuthentication().isDeviceSupported();
    } catch (_) {
      return false;
    }
  }

  static Future<bool> authenticate({
    String reason = 'Unlock your saved OneSpace session',
  }) async {
    if (fake case final phone?) return phone.authenticate();
    try {
      final auth = LocalAuthentication();
      if (!await auth.isDeviceSupported()) return false;
      return await auth.authenticate(
        localizedReason: reason,
        biometricOnly: false,
        persistAcrossBackgrounding: true,
        authMessages: [
          AndroidAuthMessages(
            signInTitle: tt('Unlock OneSpace'),
            signInHint: tt('Use your phone PIN or fingerprint'),
            cancelButton: tt('Cancel'),
          ),
        ],
      );
    } catch (_) {
      return false;
    }
  }

  /// Best-effort cancellation of an active Android authentication prompt.
  /// The OS Back gesture also dismisses a biometric/PIN prompt.
  static Future<void> cancel() async {
    try {
      await LocalAuthentication().stopAuthentication();
    } catch (_) {
      // The prompt may already be gone.
    }
  }
}
