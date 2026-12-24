import 'package:onespace/theme/space_design.dart';
import 'package:onespace/theme/space_icon.dart';

import '../notifications/announcement_settings.dart';
import '../profile/account_surfaces.dart';

import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:onespace/l10n/phrases.dart';

import '../../core/app_env.dart';
import '../../core/usage_events.dart';
import '../auth/session_security.dart';

/// R59 (D47): Download my data · Delete my account.
///
/// After a seven-day grace period the approved future deletion workflow
/// deletes the requester's account/private records AND the current couple's
/// shared records; the surviving partner keeps only their own private data.
/// The backend currently fails closed; never enable deletion until verified.
class AccountDataRules {
  const AccountDataRules._();
  // QA only. The server gate (private.qa_account_v2_gate) is the real
  // control; Production keeps the request button disabled.
  static bool get qaDeletionControlsApproved => !OneSpaceEnv.usesLegacyBackend;
  static const confirmWord = 'DELETE';
  static bool confirmed(String typed) =>
      typed.trim().toUpperCase() == confirmWord;
  static String fileName(DateTime now) =>
      'OneSpace-my-data-${now.year}-${now.month.toString().padLeft(2, '0')}-${now.day.toString().padLeft(2, '0')}.json';
  static bool pending(Map<String, dynamic>? request) =>
      request != null &&
      request['cancelled_at'] == null &&
      request['completed_at'] == null;
}

class AccountDataScreen extends StatefulWidget {
  const AccountDataScreen({super.key});
  @override
  State<AccountDataScreen> createState() => _AccountDataScreenState();
}

