import 'dart:async';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../profile/account_surfaces.dart';
import 'session_lock_rules.dart';

/// The optional privacy lock for the one signed-in account, off unless the
/// person turns it on in Settings. It never signs anyone out: the Supabase
/// session stays as it is while the app is locked.
class AppLock extends ChangeNotifier {
  AppLock();
  static final AppLock instance = AppLock();

  bool _enabled = false;
  bool _signedIn = false;
  bool _locked = false;
  bool _covered = false;
  bool _opened = false;
  int _unlockRequest = 0;
  bool _recovering = false;
  DateTime _lastInteraction = DateTime.now();
  DateTime? _backgroundedAt;
  Timer? _idleTimer;

  /// Off: the app opens directly and never locks or hides its content.
  bool get enabled => _enabled;
  set enabled(bool on) {
    _enabled = on;
    if (on && _signedIn && !_locked && !_covered) {
      _startIdleTimer();
    } else if (!on) {
      _idleTimer?.cancel();
      _covered = false;
    }
    notifyListeners();
  }

  bool get locked => _locked;

  /// Hides the content while the app is in the background.
  bool get covered => _covered;

  /// False until the lock setting is known and any lock is opened after a
  /// restart, so nothing private is loaded behind the lock.
  bool get opened => _opened;

  /// Above zero, and going up, when the phone's own unlock prompt should open
  /// by itself: on start and on return. Zero for a phone left on a table.
  int get unlockRequest => _unlockRequest;

  /// A saved session was found when the app started.
  void sessionRestored({required bool lockOn}) {
    _enabled = lockOn;
    if (!lockOn) return open();
    _signedIn = true;
    _opened = false;
    _lock(prompt: true);
  }

  /// The person proved who they are (phone unlock, password or email link).
  void open() {
    _signedIn = true;
    _locked = false;
    _opened = true;
    _unlockRequest = 0;
    // The phone's prompt puts the app in the background, so count from now.
    _lastInteraction = DateTime.now();
    if (!_covered) _startIdleTimer();
    notifyListeners();
  }

  /// A password reset ends in a sign-out. Until then the lock stays away: it
  /// would ask for the password that was just forgotten.
  void openForPasswordReset() {
    _recovering = true;
    open();
  }

  void signedOut() {
    _idleTimer?.cancel();
    _backgroundedAt = null;
    _enabled = _signedIn = _locked = false;
    _covered = _opened = _recovering = false;
    _unlockRequest = 0;
    notifyListeners();
  }

  void touched() {
    if (_signedIn && !_locked && !_covered) _startIdleTimer();
  }

  void leftApp(DateTime now) {
    if (!_signedIn || !_enabled) return;
    _backgroundedAt ??= now;
    _idleTimer?.cancel();
    if (_covered) return;
    _covered = true;
    notifyListeners();
  }

  void returned(DateTime now) {
    if (!_signedIn || !_enabled) return;
    final since = _backgroundedAt;
    _backgroundedAt = null;
    _covered = false;
    final longAway =
        since != null && SessionLockRules.backgroundExpired(since, now);
    // Already locked: coming back from the phone's own prompt is not a new
    // return, so a cancelled prompt does not open again.
    final idle =
        !_locked &&
        since != null &&
        SessionLockRules.idleExpired(_lastInteraction, now);
    if (!_recovering && (longAway || idle)) {
      _lock(prompt: true);
      return;
    }
    if (!_locked) _startIdleTimer();
    notifyListeners();
  }

  void _lock({required bool prompt}) {
    _idleTimer?.cancel();
    _locked = true;
    _unlockRequest = prompt ? _unlockRequest + 1 : 0;
    notifyListeners();
  }

  void _startIdleTimer() {
    _idleTimer?.cancel();
    if (!_enabled) return;
    _lastInteraction = DateTime.now();
    _idleTimer = Timer(SessionLockRules.idleTimeout, () {
      if (_signedIn && !_recovering) _lock(prompt: false);
    });
  }

  @override
  void dispose() {
    _idleTimer?.cancel();
    super.dispose();
  }
}

/// Sits above the app's Navigator, so the lock also covers opened pages,
/// dialogs and anything a tapped notification opens. The pages underneath stay
/// as they were, including unsaved text.
class AppLockLayer extends StatefulWidget {
  const AppLockLayer({
    super.key,
    required this.lock,
    required this.lockPage,
    required this.child,
  });
  final AppLock lock;
  final Widget Function(int unlockRequest) lockPage;
  final Widget child;

