import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import 'share_intake_rules.dart';

/// The one place that receives what other apps share into OneSpace. The lock
/// page may look at a shared link first; the opened app takes it if the person
/// unlocks instead of saving.
class IncomingShares extends ChangeNotifier {
  IncomingShares();
  static final IncomingShares instance = IncomingShares();
  static const channel = MethodChannel('onespace/incoming_share');

  Map<String, dynamic>? _held;
  Future<void>? _fetching;

  void start() => channel.setMethodCallHandler((call) async {
    if (call.method != 'shareAvailable') return;
    _held = null; // The newest share replaces one that was never saved.
    notifyListeners();
  });

  Future<Map<String, dynamic>?> take() async {
    await _fetching; // The lock page may be reading it right now.
    final held = _held;
    _held = null;
    return held ??
        await channel.invokeMapMethod<String, dynamic>('takePendingShare');
  }

  Future<void> _fetch() async {
    final next = await channel.invokeMapMethod<String, dynamic>(
      'takePendingShare',
    );
    if (next != null) _held = next;
  }

  /// A waiting link or text, still kept for [take]. Null for photos and PDFs,
  /// and on iPhone, where the share sheet already saves without opening the app.
  Future<IncomingShare?> waitingText() async {
    if (defaultTargetPlatform != TargetPlatform.android) return null;
    try {
      // Android hands a share over once, so callers wait for one request.
      if (_held == null) {
        await (_fetching ??= _fetch().whenComplete(() => _fetching = null));
      }
    } on MissingPluginException {
      return null;
    } on PlatformException {
      return null;
    }
    final held = _held;
    if (held == null ||
        held['fileBytes'] != null ||
        held['fileError'] != null) {
      return null;
    }
    final share = ShareIntakeRules.fromExternal(held);
    return share.hasContent ? share : null;
  }

  void clear() => _held = null;
}
