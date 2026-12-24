import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:onespace/l10n/phrases.dart';
import 'package:onespace/theme/space_icon.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../core/app_env.dart';
import '../../l10n/onespace_strings.dart';
import 'invitation_code.dart';
import 'invitation_qr.dart';

/// Joins the space of [code]. The server alone decides whether this account may
/// join. False when it had already joined, on another phone for example.
Future<bool> joinWithInvitation(SupabaseClient client, String code) async {
  var resolved = code;
  if (!OneSpaceEnv.usesLegacyBackend) {
    final value = await client.rpc(
      'resolve_my_addressed_invitation',
      params: {'p_token': code},
    );
    final invitation = value is Map
        ? Map<String, dynamic>.from(value)
        : const <String, dynamic>{};
    final status = invitation['status']?.toString();
    if (status == 'ready' || status == 'updated') {
      resolved = invitation['code']?.toString() ?? '';
      if (normalizedInvitationCode(resolved) == null) {
        throw StateError(
          'Invitation validation could not complete. Try again.',
        );
      }
    } else if (status == 'already_joined') {
      // The membership was accepted on another device / a previous
      // attempt. Do not strand the user on an obsolete invite error.
      return false;
    } else {
      final message = switch (status) {
        'wrong_account' => 'This invitation belongs to another email address. Sign out and sign in with the invited email.',
        'confirm_email' =>
          'Confirm your account email before accepting this invitation.',
        'already_paired' => 'Your account already belongs to a space. You cannot join a second space.',
        'expired' =>
          'This invitation has expired. Ask your partner to send a new one.',
        'replaced' => 'This invitation was replaced. Ask your partner for their latest invitation link.',
        'already_used' => 'This invitation has already been accepted. Ask for a new invitation if needed.',
        'full' => 'This space already has two members.',
        _ => 'This invitation could not be found in OneSpace QA. Check that you opened the QA invitation in the QA app.',
      };
      throw StateError(message);
    }
  }
  await client.rpc('accept_invitation', params: {'p_token': resolved});
  return true;
}

/// What to tell the person when [joinWithInvitation] fails.
String joinProblem(Object error) => switch (error) {
  PostgrestException(:final message) => message,
  StateError(:final message) => message,
  _ => 'Unable to join right now. Your invitation is saved. Try again.',
};

/// Type, paste or scan an invitation code. Used by the first page and Connect.
class InvitationCodeFields extends StatelessWidget {
  const InvitationCodeFields({
    super.key,
    required this.controller,
    required this.busy,
    required this.onJoin,
  });

  final TextEditingController controller;
  final bool busy;
  final Future<void> Function() onJoin;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      TextField(
        key: const Key('joinSpaceInvitationCode'),
        controller: controller,
        autocorrect: false,
        enableSuggestions: false,
        decoration: InputDecoration(
          labelText: tr(context, 'invitationCode'),
          border: const OutlineInputBorder(),
          suffixIcon: IconButton(
            tooltip: tr(context, 'pasteCode'),
            icon: const SpaceIcon(Icons.content_paste),
            onPressed: busy
                ? null
                : () async {
                    final clip = await Clipboard.getData('text/plain');
                    if (!context.mounted) return;
                    final code = clip?.text;
                    if (code != null) {
                      controller.text = code.trim();
                    }
                  },
          ),
        ),
      ),
      const SizedBox(height: 10),
      FilledButton.icon(
        key: const Key('joinSpaceSingleAction'),
        onPressed: busy ? null : onJoin,
        icon: const SpaceIcon(Icons.people_outline),
        label: Text(tt('Join my partner’s space')),
      ),
      const SizedBox(height: 6),
      OutlinedButton.icon(
        icon: const SpaceIcon(Icons.qr_code_scanner),
        label: Text(tt('Scan invitation QR code')),
        onPressed: busy
            ? null
            : () async {
                final code = await scanInvitation(context);
                if (code == null || !context.mounted) return;
                controller.text = code;
                await onJoin();
              },
      ),
    ],
  );
}
