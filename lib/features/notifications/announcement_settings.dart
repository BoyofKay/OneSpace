import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:onespace/l10n/phrases.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../settings/account_data_screen.dart';
import 'promo_message.dart';

/// D219: no answer yet means on for Android, once the messages are live, and
/// off for iPhone.
class AnnouncementChoice {
  const AnnouncementChoice({
    required this.enabled,
    this.ask = false,
    this.popup = false,
    this.popupId,
  });
  final bool enabled, ask;

  /// Messages are live and this person accepts them on this kind of phone.
  final bool popup;

  /// The message the server allows now. Null on a backend without 0360, where
  /// the newest unread one counts.
  final String? popupId;

  static Future<AnnouncementChoice> read() async {
    final db = Supabase.instance.client;
    try {
      final reply = await db.rpc<Map<String, dynamic>>(
        'get_announcement_choice',
        params: {'p_platform': promoPlatform},
      );
      return AnnouncementChoice(
        enabled: reply['enabled'] == true,
        ask: reply['ask'] == true,
        popup:
            reply['popup'] == true &&
            (!reply.containsKey('popup_id') || reply['popup_id'] != null),
        popupId: reply['popup_id']?.toString(),
      );
    } on PostgrestException catch (e) {
      // A backend without 0356 only knows the earlier yes or no.
      if (e.code != 'PGRST202') rethrow;
      return AnnouncementChoice(
        enabled: await db.rpc<bool>('get_announcement_consent'),
      );
    }
  }

  static Future<bool> write(bool on) => Supabase.instance.client.rpc<bool>(
    'set_announcement_consent',
    params: {'p_enabled': on},
  );
}

/// The switch in Me > Your data and account. It is separate from the phone's
/// own permission, from reminders and from the usage statistics preference.
class AnnouncementPreference extends StatefulWidget {
  const AnnouncementPreference({
    super.key,
    required this.currentUser,
    required this.read,
    required this.write,
  });

  AnnouncementPreference.live({super.key})
    : currentUser = (() => Supabase.instance.client.auth.currentUser?.id),
      read = (() async => (await AnnouncementChoice.read()).enabled),
      write = AnnouncementChoice.write;

  final String? Function() currentUser;
  final Future<bool> Function() read;
  final Future<bool> Function(bool) write;

  @override
  State<AnnouncementPreference> createState() => _AnnouncementPreferenceState();
}

class _AnnouncementPreferenceState extends State<AnnouncementPreference>
    with WidgetsBindingObserver {
  late final String? _owner = widget.currentUser();
  bool? _enabled;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    unawaited(_sync());
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) unawaited(_sync());
  }

  Future<void> _sync([bool? value]) async {
    if (_busy) return;
    if (_owner == null || widget.currentUser() != _owner) {
      setState(() => _enabled = null);
      return;
    }
    setState(() => _busy = true);
    bool? confirmed;
    try {
      final request = value == null ? widget.read() : widget.write(value);
      confirmed = await request.timeout(const Duration(seconds: 10));
    } catch (_) {
      // A timeout can happen after the server saved the change. Only a new
      // read is safe, so do not show the old value or replay the request.
    }
    if (!mounted) return;
    setState(() {
      _enabled = widget.currentUser() == _owner ? confirmed : null;
      _busy = false;
    });
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final on = _enabled;
    return AccountDataSection(
      icon: Icons.campaign_outlined,
      title: tt('News and ideas'),
      description: tt(
        'Ideas for using the app, holiday wishes, news and offers from OneSpace. This does not change your reminders or partner notifications. To see them on your phone, also allow notifications in your phone settings.',
      ),
      onToggle: on == null || _busy ? null : () => _sync(!on),
      toggle: on == null
          ? null
          : AccountDataSwitch(value: on, onChanged: _busy ? null : _sync),
      action: _busy
          ? const LinearProgressIndicator()
          : on != null
          ? null
          : Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  tt(
                    'We couldn’t confirm your choice. Check your connection and refresh.',
                  ),
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: theme.colorScheme.error,
                  ),
                ),
                TextButton(onPressed: _sync, child: Text(tt('Retry'))),
              ],
            ),
    );
  }
}
