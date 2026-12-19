import 'package:onespace/theme/space_icon.dart';

import '../remember/folio.dart';
import 'library_surfaces.dart';
import '../../core/item_menu.dart';
import '../../core/editor_scaffold.dart';

import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../l10n/onespace_strings.dart';
import '../../core/current_space_cache.dart';
import '../../core/scoped_stream.dart';
import '../../core/app_env.dart';
import '../../core/record_list_top_actions.dart';
import 'note_draft_rules.dart';
import 'notes_library_rules.dart';
import 'note_photos_panel.dart';
import 'quill_note_editor_screen.dart';
import '../mentions/partner_mention_button.dart';
import '../sharing/object_permissions.dart';
import '../sharing/private_share_button.dart';
import '../sharing/share_grant_watcher.dart';

import 'package:onespace/l10n/phrases.dart';
import 'package:onespace/core/space_members_cache.dart';
import 'package:onespace/core/storage_scopes_cache.dart';

/// Partner-visible and creator-only notes. Live list updates are streamed, while
/// edits use optimistic concurrency to avoid silently overwriting another edit.
class NotesScreen extends StatefulWidget {
  const NotesScreen({super.key, this.initialNoteId});
  final String? initialNoteId;
  @override
  State<NotesScreen> createState() => _NotesScreenState();
}

