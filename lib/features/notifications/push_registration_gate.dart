import 'dart:async';
import 'dart:io';

import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../core/app_env.dart';
import '../../core/installed_build.dart';
import '../../core/usage_events.dart';
import 'notifications_screen.dart';
import 'promo_message.dart';

/// FCM is an optional transport, not a second account system.
/// A preview without google-services.json works normally with in-app alerts.
/// Only the unlocked owner may register a device or open an alert.
class PushRegistrationGate extends StatefulWidget {
  const PushRegistrationGate({super.key, required this.child});
  final Widget child;

  static final _opening = Completer<void>();

  /// Completes when the first start knows whether a notification tap opened
  /// the app, so nothing else is shown over the item the person chose.
  static Future<void> get openingChecked => _opening.future;

  @override
  State<PushRegistrationGate> createState() => _PushRegistrationGateState();
}

class _PushRegistrationGateState extends State<PushRegistrationGate>
    with WidgetsBindingObserver {
  /// D216: the native side draws notifications and answers their buttons.
  static const _native = MethodChannel('onespace/push');
  final db = Supabase.instance.client;
  StreamSubscription<String>? _tokenUpdates;
  StreamSubscription<RemoteMessage>? _openedNotifications;
  bool _initializing = false, _ready = false;
  String? _deviceId;
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _native.setMethodCallHandler((call) async {
      if (call.method == 'openAvailable') await _takeNativeOpen();
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) unawaited(_start());
    });
  }

  /// Wait briefly for APNs on iPhone before calling Firebase getToken.
  /// A return of null means a later app resume retries instead of silently
  /// treating push setup as successful.
  Future<String?> _readyToken(FirebaseMessaging messaging) async {
    if (Platform.isIOS) {
      for (var attempt = 0; attempt < 12; attempt++) {
        final apns = await messaging.getAPNSToken();
        if (apns != null && apns.isNotEmpty) break;
        if (attempt == 11) return null;
        await Future<void>.delayed(const Duration(milliseconds: 500));
      }
    }
    return messaging.getToken();
  }

  /// Buttons need the backend address without a session. False on failure keeps
  /// this phone on the plain notifications drawn by Firebase.
  Future<bool> _configureNative() async {
    try {
      return await _native.invokeMethod<bool>('configure', {
            'url': OneSpaceEnv.supabaseUrl,
            'key': OneSpaceEnv.publishableKey,
          }) ??
          false;
    } catch (_) {
      return false;
    }
  }

  /// An Android tap. iPhone taps arrive through Firebase instead.
  Future<void> _takeNativeOpen() async {
    if (!mounted || db.auth.currentUser == null) return;
    try {
      final open = await _native.invokeMapMethod<String, dynamic>('takeOpen');
      if (open != null) {
        _openPush(
          open['type'],
          open['notification_id'],
          fromButton: open['from'] == 'button',
        );
      }
    } catch (_) {}
  }

  Future<void> _registerToken(String token) async {
    if (!mounted || db.auth.currentUser == null || token.length < 24) return;
    final uid = db.auth.currentUser?.id;
    try {
      final id = _deviceId ?? await InstallationId.getOrCreate();
      if (!mounted || uid == null || db.auth.currentUser?.id != uid) return;
      _deviceId = id;
      final rich = await _configureNative();
      final params = {
        'p_device_id': id,
        'p_fcm_token': token,
        'p_platform': Platform.isIOS ? 'ios' : 'android',
      };
      try {
        await db.rpc(
          'register_push_device',
          params: {...params, 'p_rich': rich},
        );
      } on PostgrestException catch (e) {
        // A backend without 0354 only knows the three-part call.
        if (e.code != 'PGRST202') rethrow;
        await db.rpc('register_push_device', params: params);
      }
    } catch (_) {
      // In-app alerts remain visible while offline. A later unlock retries.
      debugPrint(
        'OneSpace push-device registration will retry when available.',
      );
    }
  }

  Future<void> _start() async {
    if (_initializing || _ready || !mounted) return;
    if (!(Platform.isAndroid || Platform.isIOS)) {
      _checkedOpening();
      return;
    }
    _initializing = true;
    final nativeOpen = _takeNativeOpen();
    try {
      // Without registered Firebase app configuration this gracefully
      // declines to initialize. The prior notification system remains intact.
      await Firebase.initializeApp();
      if (!mounted || db.auth.currentUser == null) return;
      final messaging = FirebaseMessaging.instance;
      final prefs = SharedPreferencesAsync();
      final requested =
          await prefs.getBool('onespace_push_permission_requested_v1') ?? false;
      _openedNotifications ??= FirebaseMessaging.onMessageOpenedApp.listen(
        _onOpen,
      );
      final initial = await messaging.getInitialMessage();
      if (initial != null && mounted) _onOpen(initial);
      await nativeOpen;
      // Known now, before the slower permission and token steps. The first
      // start still waits, because the phone asks its own question then.
      if (requested) _checkedOpening();
      NotificationSettings permission;
      if (!requested) {
        permission = await messaging.requestPermission(
          alert: true,
          badge: true,
          sound: true,
          provisional: false,
        );
        await prefs.setBool('onespace_push_permission_requested_v1', true);
      } else {
        permission = await messaging.getNotificationSettings();
      }
      if (permission.authorizationStatus != AuthorizationStatus.authorized &&
          permission.authorizationStatus != AuthorizationStatus.provisional) {
        return;
      }
      if (Platform.isIOS) {
        await messaging.setForegroundNotificationPresentationOptions(
          alert: true,
          badge: true,
          sound: true,
        );
      }
      // iOS may grant notification permission before APNs supplies a token.
      // Firebase cannot issue a usable FCM token until APNs registration finishes.
      final token = await _readyToken(messaging);
      if (token == null) return;
      await _registerToken(token);
      _tokenUpdates = messaging.onTokenRefresh.listen((token) {
        unawaited(_registerToken(token));
      });
      _ready = true;
    } catch (_) {
      // Firebase is not yet configured, Play Services are unavailable, or the
      // device denied notification permission. Never block login on FCM.
      debugPrint(
        'OneSpace push integration inactive; in-app alerts remain available.',
      );
    } finally {
      _initializing = false;
      _checkedOpening();
    }
  }

  void _checkedOpening() {
    if (!PushRegistrationGate._opening.isCompleted) {
      PushRegistrationGate._opening.complete();
    }
  }

  /// R48: a tapped push opens the exact item (the Activity conversation, the
  /// reminder with its buttons, the gesture pop-up), never just the list.
  void _onOpen(RemoteMessage message) =>
      _openPush(message.data['type'], message.data['notification_id']);

  void _openPush(Object? type, Object? id, {bool fromButton = false}) {
    if (!mounted || db.auth.currentUser == null) return;
    if (type != 'notification' && type != 'summary') return;
    UsageEvents.instance.log('push_open/$type');
    PromoPopup.tapped('$id');
    unawaited(
      openNotificationById(
        context,
        id?.toString(),
        summary: type == 'summary',
        fromButton: fromButton,
      ).whenComplete(() => PromoPopup.tapDone('$id')),
    );
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && mounted) {
      // Retry after the first APNs token becomes available or permissions change.
      if (_ready) {
        unawaited(_refreshOnResume());
      } else {
        unawaited(_start());
      }
    }
  }

  Future<void> _refreshOnResume() async {
    try {
      final settings = await FirebaseMessaging.instance
          .getNotificationSettings();
      if (settings.authorizationStatus == AuthorizationStatus.authorized ||
          settings.authorizationStatus == AuthorizationStatus.provisional) {
        final token = await _readyToken(FirebaseMessaging.instance);
        if (token != null) await _registerToken(token);
      }
    } catch (_) {}
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _native.setMethodCallHandler(null);
    _openedNotifications?.cancel();
    _tokenUpdates?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.child;
}

/// Call before an intentional sign-out while the owner still has a valid
/// Supabase session. An inactivity lock must NEVER unregister the device.
/// D216: with 0354 the backend only records the sign-out. This phone keeps its
/// notifications until another account registers it or the account is deleted.
Future<void> disableCurrentPushDevice() async {
  try {
    final id = await InstallationId.saved();
    if (id == null) return;
    await Supabase.instance.client
        .rpc('disable_push_device', params: {'p_device_id': id})
        .timeout(const Duration(seconds: 3));
  } catch (_) {}
}
