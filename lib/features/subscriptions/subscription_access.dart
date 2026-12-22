import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../core/app_env.dart';
import '../../core/current_space_cache.dart';
import 'store_billing.dart';

enum AccessKind { disabled, trial, founder, active, partner, expired }

/// Display only. Subscription dates, eligibility, partner coverage and the
/// right to create are always decided by the server for the signed-in user.
@immutable
class SubscriptionStatus {
  const SubscriptionStatus({
    required this.kind,
    required this.serverTime,
    required this.canCreate,
    required this.qa,
    this.startsAt,
    this.endsAt,
    this.plan,
    this.store,
    this.simulation,
    this.trialDays,
    this.monthlyCents,
    this.annualCents,
    this.autoRenew = false,
  });

  factory SubscriptionStatus.parse(Map<String, dynamic> row) {
    final kind = AccessKind.values.byName(row['state'] as String);
    final time = DateTime.parse(row['server_time'] as String).toUtc();
    DateTime? date(String key) =>
        DateTime.tryParse(row[key]?.toString() ?? '')?.toUtc();
    final end = date('ends_at');
    final allowed = row['can_create'] ?? row['can_write'];
    if (kind != AccessKind.disabled &&
        (allowed is! bool || (kind != AccessKind.expired && end == null))) {
      throw const FormatException('Incomplete subscription');
    }
    return SubscriptionStatus(
      kind: kind,
      serverTime: time,
      canCreate:
          kind == AccessKind.disabled ||
          (kind != AccessKind.expired && allowed == true && end!.isAfter(time)),
      qa: row['qa'] == true,
      startsAt: date('starts_at'),
      endsAt: end,
      plan: row['plan'] as String?,
      store: row['store'] as String?,
      autoRenew: row['auto_renew'] == true,
      trialDays: row['trial_days'] as int?,
      monthlyCents: row['monthly_cents'] as int?,
      annualCents: row['annual_cents'] as int?,
      simulation: row['simulation'] as String?,
    );
  }

  final AccessKind kind;
  final bool canCreate, qa, autoRenew;
  final DateTime serverTime;
  final DateTime? startsAt, endsAt;
  final String? plan, store, simulation;
  final int? trialDays, monthlyCents, annualCents;

  /// Prices supplied by Command Center are simulated USD only. On customers'
  /// devices show exclusively store-supplied, localized product prices.
  String? previewPrice(String period) {
    final cents = period == 'monthly' ? monthlyCents : annualCents;
    if (!qa || cents == null || cents <= 0) return null;
    return 'US\$${(cents / 100).toStringAsFixed(2)}';
  }
}

typedef SubscriptionRequest = Future<Map<String, dynamic>> Function(
  String? action,
);

/// One controller for the entire app, including pushed routes. No customer's
/// status or sandbox selection is persisted on a device or reused after logout.
class SubscriptionAccess extends ChangeNotifier {
  SubscriptionAccess({required this.account, required this.request});

  factory SubscriptionAccess.live(SupabaseClient client) => SubscriptionAccess(
    account: () => client.auth.currentUser?.id,
    request: (action) async {
      if (action == null) {
        return await client.rpc('my_subscription');
      }
      if (OneSpaceEnv.isProduction) throw StateError('QA only');
      return await client.rpc(
        'qa_subscription_action',
        params: {'p_action': action},
      );
    },
  );

  final String? Function() account;
  final SubscriptionRequest request;
  SubscriptionStatus? _status;
  String? _user;
  int _generation = 0;
  bool _closed = false;
  bool _failed = false;
  Timer? _timer;
  Future<void>? _running;
  StoreBilling? _store;
  bool _expired = false;

  SubscriptionStatus? get status => _user == account() ? _status : null;
  bool get busy => _running != null;
  bool get failed => _failed;
  bool get enabled => status != null && status!.kind != AccessKind.disabled;
  bool get blocked => enabled && (!status!.canCreate || _expired);
  bool get testing =>
      !OneSpaceEnv.isProduction && status?.qa == true && enabled;
  StoreBilling? get store =>
      enabled && OneSpaceEnv.isProduction ? _store : null;
  bool get endingSoon =>
      !blocked &&
      enabled &&
      !status!.autoRenew &&
      status!.endsAt != null &&
      status!.endsAt!.difference(status!.serverTime) <= const Duration(days: 3);

  void _reset(String? id) {
    ++_generation;
    _timer?.cancel();
    _store?.dispose();
    _store = null;
    _running = null;
    _user = id;
    _status = null;
    _failed = _expired = false;
  }

  /// Drop the previous account immediately, even when an RPC is still pending.
  void sessionChanged() {
    if (_closed || _user == account()) return;
    final switching = _user != null && account() != null;
    _reset(null);
    notifyListeners();
    if (switching) unawaited(refresh());
  }

  Future<void> refresh() => _run(null);