class _NotesScreenState extends State<NotesScreen> {
  final _client = Supabase.instance.client;
  String? _spaceId;
  Stream<List<Map<String, dynamic>>>? _stream;
  StreamSubscription<List<Map<String, dynamic>>>? _shareWatcher;
  bool _loading = true;
  bool _showArchived = false;
  String _scope = 'all';
  String? _error;
  bool _deepLinkOpened = false;
  final _search = TextEditingController();
  String _query = '';

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _shareWatcher?.cancel();
    _search.dispose();
    super.dispose();
  }

  void _watchGrants(String id) {
    _shareWatcher?.cancel();
    _shareWatcher = watchObjectShares(
      client: _client,
      spaceId: id,
      objectType: 'note',
      onChanged: () {
        if (!mounted || _spaceId != id) return;
        setState(
          () => _stream = OneSpaceEnv.usesLegacyBackend
              ? _client
                    .from('notes')
                    .stream(primaryKey: ['id'])
                    .eq('space_id', id)
                    .order('updated_at', ascending: false)
              : _scopedNotes(),
        );
      },
    );
  }

  String? _memberSpaceId;

  /// D147: only this couple's and this person's notes, not every change.
  Stream<List<Map<String, dynamic>>> _scopedNotes() => scopedTableStream(
    _client,
    'notes',
    memberSpaceId: _memberSpaceId,
    privateSpaceId: _client.auth.currentUser?.id,
    orderBy: 'updated_at',
  );

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final legacy = await CurrentSpaceCache.instance.get();
      String? id = legacy;
      if (!OneSpaceEnv.usesLegacyBackend) {
        final scopes = await StorageScopesCache.get(_client);
        if (scopes is! Map || scopes['private_space_id'] == null) {
          throw StateError('Personal scope unavailable');
        }
        id = scopes['shared_space_id']?.toString();
        _memberSpaceId = scopes['legacy_space_id']?.toString();
      }
      if (!mounted) return;
      setState(() {
        _spaceId = id;
        // In QA, row-level security combines account-owned and current
        // relationship-owned notes into one feed.
        _stream = OneSpaceEnv.usesLegacyBackend
            ? (id == null
                  ? null
                  : _client
                        .from('notes')
                        .stream(primaryKey: ['id'])
                        .eq('space_id', id)
                        .order('updated_at', ascending: false))
            : _scopedNotes();
      });
      if (id != null) _watchGrants(id);
      if ((id != null || !OneSpaceEnv.usesLegacyBackend) &&
          widget.initialNoteId != null &&
          !_deepLinkOpened) {
        _deepLinkOpened = true;
        try {
          var lookup = _client.from('notes').select();
          if (OneSpaceEnv.usesLegacyBackend) {
            lookup = lookup.eq('space_id', id!);
          }
          final found = await lookup.eq('id', widget.initialNoteId!).limit(1);
          if (mounted && found.isNotEmpty) {
            WidgetsBinding.instance.addPostFrameCallback((_) {
              if (mounted) {
                _openEditor(note: found.first);
              }
            });
          }
        } catch (_) {}
      }
    } on PostgrestException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } catch (_) {
      if (mounted) setState(() => _error = tr(context, 'loadFailed'));
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _openEditor({Map<String, dynamic>? note}) async {
    final id = _spaceId;
    if (id == null && OneSpaceEnv.usesLegacyBackend) return;
    await Navigator.of(context).push<void>(
      MaterialPageRoute<void>(
        builder: (_) =>
            QuillNoteEditorScreen(spaceId: id ?? '', existing: note),
      ),
    );
  }

  /// R55: this screen's filter groups (drawn by the shared panel).
  List<FilterGroupSpec> _filterGroups() => [
    FilterGroupSpec(
      id: 'who',
      label: tt('Who can see'),
      options: const {'all': 'All', 'shared': 'Shared', 'private': 'Only me'},
      selected: _scope,
      defaultValue: 'all',
    ),
  ];

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(tt('Notes')),
        actions: [
          RecordListTopActions(
            historyKinds: const ['note'],
            historyTitle: tt('Notes'),
            showHistory: _showArchived,
            onToggleHistory: () =>
                setState(() => _showArchived = !_showArchived),
            groups: _filterGroups(),
            onApply: (v) => setState(() {
              _scope = v['who']!;
            }),
          ),
        ],
        bottom: filterShowingBar(
          _filterGroups(),
          removed: _showArchived,
          onClear: () => setState(() {
            _showArchived = false;
            _scope = 'all';
          }),
        ),
      ),
      floatingActionButton: _spaceId == null && OneSpaceEnv.usesLegacyBackend
          ? null
          : AddFab(label: tt('Add note'), onPressed: () => _openEditor()),
      body: RefreshIndicator(
        onRefresh: _load,
        child: ListView(
          padding: const EdgeInsetsDirectional.fromSTEB(16, 12, 16, 104),
          physics: const AlwaysScrollableScrollPhysics(),
          children: [
            if (_error != null)
              Text(
                tt(_error!),
                style: TextStyle(color: Theme.of(context).colorScheme.error),
              ),
            if (_loading)
              const Padding(
                padding: EdgeInsets.all(36),
                child: Center(child: CircularProgressIndicator()),
              )
            else if (_spaceId == null && OneSpaceEnv.usesLegacyBackend)
              Text(tr(context, 'noSpace'))
            else ...[
              FolioSheet(
                kind: FolioKind.page,
                padding: const EdgeInsetsDirectional.fromSTEB(4, 8, 12, 8),
                child: Row(
                  children: [
                    const FolioMark(FolioKind.page, size: 60),
                    Expanded(
                      child: TextField(
                        controller: _search,
                        onChanged: (value) => setState(() => _query = value),
                        decoration: InputDecoration(
                          labelText: tt('Search notes'),
                          hintText: tt('Titles and note text'),
                          prefixIcon: const SpaceIcon(Icons.search),
                          suffixIcon: _query.isEmpty
                              ? null
                              : IconButton(
                                  tooltip: tt('Clear search'),
                                  icon: const SpaceIcon(Icons.clear),
                                  onPressed: () {
                                    _search.clear();
                                    setState(() => _query = '');
                                  },
                                ),
                          border: const OutlineInputBorder(),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              LibraryFilter(
                options: _filterGroups().first.options,
                value: _scope,
                onChanged: (v) => setState(() => _scope = v),
              ),
              StreamBuilder<List<Map<String, dynamic>>>(
                stream: _stream,
                builder: (context, snapshot) {
                  if (snapshot.hasError) return Text(tr(context, 'loadFailed'));
                  if (!snapshot.hasData) {
                    return const Center(child: CircularProgressIndicator());
                  }
                  final shown = NotesLibraryRules.visible(
                    snapshot.data!,
                    scope: _scope,
                    showArchived: _showArchived,
                    query: _query,
                  );
                  if (shown.isEmpty) {
                    return Padding(
                      padding: const EdgeInsets.all(44),
                      child: Column(
                        children: [
                          const FolioMark(FolioKind.page, size: 112),
                          Text(
                            tr(context, 'noNotes'),
                            textAlign: TextAlign.center,
                          ),
                        ],
                      ),
                    );
                  }
                  return LibraryShelf(
                    minWidth: 225,
                    children: shown.map((note) {
                      final archived = note['archived_at'] != null;
                      final body = note['body'] as String? ?? '';
                      final canEdit = ObjectPermissions.canEdit(
                        visibility: note['visibility'] as String,
                        createdBy: note['created_by'] as String,
                        userId: _client.auth.currentUser!.id,
                      );
                      final canShare =
                          (OneSpaceEnv.usesLegacyBackend ||
                              note['private_space_id'] == null) &&
                          ObjectPermissions.canManagePrivateShare(
                            visibility: note['visibility'] as String,
                            createdBy: note['created_by'] as String,
                            userId: _client.auth.currentUser!.id,
                          );
                      return NotePaper(
                        key: ValueKey(note['id']),
                        title: note['title'] as String,
                        body: body,
                        pinned: note['pinned'] == true,
                        updated: DateTime.tryParse(
                          (note['updated_at'] ?? '').toString(),
                        ),
                        scope: [
                          tr(context, note['visibility'] as String),
                          if (archived) tr(context, 'archived'),
                          if (!canEdit) tr(context, 'viewOnly'),
                        ].join(' · '),
                        menu: ItemMenu(
                          kind: 'note',
                          recordId: note['id'].toString(),
                          title: note['title']?.toString(),
                          onOpen: () => _openEditor(note: note),
                          openLabel: canEdit ? 'Edit' : 'Open',
                          table: canEdit ? 'notes' : null,
                          removed: archived,
                          onChanged: _load,
                        ),
                        onTap: () => _openEditor(note: note),
                        share: canShare
                            ? PrivateShareButton(
                                objectType: 'note',
                                objectId: note['id'] as String,
                              )
                            : null,
                      );
                    }).toList(),
                  );
                },
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class NoteEditorScreen extends StatefulWidget {
  const NoteEditorScreen({super.key, required this.spaceId, this.existing});
  final String spaceId;
  final Map<String, dynamic>? existing;

  @override
  State<NoteEditorScreen> createState() => _NoteEditorScreenState();
}

class _NoteEditorScreenState extends State<NoteEditorScreen> {
  final _client = Supabase.instance.client;
  late final TextEditingController _title;
  late final TextEditingController _body;
  late String _visibility;
  late bool _pinned;
  bool _busy = false;
  bool _preview = false;
  String? _error;
  String? _noteMention;
  int _noteMentionStart = -1;
  String? _partnerFullName;
  StreamSubscription<List<Map<String, dynamic>>>? _revocationWatcher;

  bool get _editing => widget.existing != null;
  bool get _canEdit =>
      widget.existing == null ||
      ObjectPermissions.canEdit(
        visibility: widget.existing!['visibility'] as String,
        createdBy: widget.existing!['created_by'] as String,
        userId: _client.auth.currentUser!.id,
      );
  bool get _archived => widget.existing?['archived_at'] != null;

  @override
  void initState() {
    super.initState();
    _title = TextEditingController(
      text: widget.existing?['title'] as String? ?? '',
    );
    _body = TextEditingController(
      text: widget.existing?['body'] as String? ?? '',
    );
    _visibility = widget.existing?['visibility'] as String? ?? 'shared';
    _pinned = widget.existing?['pinned'] == true;
    _resolvePartner();
    if (_editing && !_canEdit) {
      _revocationWatcher = watchObjectShares(
        client: _client,
        spaceId: widget.spaceId,
        objectType: 'note',
        onChanged: _validateViewingPermission,
      );
    }
  }

  Future<void> _validateViewingPermission() async {
    final id = widget.existing?['id'] as String?;
    if (id == null) return;
    try {
      final visible = await _client
          .from('notes')
          .select('id')
          .eq('id', id)
          .limit(1);
      if (mounted && visible.isEmpty) {
        Navigator.of(context).pop();
      }
    } catch (_) {
      // A network failure should not automatically close a note.
    }
  }

  @override
  void dispose() {
    _revocationWatcher?.cancel();
    _title.dispose();
    _body.dispose();
    super.dispose();
  }

  void _insertFormatting(
    String before, {
    String after = '',
    String placeholder = 'text',
  }) {
    if (!_canEdit || _busy || _archived) {
      return;
    }
    final selection = _body.selection;
    final start = selection.isValid ? selection.start : _body.text.length;
    final end = selection.isValid ? selection.end : _body.text.length;
    final selected = start == end
        ? placeholder
        : _body.text.substring(start, end);
    final replacement = '$before$selected$after';
    _body.value = TextEditingValue(
      text: _body.text.replaceRange(start, end, replacement),
      selection: TextSelection.collapsed(offset: start + replacement.length),
    );
  }

  Future<void> _resolvePartner() async {
    final me = _client.auth.currentUser?.id;
    if (me == null) return;
    final cached = CurrentSpaceCache.instance.memberNamesFor(widget.spaceId);
    final existing = cached?.entries
        .where((e) => e.key != me)
        .map((e) => e.value)
        .firstOrNull;
    if (existing != null) {
      if (mounted) setState(() => _partnerFullName = existing);
      return;
    }
    try {
      final members = await SpaceMembersCache.of(_client, widget.spaceId);
      final partner = members.where((r) => r['user_id'] != me).firstOrNull;
      if (partner == null) return;
      final profile = await _client
          .from('profiles')
          .select('display_name')
          .eq('id', partner['user_id'].toString())
          .single();
      if (mounted) {
        setState(() => _partnerFullName = profile['display_name']?.toString());
      }
    } catch (_) {}
  }

  void _onNoteText(String text) {
    if (_visibility != 'shared' || _partnerFullName == null) return;
    final caret = _body.selection.isValid
        ? _body.selection.baseOffset
        : text.length;
    final before = text.substring(0, caret.clamp(0, text.length));
    final hit = RegExp(r'(^|\s)@([^\s@]*)$').firstMatch(before);
    final partial = hit?.group(2) ?? '';
    final show =
        hit != null &&
        _partnerFullName!.toLowerCase().startsWith(partial.toLowerCase());
    setState(() {
      _noteMention = show ? _partnerFullName : null;
      _noteMentionStart = show ? caret - partial.length - 1 : -1;
    });
  }

  void _acceptNoteMention() {
    final name = _noteMention;
    if (name == null || _noteMentionStart < 0) return;
    final caret = _body.selection.isValid
        ? _body.selection.baseOffset
        : _body.text.length;
    final end = caret.clamp(_noteMentionStart, _body.text.length);
    final insertion = '@' + name + ' ';
    _body.value = TextEditingValue(
      text: _body.text.replaceRange(_noteMentionStart, end, insertion),
      selection: TextSelection.collapsed(
        offset: _noteMentionStart + insertion.length,
      ),
    );
    setState(() {
      _noteMention = null;
      _noteMentionStart = -1;
    });
  }

  Widget _formattingToolbar() => SingleChildScrollView(
    scrollDirection: Axis.horizontal,
    child: Row(
      children: [
        TextButton.icon(
          onPressed: () => _insertFormatting('## ', placeholder: tt('Heading')),
          icon: const SpaceIcon(Icons.title),
          label: Text(tt('Heading')),
        ),
        IconButton(
          tooltip: tt('Heading (compact)'),
          icon: const SpaceIcon(Icons.title),
          onPressed: () => _insertFormatting('## ', placeholder: tt('Heading')),
        ),
        TextButton.icon(
          onPressed: () => _insertFormatting('**', after: '**'),
          icon: const SpaceIcon(Icons.format_bold),
          label: Text(tt('Bold')),
        ),
        IconButton(
          tooltip: tt('Bold (compact)'),
          icon: const SpaceIcon(Icons.format_bold),
          onPressed: () => _insertFormatting('**', after: '**'),
        ),
        IconButton(
          tooltip: tt('Italic'),
          icon: const SpaceIcon(Icons.format_italic),
          onPressed: () => _insertFormatting('*', after: '*'),
        ),
        TextButton.icon(
          onPressed: () =>
              _insertFormatting('- [ ] ', placeholder: tt('To-do')),
          icon: const SpaceIcon(Icons.check_box_outlined),
          label: Text(tt('Checklist')),
        ),
        IconButton(
          tooltip: tt('Checklist (compact)'),
          icon: const SpaceIcon(Icons.check_box_outlined),
          onPressed: () =>
              _insertFormatting('- [ ] ', placeholder: tt('To-do')),
        ),
        IconButton(
          tooltip: tt('Bullets'),
          icon: const SpaceIcon(Icons.format_list_bulleted),
          onPressed: () =>
              _insertFormatting('- ', placeholder: tt('List item')),
        ),
        IconButton(
          tooltip: tt('Numbers'),
          icon: const SpaceIcon(Icons.format_list_numbered),
          onPressed: () =>
              _insertFormatting('1. ', placeholder: tt('List item')),
        ),
        IconButton(
          tooltip: tt('Link'),
          icon: const SpaceIcon(Icons.link),
          onPressed: () => _insertFormatting(
            '[',
            after: '](https://)',
            placeholder: tt('Link name'),
          ),
        ),
      ],
    ),
  );

  Widget _previewRow(String line, int index) {
    final heading = line.startsWith('# ');
    final subheading = line.startsWith('## ');
    final task = line.startsWith('- [ ] ') || line.startsWith('- [x] ');
    final done = line.startsWith('- [x] ');
    final content = heading
        ? line.substring(2)
        : subheading
        ? line.substring(3)
        : task
        ? line.substring(6)
        : line;
    final style = heading
        ? Theme.of(context).textTheme.titleLarge
        : subheading
        ? Theme.of(context).textTheme.titleMedium
        : Theme.of(context).textTheme.bodyMedium;
    final spans = <TextSpan>[];
    final matcher = RegExp(r'(\*\*[^*]+\*\*|\*[^*]+\*)');
    var position = 0;
    for (final match in matcher.allMatches(content)) {
      if (match.start > position) {
        spans.add(TextSpan(text: content.substring(position, match.start)));
      }
      final raw = match.group(0)!;
      if (raw.startsWith('**')) {
        spans.add(
          TextSpan(
            text: raw.substring(2, raw.length - 2),
            style: const TextStyle(fontWeight: FontWeight.bold),
          ),
        );
      } else {
        spans.add(
          TextSpan(
            text: raw.substring(1, raw.length - 1),
            style: const TextStyle(fontStyle: FontStyle.italic),
          ),
        );
      }
      position = match.end;
    }
    if (position < content.length) {
      spans.add(TextSpan(text: content.substring(position)));
    }
    final preview = Text.rich(TextSpan(style: style, children: spans));
    if (!task) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 4),
        child: preview,
      );
    }
    return CheckboxListTile(
      contentPadding: EdgeInsets.zero,
      controlAffinity: ListTileControlAffinity.leading,
      value: done,
      onChanged: !_canEdit || _busy
          ? null
          : (value) {
              final lines = _body.text.split('\n');
              if (index >= lines.length) {
                return;
              }
              lines[index] = lines[index].replaceFirst(
                RegExp(r'^- \[[ x]\] '),
                value == true ? '- [x] ' : '- [ ] ',
              );
              setState(() => _body.text = lines.join('\n'));
            },
      title: DefaultTextStyle.merge(
        style: TextStyle(
          decoration: done ? TextDecoration.lineThrough : null,
          color: done ? Theme.of(context).colorScheme.outline : null,
        ),
        child: preview,
      ),
    );
  }

  Future<void> _save() async {
    if (!_canEdit) return;
    final title = _title.text.trim();
    final body = _body.text.trim();
    if (!NoteDraftRules.isValid(title: title, body: body)) {
      setState(() => _error = tr(context, 'noteValidation'));
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final fields = <String, dynamic>{
        'title': title,
        'body': body,
        'pinned': _pinned,
      };
      if (!_editing) {
        await _client.from('notes').insert({
          ...fields,
          'space_id': widget.spaceId,
          'created_by': _client.auth.currentUser!.id,
          'visibility': _visibility,
        });
      } else {
        final existing = widget.existing!;
        final matches = await _client
            .from('notes')
            .update(fields)
            .eq('id', existing['id'] as String)
            .eq('space_id', widget.spaceId)
            .eq('updated_at', existing['updated_at'] as String)
            .select('id');
        if (matches.isEmpty) {
          if (mounted) {
            setState(() => _error = tr(context, 'noteConflict'));
          }
          return;
        }
      }
      if (mounted) Navigator.of(context).pop();
    } on PostgrestException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } catch (_) {
      if (mounted) setState(() => _error = tr(context, 'saveFailed'));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _archiveOrRestore() async {
    if (!_editing || !_canEdit) return;
    final restoring = _archived;
    if (!restoring) {
      final proceed = await showDialog<bool>(
        context: context,
        builder: (dialogContext) => AlertDialog(
          scrollable: true,
          title: Text(tr(context, 'archiveNote')),
          content: Text(tr(context, 'archiveExplanation')),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext, false),
              child: Text(tr(context, 'cancel')),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(dialogContext, true),
              child: Text(tr(context, 'archive')),
            ),
          ],
        ),
      );
      if (proceed != true) return;
    }
    setState(() => _busy = true);
    try {
      final matches = await _client
          .from('notes')
          .update({
            'archived_at': restoring
                ? null
                : DateTime.now().toUtc().toIso8601String(),
          })
          .eq('id', widget.existing!['id'] as String)
          .eq('space_id', widget.spaceId)
          .eq('updated_at', widget.existing!['updated_at'] as String)
          .select('id');
      if (matches.isEmpty) {
        if (mounted) setState(() => _error = tr(context, 'noteConflict'));
        return;
      }
      if (mounted) Navigator.of(context).pop();
    } on PostgrestException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } catch (_) {
      if (mounted) setState(() => _error = tr(context, 'saveFailed'));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(tr(context, _editing ? 'editNote' : 'newNote')),
      ),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(20),
          children: [
            if (!_canEdit)
              Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: Text(tr(context, 'viewOnly')),
              ),
            if (_archived)
              Text(
                tr(context, 'archived'),
                style: const TextStyle(fontWeight: FontWeight.bold),
              ),
            FolioSpread(
              main: [
                FolioSection(
                  kind: FolioKind.page,
                  children: [
                    TextField(
                      controller: _title,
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
                      readOnly: !_canEdit,
                      textCapitalization: TextCapitalization.sentences,
                      decoration: InputDecoration(
                        labelText: tr(context, 'noteTitle'),
                        filled: false,
                        border: const UnderlineInputBorder(),
                        enabledBorder: UnderlineInputBorder(
                          borderSide: BorderSide(
                            color: Theme.of(context).colorScheme.outlineVariant,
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
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            tt('Content'),
                            style: Theme.of(context).textTheme.titleSmall,
                          ),
                        ),
                        TextButton.icon(
                          onPressed: () => setState(() => _preview = !_preview),
                          icon: SpaceIcon(
                            _preview
                                ? Icons.edit_outlined
                                : Icons.visibility_outlined,
                          ),
                          label: Text(
                            tt(_preview ? tt('Edit') : tt('Preview')),
                          ),
                        ),
                      ],
                    ),
                    if (!_preview && _canEdit) _formattingToolbar(),
                    if (_preview)
                      Card(
                        elevation: 0,
                        child: Padding(
                          padding: const EdgeInsets.all(12),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              for (final line in _body.text.split('\n').indexed)
                                _previewRow(line.$2, line.$1),
                            ],
                          ),
                        ),
                      )
                    else
                      TextField(
                        controller: _body,
                        onChanged: _onNoteText,
                        readOnly: !_canEdit,
                        maxLength: 30000,
                        maxLines: 18,
                        minLines: 7,
                        textCapitalization: TextCapitalization.sentences,
                        decoration: InputDecoration(
                          labelText: tr(context, 'noteBody'),
                          hintText: tt(
                            'Write your thoughts. Select text then tap a formatting action above.',
                          ),
                          border: const OutlineInputBorder(),
                          alignLabelWithHint: true,
                        ),
                      ),
                    PartnerMentionButton(
                      spaceId: widget.spaceId,
                      controller: _body,
                      enabled: _canEdit && _visibility == 'shared',
                    ),
                    if (_noteMention != null)
                      Align(
                        alignment: AlignmentDirectional.centerStart,
                        child: ActionChip(
                          avatar: const SpaceIcon(
                            Icons.alternate_email,
                            size: 17,
                          ),
                          label: Text(tt(_noteMention!)),
                          onPressed: _acceptNoteMention,
                        ),
                      ),
                  ],
                ),
              ],
              side: [
                if (_editing) ...[
                  NotePhotosPanel(
                    noteId: widget.existing!['id'].toString(),
                    canEdit: _canEdit && !_archived,
                  ),
                  const SizedBox(height: 10),
                ] else
                  Card(
                    child: Padding(
                      padding: const EdgeInsets.all(12),
                      child: Row(
                        children: [
                          const SpaceIcon(Icons.add_photo_alternate_outlined),
                          const SizedBox(width: 9),
                          Expanded(
                            child: Text(
                              tt('Save this note to attach pictures securely.'),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                const SizedBox(height: 10),
                FolioSection(
                  kind: FolioKind.people,
                  title: tr(context, 'visibility'),
                  children: [
                    Wrap(
                      spacing: 8,
                      children: ['shared', 'private']
                          .map(
                            (scope) => ChoiceChip(
                              selected: _visibility == scope,
                              label: Text(tr(context, scope)),
                              onSelected: _busy || _editing
                                  ? null
                                  : (_) => setState(() => _visibility = scope),
                            ),
                          )
                          .toList(),
                    ),
                    const SizedBox(height: 5),
                    Text(
                      tr(
                        context,
                        _editing ? 'privacyAlreadyFixed' : 'privacyFixed',
                      ),
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                    SwitchListTile(
                      contentPadding: EdgeInsets.zero,
                      title: Text(tr(context, 'pinNote')),
                      value: _pinned,
                      onChanged: _busy || !_canEdit
                          ? null
                          : (value) => setState(() => _pinned = value),
                    ),
                  ],
                ),
                if (_error != null)
                  Text(
                    tt(_error!),
                    style: TextStyle(
                      color: Theme.of(context).colorScheme.error,
                    ),
                  ),
                const SizedBox(height: 12),
                if (_canEdit)
                  FilledButton.icon(
                    onPressed: _busy || _archived ? null : _save,
                    icon: const SpaceIcon(Icons.save_outlined),
                    label: Text(tr(context, 'saveNote')),
                  ),
                if (_editing && _canEdit) ...[
                  const SizedBox(height: 14),
                  OutlinedButton(
                    onPressed: _busy ? null : _archiveOrRestore,
                    child: Text(tr(context, _archived ? 'restore' : 'archive')),
                  ),
                ],
                const SizedBox(height: 12),
                Text(
                  tr(context, 'notesEditingInfo'),
                  style: Theme.of(context).textTheme.bodySmall,
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
