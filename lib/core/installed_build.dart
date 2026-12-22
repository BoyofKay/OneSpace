import 'dart:io';

import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:uuid/uuid.dart';

import 'app_env.dart';

/// Same random installation UUID as existing push registrations, never a
/// hardware identifier or messaging token. Usage reporting and push can
/// both start at unlock, so let only one of them create the ID.
class InstallationId {
  InstallationId._();
  static const _key = 'onespace_push_device_id_v1';
  static Future<String>? _pending;

  static Future<String?> saved() => SharedPreferencesAsync().getString(_key);

  static Future<String> getOrCreate() =>
      _pending ??= _create().whenComplete(() => _pending = null);

  static Future<String> _create() async {
    final savedId = await saved();
    if (savedId != null && Uuid.isValidUUID(fromString: savedId)) {
      return savedId;
    }
    final id = const Uuid().v4();
    await SharedPreferencesAsync().setString(_key, id);
    return id;
  }
}

/// Actual signed package metadata. A provider can ship a different build
/// number from the Flutter build-time define, especially on iOS.
class InstalledBuild {
  const InstalledBuild(this.platform, this.version, this.build);
  final String platform, version, build;
  static InstalledBuild? _cached;
  static InstalledBuild? get cached => _cached;

  /// iOS already supplies these fields during the mandatory identity check.
  /// Cache them before any usage event can flush, even if reporting is off.
  /// This local read never sends information or creates an installation ID.
  static void rememberVerifiedIos(Map<String, dynamic> config) {
    _cached = parse('ios', config);
  }

  /// Some QA builds also include the flavor suffix in the Dart define.
  /// Keep one suffix even when an early event uses that fallback.
  static String usageVersion(String version) =>
      OneSpaceEnv.isProduction || version.endsWith('-qa')
      ? version
      : '$version-qa';

  static Future<InstalledBuild?> read() async {
    if (_cached != null) return _cached;
    if (!Platform.isAndroid && !Platform.isIOS) return null;
    final platform = Platform.isAndroid ? 'android' : 'ios';
    final result =
        await (Platform.isAndroid
                ? const MethodChannel('onespace/environment')
                      .invokeMapMethod<String, dynamic>('installedVersion')
                : const MethodChannel('onespace/build_environment')
                      .invokeMapMethod<String, dynamic>('read'))
            .timeout(const Duration(seconds: 3));
    return _cached = parse(platform, result);
  }

  static InstalledBuild? parse(String platform, Map<String, dynamic>? values) {
    if (platform != 'android' && platform != 'ios') return null;
    final version = values?['version'];
    final build = values?['build'];
    if (version is! String || build is! String) return null;
    // QA's Android flavor adds its own suffix. The dashboard already groups
    // by environment; log_app_events appends the suffix separately.
    final number = platform == 'android' && !OneSpaceEnv.isProduction
        ? version.replaceFirst(RegExp(r'-qa$'), '')
        : version;
    if (!RegExp(r'^\d{1,10}(\.\d{1,10}){1,3}$').hasMatch(number) ||
        !RegExp(r'^\d{1,10}(\.\d{1,10}){0,2}$').hasMatch(build)) {
      return null;
    }
    return InstalledBuild(platform, number, build);
  }
}

/// One latest observation per account and installation. An idle phone needs
/// no timers. A resume retries failures and refreshes stale observations.
class VersionReporter {
  VersionReporter({
    required this.currentUser,
    required this.sharing,
    required this.call,
    this.readBuild = InstalledBuild.read,
    this.getId = InstallationId.getOrCreate,
    this.savedId = InstallationId.saved,
    this.now = DateTime.now,
  });

  final String? Function() currentUser;
  final bool Function() sharing;
  final Future<void> Function(String, Map<String, String>) call;
  final Future<InstalledBuild?> Function() readBuild;
  final Future<String> Function() getId;
  final Future<String?> Function() savedId;
  final DateTime Function() now;

  String? _lastUser;
  DateTime? _lastAt;
  String? _clearFor;
  Future<void> _pending = Future<void>.value();

  Future<void> preferenceChanged() {
    _lastAt = null;
    _clearFor = sharing() ? null : currentUser();
    return refresh();
  }

  Future<void> refresh() {
    return _pending = _pending.then((_) => _refresh());
  }

  // Serialize a withdrawal behind an in-flight report. Recheck the active
  // account and preference after asynchronous platform work, before each RPC.
  Future<void> _refresh() async {
    final uid = currentUser();
    if (uid == null) return;
    try {
      if (!sharing()) {
        if (_clearFor != uid) return;
        final id = await savedId();
        if (uid != currentUser() || sharing()) return;
        if (id != null) {
          await call('clear_app_version', {'p_device_id': id});
        }
        _clearFor = null;
        return;
      }
      final since = _lastAt == null ? null : now().difference(_lastAt!);
      if (uid == _lastUser &&
          since != null &&
          !since.isNegative &&
          since < const Duration(hours: 12)) {
        return;
      }
      final data = await readBuild();
      if (data == null || uid != currentUser() || !sharing()) return;
      final id = await getId();
      if (uid != currentUser() || !sharing()) return;
      await call('report_app_version', {
        'p_device_id': id,
        'p_platform': data.platform,
        'p_version': data.version,
        'p_build': data.build,
      });
      if (uid == currentUser() && sharing()) {
        _lastUser = uid;
        _lastAt = now();
      }
    } catch (_) {
      // Offline, a native lookup failed or this backend is still upgrading.
      // Never delay sign-in or discard an outstanding opt-out on failure.
    }
  }
}
