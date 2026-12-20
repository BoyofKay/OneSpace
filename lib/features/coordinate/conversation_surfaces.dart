import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:onespace/l10n/phrases.dart';
import 'package:onespace/theme/space_icon.dart';

import '../plans/plan_surfaces.dart';
import '../mentions/inline_mention_field.dart';
import 'activity_message_identity.dart';

/// The add action floats over the scrolling content, never over the send
/// control. A short window (e.g. landscape with a keyboard) can scroll
/// the composer independently to reach the reply and recording controls.
class ConversationBody extends StatelessWidget {
  const ConversationBody({
    super.key,
    required this.content,
    this.composer,
    this.onAdd,
    this.addLabel = 'Add',
  });

  final Widget content;
  final Widget? composer;
  final VoidCallback? onAdd;
  final String addLabel;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, bounds) => Column(
      children: [
        Expanded(
          child: Stack(
            fit: StackFit.expand,
            children: [
              content,
              if (onAdd != null &&
                  MediaQuery.viewInsetsOf(context).bottom == 0 &&
                  View.of(context).viewInsets.bottom == 0)
                PositionedDirectional(
                  end: 16,
                  bottom: 16,
                  child: SafeArea(
                    top: false,
                    bottom: composer == null,
                    child: PlanAddAction(label: tt(addLabel), onPressed: onAdd),
                  ),
                ),
            ],
          ),
        ),
        if (composer != null)
          ConstrainedBox(
            constraints: BoxConstraints(maxHeight: bounds.maxHeight * .72),
            child: SingleChildScrollView(reverse: true, child: composer),
          ),
      ],
    ),
  );
}

/// Share the same conversation surface without giving either feature
/// unsupported storage capabilities. Only Activities can store voice/reply
/// references. Only a trip message's author may retract it.
class ConversationBubble extends StatelessWidget {
  const ConversationBubble({
    super.key,
    required this.author,
    required this.me,
    required this.memberNames,
    required this.body,
    required this.createdAt,
    this.onReply,
    this.onRetract,
    this.voice,
    this.replyQuote,
    this.target,
  });

  final String? author, replyQuote, target;
  final String me, body;
  final Map<String, String>? memberNames;
  final Object? createdAt;
  final Widget? voice;
  final VoidCallback? onReply, onRetract;

  bool get mine => me.isNotEmpty && author == me;

