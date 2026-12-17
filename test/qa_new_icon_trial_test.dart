import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:onespace/core/app_env.dart';

// 17 Dec 2026: the new OneSpace icon and logo are on trial in the QA app only.
// Production keeps its current icon and in-app mark until the owner approves.
void main() {
  test('QA flavor has its own adaptive icon with the QA strip layers', () {
    for (final name in ['ic_launcher.xml', 'ic_launcher_round.xml']) {
      final xml = File(
        'android/app/src/qa/res/mipmap-anydpi-v26/$name',
      ).readAsStringSync();
      expect(xml, contains('@mipmap/ic_launcher_foreground_qa'));
      expect(xml, contains('@mipmap/ic_launcher_background_qa'));
    }
    for (final density in ['mdpi', 'hdpi', 'xhdpi', 'xxhdpi', 'xxxhdpi']) {
      for (final layer in ['foreground', 'background', 'monochrome']) {
        expect(
          File(
            'android/app/src/qa/res/mipmap-$density/ic_launcher_${layer}_qa.png',
          ).existsSync(),
          isTrue,
          reason: '$density $layer',
        );
      }
    }
  });

  test('Production icon is unchanged', () {
    final xml = File(
      'android/app/src/main/res/mipmap-anydpi-v26/ic_launcher.xml',
    ).readAsStringSync();
    expect(xml, contains('@mipmap/ic_launcher_foreground'));
    expect(xml, isNot(contains('_qa')));
  });

  test('in-app logo: new logo in QA, current mark in Production', () {
    expect(File('assets/branding/mark_new.png').existsSync(), isTrue);
    expect(
      OneSpaceEnv.brandMark,
      OneSpaceEnv.isProduction
          ? 'assets/branding/mark.png'
          : 'assets/branding/mark_new.png',
    );
  });
}