  Future<void> simulate(String action) {
    if (!testing ||
        busy ||
        !const {
          'trial',
          'founder',
          'expire',
          'monthly',
          'annual',
          'cancel',
          'restore',
          'reset',
        }.contains(action)) {
      return Future.value();
    }
    return _run(action);
  }

  Future<void> _run(String? action) {
    if (_closed) return Future.value();
    final user = account();
    if (_user != user) _reset(user);
    if (user == null) return Future.value();
    final pending = _running;
    if (pending != null) return pending;
    final generation = _generation;
    final task = _fetch(action, generation).whenComplete(() {
      if (_closed || generation != _generation) return;
      _running = null;
      notifyListeners();
    });
    _running = task;
    notifyListeners();
    return task;
  }

  Future<void> _fetch(String? action, int generation) async {
    bool current() =>
        !_closed && generation == _generation && _user == account();
    try {
      final row = await request(action).timeout(const Duration(seconds: 12));
      if (!current()) return;
      final next = SubscriptionStatus.parse(row);
      if (next.qa && OneSpaceEnv.isProduction) {
        throw StateError('Wrong environment');
      }
      _status = next;
      _failed = _expired = false;
      _timer?.cancel();
      _schedule(next);
      if (!enabled) {
        _store?.dispose();
        _store = null;
        return;
      }
      if (OneSpaceEnv.isProduction) {
        _store ??= StoreBilling(
          onVerified: () async {
            if (!current()) return;
            // A receipt can finish while a previous status call is in flight.
            await _running;
            if (current()) await refresh();
          },
        );
      }
    } catch (_) {
      if (current()) {
        // Offline, missing migration or transient store outage. Never infer
        // expiry from a network error, or fall back to client purchase flags.
        _failed = true;
      }
    }
  }

  void _schedule(SubscriptionStatus next) {
    if (!enabled || blocked || next.endsAt == null) return;
    final left = next.endsAt!.difference(next.serverTime);
    // Anchor to server time, not the wall clock the phone owner can change.
    const warning = Duration(days: 3);
    final warn = !next.autoRenew && left > warning;
    _timer = Timer(warn ? left - warning : left, () {
      if (_closed || next != status) return;
      if (!warn) _expired = true;
      // Keep a hard expiry even if refreshing the reminder fails offline.
      if (warn) {
        _timer = Timer(warning, () {
          if (_closed || next != status) return;
          _expired = true;
          unawaited(refresh());
        });
      }
      unawaited(refresh());
    });
  }

  @override
  void dispose() {
    _closed = true;
    _reset(null);
    super.dispose();
  }
}

/// Placed above the navigator so a pushed editor sees the same grant as Home.
class SubscriptionScope extends InheritedNotifier<SubscriptionAccess> {
  const SubscriptionScope({
    required SubscriptionAccess access,
    required this.page,
    required super.child,
    super.key,
  }) : super(notifier: access);

  final WidgetBuilder page;

  static SubscriptionAccess? watch(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<SubscriptionScope>()?.notifier;
  static SubscriptionAccess? read(BuildContext context) =>
      context.getInheritedWidgetOfExactType<SubscriptionScope>()?.notifier;

  static void open(BuildContext context) {
    final scope = context.getInheritedWidgetOfExactType<SubscriptionScope>();
    if (scope != null) {
      Navigator.of(context)
          .push<void>(MaterialPageRoute<void>(builder: scope.page));
    }
  }

  /// Guard only new content. Reading, updating an existing item, completing it,
  /// deleting, export, support and account actions stay available after expiry.
  static bool allowNew(BuildContext context) {
    if (read(context)?.blocked != true) return true;
    open(context);
    return false;
  }
}

class SubscriptionHost extends StatefulWidget {
  const SubscriptionHost({super.key, required this.child, required this.page});
  final Widget child;
  final WidgetBuilder page;

  @override
  State<SubscriptionHost> createState() => _SubscriptionHostState();
}

class _SubscriptionHostState extends State<SubscriptionHost> {
  late final access = SubscriptionAccess.live(Supabase.instance.client);
  late final StreamSubscription<AuthState> _auth;
  bool? _paired;

  @override
  void initState() {
    super.initState();
    _auth = Supabase.instance.client.auth.onAuthStateChange.listen(
      (_) => access.sessionChanged(),
      onError: (Object _) {},
    );
    CurrentSpaceCache.paired.addListener(_membershipChanged);
  }

  void _membershipChanged() {
    final paired = CurrentSpaceCache.paired.value;
    if (_paired != null && paired != null && _paired != paired) {
      // Cache updates can originate during rebuilds. Publish after this frame.
      scheduleMicrotask(() {
        if (mounted) unawaited(access.refresh());
      });
    }
    if (paired != null) _paired = paired;
  }

  @override
  void dispose() {
    _auth.cancel();
    CurrentSpaceCache.paired.removeListener(_membershipChanged);
    access.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) =>
      SubscriptionScope(access: access, page: widget.page, child: widget.child);
}