class _AccountDataScreenState extends State<AccountDataScreen> {
  static const _channel = MethodChannel('onespace/data_export');
  final db = Supabase.instance.client;
  Map<String, dynamic>? request;
  bool loading = true, exporting = false, busy = false;
  String? message, error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final me = db.auth.currentUser?.id;
      if (me == null) return;
      final row = await db
          .from('account_deletion_requests')
          .select(
            'user_id,requested_at,purge_after,cancelled_at,completed_at,processing_at',
          )
          .eq('user_id', me)
          .maybeSingle();
      if (mounted) {
        setState(() {
          request = row;
          loading = false;
        });
      }
    } catch (_) {
      if (mounted) setState(() => loading = false);
    }
  }

  Future<void> _export() async {
    setState(() {
      exporting = true;
      error = null;
      message = null;
    });
    try {
      final data = await db.rpc('export_my_data');
      final text = const JsonEncoder.withIndent('  ').convert(data);
      final saved = await _channel.invokeMethod<String>('saveToDownloads', {
        'name': AccountDataRules.fileName(DateTime.now()),
        'bytes': Uint8List.fromList(utf8.encode(text)),
      });
      if (mounted) {
        setState(() => message = 'Saved to ${saved ?? 'Downloads'}.');
      }
    } on PlatformException catch (e) {
      if (mounted) {
        setState(() => error = e.message ?? 'Could not save the file.');
      }
    } on MissingPluginException {
      if (mounted) {
        setState(
          () => error = 'Saving files is not available on this phone yet.',
        );
      }
    } catch (_) {
      if (mounted) {
        setState(
          () => error = 'Could not prepare your data. Please try again.',
        );
      }
    } finally {
      if (mounted) setState(() => exporting = false);
    }
  }

  Future<void> _cancelDeletion() async {
    setState(() {
      busy = true;
      error = null;
    });
    try {
      await db.rpc('cancel_account_deletion');
      await _load();
      if (mounted) {
        setState(
          () => message = 'Deletion cancelled. Your account stays as it is.',
        );
      }
    } catch (_) {
      if (mounted) {
        setState(() => error = 'Could not cancel. Please try again.');
      }
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> _requestDeletion() async {
    if (AccountDataRules.qaDeletionControlsApproved == false || busy) return;
    final phrase = TextEditingController();
    final password = TextEditingController();
    try {
      final confirmed = await showDialog<bool>(
        context: context,
        barrierDismissible: false,
        builder: (dialogContext) => StatefulBuilder(
          builder: (dialogContext, refresh) => AlertDialog(
            scrollable: true,
            icon: const Center(child: SpaceArt('lock', width: 68)),
            title: Text(tt('Delete your account?')),
            content: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    tt(
                      'You have 7 days to cancel this request. '
                      'After the deadline, your account and ALL your private '
                      'data and files will be permanently deleted. '
                      'Your current couple’s shared space and all shared '
                      'data and files will also be deleted. Your partner '
                      'will become unpaired and keep only their own private '
                      'content. Nothing is transferred to a new partner.',
                    ),
                  ),
                  const SizedBox(height: 12),
                  Text(tt('No automatic archive or recovery is created.')),
                  const SizedBox(height: 12),
                  Text(
                    OneSpacePhrases.arabic
                        ? 'حذف حسابك في OneSpace أو إزالة التطبيق لا يلغي اشتراك المتجر. ألغِ الاشتراك بشكل منفصل من Google Play أو App Store.'
                        : 'Deleting your OneSpace account or uninstalling the app does not cancel a store subscription. Cancel it separately in Google Play or the App Store.',
                  ),
                  const SizedBox(height: 14),
                  Text(tt('Type DELETE to confirm:')),
                  TextField(
                    key: const Key('qaAccountDeletionTypedConfirmation'),
                    controller: phrase,
                    textDirection: TextDirection.ltr,
                    autocorrect: false,
                    enableSuggestions: false,
                    onChanged: (_) => refresh(() {}),
                    decoration: InputDecoration(labelText: tt('Confirmation')),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    key: const Key('accountDeletionPassword'),
                    controller: password,
                    obscureText: true,
                    autocorrect: false,
                    enableSuggestions: false,
                    autofillHints: const [AutofillHints.password],
                    onChanged: (_) => refresh(() {}),
                    decoration: InputDecoration(
                      labelText: tt('Your OneSpace password'),
                    ),
                  ),
                ],
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(dialogContext, false),
                child: Text(tt('Cancel')),
              ),
              FilledButton(
                key: const Key('qaConfirmAccountDeletionRequest'),
                style: FilledButton.styleFrom(
                  backgroundColor: Theme.of(dialogContext).colorScheme.error,
                  foregroundColor: Theme.of(dialogContext).colorScheme.onError,
                ),
                onPressed:
                    AccountDataRules.confirmed(phrase.text) &&
                        password.text.isNotEmpty
                    ? () => Navigator.pop(dialogContext, true)
                    : null,
                child: Text(tt('Schedule deletion in 7 days')),
              ),
            ],
          ),
        ),
      );
      if (confirmed != true || !mounted) return;
      setState(() {
        busy = true;
        error = null;
        message = null;
      });
      try {
        final email = db.auth.currentUser?.email ?? '';
        if (!await passwordIsCorrect(email, password.text)) {
          if (mounted) {
            setState(
              () => error = tt(
                'That password is not correct. Nothing was scheduled.',
              ),
            );
          }
          return;
        }
        await db.rpc('qa_request_account_deletion');
        await _load();
        if (mounted) {
          setState(
            () => message = tt(
              'Deletion requested. You can cancel within 7 days.',
            ),
          );
        }
      } catch (_) {
        if (mounted) {
          setState(
            () => error =
                'Account deletion could not be scheduled. No data was deleted.',
          );
        }
      } finally {
        if (mounted) setState(() => busy = false);
      }
    } finally {
      phrase.dispose();
      password.dispose();
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final pending = AccountDataRules.pending(request);
    final due = DateTime.tryParse(request?['purge_after']?.toString() ?? '')
        ?.toLocal();
    return Scaffold(
      appBar: AppBar(
        title: Text(
          tt('Your data and account'),
          maxLines: 2,
          style: SpaceDesign.of(context).title(21),
        ),
        toolbarHeight: 76,
        actions: const [
          Padding(
            padding: EdgeInsetsDirectional.only(end: 12),
            child: SpaceArt('privacy', width: 56),
          ),
        ],
      ),
      body: loading
          ? const Center(child: CircularProgressIndicator())
          : ListView(
              padding: const EdgeInsets.all(18),
              children: [
                if (pending)
                  Card(
                    elevation: 0,
                    color: theme.colorScheme.errorContainer,
                    child: Padding(
                      padding: const EdgeInsets.all(14),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            tt('Your account is scheduled for deletion'),
                            style: theme.textTheme.titleSmall?.copyWith(
                              color: theme.colorScheme.onErrorContainer,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            tt(
                              due == null
                                  ? 'It will be deleted soon.'
                                  : 'It will be deleted on ${MaterialLocalizations.of(context).formatFullDate(due)}.',
                            ),
                            style: TextStyle(
                              color: theme.colorScheme.onErrorContainer,
                            ),
                          ),
                          const SizedBox(height: 10),
                          FilledButton.icon(
                            onPressed: busy ? null : _cancelDeletion,
                            icon: const SpaceIcon(Icons.undo),
                            label: Text(tt('Keep my account')),
                          ),
                        ],
                      ),
                    ),
                  ),
                const SizedBox(height: 8),
                AnnouncementPreference.live(),
                const SizedBox(height: 14),
                const UsageSharingPanel(),
                const SizedBox(height: 14),
                AccountDataSection(
                  icon: Icons.download_outlined,
                  title: tt('Download my data'),
                  description: tt(
                    'This exports available account information as an unencrypted '
                    'JSON file in your phone Downloads. Photos, documents and other '
                    'attachments are NOT included. This is an optional manual export unrelated to account or relationship '
                    'deletion. Store this JSON file privately.',
                  ),
                  action: FilledButton.tonalIcon(
                    onPressed: exporting ? null : _export,
                    icon: exporting
                        ? const SizedBox(
                            width: 18,
                            height: 18,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const SpaceIcon(Icons.download_outlined),
                    label: Text(
                      tt(exporting ? tt('Preparing…') : tt('Download')),
                    ),
                  ),
                ),
                if (!pending) ...[
                  const SizedBox(height: 14),
                  AccountDataSection(
                    icon: Icons.person_remove_outlined,
                    warning: true,
                    title: tt('Delete my account'),
                    description: tt(
                      'After you request deletion, you will have 7 days '
                      'to cancel. During that period, nothing is deleted. '
                      'At the deadline, your account and all your private '
                      'records will be permanently deleted. Your current '
                      'relationship’s shared records and attachments will '
                      'also be permanently deleted. Your partner will keep '
                      'only their own private content and become unpaired. '
                      'Deleted content cannot be restored.',
                    ),
                    action: OutlinedButton.icon(
                      style: OutlinedButton.styleFrom(
                        foregroundColor: theme.colorScheme.error,
                      ),
                      onPressed:
                          AccountDataRules.qaDeletionControlsApproved && !busy
                          ? _requestDeletion
                          : null,
                      icon: const SpaceIcon(Icons.person_remove_outlined),
                      label: Text(
                        tt(
                          AccountDataRules.qaDeletionControlsApproved
                              ? 'Delete my account'
                              : 'Account deletion temporarily unavailable',
                        ),
                      ),
                    ),
                  ),
                ],
                if (message != null)
                  Padding(
                    padding: const EdgeInsets.only(top: 12),
                    child: AccountNotice(tt(message!)),
                  ),
                if (error != null)
                  Padding(
                    padding: const EdgeInsets.only(top: 12),
                    child: AccountNotice(tt(error!), error: true),
                  ),
              ],
            ),
    );
  }
}

