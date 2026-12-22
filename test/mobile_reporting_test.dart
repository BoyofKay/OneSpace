import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:onespace/core/app_env.dart';
import 'package:onespace/core/installed_build.dart';
import 'package:onespace/core/ios_build_configuration.dart';
import 'package:shared_preferences/shared_preferences.dart';
// ignore: depend_on_referenced_packages
import 'package:shared_preferences_platform_interface/in_memory_shared_preferences_async.dart';
// ignore: depend_on_referenced_packages
import 'package:shared_preferences_platform_interface/shared_preferences_async_platform_interface.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('Use the installed version and numeric build from each mobile OS', () {
    final qa = InstalledBuild.parse('android', {
      'version': '0.1.506-qa',
      'build': '506',
    });
    if (OneSpaceEnv.isProduction) {
      expect(qa, isNull, reason: 'Do not accept QA labels in Production');
    } else {
      expect(qa?.version, '0.1.506');
      expect(qa?.build, '506');
      expect(InstalledBuild.usageVersion('0.1.506-qa'), '0.1.506-qa');
      expect(InstalledBuild.usageVersion(qa!.version), '0.1.506-qa');
    }
    final android = InstalledBuild.parse('android', {
      'version': '1.0.1',
      'build': '14',
    });
    expect(android?.version, '1.0.1');
    expect(android?.build, '14');
    expect(
      InstalledBuild.usageVersion(android!.version),
      OneSpaceEnv.isProduction ? '1.0.1' : '1.0.1-qa',
    );
    final ios = InstalledBuild.parse('ios', {
      'version': '1.1.0',
      'build': '4.8.1',
    });
    expect(ios?.version, '1.1.0');
    expect(ios?.build, '4.8.1');
    for (final values in [
      null,
      {'version': 'dev', 'build': '1'},
      {'version': '1.2.3'},
      {'version': '1.2', 'build': 'debug'},
    ]) {
      expect(InstalledBuild.parse('ios', values), isNull);
    }
  });

  test('Verified iPhone bundle is available before the first report', () async {
    const channel = MethodChannel('onespace/build_environment');
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    final previous = debugDefaultTargetPlatformOverride;
    addTearDown(() {
      debugDefaultTargetPlatformOverride = previous;
      messenger.setMockMethodCallHandler(channel, null);
      InstalledBuild.rememberVerifiedIos({});
    });
    debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
    var valid = false;
    var calls = 0;
    messenger.setMockMethodCallHandler(channel, (request) async {
      expect(request.method, 'read');
      calls++;
      return {
        'bundleId': valid ? OneSpaceEnv.iosBundleId : 'wrong',
        'environment': OneSpaceEnv.name,
        'authScheme': OneSpaceEnv.isProduction
            ? 'onespace'
            : 'onespace-preview',
        'version': '1.2.3',
        'build': '22',
      };
    });
    await expectLater(
      IosBuildConfiguration.verify(),
      throwsA(isA<IosBuildConfigurationException>()),
    );
    expect(InstalledBuild.cached, isNull);
    valid = true;
    await IosBuildConfiguration.verify();
    expect(InstalledBuild.cached?.version, '1.2.3');
    expect(InstalledBuild.cached?.build, '22');
    expect((await InstalledBuild.read())?.platform, 'ios');
    expect(calls, 2, reason: 'No redundant native request for the report');
  });

  test(
    'Concurrent push and reporting share one existing or fresh UUID',
    () async {
      SharedPreferencesAsyncPlatform.instance =
          InMemorySharedPreferencesAsync.empty();
      final prefs = SharedPreferencesAsync();
      const id = 'b025bd4e-5e56-4718-a8bd-0b26aec4d577';
      const key = 'onespace_push_device_id_v1';
      await prefs.setString(key, id);
      expect(await InstallationId.getOrCreate(), id);
      await prefs.remove(key);
      final ids = await Future.wait([
        InstallationId.getOrCreate(),
        InstallationId.getOrCreate(),
      ]);
      expect(ids.toSet(), {await InstallationId.saved()});
      expect(ids.first, isNot(id));
    },
  );

  String? user;
  late bool enabled;
  late DateTime now;
  final log = <(String, String?, Map<String, String>)>[];
  const build = InstalledBuild('ios', '1.0.0', '3');
  VersionReporter reporter({
    Future<InstalledBuild?> Function()? read,
    Future<void> Function(String)? wait,
  }) => VersionReporter(
    currentUser: () => user,
    sharing: () => enabled,
    call: (method, params) async {
      log.add((method, user, params));
      await wait?.call(method);
    },
    readBuild: read ?? () async => build,
    getId: () async => 'installation',
    savedId: () async => 'installation',
    now: () => now,
  );

  setUp(() {
    user = 'one';
    now = DateTime.utc(2026, 12, 22);
    enabled = true;
    log.clear();
  });

  test('No push permission, only a minimal installation report every 12 hours per account', () async {
    final r = reporter();
    await Future.wait([r.refresh(), r.refresh()]);
    expect(log, hasLength(1));
    expect(log.single.$1, 'report_app_version');
    expect(log.single.$3, {
      'p_device_id': 'installation',
      'p_platform': 'ios',
      'p_version': '1.0.0',
      'p_build': '3',
    });
    now = now.add(const Duration(hours: 11));
    await r.refresh();
    expect(log, hasLength(1));
    now = now.add(const Duration(hours: 1));
    await r.refresh();
    user = 'two';
    await r.refresh();
    expect(log.map((e) => e.$2), ['one', 'one', 'two']);
  });

  test(
    'Signed-out or opted-out users do not initiate platform lookups or reports',
    () async {
      var reads = 0;
      final r = reporter(
        read: () async {
          reads++;
          return build;
        },
      );
      user = null;
      await r.refresh();
      enabled = false;
      user = 'one';
      await r.refresh();
      expect(reads, 0);
      expect(log, isEmpty);
      enabled = true;
      await r.preferenceChanged();
      expect(log, hasLength(1));
    },
  );

  test('An account change while loading drops the stale report', () async {
    final entered = Completer<void>();
    final data = Completer<InstalledBuild?>();
    final r = reporter(
      read: () {
        entered.complete();
        return data.future;
      },
    );
    final result = r.refresh();
    await entered.future;
    user = 'two';
    data.complete(build);
    await result;
    expect(log, isEmpty);
  });

  test('Opt-out waits for an in-flight version report and clears it', () async {
    final entered = Completer<void>();
    final sent = Completer<void>();
    final r = reporter(
      wait: (event) async {
        if (event == 'report_app_version') {
          entered.complete();
          await sent.future;
        }
      },
    );
    final reporting = r.refresh();
    await entered.future;
    enabled = false;
    final cleared = r.preferenceChanged();
    sent.complete();
    await Future.wait([reporting, cleared, r.refresh()]);
    expect(log.map((e) => e.$1), ['report_app_version', 'clear_app_version']);
    expect(log.last.$3, {'p_device_id': 'installation'});
  });

  test(
    'Transient network errors retry on the next resume, including opt-out',
    () async {
      var offline = true;
      final r = reporter(
        wait: (method) async {
          if (offline) throw StateError('Offline');
        },
      );
      await r.refresh();
      offline = false;
      await r.refresh();
      enabled = false;
      offline = true;
      await r.preferenceChanged();
      offline = false;
      await r.refresh();
      await r.refresh();
      expect(log.map((e) => e.$1), [
        'report_app_version',
        'report_app_version',
        'clear_app_version',
        'clear_app_version',
      ]);
    },
  );
}
