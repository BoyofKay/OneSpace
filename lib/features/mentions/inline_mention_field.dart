import 'package:material_ui/material_ui.dart';
import 'package:onespace/core/current_space_cache.dart';
import 'package:onespace/core/space_members_cache.dart';
import 'package:onespace/l10n/phrases.dart';
import 'package:onespace/theme/space_icon.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// Match a partial name at the caret, never an address or a selection.
TextRange? mentionRange(String text, TextSelection selection, String name) {
  if (name.isEmpty ||
      !selection.isValid ||
      !selection.isCollapsed ||
      selection.end > text.length) {
    return null;
  }
  final prefix = text.substring(0, selection.end);
  final match = RegExp(r'(^|\s)@([^\s@]*)$').firstMatch(prefix);
  if (match == null) return null;
  final partial = match.group(2)!;
  if (!name.toLowerCase().startsWith(partial.toLowerCase())) return null;
  return TextRange(
    start: selection.end - partial.length - 1,
    end: selection.end,
  );
}

Future<String?> _partner(String space) async {
  final db = Supabase.instance.client;
  final me = db.auth.currentUser?.id;
  if (me == null) return null;
  final cached = CurrentSpaceCache.instance.memberNamesFor(space);
  final known = cached?.entries
      .where((e) => e.key != me)
      .firstOrNull
      ?.value
      .trim();
  if (known != null && known.isNotEmpty && known != 'Member') return known;
  final members = await SpaceMembersCache.of(db, space);
  final other = members.where((e) => e['user_id'] != me).firstOrNull;
  if (other == null || db.auth.currentUser?.id != me) return null;
  final row = await db
      .from('profiles')
      .select('display_name')
      .eq('id', other['user_id'])
      .maybeSingle();
  if (db.auth.currentUser?.id != me) return null;
  return row?['display_name']?.toString().trim();
}

/// Leaves the form's own label, focus, validation and formatting intact.
/// Only the focused shared field can offer a completion. The database still
/// controls notification delivery and limits access to the shared item.
class MentionInput extends StatefulWidget {
  const MentionInput({
    super.key,
    required this.spaceId,
    required this.controller,
    required this.child,
    this.maxLength,
    this.lookup = _partner,
  }) : document = null,
       selection = null,
       replace = null;

  const MentionInput.rich({
    super.key,
    required this.spaceId,
    required this.controller,
    required this.child,
    required this.document,
    required this.selection,
    required this.replace,
    this.lookup = _partner,
  }) : maxLength = null;

  final String? spaceId;
  final Listenable controller;
  final Widget child;
  final int? maxLength;
  final String Function()? document;
  final TextSelection Function()? selection;
  final void Function(TextRange, String)? replace;
  final Future<String?> Function(String) lookup;

  @override
  State<MentionInput> createState() => _MentionInputState();
}

class _MentionInputState extends State<MentionInput> {
  bool focused = false;
  String? name;
  int generation = 0;

  @override
  void initState() {
    super.initState();
    CurrentSpaceCache.paired.addListener(_membershipChanged);
  }

  @override
  void didUpdateWidget(covariant MentionInput oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.spaceId != oldWidget.spaceId ||
        oldWidget.controller != widget.controller) {
      name = null;
      _resolve();
    }
  }

  @override
  void dispose() {
    CurrentSpaceCache.paired.removeListener(_membershipChanged);
    super.dispose();
  }

  void _membershipChanged() {
    setState(() => name = null);
    _resolve();
  }

  Future<void> _resolve() async {
    final request = ++generation;
    final space = widget.spaceId;
    if (!focused ||
        space == null ||
        space.trim().isEmpty ||
        CurrentSpaceCache.paired.value == false) {
      return;
    }
    try {
      final value = await widget.lookup(space);
      if (mounted && request == generation) setState(() => name = value);
    } catch (_) {
      // Offline editing must remain available.
    }
  }

  (TextRange, String)? get completion {
    final partner = name;
    if (!focused || partner == null || widget.spaceId == null) return null;
    final text =
        widget.document?.call() ??
        (widget.controller as TextEditingController).text;
    final selection =
        widget.selection?.call() ??
        (widget.controller as TextEditingController).selection;
    final range = mentionRange(text, selection, partner);
    if (range == null) return null;
    final insertion = '@$partner ';
    if (widget.maxLength != null &&
        text.replaceRange(range.start, range.end, insertion).characters.length >
            widget.maxLength!) {
      return null;
    }
    return (range, insertion);
  }

  void _accept() {
    final match = completion;
    if (match == null) return;
    final (range, insertion) = match;
    if (widget.replace != null) {
      widget.replace!(range, insertion);
    } else {
      final c = widget.controller as TextEditingController;
      c.value = TextEditingValue(
        text: c.text.replaceRange(range.start, range.end, insertion),
        selection: TextSelection.collapsed(
          offset: range.start + insertion.length,
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) => Focus(
    canRequestFocus: false,
    onFocusChange: (value) {
      setState(() {
        focused = value;
        name = null;
      });
      _resolve();
    },
    child: Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ListenableBuilder(
          listenable: widget.controller,
          builder: (context, _) => completion == null
              ? const SizedBox.shrink()
              : TextFieldTapRegion(
                  child: Align(
                    alignment: AlignmentDirectional.centerStart,
                    child: ActionChip(
                      backgroundColor: Theme.of(context)
                          .colorScheme
                          .primaryContainer,
                      avatar: const SpaceIcon(Icons.alternate_email, size: 18),
                      label: Text(
                        name!,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      onPressed: _accept,
                    ),
                  ),
                ),
        ),
        widget.child,
      ],
    ),
  );
}

class InlineMentionField extends StatelessWidget {
  const InlineMentionField({
    super.key,
    required this.spaceId,
    required this.controller,
    this.focusNode,
    this.hintText,
    this.maxLength = 2000,
    this.minLines = 1,
    this.maxLines = 4,
  });
  final String? spaceId;
  final TextEditingController controller;
  final FocusNode? focusNode;
  final String? hintText;
  final int maxLength, minLines, maxLines;

  @override
  Widget build(BuildContext context) => MentionInput(
    spaceId: spaceId,
    controller: controller,
    maxLength: maxLength,
    child: TextField(
      controller: controller,
      focusNode: focusNode,
      minLines: minLines,
      maxLines: maxLines,
      maxLength: maxLength,
      textCapitalization: TextCapitalization.sentences,
      decoration: InputDecoration(
        hintText: hintText ?? tt('Message… type @ to mention'),
        isDense: true,
        counterText: '',
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 12,
          vertical: 10,
        ),
      ),
    ),
  );
}
