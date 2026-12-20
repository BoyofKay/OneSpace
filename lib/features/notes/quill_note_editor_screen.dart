import 'package:onespace/theme/space_icon.dart';

import '../remember/folio.dart';
import '../../core/form_kit.dart';
import '../../core/editor_scaffold.dart';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_quill/flutter_quill.dart' as quill;
import 'package:supabase_flutter/supabase_flutter.dart';

import '../sharing/object_permissions.dart';
import '../sharing/share_grant_watcher.dart';
import 'note_draft_rules.dart';
import 'note_photos_panel.dart';
import 'note_references_panel.dart';
import 'note_format_bar.dart';
import '../mentions/inline_mention_field.dart';

import 'dart:async';

import '../../core/app_env.dart';

import 'package:onespace/l10n/phrases.dart';

/// OneSpace Notes 2.0: real rich-text editing, native selection/copy/paste,
/// lists, headings, links and basic formatting, not markdown-in-text fields.
class QuillNoteEditorScreen extends StatefulWidget {
  const QuillNoteEditorScreen({
    super.key,
    required this.spaceId,
    this.existing,
    this.initialTitle = '',
    this.initialBody = '',
  });
  final String spaceId;

  /// R60: pre-filled by voice ("take a note …").
  final String initialTitle, initialBody;
  final Map<String, dynamic>? existing;
  @override
  State<QuillNoteEditorScreen> createState() => _QuillNoteEditorState();
}

