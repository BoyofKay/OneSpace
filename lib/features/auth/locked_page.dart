import 'dart:async';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:onespace/l10n/phrases.dart';
import 'package:onespace/theme/space_icon.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../profile/account_surfaces.dart';
import '../share_in/incoming_shares.dart';
import '../share_in/share_intake_rules.dart';
import 'app_lock.dart';
import 'auth_gate.dart';

/// The sign-in page in its locked state. The phone's unlock prompt opens by
/// itself, except when another app shared a link: that can be saved straight
/// away, privately, because it shows nothing that is already in OneSpace.
class LockedPage extends StatefulWidget {
  const LockedPage({
    super.key,
    required this.email,
    required this.unlockRequest,
    this.onUnlocked,
    this.shares,
    this.save,
  });
  final String email;
  final int unlockRequest;
  final VoidCallback? onUnlocked;
  final IncomingShares? shares;
  final Future<void> Function(IncomingShare share)? save;

  @override
  State<LockedPage> createState() => _LockedPageState();
}

class _LockedPageState extends State<LockedPage> {
  late final _shares = widget.shares ?? IncomingShares.instance;
  IncomingShare? _share;
  bool _saving = false, _saved = false, _another = false;
  String? _error;
  int _prompts = 0;

  @override
  void initState() {
    super.initState();
    _shares.addListener(_look);
    unawaited(_look());
  }

  @override
  void didUpdateWidget(LockedPage old) {
    super.didUpdateWidget(old);
    if (widget.unlockRequest > old.unlockRequest) unawaited(_look());
  }

  @override
  void dispose() {
    _shares.removeListener(_look);
    super.dispose();
  }

  Future<void> _look() async {
    if (_saving) {
      _another = true; // Shown as soon as this save ends.
      return;
    }
    final share = await _shares.waitingText();
    if (!mounted) return;
    setState(() {
      _share = share;
      _saved = false;
      _error = null;
      if (share == null && widget.unlockRequest > 0) _prompts++;
    });
  }

  Future<void> _save() async {
    final share = _share;
    if (share == null || _saving) return;
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      await (widget.save ?? saveShareToTray)(share);
      _shares.clear();
      if (mounted) setState(() => _saved = true);
    } catch (_) {
      // Offline, or a plan limit the opened app explains. Nothing is lost.
      if (mounted) {
        setState(
          () => _error = tt('Could not save. Try again, or unlock OneSpace.'),
        );
      }
    } finally {
      if (mounted) {
        setState(() => _saving = false);
        if (_another) {
          _another = false;
          unawaited(_look());
        }
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final share = _share;
    return SignInScreen(
      activeSessionEmail: widget.email,
      onSessionUnlocked: widget.onUnlocked ?? AppLock.instance.open,
      unlockRequest: _prompts,
      banner: share == null ? null : _shareCard(context, share),
    );
  }

  Widget _shareCard(BuildContext context, IncomingShare share) {
    final theme = Theme.of(context);
    return AccountPanel(
      padding: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              _saved
                  ? tt('Saved to Items to sort')
                  : share.link.isEmpty
                  ? tt('Save this text?')
                  : tt('Save this link?'),
              style: theme.textTheme.titleMedium,
            ),
            const SizedBox(height: 4),
            Text(share.title, maxLines: 2, overflow: TextOverflow.ellipsis),
            const SizedBox(height: 4),
            Text(
              tt('Only you can see it. Unlock OneSpace to sort it.'),
              style: theme.textTheme.bodySmall,
            ),
            if (_error != null) ...[
              const SizedBox(height: 8),
              AccountNotice(_error!, error: true),
            ],
            const SizedBox(height: 10),
            FilledButton.icon(
              key: Key(_saved ? 'lockedShareDone' : 'lockedShareSave'),
              onPressed: _saving
                  ? null
                  : _saved
                  ? () => SystemNavigator.pop()
                  : _save,
              icon: SpaceIcon(_saved ? Icons.check : Icons.inbox_outlined),
              label: Text(tt(_saved ? 'Done' : 'Save')),
            ),
          ],
        ),
      ),
    );
  }
}

/// Always private to the signed-in person. The server checks the owner and
/// the plan again, exactly as when saving from the opened app.
Future<void> saveShareToTray(IncomingShare share) async {
  final db = Supabase.instance.client;
  final me = db.auth.currentUser!.id;
  await db.from('items_to_sort').insert({
    'private_space_id': me,
    'created_by': me,
    'title': share.title,
    'link': share.link.isEmpty ? null : share.link,
    'note': share.note.isEmpty ? null : share.note,
    'visibility': 'private',
  });
}
