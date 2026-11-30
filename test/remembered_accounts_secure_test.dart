import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:onespace/features/auth/remembered_accounts.dart';
import 'package:shared_preferences/shared_preferences.dart';
// ignore: depend_on_referenced_packages
import 'package:shared_preferences_platform_interface/in_memory_shared_preferences_async.dart';
// ignore: depend_on_referenced_packages
import 'package:shared_preferences_platform_interface/shared_preferences_async_platform_interface.dart';

/// D143 (security review, 29 Nov 2026): the remembered email and the
/// greeting are personal data and live in encrypted storage, not in plain
/// preferences; an older install's plain copies are moved over and removed.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late SharedPreferencesAsync prefs;

  setUp(() {
    SharedPreferencesAsyncPlatform.instance =
        InMemorySharedPreferencesAsync.empty();
    FlutterSecureStorage.setMockInitialValues({});
    prefs = SharedPreferencesAsync();
  });

  test(
    'a remembered email is stored encrypted, never in preferences',
    () async {
      await RememberedAccounts.remember('  Ahmed@Example.com ');
      expect(await RememberedAccounts.lastUsedEmail(), 'ahmed@example.com');
      expect(await prefs.getStringList('onespace_recent_emails_v1'), isNull);
      expect(
        await const FlutterSecureStorage().read(
          key: 'onespace_recent_emails_v1',
        ),
        'ahmed@example.com',
      );
    },
  );

  test('old plain copies move to encrypted storage and are removed', () async {
    await prefs.setStringList('onespace_recent_emails_v1', ['old@example.com']);
    await prefs.setString('onespace_greeting_email_v1', 'old@example.com');
    await prefs.setString('onespace_greeting_first_name_v1', 'Sara');

    expect(await RememberedAccounts.lastUsedEmail(), 'old@example.com');
    final greeting = await RememberedAccounts.greeting();
    expect(greeting.email, 'old@example.com');
    expect(greeting.firstName, 'Sara');

    expect(await prefs.getStringList('onespace_recent_emails_v1'), isNull);
    expect(await prefs.getString('onespace_greeting_email_v1'), isNull);
    expect(await prefs.getString('onespace_greeting_first_name_v1'), isNull);
  });

  test('forgetAll removes the remembered email', () async {
    await RememberedAccounts.remember('a@example.com');
    await RememberedAccounts.forgetAll();
    expect(await RememberedAccounts.lastUsedEmail(), isNull);
  });
}
