import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

// 17 Dec 2026: the Production app must open Production invitation links
// (onespace.live/app-invite/), the QA app only QA links (/qa-invite/).
void main() {
  test('invitation App Link path comes from the flavor', () {
    final manifest = File(
      'android/app/src/main/AndroidManifest.xml',
    ).readAsStringSync();
    expect(manifest, contains(r'android:pathPrefix="${invitePath}"'));
    expect(manifest, isNot(contains('android:pathPrefix="/qa-invite"')));

    final gradle = File('android/app/build.gradle.kts').readAsStringSync();
    final qa = gradle.indexOf('create("qa")');
    final prod = gradle.indexOf('create("prod")');
    expect(qa, greaterThan(-1));
    expect(prod, greaterThan(qa));
    final qaBlock = gradle.substring(qa, prod);
    final prodBlock = gradle.substring(prod);
    expect(
      qaBlock,
      contains('manifestPlaceholders["invitePath"] = "/qa-invite"'),
    );
    expect(
      prodBlock,
      contains('manifestPlaceholders["invitePath"] = "/app-invite"'),
    );
  });
}
