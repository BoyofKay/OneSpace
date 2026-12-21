import 'package:material_ui/material_ui.dart';
import 'package:onespace/l10n/phrases.dart';
import 'package:onespace/theme/space_design.dart';
import 'package:onespace/theme/space_icon.dart';

import 'connect_surfaces.dart';
import 'gesture_experience.dart';
import 'gesture_pool_rules.dart';

enum GesturePreviewResult { sent, manage }

/// A single, explicit confirmation for gestures opened from any manual entry
/// point. A shuffle never touches storage, and a failed send keeps the text.
class GestureMessageSheet extends StatefulWidget {
  const GestureMessageSheet({
    super.key,
    required this.title,
    required this.kind,
    required this.recipient,
    required this.messages,
    this.previous,
    required this.onSend,
  });

  final String kind, title, recipient;
  final String? previous;
  final List<String> messages;
  final Future<void> Function(String message) onSend;

  @override
  State<GestureMessageSheet> createState() => _GestureMessageSheetState();
}

class _GestureMessageSheetState extends State<GestureMessageSheet> {
  late final deck = GestureMessageDeck(
    widget.messages,
    previous: widget.previous,
  );
  bool _sending = false;
  bool _failed = false;

  Future<void> _send() async {
    final selected = deck.current;
    if (selected == null || _sending) return;
    setState(() {
      _sending = true;
      _failed = false;
    });
    try {
      await widget.onSend(selected);
    } catch (_) {
      if (mounted) {
        setState(() {
          _sending = false;
          _failed = true;
        });
      }
      return;
    }
    if (mounted) Navigator.pop(context, GesturePreviewResult.sent);
  }

  @override
  Widget build(BuildContext context) {
    final d = SpaceDesign.of(context);
    final current = deck.current;
    final compact = MediaQuery.sizeOf(context).height < 550;
    return PopScope(
      canPop: !_sending,
      child: SafeArea(
        top: false,
        child: SingleChildScrollView(
          padding: const EdgeInsetsDirectional.fromSTEB(22, 12, 22, 20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Stack(
                alignment: AlignmentDirectional.topEnd,
                children: [
                  Center(
                    child: GestureKindSymbol(
                      kind: widget.kind,
                      size: compact ? 72 : 100,
                    ),
                  ),
                  IconButton(
                    tooltip: tt('Cancel'),
                    icon: const SpaceIcon(Icons.close_rounded),
                    onPressed: _sending ? null : () => Navigator.pop(context),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              Text(
                widget.title,
                textAlign: TextAlign.center,
                style: d.title(24),
              ),
              const SizedBox(height: 5),
              Text(
                connectText(
                  'To ${widget.recipient}',
                  'إلى ${widget.recipient}',
                ),
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 14, color: d.sub),
              ),
              const SizedBox(height: 20),
              if (current == null) ...[
                Text(
                  tt('No active messages in this gesture type.'),
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 16),
                FilledButton(
                  onPressed: () =>
                      Navigator.pop(context, GesturePreviewResult.manage),
                  child: Text(connectText('Edit messages', 'تعديل الرسائل')),
                ),
              ] else ...[
                Semantics(
                  liveRegion: true,
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      color: d.tint('rose'),
                      borderRadius: BorderRadius.circular(20),
                    ),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 18,
                        vertical: 20,
                      ),
                      child: Text(
                        current,
                        key: const Key('gesture-message'),
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          color: d.ink,
                          fontSize: 19,
                          height: 1.44,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                    ),
                  ),
                ),
                if (_failed) ...[
                  const SizedBox(height: 12),
                  Semantics(
                    liveRegion: true,
                    child: Text(
                      tt('Could not send this gesture. Please retry.'),
                      textAlign: TextAlign.center,
                      style: TextStyle(color: d.danger),
                    ),
                  ),
                ],
                const SizedBox(height: 18),
                if (deck.hasAlternatives) ...[
                  TextButton.icon(
                    key: const Key('gesture-shuffle'),
                    onPressed: _sending
                        ? null
                        : () => setState(() {
                            _failed = false;
                            deck.next();
                          }),
                    icon: const SpaceIcon(Icons.shuffle_rounded, size: 21),
                    label: Text(connectText('Shuffle', 'رسالة أخرى')),
                  ),
                  const SizedBox(height: 6),
                ],
                FilledButton.icon(
                  key: const Key('gesture-send'),
                  onPressed: _sending ? null : _send,
                  icon: _sending
                      ? const SizedBox.square(
                          dimension: 18,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const SpaceIcon(Icons.send_rounded, size: 20),
                  label: Text(tt('Send')),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
