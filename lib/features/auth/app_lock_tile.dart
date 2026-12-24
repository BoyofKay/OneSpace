import 'package:material_ui/material_ui.dart';
import 'package:onespace/l10n/phrases.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../profile/account_surfaces.dart';
import 'app_lock.dart';
import 'device_unlock.dart';

/// The App lock switch in Settings. Both directions ask the phone first: on,
/// to prove the unlock works; off, so nobody else can remove the lock.
class AppLockTile extends StatefulWidget {
  const AppLockTile({super.key, this.lock, this.save});
  final AppLock? lock;
  final Future<void> Function(bool on)? save;

  @override
  State<AppLockTile> createState() => _AppLockTileState();
}

class _AppLockTileState extends State<AppLockTile> {
  late final _lock = widget.lock ?? AppLock.instance;
  bool _busy = false;

  static Future<void> _saveForAccount(bool on) => DeviceUnlock.setEnabled(
    Supabase.instance.client.auth.currentUser!.id,
    on,
  );

  Future<void> _change(bool on) async {
    setState(() => _busy = true);
    String? problem;
    try {
      if (!await DeviceUnlock.isAvailable()) {
        // Without a phone lock there is nothing to ask for, so off is allowed.
        if (on) {
          problem = 'Set a screen lock in your phone settings first.';
        }
      } else if (!await DeviceUnlock.authenticate(
        reason: tt('Unlock OneSpace'),
      )) {
        problem = 'App lock was not changed.';
      }
      if (problem == null) {
        await (widget.save ?? _saveForAccount)(on);
        _lock.enabled = on;
      }
    } catch (_) {
      problem = 'App lock was not changed.';
    }
    if (!mounted) return;
    setState(() => _busy = false);
    if (problem != null) {
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(tt(problem))));
    }
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: _lock,
    builder: (context, _) => SwitchListTile(
      key: const Key('appLockSwitch'),
      secondary: const AccountGlyph(Icons.lock_outline),
      title: Text(tt('App lock')),
      subtitle: Text(
        tt('Ask for face, fingerprint or phone PIN when OneSpace opens'),
      ),
      contentPadding: const EdgeInsetsDirectional.fromSTEB(18, 4, 12, 4),
      value: _lock.enabled,
      onChanged: _busy ? null : _change,
    ),
  );
}
