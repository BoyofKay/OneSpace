import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:in_app_purchase/in_app_purchase.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/app_env.dart';

/// Separate auto-renewing products. Configure one regular base plan per
/// product on Play and a single subscription group on App Store Connect.
/// The initial no-card period is a server grant, never a second store trial.
const subscriptionProducts = {
  'monthly': 'onespace.monthly',
  'annual': 'onespace.annual',
};

class StoreBilling extends ChangeNotifier {
  StoreBilling({required this.onVerified}) {
    if (!OneSpaceEnv.isProduction) {
      throw StateError('Store checkout disabled in QA');
    }
    _user = _client.auth.currentUser!.id;
    _listener = _store.purchaseStream.listen(
      (events) => _queue = _queue.then((_) => _process(events)),
      onError: (Object _) => _finish('Unable to verify purchase'),
    );
  }

  final VoidCallback onVerified;
  late final _client = Supabase.instance.client;
  late final _store = InAppPurchase.instance;
  late final String _user;
  late final StreamSubscription<List<PurchaseDetails>> _listener;
  Future<void> _queue = Future<void>.value();
  final _products = <String, ProductDetails>{};
  bool _busy = false, _closed = false;
  String? _error;
  Timer? _timeout;
  bool get busy => _busy;
  String? get error => _error;
  String? price(String plan) => _products[subscriptionProducts[plan]]?.price;
  bool get _current => !_closed && _client.auth.currentUser?.id == _user;

  bool _start() {
    if (!_current || busy) return false;
    _busy = true;
    _error = null;
    notifyListeners();
    return true;
  }

  void _finish([String? problem]) {
    if (!_current) return;
    _timeout?.cancel();
    _busy = false;
    _error = problem;
    notifyListeners();
  }

  Future<void> load() async {
    if (!_start()) return;
    _products.clear();
    try {
      if (!await _store.isAvailable().timeout(const Duration(seconds: 10))) {
        return _finish('Store unavailable');
      }
      final results = await _store
          .queryProductDetails(subscriptionProducts.values.toSet())
          .timeout(const Duration(seconds: 15));
      if (!_current) return;
      for (final product in results.productDetails) {
        if (subscriptionProducts.containsValue(product.id)) {
          _products[product.id] = product;
        }
      }
      _finish(
        _products.length == subscriptionProducts.length
            ? null
            : 'Store unavailable',
      );
    } catch (_) {
      _finish('Store unavailable');
    }
  }

  Future<String> _token() async {
    final value = await _client
        .rpc('subscription_purchase_account')
        .timeout(const Duration(seconds: 12));
    if (!_current || value is! String || value.isEmpty) {
      throw StateError('Account unavailable');
    }
    return value;
  }

  Future<void> buy(String plan) async {
    if (!_start()) return;
    final product = _products[subscriptionProducts[plan]];
    if (product == null) return _finish('Store unavailable');
    try {
      final account = await _token();
      if (!_current) return;
      _timeout = Timer(
        const Duration(minutes: 3),
        () => _finish('Purchase pending'),
      );
      if (!await _store.buyNonConsumable(
        purchaseParam: PurchaseParam(
          productDetails: product,
          applicationUserName: account,
        ),
      )) {
        _finish('Store unavailable');
      }
    } catch (_) {
      _finish('Store unavailable');
    }
  }

  Future<void> restore() async {
    if (!_start()) return;
    try {
      final account = await _token();
      if (!_current) return;
      _timeout = Timer(
        const Duration(seconds: 40),
        () => _finish('Unable to verify purchase'),
      );
      await _store.restorePurchases(applicationUserName: account);
    } catch (_) {
      _finish('Unable to verify purchase');
    }
  }

  Future<void> _process(List<PurchaseDetails> events) async {
    if (!_current) return;
    if (events.isEmpty) {
      _finish('No purchases found');
      return;
    }
    var verified = false;
    String? problem;
    for (final p in events) {
      if (!_current) return;
      if (!subscriptionProducts.containsValue(p.productID)) continue;
      if (p.status == PurchaseStatus.pending) {
        problem = 'Purchase pending';
        continue;
      }
      try {
        if (p.status == PurchaseStatus.error ||
            p.status == PurchaseStatus.canceled) {
          if (p.status == PurchaseStatus.error) problem = 'Store unavailable';
          if (p.pendingCompletePurchase) await _store.completePurchase(p);
          continue;
        }
        final isApple = defaultTargetPlatform == TargetPlatform.iOS;
        final response = await _client.functions
            .invoke(
              'onespace-store-receipt',
              body: {
                'store': isApple ? 'apple' : 'google',
                'proof': isApple
                    ? p.purchaseID
                    : p.verificationData.serverVerificationData,
              },
            )
            .timeout(const Duration(seconds: 25));
        if (!_current) return;
        // The signed-in user and a store-supplied opaque account token must
        // match on the server. Only the server can grant or revoke access.
        if (response.status != 200 || response.data?['verified'] != true) {
          problem = 'Unable to verify purchase';
          continue;
        }
        if (p.pendingCompletePurchase) await _store.completePurchase(p);
        verified = true;
      } catch (_) {
        problem = 'Unable to verify purchase';
      }
    }
    if (!_current) return;
    _finish(verified ? null : problem);
    if (verified) onVerified();
  }

  Future<void> manage(String? store) async {
    if (!_current) return;
    final apple =
        store == 'apple' ||
        (store == null && defaultTargetPlatform == TargetPlatform.iOS);
    final url = Uri.parse(
      apple
          ? 'https://apps.apple.com/account/subscriptions'
          : 'https://play.google.com/store/account/subscriptions',
    );
    try {
      if (await launchUrl(url, mode: LaunchMode.externalApplication)) return;
    } catch (_) {
      // Keep native errors and billing data out of customer-facing messages.
    }
    _finish('Store unavailable');
  }

  @override
  void dispose() {
    _closed = true;
    _timeout?.cancel();
    unawaited(_listener.cancel());
    super.dispose();
  }
}
