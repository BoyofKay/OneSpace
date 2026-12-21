import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:onespace/core/app_env.dart';

// Validate the committed resources without depending on a mobile toolchain.
void expectPng(String path, int edge, {bool opaque = false}) {
  final bytes = File(path).readAsBytesSync();
  final header = ByteData.sublistView(bytes);
  expect(header.getUint32(0), 0x89504e47, reason: path);
  expect(header.getUint32(16), edge, reason: path);
  expect(header.getUint32(20), edge, reason: path);
  expect(header.getUint8(25), opaque ? 2 : 6, reason: path);
}

void main() {
  test('QA flavor has its own adaptive icon with the QA strip layers', () {
    for (final name in ['ic_launcher.xml', 'ic_launcher_round.xml']) {
      final xml = File('android/app/src/qa/res/mipmap-anydpi-v26/$name')
          .readAsStringSync();
      expect(xml, contains('@mipmap/ic_launcher_foreground_qa'));
      expect(xml, contains('@mipmap/ic_launcher_background_qa'));
      expect(xml, contains('@mipmap/ic_launcher_monochrome_qa'));
    }
    for (final (density, size) in const [
      ('mdpi', 48),
      ('hdpi', 72),
      ('xhdpi', 96),
      ('xxhdpi', 144),
      ('xxxhdpi', 192),
    ]) {
      final prefix = 'android/app/src/qa/res/mipmap-$density/ic_launcher';
      expectPng('$prefix.png', size, opaque: true);
      for (final layer in ['foreground', 'background', 'monochrome']) {
        expectPng(
          '${prefix}_${layer}_qa.png',
          size * 108 ~/ 48,
          opaque: layer == 'background',
        );
      }
    }
  });

  test('Every QA iOS icon has the declared pixel size and no alpha', () {
    const catalog = 'ios/Runner/Assets.xcassets/AppIconQA.appiconset';
    final entries =
        jsonDecode(File('$catalog/Contents.json').readAsStringSync())['images']
            as List;
    expect(entries, isNotEmpty);
    for (final entry in entries) {
      final size = double.parse((entry['size'] as String).split('x').first);
      final scale = int.parse((entry['scale'] as String).split('x').first);
      expectPng(
        '$catalog/${entry['filename']}',
        (size * scale).round(),
        opaque: true,
      );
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
    expectPng('assets/branding/mark_new.png', 512);
    expect(
      OneSpaceEnv.brandMark,
      OneSpaceEnv.isProduction
          ? 'assets/branding/mark.png'
          : 'assets/branding/mark_new.png',
    );
  });
}
