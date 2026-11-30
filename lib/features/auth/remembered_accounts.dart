import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Email addresses only. Passwords, biometric templates and auth tokens are
/// never stored here; Supabase manages the one active session separately.
///
/// D143 (security review, 29 Nov 2026): the last email and the greeting
/// (email + first name) are personal data, so they live in the phone's
/// encrypted storage (Android Keystore / iOS Keychain) beside the session,
/// not in plain preferences. Older installs are moved over once and the
/// plain copies removed.
class RememberedAccounts {
  const RememberedAccounts._();
  static const _key = 'onespace_recent_emails_v1';
  static const _greetingEmail = 'onespace_greeting_email_v1';
  static const _greetingName = 'onespace_greeting_first_name_v1';
  static const _secure = FlutterSecureStorage();
  static SharedPreferencesAsync get _prefs => SharedPreferencesAsync();

  /// Reads [key] from encrypted storage, moving an old plain copy over first.
  static Future<String?> _read(String key, {bool list = false}) async {
    final saved = await _secure.read(key: key);
    if (saved != null) return saved;
    String? legacy;
    try {
      legacy = list
          ? (await _prefs.getStringList(key))?.join('\n')
          : await _prefs.getString(key);
    } catch (_) {
      legacy = null;
    }
    if (legacy == null) return null;
    await _secure.write(key: key, value: legacy);
    if (await _secure.read(key: key) == legacy) {
      try {
        await _prefs.remove(key);
      } catch (_) {}
    }
    return legacy;
  }

  static Future<List<String>> list() async {
    final raw = await _read(_key, list: true) ?? '';
    return raw
        .split('\n')
        .where((email) => email.contains('@'))
        .take(1)
        .toList();
  }

  static Future<String?> lastUsedEmail() async {
    final entries = await list();
    return entries.isEmpty ? null : entries.first;
  }

  static Future<void> remember(String email) async {
    final normalized = email.trim().toLowerCase();
    if (!normalized.contains('@')) return;
    // A private device remembers only its most recently authenticated email.
    await _secure.write(key: _key, value: normalized);
    try {
      await _prefs.remove(_key);
    } catch (_) {}
  }

  static Future<void> forgetAll() async {
    await _secure.delete(key: _key);
    try {
      await _prefs.remove(_key);
    } catch (_) {}
  }

  /// The device-local greeting: the account email it belongs to and the
  /// first name to show for it (both null when none is saved).
  static Future<({String? email, String? firstName})> greeting() async => (
    email: await _read(_greetingEmail),
    firstName: await _read(_greetingName),
  );

  static Future<void> saveGreeting(String email, String firstName) async {
    await _secure.write(key: _greetingName, value: firstName);
    await _secure.write(key: _greetingEmail, value: email);
    try {
      await _prefs.remove(_greetingName);
      await _prefs.remove(_greetingEmail);
    } catch (_) {}
  }
}
