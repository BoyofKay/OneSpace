import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

// D224: OneSpace opens once. Whatever other apps send goes through EntryActivity,
// which hands it to the one MainActivity in OneSpace's own window.
void main() {
  final manifest = File('android/app/src/main/AndroidManifest.xml')
      .readAsStringSync();
  String activity(String name) {
    final start = manifest.indexOf(
      'android:name="com.onespace.onespace.$name"',
    );
    expect(start, greaterThan(-1), reason: name);
    return manifest.substring(start, manifest.indexOf('</activity>', start));
  }

  String kotlin(String name) =>
      File('android/app/src/main/kotlin/com/onespace/onespace/$name.kt')
          .readAsStringSync();

  test('other apps can only reach the entry screen', () {
    final main = activity('MainActivity');
    expect(main, contains('android.intent.category.LAUNCHER'));
    expect(main, isNot(contains('android.intent.action.SEND')));
    expect(main, isNot(contains('android.intent.action.VIEW')));

    final entry = activity('EntryActivity');
    expect(entry, contains('android.intent.action.SEND'));
    expect(entry, contains('android:host="invite"'));
    expect(entry, contains('android:host="auth-callback"'));
    expect(entry, contains('android:autoVerify="true"'));

    final debug = File('android/app/src/debug/AndroidManifest.xml')
        .readAsStringSync();
    expect(debug, isNot(contains('<intent-filter')));
  });

  test('the entry screen reuses the running OneSpace', () {
    final entry = kotlin('EntryActivity');
    for (final flag in ['NEW_TASK', 'SINGLE_TOP', 'CLEAR_TOP']) {
      expect(entry, contains('Intent.FLAG_ACTIVITY_$flag'));
    }
    expect(entry, contains('FLAG_GRANT_READ_URI_PERMISSION'));
  });

  test('the icon returns to an open picker or payment', () {
    // singleTask would cancel them; the guard closes a stacked copy instead.
    expect(
      activity('MainActivity'),
      contains('android:launchMode="singleTop"'),
    );
    expect(kotlin('MainActivity'), contains('!isTaskRoot'));
  });
}
