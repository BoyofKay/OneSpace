import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:onespace/l10n/phrases.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../profile/account_surfaces.dart';

/// Account-level announcements are separate from device push permission,
/// reminder schedules, and the local usage statistics preference.
class AnnouncementSettingsScreen extends StatelessWidget {
  const AnnouncementSettingsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final db = Supabase.instance.client;
    return Scaffold(
      appBar: AppBar(title: Text(tt('Notification settings'))),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 720),
            child: ListView(
              padding: const EdgeInsets.all(18),
              children: [
                AnnouncementPreference(
                  currentUser: () => db.auth.currentUser?.id,
                  read: () => db.rpc<bool>('get_announcement_consent'),
                  write: (on) => db.rpc<bool>(
                    'set_announcement_consent',
                    params: {'p_enabled': on},
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class AnnouncementPreference extends StatefulWidget {
  const AnnouncementPreference({
    super.key,
    required this.currentUser,
    required this.read,
    required this.write,
  });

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
    return AccountPanel(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (_enabled != null)
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              value: _enabled!,
              onChanged: _busy ? null : _sync,
              title: Text(tt('OneSpace announcements')),
              subtitle: Text(
                tt(
                  'Get news, tips and offers from OneSpace on this account. You can turn these off at any time.',
                ),
              ),
            )
          else
            Text(
              tt('OneSpace announcements'),
              style: theme.textTheme.titleMedium,
            ),
          const SizedBox(height: 10),
          if (_busy) const LinearProgressIndicator(),
          if (!_busy && _enabled == null) ...[
            Text(
              tt(
                'We couldn’t confirm your choice. Check your connection and refresh.',
              ),
              style: theme.textTheme.bodyMedium?.copyWith(
                color: theme.colorScheme.error,
              ),
            ),
            Align(
              alignment: AlignmentDirectional.centerStart,
              child: TextButton(onPressed: _sync, child: Text(tt('Retry'))),
            ),
          ],
          Text(
            tt(
              'This choice does not change reminders or partner notifications. To see alerts on your phone, also allow notifications in your phone settings.',
            ),
            style: theme.textTheme.bodyMedium,
          ),
        ],
      ),
    );
  }
}