  @override
  State<AppLockLayer> createState() => _AppLockLayerState();
}

class _AppLockLayerState extends State<AppLockLayer> {
  final _navigator = GlobalKey<NavigatorState>();

  /// Whether the app's own pages want Android Back, kept while locked.
  bool _appHandlesBack = false;
  bool _wasLocked = false;

  @override
  void initState() {
    super.initState();
    AppLockBack._handler = _back;
    _wasLocked = widget.lock.locked;
    widget.lock.addListener(_lockChanged);
  }

  @override
  void dispose() {
    widget.lock.removeListener(_lockChanged);
    if (AppLockBack._handler == _back) AppLockBack._handler = null;
    super.dispose();
  }

  void _lockChanged() {
    if (widget.lock.locked == _wasLocked) return;
    _wasLocked = widget.lock.locked;
    SystemNavigator.setFrameworkHandlesBack(!_wasLocked && _appHandlesBack);
  }

  bool _appNavigation(NavigationNotification note) {
    _appHandlesBack = note.canHandlePop;
    return widget.lock.locked; // The app may not claim Back behind the lock.
  }

  /// Android Back while locked belongs to the lock page. Without this the
  /// app's own Navigator would close a page hidden behind the lock.
  Future<bool> _back() async {
    if (!widget.lock.locked) return false;
    final closed = await _navigator.currentState?.maybePop() ?? false;
    if (!closed) await SystemNavigator.pop();
    return true;
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: widget.lock,
    child: widget.child,
    builder: (context, app) {
      final lock = widget.lock;
      return Stack(
        fit: StackFit.expand,
        children: [
          Offstage(
            offstage: lock.locked,
            child: TickerMode(
              enabled: !lock.locked,
              child: ExcludeFocus(
                excluding: lock.locked,
                child: Listener(
                  behavior: HitTestBehavior.translucent,
                  onPointerDown: (_) => lock.touched(),
                  onPointerSignal: (_) => lock.touched(),
                  child: NotificationListener<NavigationNotification>(
                    onNotification: _appNavigation,
                    child: Theme(
                      data: _behindLock(Theme.of(context), lock.locked),
                      child: app!,
                    ),
                  ),
                ),
              ),
            ),
          ),
          if (lock.locked)
            ScaffoldMessenger(
              child: HeroControllerScope.none(
                child: Navigator(
                  key: _navigator,
                  onGenerateRoute: (_) => PageRouteBuilder<void>(
                    transitionDuration: Duration.zero,
                    pageBuilder: (_, _, _) => ListenableBuilder(
                      listenable: lock,
                      builder: (_, _) => widget.lockPage(lock.unlockRequest),
                    ),
                  ),
                ),
              ),
            ),
          if (lock.covered) const _PrivacyCover(),
        ],
      );
    },
  );
}

/// Android's back swipe is offered to every page, visible or not. Pages behind
/// the lock use a transition that does not listen for it, so they stay open.
ThemeData _behindLock(ThemeData theme, bool locked) => !locked
    ? theme
    : theme.copyWith(
        pageTransitionsTheme: PageTransitionsTheme(
          builders: {
            ...theme.pageTransitionsTheme.builders,
            TargetPlatform.android: const ZoomPageTransitionsBuilder(),
          },
        ),
      );

/// Flutter asks observers in the order they registered. The app registers this
/// before MaterialApp exists, so the lock is asked before the app's Navigator.
class AppLockBack with WidgetsBindingObserver {
  static Future<bool> Function()? _handler;

  @override
  Future<bool> didPopRoute() async => await _handler?.call() ?? false;
}

class _PrivacyCover extends StatelessWidget {
  const _PrivacyCover();

  @override
  Widget build(BuildContext context) => ColoredBox(
    color: Theme.of(context).colorScheme.surface,
    child: Center(
      child: DecoratedBox(
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          border: Border.all(
            color: Theme.of(context).colorScheme.outlineVariant,
          ),
        ),
        child: const Padding(
          padding: EdgeInsets.all(19),
          child: AccountGlyph(Icons.lock_outline_rounded, inverted: true),
        ),
      ),
    ),
  );
}