  Future<void> _actions(BuildContext context) async {
    FocusManager.instance.primaryFocus?.unfocus();
    final action = await showModalBottomSheet<String>(
      context: context,
      showDragHandle: true,
      builder: (ctx) => SafeArea(
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (onReply != null)
                ListTile(
                  leading: const SpaceIcon(Icons.reply_outlined),
                  title: Text(tt('Reply')),
                  onTap: () => Navigator.pop(ctx, 'reply'),
                ),
              if (voice == null)
                ListTile(
                  leading: const SpaceIcon(Icons.copy_outlined),
                  title: Text(tt('Copy message')),
                  onTap: () => Navigator.pop(ctx, 'copy'),
                ),
              if (mine && onRetract != null)
                ListTile(
                  leading: const SpaceIcon(Icons.delete_outline),
                  title: Text(tt('Retract my message')),
                  onTap: () => Navigator.pop(ctx, 'retract'),
                ),
            ],
          ),
        ),
      ),
    );
    if (!context.mounted) return;
    if (action == 'copy') {
      await Clipboard.setData(ClipboardData(text: body));
    } else if (action == 'reply') {
      onReply?.call();
    } else if (action == 'retract' && mine) {
      onRetract?.call();
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final initials = ActivityMessageIdentity.initials(
      authorId: author,
      currentUserId: me,
      memberNames: memberNames,
    );
    final label = ActivityMessageIdentity.label(
      authorId: author,
      currentUserId: me,
      memberNames: memberNames,
    );
    final date = DateTime.tryParse(createdAt?.toString() ?? '')?.toLocal();
    final loc = MaterialLocalizations.of(context);
    return Align(
      alignment: mine
          ? AlignmentDirectional.centerEnd
          : AlignmentDirectional.centerStart,
      child: GestureDetector(
        onTap: voice == null ? onReply : null,
        onLongPress: () => _actions(context),
        child: Container(
          constraints: const BoxConstraints(maxWidth: 350),
          margin: const EdgeInsets.only(bottom: 7),
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
          decoration: BoxDecoration(
            color: mine ? colors.primaryContainer : colors.surfaceContainerHigh,
            borderRadius: BorderRadius.circular(13),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Wrap(
                spacing: 6,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  Semantics(
                    label: label == 'You' || label == 'Partner'
                        ? tt(label)
                        : label,
                    excludeSemantics: true,
                    child: CircleAvatar(
                      radius: 12,
                      backgroundColor: colors.surface,
                      child: FittedBox(
                        child: Text(
                          initials,
                          style: theme.textTheme.labelSmall?.copyWith(
                            fontWeight: FontWeight.bold,
                            color: colors.primary,
                          ),
                        ),
                      ),
                    ),
                  ),
                  if (date != null)
                    Text(
                      '${loc.formatShortDate(date)} · ${TimeOfDay.fromDateTime(date).format(context)}',
                      style: theme.textTheme.labelSmall,
                    ),
                  if (mine && onRetract != null)
                    IconButton(
                      onPressed: () => _actions(context),
                      tooltip: tt('More'),
                      icon: const SpaceIcon(Icons.more_horiz, size: 18),
                    ),
                ],
              ),
              if (replyQuote != null || target != null) ...[
                const SizedBox(height: 4),
                Container(
                  padding: const EdgeInsetsDirectional.fromSTEB(8, 4, 6, 4),
                  decoration: BoxDecoration(
                    border: BorderDirectional(
                      start: BorderSide(width: 2, color: colors.outline),
                    ),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      if (target != null)
                        Text(
                          '${tt('About')}: $target',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.labelSmall,
                        ),
                      if (replyQuote != null)
                        Text(
                          tt(replyQuote!),
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.labelSmall,
                        ),
                    ],
                  ),
                ),
              ],
              const SizedBox(height: 4),
              voice ?? Text(body, style: theme.textTheme.bodyMedium),
            ],
          ),
        ),
      ),
    );
  }
}

class ConversationComposer extends StatelessWidget {
  const ConversationComposer({
    super.key,
    required this.spaceId,
    required this.controller,
    required this.maxLength,
    required this.onSend,
    this.focusNode,
    this.hint,
    this.sendLabel,
    this.replyLabel,
    this.onCancelReply,
    this.onVoice,
    this.recording,
  });

  final String? spaceId, hint, sendLabel, replyLabel;
  final TextEditingController controller;
  final FocusNode? focusNode;
  final int maxLength;
  final VoidCallback? onSend, onCancelReply, onVoice;
  final Widget? recording;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return SafeArea(
      top: false,
      child: Container(
        padding: const EdgeInsetsDirectional.fromSTEB(12, 10, 12, 10),
        decoration: BoxDecoration(
          color: colors.surface,
          borderRadius: const BorderRadius.vertical(top: Radius.circular(26)),
          boxShadow: [
            BoxShadow(
              color: colors.shadow.withValues(alpha: .08),
              blurRadius: 22,
              offset: const Offset(0, -3),
            ),
          ],
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (replyLabel != null)
              Row(
                children: [
                  Expanded(
                    child: Text(
                      replyLabel!,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: Theme.of(context).textTheme.labelSmall,
                    ),
                  ),
                  IconButton(
                    icon: const SpaceIcon(Icons.close, size: 16),
                    tooltip: tt('Cancel reply'),
                    onPressed: onCancelReply,
                  ),
                ],
              ),
            recording ??
                Row(
                  children: [
                    if (onVoice != null)
                      IconButton(
                        tooltip: tt('Record voice message'),
                        onPressed: onSend == null ? null : onVoice,
                        icon: const SpaceIcon(Icons.mic_none_outlined),
                      ),
                    Expanded(
                      child: InlineMentionField(
                        key: ValueKey(spaceId),
                        controller: controller,
                        focusNode: focusNode,
                        spaceId: spaceId,
                        maxLength: maxLength,
                        hintText: hint ?? tt('Message your partner…'),
                      ),
                    ),
                    IconButton.filled(
                      tooltip: sendLabel ?? tt('Send message'),
                      onPressed: onSend,
                      icon: const SpaceIcon(Icons.send_rounded),
                    ),
                  ],
                ),
          ],
        ),
      ),
    );
  }
}
