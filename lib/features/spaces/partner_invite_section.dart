import 'package:material_ui/material_ui.dart';
import 'package:onespace/l10n/phrases.dart';
import 'package:onespace/theme/space_icon.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../core/current_space_cache.dart';
import '../../l10n/onespace_strings.dart';
import '../connect/paper_sky.dart';
import '../remember/folio.dart' show folioMotion;
import 'invitation_code.dart';
import 'invitation_join.dart';
import 'invitation_link_inbox.dart';
import 'invite_partner_screen.dart';

/// D233: everything about inviting or joining a partner, in Connect, for
/// someone using OneSpace on their own. The arrow leaves only the header.
class PartnerInviteSection extends StatefulWidget {
  const PartnerInviteSection({
    super.key,
    required this.tint,
    required this.onOpen,
    this.inviteExpiry,
    this.onJoined,
  });

  final Color tint;
  final ValueChanged<Widget> onOpen;

  /// When the invitation I sent expires, or null without one.
  final DateTime? inviteExpiry;
  final VoidCallback? onJoined;

  @override
  State<PartnerInviteSection> createState() => _PartnerInviteSectionState();
}

class _PartnerInviteSectionState extends State<PartnerInviteSection> {
  final _code = TextEditingController();
  bool _expanded = true;
  bool _touched = false;
  bool _entering = false;
  bool _busy = false;
  String? _issue;

  @override
  void initState() {
    super.initState();
    _restore();
  }

  @override
  void dispose() {
    _code.dispose();
    super.dispose();
  }

  String get _key =>
      'onespace_partner_section_collapsed_v1_'
      '${Supabase.instance.client.auth.currentUser?.id}';

  Future<void> _restore() async {
    try {
      final collapsed = await SharedPreferencesAsync().getBool(_key) ?? false;
      if (mounted && !_touched && collapsed) setState(() => _expanded = false);
    } catch (_) {
      // Stays open, as the first time.
    }
  }

  Future<void> _toggle() async {
    _touched = true;
    setState(() => _expanded = !_expanded);
    try {
      await SharedPreferencesAsync().setBool(_key, !_expanded);
    } catch (_) {
      // Open again next time at worst.
    }
  }

  Future<void> _join() async {
    if (_busy) return;
    final code = normalizedInvitationCode(_code.text);
    if (code == null) {
      setState(() => _issue = tr(context, 'invalidInvite'));
      return;
    }
    final messenger = ScaffoldMessenger.of(context);
    setState(() {
      _busy = true;
      _issue = null;
    });
    try {
      final joined = await joinWithInvitation(Supabase.instance.client, code);
      await InvitationLinkInbox.instance.clear();
      _code.clear();
      if (joined) {
        messenger.showSnackBar(
          SnackBar(
            content: Text(
              tt('Invitation accepted. Welcome to your shared space!'),
            ),
          ),
        );
      }
      widget.onJoined?.call();
      try {
        // Once the partner is known, Connect shows the page for two.
        await CurrentSpaceCache.instance.get(refresh: true);
      } catch (_) {
        // Today, which reloads now too, tells it.
      }
      if (mounted) setState(() => _entering = false);
    } catch (error) {
      if (mounted) setState(() => _issue = joinProblem(error));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => WritingSheet(
    tint: widget.tint,
    children: [
      Semantics(
        button: true,
        expanded: _expanded,
        child: Material(
          type: MaterialType.transparency,
          child: InkWell(
            key: const Key('partnerSectionHeader'),
            borderRadius: BorderRadius.circular(12),
            onTap: _toggle,
            child: ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 48),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      tt('Better with your partner'),
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                  ),
                  const SizedBox(width: 8),
                  SpaceIcon(_expanded ? Icons.expand_less : Icons.expand_more),
                ],
              ),
            ),
          ),
        ),
      ),
      AnimatedSize(
        duration: folioMotion(context),
        alignment: Alignment.topCenter,
        child: _expanded
            ? _body(context)
            : const SizedBox(width: double.infinity),
      ),
    ],
  );

  Widget _body(BuildContext context) {
    final theme = Theme.of(context);
    final expiry = widget.inviteExpiry?.toLocal();
    final invited = expiry != null && expiry.isAfter(DateTime.now());
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          tt(
            'Invite your partner to share letters, gestures and plans. What you saved for yourself stays private.',
          ),
        ),
        const SizedBox(height: 10),
        if (invited) ...[
          Text(
            '${tr(context, 'invitePendingHint')}\n'
            '${tr(context, 'invitationExpires')}: '
            '\u2066${expiry.toString().substring(0, 16)}\u2069',
            style: theme.textTheme.bodySmall,
          ),
          const SizedBox(height: 10),
        ],
        FilledButton.icon(
          key: const Key('connectInvitePartner'),
          onPressed: _busy
              ? null
              : () => widget.onOpen(const InvitePartnerScreen()),
          icon: SpaceIcon(
            invited ? Icons.send_outlined : Icons.person_add_alt_1,
          ),
          label: Text(tt(invited ? 'Manage invitation' : 'Invite my partner')),
        ),
        const SizedBox(height: 4),
        if (!_entering)
          TextButton(
            key: const Key('haveInvitationCode'),
            onPressed: () => setState(() => _entering = true),
            child: Text(tt('I have an invitation code')),
          )
        else ...[
          const SizedBox(height: 8),
          Text(
            tt(
              invited
                  ? 'Your own items stay private to you. The invitation you sent will be cancelled if you accept.'
                  : 'Your own items stay private to you.',
            ),
          ),
          const SizedBox(height: 10),
          if (_issue != null) ...[
            Text(tt(_issue!), style: TextStyle(color: theme.colorScheme.error)),
            const SizedBox(height: 10),
          ],
          InvitationCodeFields(controller: _code, busy: _busy, onJoin: _join),
          TextButton(
            onPressed: _busy
                ? null
                : () => setState(() {
                    _entering = false;
                    _issue = null;
                    _code.clear();
                  }),
            child: Text(tt('Cancel')),
          ),
        ],
      ],
    );
  }
}
