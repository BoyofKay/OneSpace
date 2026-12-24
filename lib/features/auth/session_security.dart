import 'package:supabase_flutter/supabase_flutter.dart';

import '../../core/app_env.dart';

/// Asks the server whether this account or session still exists.
///
/// The one-hour access token is renewed first. Asking with an expired token
/// gets a refusal that says nothing about the account, and treating it as
/// "account gone" signed people out each time they came back after an hour.
/// A rejected renewal needs nothing here: Supabase ends that session itself.
Future<bool> accountIsGone(GoTrueClient auth) async {
  try {
    final session = await auth.getSession();
    if (session == null) return false;
    try {
      await auth.getUser(session.accessToken);
      return false;
    } on AuthException catch (e) {
      if (e.code == 'user_not_found' || e.code == 'session_not_found') {
        // Someone may have signed in again while the server was answering.
        return auth.currentSession?.accessToken == session.accessToken;
      }
      // A wrong phone clock can hide that the token expired: renew it.
      if (e.code == 'bad_jwt') await auth.refreshSession();
      return false;
    }
  } catch (_) {
    // Offline or server busy: keep the saved session.
    return false;
  }
}

/// Checks the account password without touching the session in use.
/// Returns false for a wrong password; throws when it could not be checked.
Future<bool> passwordIsCorrect(
  String email,
  String password, {
  GoTrueClient? client,
}) async {
  final auth =
      client ??
      GoTrueClient(
        url: '${OneSpaceEnv.supabaseUrl}/auth/v1',
        headers: const {'apikey': OneSpaceEnv.publishableKey},
        autoRefreshToken: false,
      );
  try {
    try {
      await auth.signInWithPassword(email: email, password: password);
    } on AuthException catch (e) {
      if (e.code == 'invalid_credentials') return false;
      rethrow;
    }
    try {
      await auth.signOut(); // Ends only the short session made by this check.
    } catch (_) {}
    return true;
  } finally {
    auth.dispose();
  }
}

/// Ends the sign-in on every other device and stops their notifications.
/// Throws when the server did not confirm it, so the app never says a lost
/// phone is signed out when it is not.
Future<void> signOutOtherDevices(
  SupabaseClient db, {
  required String? thisDeviceId,
}) async {
  final session = await db.auth.getSession();
  if (session == null) throw const AuthException('Not signed in');
  await db.auth.admin.signOut(session.accessToken, scope: SignOutScope.others);
  await db.rpc<void>(
    'stop_other_push_devices',
    params: {'p_keep_device_id': thisDeviceId},
  );
}