class _QuillNoteEditorState extends State<QuillNoteEditorScreen>
    with FormChangeTracker<QuillNoteEditorScreen> {
  /// R55: current form values; Save turns on only when they change.
  @override
  String get signature => [
    title.text,
    editor.document.toDelta().toJson().toString(),
    visibility,
    pinned,
  ].join('|');

  final db = Supabase.instance.client;
  late final TextEditingController title;
  late final quill.QuillController editor;
  late String visibility;
  late bool pinned;
  bool busy = false;
  String? error;
  StreamSubscription<List<Map<String, dynamic>>>? revocationWatcher;

  /// R66: the saved note — the one opened, or the one saved quietly when
  /// photos or links are added to a new note.
  Map<String, dynamic>? record;
  bool createdHere = false;
  bool get editing => record != null;
  bool get archived => record?['archived_at'] != null;
  bool get canEdit =>
      widget.existing == null ||
      ObjectPermissions.canEdit(
        visibility: widget.existing!['visibility'].toString(),
        createdBy: widget.existing!['created_by'].toString(),
        userId: db.auth.currentUser?.id ?? '',
      );
  @override
  void initState() {
    super.initState();
    record = widget.existing;
    final old = widget.existing;
    title = TextEditingController(
      text: (old?['title'] ?? widget.initialTitle).toString(),
    );
    final raw = old?['rich_delta'];
    quill.Document document;
    if (raw is List) {
      try {
        document = quill.Document.fromJson(
          raw.map((x) => Map<String, dynamic>.from(x as Map)).toList(),
        );
      } catch (_) {
        document = _fromPlain((old?['body'] ?? '').toString());
      }
    } else {
      document = _fromPlain((old?['body'] ?? widget.initialBody).toString());
    }
    editor = quill.QuillController(
      document: document,
      selection: const TextSelection.collapsed(offset: 0),
    );
    editor.readOnly = !canEdit || archived;
    visibility =
        (old?['visibility'] ??
                (!OneSpaceEnv.usesLegacyBackend && widget.spaceId.isEmpty
                    ? 'private'
                    : 'shared'))
            .toString();
    pinned = old?['pinned'] == true;
    if (editing && !canEdit) {
      revocationWatcher = watchObjectShares(
        client: db,
        spaceId: widget.spaceId,
        objectType: 'note',
        onChanged: () async {
          try {
            final result = await db
                .from('notes')
                .select('id')
                .eq('id', widget.existing!['id'])
                .limit(1);
            if (mounted && result.isEmpty) Navigator.of(context).pop();
          } catch (_) {}
        },
      );
    }
  }

  quill.Document _fromPlain(String value) => quill.Document.fromJson([
    {'insert': value.endsWith('\n') ? value : value + '\n'},
  ]);
  @override
  void dispose() {
    revocationWatcher?.cancel();
    title.dispose();
    editor.dispose();
    super.dispose();
  }

  Future<void> save() async {
    if (!canEdit || archived || busy) return;
    final name = title.text.trim();
    final plain = editor.document.toPlainText().trim();
    if (!NoteDraftRules.isValid(title: name, body: plain)) {
      setState(
        () => error = 'Add a title and keep the note within 30,000 characters.',
      );
      return;
    }
    final delta = editor.document.toDelta().toJson();
    // Protect backend from exceptionally large formatted payloads.
    if (delta.toString().length > 120000) {
      setState(
        () => error =
            'This document is too large. Shorten it or split into two notes.',
      );
      return;
    }
    if (!OneSpaceEnv.usesLegacyBackend &&
        visibility == 'shared' &&
        widget.spaceId.isEmpty) {
      setState(
        () => error = tt('Connect with a partner before sharing a note.'),
      );
      return;
    }
    setState(() {
      busy = true;
      error = null;
    });
    final fields = <String, dynamic>{
      'title': name,
      'body': plain,
      'rich_delta': delta,
      'pinned': pinned,
    };
    try {
      if (!editing) {
        await db.from('notes').insert({
          ...fields,
          if (!OneSpaceEnv.usesLegacyBackend && visibility == 'private')
            'private_space_id': db.auth.currentUser!.id
          else
            'space_id': widget.spaceId,
          'visibility': visibility,
          'created_by': db.auth.currentUser!.id,
        });
      } else {
        final old = record!;
        var query = db.from('notes').update(fields).eq('id', old['id']);
        if (OneSpaceEnv.usesLegacyBackend) {
          query = query.eq('space_id', widget.spaceId);
        }
        // Created a moment ago in this editor: photos may have touched it since.
        if (!createdHere) query = query.eq('updated_at', old['updated_at']);
        final result = await query.select('id');
        if (result.isEmpty) {
          if (mounted) {
            setState(
              () => error = 'This note was updated elsewhere. Reopen it to avoid overwriting your partner’s work.',
            );
          }
          return;
        }
      }
      if (mounted) Navigator.of(context).pop();
    } on PostgrestException catch (e) {
      if (mounted) setState(() => error = e.message);
    } catch (_) {
      if (mounted) setState(() => error = 'Could not save your note.');
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  /// R66: photos and links on a new note — save it quietly first.
  Future<void> ensureSaved() async {
    if (record != null || busy) return;
    final name = title.text.trim();
    if (name.isEmpty) {
      setState(() => error = 'Add a title first, then photos and links.');
      return;
    }
    setState(() {
      busy = true;
      error = null;
    });
    try {
      if (!OneSpaceEnv.usesLegacyBackend &&
          visibility == 'shared' &&
          widget.spaceId.isEmpty) {
        if (mounted) {
          setState(
            () => error = tt('Connect with a partner before sharing a note.'),
          );
        }
        return;
      }
      final row = await db
          .from('notes')
          .insert({
            'title': name,
            'body': editor.document.toPlainText().trim(),
            'rich_delta': editor.document.toDelta().toJson(),
            'pinned': pinned,
            if (!OneSpaceEnv.usesLegacyBackend && visibility == 'private')
              'private_space_id': db.auth.currentUser!.id
            else
              'space_id': widget.spaceId,
            'visibility': visibility,
            'created_by': db.auth.currentUser!.id,
          })
          .select('id,updated_at,visibility,created_by,archived_at')
          .single();
      if (mounted) {
        setState(() {
          record = row;
          createdHere = true;
        });
      }
    } on PostgrestException catch (e) {
      if (mounted) setState(() => error = e.message);
    } catch (_) {
      if (mounted) setState(() => error = 'Could not save your note.');
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> archive() async {
    if (!editing || !canEdit || busy) return;
    final old = widget.existing!;
    final archived = old['archived_at'] != null;
    setState(() => busy = true);
    try {
      final result = await db
          .from('notes')
          .update({
            'archived_at': archived
                ? null
                : DateTime.now().toUtc().toIso8601String(),
          })
          .eq('id', old['id'])
          .eq('updated_at', old['updated_at'])
          .select('id');
      if (result.isEmpty) {
        if (mounted) {
          setState(() => error = 'Note changed on another device. Reopen it.');
        }
        return;
      }
      if (mounted) Navigator.pop(context);
    } on PostgrestException catch (e) {
      if (mounted) setState(() => error = e.message);
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final isEditingAllowed = canEdit && !archived;
    return EditorScaffold(
      illustration: Icons.edit_note_outlined,
      title: editing ? tt('Edit note') : tt('Add note'),
      isNew: !editing,
      isChanged: () => changed,
      isComplete: () => isEditingAllowed && title.text.trim().isNotEmpty,
      listenTo: [title, editor],
      saving: busy,
      onSave: save,
      meta: MetaStrip(
        personal: widget.spaceId.isEmpty,
        value: MetaValues(shared: visibility == 'shared'),
        showBelongs: false,
        showDate: false,
        enabled:
            !editing &&
            !busy &&
            (OneSpaceEnv.usesLegacyBackend || widget.spaceId.isNotEmpty),
        onChanged: (v) =>
            setState(() => visibility = v.shared ? 'shared' : 'private'),
        extras: [
          FilterChip(
            avatar: SpaceIcon(
              pinned ? Icons.push_pin : Icons.push_pin_outlined,
              size: 18,
            ),
            showCheckmark: false,
            label: Text(tt(pinned ? 'Pinned' : 'Pin')),
            selected: pinned,
            tooltip: tt('Pin to the top'),
            onSelected: isEditingAllowed
                ? (v) => setState(() => pinned = v)
                : null,
          ),
        ],
      ),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsetsDirectional.fromSTEB(16, 14, 16, 36),
          children: [
            FolioSpread(
              main: [
                FolioSheet(
                  kind: FolioKind.page,
                  padding: const EdgeInsets.all(12),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      if (!isEditingAllowed)
                        Text(
                          tt('Read-only note'),
                          style: TextStyle(fontWeight: FontWeight.bold),
                        ),
                      TextField(
                        controller: title,
                        style: Theme.of(context).textTheme.headlineSmall
                            ?.copyWith(
                              fontFamily: 'Editorial',
                              fontSize: 30,
                              fontWeight: FontWeight.w700,
                            ),
                        minLines: 1,
                        maxLines: 3,
                        textInputAction: TextInputAction.next,
                        maxLength: 120,
                        autofocus: !editing,
                        readOnly: !isEditingAllowed,
                        textCapitalization: TextCapitalization.sentences,
                        decoration: InputDecoration(
                          labelText: tt('Title *'),
                          filled: false,
                          border: const UnderlineInputBorder(),
                          enabledBorder: UnderlineInputBorder(
                            borderSide: BorderSide(
                              color: Theme.of(context)
                                  .colorScheme
                                  .outlineVariant,
                            ),
                          ),
                          focusedBorder: UnderlineInputBorder(
                            borderSide: BorderSide(
                              color: Theme.of(context).colorScheme.primary,
                              width: 2,
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(height: 10),
                      if (isEditingAllowed) ...[
                        // R68: friendly formatting bar (words under every button).
                        NoteFormatBar(controller: editor),
                      ],
                      const SizedBox(height: 8),
                      Container(
                        padding: const EdgeInsets.all(14),
                        decoration: BoxDecoration(
                          color: Theme.of(context).colorScheme.surface,
                          borderRadius: BorderRadius.circular(22),
                          boxShadow: [
                            BoxShadow(
                              color: Theme.of(context).shadowColor
                                  .withValues(alpha: .06),
                              blurRadius: 24,
                              offset: const Offset(0, 6),
                            ),
                          ],
                        ),
                        child: MentionInput.rich(
                          spaceId: isEditingAllowed && visibility == 'shared'
                              ? widget.spaceId
                              : null,
                          controller: editor,
                          document: () => editor.document.toPlainText(),
                          selection: () => editor.selection,
                          replace: (range, insertion) => editor.replaceText(
                            range.start,
                            range.end - range.start,
                            insertion,
                            TextSelection.collapsed(
                              offset: range.start + insertion.length,
                            ),
                          ),
                          child: SizedBox(
                            height: MediaQuery.sizeOf(context).height * .42,
                            child: quill.QuillEditor.basic(
                              controller: editor,
                              config: const quill.QuillEditorConfig(),
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 12),
              ],
              side: [
                // QA: personal notes keep photos in the account's private bucket.
                // Links to other items stay shared-only.
                if (!OneSpaceEnv.usesLegacyBackend &&
                    visibility != 'shared') ...[
                  if (editing) ...[
                    NotePhotosPanel(
                      noteId: record!['id'].toString(),
                      canEdit: isEditingAllowed,
                    ),
                    const SizedBox(height: 12),
                  ] else
                    Wrap(
                      spacing: 8,
                      runSpacing: 6,
                      children: [
                        ActionChip(
                          avatar: const SpaceIcon(
                            Icons.add_photo_alternate_outlined,
                            size: 18,
                          ),
                          label: Text(tt('Add photos')),
                          onPressed: busy ? null : ensureSaved,
                        ),
                      ],
                    ),
                ],
                if (OneSpaceEnv.usesLegacyBackend ||
                    visibility == 'shared') ...[
                  if (editing) ...[
                    NotePhotosPanel(
                      noteId: record!['id'].toString(),
                      canEdit: isEditingAllowed,
                    ),
                    const SizedBox(height: 12),
                    NoteReferencesPanel(
                      noteId: record!['id'].toString(),
                      spaceId: widget.spaceId,
                      noteVisibility: visibility,
                      canEdit: isEditingAllowed,
                    ),
                  ] else
                    Wrap(
                      spacing: 8,
                      runSpacing: 6,
                      children: [
                        ActionChip(
                          avatar: const SpaceIcon(
                            Icons.add_photo_alternate_outlined,
                            size: 18,
                          ),
                          label: Text(tt('Add photos')),
                          onPressed: busy ? null : ensureSaved,
                        ),
                        ActionChip(
                          avatar: const SpaceIcon(Icons.link, size: 18),
                          label: Text(tt('Link an item')),
                          onPressed: busy ? null : ensureSaved,
                        ),
                      ],
                    ),
                ],
                if (error != null)
                  Padding(
                    padding: const EdgeInsets.all(8),
                    child: Text(
                      tt(error!),
                      style: TextStyle(
                        color: Theme.of(context).colorScheme.error,
                      ),
                    ),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