/// Shared text measure and visual hierarchy for the data controls.
/// The description always has the full card width, including on small phones.
class AccountDataSection extends StatelessWidget {
  const AccountDataSection({
    required this.icon,
    required this.title,
    required this.description,
    this.warning = false,
    this.action,
    this.toggle,
    this.onToggle,
  });

  final IconData icon;
  final String title;
  final String description;
  final bool warning;
  final Widget? action;
  final Widget? toggle;
  final VoidCallback? onToggle;

  @override
  Widget build(BuildContext context) {
    final design = SpaceDesign.of(context);
    final text = Theme.of(context).textTheme;
    final content = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            AccountGlyph(icon, tone: warning ? design.danger : design.link),
            if (toggle != null) ...[const Spacer(), toggle!],
          ],
        ),
        const SizedBox(height: 10),
        Semantics(
          header: onToggle == null,
          child: Text(title, style: design.title(21)),
        ),
        const SizedBox(height: 8),
        Text(description, style: text.bodyMedium?.copyWith(height: 1.45)),
        if (action != null) ...[const SizedBox(height: 12), action!],
      ],
    );
    return AccountPanel(
      warning: warning,
      padding: const EdgeInsets.all(18),
      child: onToggle == null
          ? content
          : MergeSemantics(
              child: InkWell(
                onTap: onToggle,
                canRequestFocus: false,
                excludeFromSemantics: true,
                borderRadius: BorderRadius.circular(12),
                child: content,
              ),
            ),
    );
  }
}

/// The full switch touch target with less visual weight.
class AccountDataSwitch extends StatelessWidget {
  const AccountDataSwitch({
    super.key,
    required this.value,
    required this.onChanged,
  });

  final bool value;
  final ValueChanged<bool>? onChanged;

  @override
  Widget build(BuildContext context) => Transform.scale(
    scale: .82,
    alignment: AlignmentDirectional.centerEnd.resolve(
      Directionality.of(context),
    ),
    transformHitTests: false,
    child: Switch(
      value: value,
      onChanged: onChanged,
      materialTapTargetSize: MaterialTapTargetSize.padded,
    ),
  );
}

/// Device-wide consent retains the existing preference and queue semantics.
class UsageSharingPanel extends StatelessWidget {
  const UsageSharingPanel({super.key});

  @override
  Widget build(BuildContext context) => ValueListenableBuilder<bool>(
    valueListenable: UsageEvents.instance.enabled,
    builder: (context, on, _) => AccountDataSection(
      icon: Icons.insights_outlined,
      title: tt('Share usage statistics'),
      description: tt(
        'Share screen visits, time in the app, notification taps, platform, app version, build and a random installation ID. Your content stays private.',
      ),
      onToggle: () => UsageEvents.instance.setEnabled(!on),
      toggle: AccountDataSwitch(
        value: on,
        onChanged: UsageEvents.instance.setEnabled,
      ),
    ),
  );
}
