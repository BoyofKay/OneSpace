import 'package:onespace/theme/space_icon.dart';
import 'package:onespace/theme/space_design.dart';

import 'invite_partner_screen.dart';
import '../settings/special_dates.dart';

import '../profile/account_surfaces.dart';
import '../hubs/section_hubs.dart' show RelationshipSettings;

import 'package:material_ui/material_ui.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../core/app_env.dart';
import '../../core/current_space_cache.dart';
import 'relationship_exit_confirmation.dart';

import 'package:onespace/l10n/phrases.dart';

/// Account-owned private storage and relationship-owned shared storage.
/// The destructive server-side transition stays disabled until all existing
/// content modules and RLS policies use the new separation-safe model.
/// Previous non-destructive archive preparations are never auto-executed.
class MySpaceScreen extends StatefulWidget {
  const MySpaceScreen({super.key});

  @override
  State<MySpaceScreen> createState() => _MySpaceScreenState();
}

class _MySpaceScreenState extends State<MySpaceScreen> {
  // QA only. The server gate (private.qa_relationship_v2_gate) is the real
  // control; Production never shows these actions as enabled.
  static const bool _qaRelationshipActionsApproved = true;
  List<String> _memberNames = const [];
  final _db = Supabase.instance.client;
  bool _loading = true;
  bool _busy = false;
  bool _owner = false;
  int _members = 0;
  String? _spaceName;
  String? _spaceId;
  String? _error;
  String? _message;
  Map<String, dynamic>? _legacyPending;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    if (mounted) {
      setState(() {
        _loading = true;
        _error = null;
      });
    }
    try {
      final me = _db.auth.currentUser?.id;
      if (me == null) throw StateError('Sign in required');
      // D149 (speed): the lifecycle check runs alongside the space look-ups.
      final lifecycle = OneSpaceEnv.usesLegacyBackend
          ? Future<dynamic>.value(null)
          : _db.rpc('my_space_lifecycle_status');
      final membership = await _db
          .from('space_members')
          .select('space_id')
          .eq('user_id', me)
          .limit(1)
          .maybeSingle();
      String? name;
      String? sharedId;
      var names = <String>[];
      var owner = false;
      var members = 0;
      if (membership != null) {
        final id = membership['space_id'].toString();
        sharedId = id;
        final both = await Future.wait<dynamic>([
          _db
              .from('spaces')
              .select('name,created_by')
              .eq('id', id)
              .maybeSingle(),
          _db.from('space_members').select('user_id').eq('space_id', id),
        ]);
        final space = both[0] as Map<String, dynamic>?;
        final list = both[1] as List;
        final ids = [for (final row in list) row['user_id'].toString()];
        final people = ids.isEmpty
            ? const []
            : await _db
                  .from('profiles')
                  .select('id,display_name')
                  .inFilter('id', ids);
        names = [
          for (final id in ids)
            (id == me
                ? '${_nameOf(people, id)} (${tt('you')})'
                : _nameOf(people, id)),
        ];
        name = space?['name']?.toString() ?? 'Our Space';
        owner = space?['created_by']?.toString() == me;
        members = list.length;
      }
      Map<String, dynamic>? pending;
      if (!OneSpaceEnv.usesLegacyBackend) {
        final result = await lifecycle;
        if (result is Map && result['active_job'] is Map) {
          pending = Map<String, dynamic>.from(result['active_job'] as Map);
        }
      }
      if (!mounted) return;
      setState(() {
        _spaceName = name;
        _spaceId = sharedId;
        _owner = owner;
        _members = members;
        _memberNames = names;
        _legacyPending = pending;
      });
    } catch (_) {
      if (mounted) {
        setState(
          () => _error = tt('Unable to load your space. No changes were made.'),
        );
      }
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  static String _nameOf(List<dynamic> people, String id) {
    for (final row in people) {
      if (row['id']?.toString() == id) {
        final name = row['display_name']?.toString().trim() ?? '';
        if (name.isNotEmpty) return name;
      }
    }
    return tt('Member');
  }

  Future<void> _cancelOldRequest() async {
    final job = _legacyPending;
    if (OneSpaceEnv.usesLegacyBackend ||
        _busy ||
        job == null ||
        job['requested_by_me'] != true) {
      return;
    }
    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        scrollable: true,
        icon: const SpaceIcon(Icons.undo_rounded, size: 30),
        title: Text(tt('Cancel previous preparation request?')),
        content: Text(
          tt(
            'This request was created under the old '
            'non-destructive archive policy. No partner has been removed '
            'and no shared content has been deleted.',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: Text(tt('Keep request')),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(tt('Cancel old request')),
          ),
        ],
      ),
    );
    if (confirm != true || !mounted) return;
    setState(() {
      _busy = true;
      _message = null;
      _error = null;
    });
    try {
      final result = await _db.rpc(
        'cancel_space_lifecycle_action',
        params: {'p_job_id': job['id'].toString()},
      );
      if (mounted) {
        setState(
          () => _message = result == true
              ? tt(
                  'Old preparation request cancelled. Your space is unchanged.',
                )
              : tt('This request cannot be cancelled at its current stage.'),
        );
      }
      await _load();
    } on PostgrestException catch (_) {
      if (mounted) {
        setState(
          () => _error = tt(
            'Could not cancel the old request. No shared content was deleted.',
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _endRelationship(RelationshipExitAction action) async {
    final space = _spaceId;
    if (!_qaRelationshipActionsApproved ||
        OneSpaceEnv.usesLegacyBackend ||
        _busy ||
        space == null) {
      return;
    }
    final confirmed = await RelationshipExitConfirmation.ask(
      context,
      action: action,
      spaceName: _spaceName,
      members: _memberNames,
    );
    if (!confirmed || !mounted) return;
    setState(() {
      _busy = true;
      _message = null;
      _error = null;
    });
    try {
      final command = switch (action) {
        RelationshipExitAction.removePartner => 'remove_partner',
        RelationshipExitAction.leaveSpace => 'leave_space',
        RelationshipExitAction.deleteSpace => 'delete_space',
      };
      await _db.rpc(
        'qa_end_current_relationship',
        params: {
          'p_space': space,
          'p_action': command,
          'p_confirmation': RelationshipExitConfirmation.requiredPhrase,
        },
      );
      // Every screen reloads from the account's own scope from now on.
      CurrentSpaceCache.instance.clear();
      await _load();
      if (mounted) {
        setState(
          () => _message = tt(
            'The shared space was removed. '
            'Your private content is unchanged.',
          ),
        );
      }
    } catch (_) {
      if (mounted) {
        setState(
          () => _error = tt(
            'Shared relationship deletion could not be verified. '
            'Please contact support; do not retry before checking status.',
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Widget _relationshipAction(
    IconData icon,
    String title,
    RelationshipExitAction action,
  ) => OutlinedButton.icon(
    style: OutlinedButton.styleFrom(
      foregroundColor: Theme.of(context).colorScheme.error,
    ),
    onPressed:
        !_qaRelationshipActionsApproved ||
            OneSpaceEnv.usesLegacyBackend ||
            _busy ||
            _spaceId == null
        ? null
        : () => _endRelationship(action),
    icon: SpaceIcon(icon),
    label: Text(tt(title)),
  );

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(
        title: Text(tt('My Space')),
        actions: [
          IconButton(
            onPressed: _loading || _busy ? null : _load,
            tooltip: tt('Refresh status'),
            icon: const SpaceIcon(Icons.refresh),
          ),
        ],
      ),
      body: SpacePaper(
        'today',
        child: SafeArea(
          child: _loading
              ? const Center(child: CircularProgressIndicator())
              : ListView(
                  padding: const EdgeInsets.all(20),
                  children: [
                    if (_spaceName == null) ...[
                      AccountCover(
                        title: tt(
                          'Your private space belongs to your account.',
                        ),
                        detail: tt(
                          'You are currently unpaired. Your private records '
                          'will remain yours when you connect with a partner.',
                        ),
                        art: 'privacy',
                      ),
                    ] else ...[
                      AccountCover(
                        title: _spaceName!,
                        art: _members == 2 ? 'together' : 'profile',
                        detail: tt(
                          _members == 2
                              ? (_owner
                                    ? 'Space owner and partner'
                                    : 'Shared with your partner')
                              : 'Not currently paired',
                        ),
                        footer: AccountPanel(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 11,
                          ),
                          child: Row(
                            children: [
                              SpaceIcon(
                                Icons.people_outline,
                                color: theme.colorScheme.primary,
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: Text(
                                  _memberNames.isEmpty
                                      ? tt('Current members: $_members / 2')
                                      : _memberNames.join(' · '),
                                  style: theme.textTheme.titleMedium?.copyWith(
                                    color: theme.colorScheme.primary,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ],

                    if (_error == null || _spaceId != null) ...[
                      const SizedBox(height: 12),
                      if (_members == 2)
                        LivingArrangementTile(paired: true, busy: _busy)
                      else if (!OneSpaceEnv.usesLegacyBackend &&
                          _members < 2 &&
                          (_owner || _spaceId == null))
                        ListTile(
                          leading: const SpaceArt('invite', width: 47),
                          title: Text(tt('Invite my partner')),
                          trailing: const SpaceIcon(Icons.chevron_right),
                          onTap: _busy
                              ? null
                              : () async {
                                  await Navigator.of(context).push<void>(
                                    MaterialPageRoute<void>(
                                      builder: (_) => InvitePartnerScreen(
                                        spaceId: _spaceId,
                                      ),
                                    ),
                                  );
                                  if (mounted) await _load();
                                },
                        ),
                      ListTile(
                        leading: const SpaceArt('occasions', width: 47),
                        title: Text(
                          OneSpacePhrases.arabic ? 'عيد ميلادي' : 'My birthday',
                        ),
                        trailing: const SpaceIcon(Icons.chevron_right),
                        onTap: _busy
                            ? null
                            : () => Navigator.of(context).push<void>(
                                MaterialPageRoute<void>(
                                  builder: (_) => const SpecialDatesScreen(
                                    action: SpecialDateAction.birthday,
                                  ),
                                ),
                              ),
                      ),
                    ],
                    if (_legacyPending != null) ...[
                      const SizedBox(height: 12),
                      Card(
                        child: Padding(
                          padding: const EdgeInsets.all(16),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                tt(
                                  'Earlier preparation request — not executed',
                                ),
                                style: theme.textTheme.titleSmall,
                              ),
                              const SizedBox(height: 7),
                              Text(
                                tt(
                                  'This request was made under the previous archive '
                                  'workflow. Nobody has been removed and no shared content '
                                  'has been deleted. Any future permanent deletion requires '
                                  'a new, explicit confirmation.',
                                ),
                              ),
                              if (_legacyPending!['requested_by_me'] == true)
                                TextButton.icon(
                                  onPressed: _busy ? null : _cancelOldRequest,
                                  icon: const SpaceIcon(Icons.close),
                                  label: Text(tt('Cancel old request')),
                                ),
                            ],
                          ),
                        ),
                      ),
                    ],
                    if (_spaceName != null) ...[
                      const SizedBox(height: 16),
                      AccountSectionTitle(tt('Relationship actions')),
                      AccountNotice(
                        error: true,
                        icon: Icons.warning_amber_rounded,
                        tt(
                          'Leaving, removing a partner or deleting a space will '
                          'permanently erase the shared content and its attachments. '
                          'Neither person will be able to restore it. Each person will '
                          'keep their own private content, even when unpaired or '
                          'connected to a different partner.',
                        ),
                      ),
                      const SizedBox(height: 10),
                      if (_members == 2 && _owner)
                        _relationshipAction(
                          Icons.person_remove_outlined,
                          'Remove partner',
                          RelationshipExitAction.removePartner,
                        ),
                      if (_members == 2 && !_owner)
                        _relationshipAction(
                          Icons.logout,
                          'Leave this space',
                          RelationshipExitAction.leaveSpace,
                        ),
                      if (_owner)
                        _relationshipAction(
                          Icons.delete_outline,
                          'Delete this space',
                          RelationshipExitAction.deleteSpace,
                        ),
                    ],
                    if (_message != null)
                      Padding(
                        padding: const EdgeInsets.only(top: 12),
                        child: AccountNotice(_message!),
                      ),
                    if (_error != null)
                      Padding(
                        padding: const EdgeInsets.only(top: 12),
                        child: AccountNotice(_error!, error: true),
                      ),
                  ],
                ),
        ),
      ),
    );
  }
}

/// Membership stays authoritative. A solo account cannot edit a joint setting.
class LivingArrangementTile extends StatelessWidget {
  const LivingArrangementTile({
    super.key,
    required this.paired,
    this.busy = false,
  });
  final bool paired;
  final bool busy;

  @override
  Widget build(BuildContext context) {
    final title = tt('Living arrangement & meeting dates');
    return AccountPanel(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: ListTile(
        leading: const AccountGlyph(Icons.favorite_border),
        title: Text(title),
        subtitle: Text(
          tt(
            paired ? 'Together or apart, last visit, next reunion' : 'Living arrangement and meeting dates can be set once your partner joins.',
          ),
        ),
        trailing: paired
            ? const SpaceIcon(Icons.chevron_right_rounded, size: 21)
            : null,
        onTap: !paired || busy
            ? null
            : () => Navigator.of(context).push<void>(
                MaterialPageRoute<void>(
                  builder: (_) => const RelationshipSettings(),
                ),
              ),
      ),
    );
  }
}
