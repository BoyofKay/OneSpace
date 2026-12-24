import 'dart:async';

import 'package:flutter/foundation.dart' show defaultTargetPlatform, kIsWeb;

import 'dart:typed_data';

import 'saved_file_picker.dart';
import 'share_intake_rules.dart';
import 'shared_file_screen.dart';
import '../../core/saved_reads.dart';
import '../../core/editor_scaffold.dart';
import '../notes/library_surfaces.dart';

import 'package:onespace/theme/space_design.dart';

import '../remember/folio.dart';

import 'package:onespace/theme/space_icon.dart';
import 'package:onespace/features/coordinate/plan_palette.dart';

import '../../core/item_menu.dart';

import 'package:material_ui/material_ui.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/collection_history_screen.dart';
import '../../core/current_space_cache.dart';
import '../../core/app_env.dart';
import '../../core/record_list_top_actions.dart';
import 'share_intake_screen.dart';
import 'share_suggestions.dart';

import 'package:onespace/l10n/phrases.dart';
import 'package:onespace/core/storage_scopes_cache.dart';

/// R52 (spec 4.3): "Items to sort", the tray for things saved quickly from
/// other apps. Private to the person who saved it unless switched to Shared.
/// Each item: Sort (destination picker with suggestions), Remove, Change log.
/// Nothing is removed automatically; old items get a gentle label.
class ItemsToSortScreen extends StatefulWidget {
  const ItemsToSortScreen({super.key});
  @override
  State<ItemsToSortScreen> createState() => _ItemsToSortScreenState();
}

class _ItemsToSortScreenState extends State<ItemsToSortScreen> {
  final db = Supabase.instance.client;
  bool loading = true, showRemoved = false;
  String? error, spaceId;
  bool personalReady = false;
  List<Map<String, dynamic>> items = const [];

  @override
  void initState() {
    super.initState();
    unawaited(SavedReads.open(_load));
  }

  bool? _shown;

  Future<void> _load() async {
    if (mounted) {
      setState(() {
        // Another list (removed or not) starts empty; a refresh does not.
        if (_shown != showRemoved) {
          loading = true;
          items = const [];
        }
        error = null;
      });
    }
    try {
      var id = await CurrentSpaceCache.instance.get();
      var personal = false;
      if (!OneSpaceEnv.usesLegacyBackend) {
        final scopes = await StorageScopesCache.get(db);
        if (scopes is! Map ||
            scopes['private_space_id']?.toString() != db.auth.currentUser?.id) {
          throw StateError('Personal inbox scope unavailable');
        }
        id = scopes['shared_space_id']?.toString();
        personal = true;
      }
      if (id == null && !personal) {
        if (mounted) {
          setState(() {
            loading = false;
            items = const [];
            _shown = null;
            error = 'Connect a shared space first.';
          });
        }
        return;
      }
      var query = OneSpaceEnv.usesLegacyBackend
          ? db
                .from('items_to_sort')
                .select(
                  'id,created_by,title,link,note,visibility,archived_at,created_at,file_path,file_bucket_id,file_name,file_mime',
                )
                .eq('space_id', id!)
          : db
                .from('items_to_sort')
                .select(
                  'id,private_space_id,created_by,title,link,note,visibility,archived_at,created_at,file_path,file_bucket_id,file_name,file_mime',
                );
      query = query.isFilter('sorted_at', null);
      query = showRemoved
          ? query.not('archived_at', 'is', null)
          : query.isFilter('archived_at', null);
      final rows = await query.order('created_at', ascending: false).limit(200);
      if (!mounted) return;
      setState(() {
        spaceId = id;
        personalReady = personal;
        items = List<Map<String, dynamic>>.from(rows);
        _shown = showRemoved;
        loading = false;
      });
    } catch (_) {
      if (SavedReads.showing) return;
      if (mounted) {
        setState(() {
          loading = false;
          error = 'Items to sort are unavailable right now.';
        });
      }
    }
  }

  Future<void> _update(
    Map<String, dynamic> item,
    Map<String, dynamic> change,
    String done,
  ) async {
    try {
      await db
          .from('items_to_sort')
          .update(change)
          .eq('id', item['id'].toString());
      if (!mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(tt(done))));
      await _load();
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(tt('Could not save the change. Try again.'))),
        );
      }
    }
  }

  Future<void> _sort(Map<String, dynamic> item) async {
    await Navigator.of(context).push<void>(
      MaterialPageRoute<void>(
        builder: (_) => ShareIntakeScreen(trayItem: item),
      ),
    );
    if (mounted) await _load();
  }

  String _bucket(Map<String, dynamic> item) => OneSpaceEnv.usesLegacyBackend
      ? 'onespace-share-in'
      : (item['file_bucket_id']?.toString() ?? 'onespace-share-in');

  Future<void> _previewFile(
    Map<String, dynamic> item, {
    Future<Uint8List>? preview,
  }) async {
    final isImage = item['file_mime']?.toString().startsWith('image/') == true;
    final name = item['file_name']?.toString() ?? '';
    final photo = isImage
        ? preview ??
              db.storage
                  .from(_bucket(item))
                  .download(item['file_path'].toString())
        : null;
    await Navigator.of(context).push<void>(
      MaterialPageRoute(
        builder: (page) => folioPage(
          appBar: folioBar(
            page,
            title: Text(isImage ? tt('Photo') : 'PDF'),
            subtitle: name,
            art: isImage ? 'photo' : 'documents',
          ),
          body: ListView(
            padding: const EdgeInsets.all(20),
            children: [
              if (photo != null)
                FutureBuilder<Uint8List>(
                  future: photo,
                  builder: (context, snap) {
                    final bytes = snap.data;
                    if (bytes != null) {
                      return ClipRRect(
                        borderRadius: BorderRadius.circular(20),
                        child: Image.memory(
                          bytes,
                          cacheWidth: 1024,
                          errorBuilder: (_, _, _) =>
                              const SpaceArt('photo', width: 90),
                        ),
                      );
                    }
                    return Center(
                      child: snap.hasError
                          ? const SpaceArt('photo', width: 90)
                          : const CircularProgressIndicator(),
                    );
                  },
                )
              else
                const Center(child: SpaceArt('documents', width: 122)),
              const SizedBox(height: 16),
              Text(
                item['title']?.toString() ?? name,
                style: SpaceDesign.of(page).title(24),
              ),
              const SizedBox(height: 12),
              Text(
                item['visibility'] == 'shared' ? tt('Shared') : tt('Only me'),
              ),
              if ((item['note']?.toString() ?? '').isNotEmpty)
                SelectableText(item['note'].toString()),
              const SizedBox(height: 24),
              FilledButton.icon(
                icon: const SpaceIcon(Icons.open_in_new_rounded),
                label: Text(
                  OneSpacePhrases.arabic ? 'فتح على الهاتف' : 'Open on phone',
                ),
                onPressed: () => _openFile(item),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _itemMenu(
    BuildContext page,
    Map<String, dynamic> item, {
    bool details = false,
  }) => PopupMenuButton<String>(
    icon: const SpaceIcon(Icons.more_horiz),
    tooltip: tt('More'),
    onSelected: (choice) {
      if (details && choice != 'log') Navigator.of(page).pop();
      switch (choice) {
        case 'share':
          _update(item, {
            'visibility': 'shared',
          }, 'Now visible to both of you.');
        case 'private':
          _update(item, {'visibility': 'private'}, 'Now only you can see it.');
        case 'remove':
          _update(item, {
            'archived_at': DateTime.now().toUtc().toIso8601String(),
          }, 'Removed. Restore it from the filter panel.');
        case 'restore':
          _update(item, {'archived_at': null}, 'Restored.');
        case 'sort':
          _sort(item);
        case 'log':
          openChangeLog(
            page,
            kind: 'sort_item',
            recordId: item['id'].toString(),
            recordTitle: item['title']?.toString(),
          );
      }
    },
    itemBuilder: (_) => [
      if (OneSpaceEnv.usesLegacyBackend &&
          item['created_by'] == db.auth.currentUser?.id)
        item['visibility'] == 'shared'
            ? iconMenuItem('private', MenuIcons.private, 'Make it only mine')
            : iconMenuItem('share', MenuIcons.share, 'Share with my partner'),
      if (item['archived_at'] == null)
        iconMenuItem('sort', Icons.drive_file_move_outlined, 'Sort'),
      const PopupMenuDivider(),
      if (item['archived_at'] == null)
        iconMenuItem('remove', MenuIcons.remove, 'Remove')
      else
        iconMenuItem('restore', MenuIcons.restore, 'Restore'),
      iconMenuItem('log', MenuIcons.changeLog, 'Change log'),
    ],
  );

  Future<void> _details(Map<String, dynamic> item) async {
    final link = item['link']?.toString() ?? '';
    final note = item['note']?.toString() ?? '';
    final removed = item['archived_at'] != null;
    final isPhoto =
        item['file_path'] != null &&
        item['file_mime']?.toString().startsWith('image/') == true;
    Future<Uint8List>? preview;
    final confirmed = await Navigator.of(context).push<bool>(
      MaterialPageRoute(
        builder: (page) => folioPage(
          appBar: folioBar(
            page,
            title: Text(tt('Saved item')),
            actions: [_itemMenu(page, item, details: true)],
            subtitle: tt(_age(item['created_at'])),
            art: 'inbox',
          ),
          body: ListView(
            padding: const EdgeInsets.all(20),
            children: [
              Text(
                item['visibility'] == 'shared' ? tt('Shared') : tt('Only me'),
                style: TextStyle(color: SpaceDesign.of(page).sub),
              ),
              const SizedBox(height: 10),
              Text(
                item['title']?.toString() ?? tt('Saved item'),
                style: SpaceDesign.of(page).title(26),
              ),
              const SizedBox(height: 14),
              if (item['file_path'] != null)
                FolioSheet(
                  kind: FolioKind.inbox,
                  onTap: () => _previewFile(item, preview: preview),
                  child: Column(
                    children: [
                      if (isPhoto)
                        FutureBuilder<Uint8List>(
                          future: preview ??= db.storage
                              .from(_bucket(item))
                              .download(item['file_path'].toString()),
                          builder: (_, snapshot) {
                            final bytes = snapshot.data;
                            if (bytes == null) {
                              return snapshot.hasError
                                  ? const SizedBox.shrink()
                                  : const LinearProgressIndicator();
                            }
                            return Padding(
                              padding: const EdgeInsets.only(bottom: 12),
                              child: ClipRRect(
                                borderRadius: BorderRadius.circular(14),
                                child: Image.memory(
                                  bytes,
                                  fit: BoxFit.cover,
                                  height: 196,
                                  width: double.infinity,
                                  cacheWidth: 1024,
                                  errorBuilder: (_, _, _) =>
                                      const SizedBox.shrink(),
                                ),
                              ),
                            );
                          },
                        ),
                      Row(
                        children: [
                          SpaceArt(
                            item['file_mime'] == 'application/pdf'
                                ? 'documents'
                                : 'photo',
                            width: 60,
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Text(
                              item['file_name']?.toString() ?? tt('Saved item'),
                            ),
                          ),
                          const SpaceIcon(Icons.chevron_right),
                        ],
                      ),
                    ],
                  ),
                ),
              if (ShareIntakeRules.isWebLink(link))
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: const SpaceIcon(Icons.link),
                  title: Text(link),
                  subtitle: Text(tt('Open link')),
                  trailing: const SpaceIcon(Icons.open_in_new_rounded),
                  onTap: () async {
                    try {
                      if (await launchUrl(
                        Uri.parse(link.trim()),
                        mode: LaunchMode.externalApplication,
                      )) {
                        return;
                      }
                    } catch (_) {
                      /* The user may have no browser installed. */
                    }
                    if (page.mounted) {
                      ScaffoldMessenger.of(page).showSnackBar(
                        SnackBar(content: Text(tt('Could not open the link.'))),
                      );
                    }
                  },
                )
              else if (link.isNotEmpty)
                SelectableText(link),
              if (note.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 14),
                  child: SelectableText(note),
                ),
              const SizedBox(height: 20),
              FilledButton.icon(
                icon: SpaceIcon(
                  removed ? Icons.restore : Icons.drive_file_move_outlined,
                ),
                label: Text(removed ? tt('Restore') : tt('Sort item')),
                onPressed: () => Navigator.of(page).pop(true),
              ),
            ],
          ),
        ),
      ),
    );
    if (!mounted || confirmed != true) return;
    if (removed) {
      await _update(item, {'archived_at': null}, 'Restored.');
    } else {
      await _sort(item);
    }
  }

  // Reuse Android's document picker, then use the same validated, private-by-
  // default intake path as an incoming share. No files use the trip bucket.
  Future<void> _pickFile() async {
    try {
      final value = await pickSavedFile();
      if (!mounted || value == null) return;
      final saved = await Navigator.of(context).push<bool>(
        MaterialPageRoute<bool>(
          builder: (_) => SharedFileScreen(spaceId: spaceId ?? '', file: value),
        ),
      );
      if (mounted && saved == true) await _load();
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              OneSpacePhrases.arabic
                  ? 'اختر ملف PDF أو صورة JPEG أو PNG أو WebP بحجم لا يتجاوز ١٠ ميجابايت.'
                  : 'Choose a PDF, JPEG, PNG or WebP up to 10 MB.',
            ),
          ),
        );
      }
    }
  }

  /// R55: open an attached photo/PDF through a short-lived signed link.
  Future<void> _openFile(Map<String, dynamic> item) async {
    try {
      final selectedBucket = _bucket(item);
      final url = await db.storage
          .from(selectedBucket)
          .createSignedUrl(item['file_path'].toString(), 300);
      final ok = await launchUrl(
        Uri.parse(url),
        mode: LaunchMode.externalApplication,
      );
      if (!ok && mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(tt('No app could open this file.'))),
        );
      }
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(tt('Could not open the file. Please retry.'))),
        );
      }
    }
  }

  Future<void> _add() async {
    await Navigator.of(context).push<void>(
      MaterialPageRoute<void>(builder: (_) => const ShareIntakeScreen()),
    );
    if (mounted) await _load();
  }

  final search = TextEditingController();
  @override
  void dispose() {
    search.dispose();
    super.dispose();
  }

  bool _matches(Map<String, dynamic> item) {
    final q = search.text.trim().toLowerCase();
    if (q.isEmpty) return true;
    return [
      item['title'],
      item['note'],
      item['link'],
      item['file_name'],
    ].map((v) => v?.toString().toLowerCase() ?? '').join(' ').contains(q);
  }

  String _age(Object? raw) {
    final at = DateTime.tryParse(raw?.toString() ?? '')?.toLocal();
    if (at == null) return '';
    final days = DateTime.now().difference(at).inDays;
    return days == 0
        ? 'Saved today'
        : days == 1
        ? 'Saved yesterday'
        : 'Saved $days days ago';
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return folioPage(
      appBar: folioBar(
        context,
        art: 'inbox',
        title: Text(tt('Items to sort')),
        subtitle: loading || _shown != showRemoved
            ? null
            : showRemoved
            ? tt('Removed')
            : OneSpacePhrases.arabic
            ? 'عدد العناصر: ${MaterialLocalizations.of(context).formatDecimal(items.where(_matches).length)}'
            : (items.where(_matches).length == 1
                  ? '1 saved item'
                  : '${items.where(_matches).length} saved items'),

        actions: [
          RecordListTopActions(
            showHistory: showRemoved,
            onToggleHistory: () {
              setState(() => showRemoved = !showRemoved);
              _load();
            },
            historyKinds: const ['sort_item'],
            historyTitle: tt('Items to sort'),
          ),
        ],
      ),
      floatingActionButton: loading || _shown != showRemoved
          ? null
          : !kIsWeb && defaultTargetPlatform == TargetPlatform.android
          ? AddFabMenu(
              label: tt('Save to OneSpace'),
              options: [
                AddFabOption(
                  OneSpacePhrases.arabic ? 'رابط أو نص' : 'Link or text',
                  Icons.link,
                  _add,
                  art: 'notes',
                ),
                AddFabOption(
                  OneSpacePhrases.arabic ? 'صورة أو ملف PDF' : 'Photo or PDF',
                  Icons.image_outlined,
                  _pickFile,
                  art: 'documents',
                ),
              ],
            )
          : AddFab(
              heroTag: 'add-sort-item',
              label: tt('Add item'),
              onPressed: _add,
            ),
      body: RefreshIndicator(
        onRefresh: _load,
        child: ListView(
          padding: const EdgeInsetsDirectional.fromSTEB(12, 4, 12, 96),
          children: [
            LibrarySearch(
              controller: search,
              label: tt('Search items to sort'),
              onChanged: (_) => setState(() {}),
            ),
            if (showRemoved)
              FilterShowingLine(
                labels: const ['Removed'],
                onClear: () {
                  setState(() => showRemoved = false);
                  _load();
                },
              ),
            if (error != null) PlanNotice(message: tt(error!), onRetry: _load),
            if (loading)
              const Padding(
                padding: EdgeInsets.all(32),
                child: Center(child: CircularProgressIndicator()),
              )
            else if (error != null && _shown != showRemoved)
              const SizedBox.shrink()
            else if (items.isEmpty)
              Padding(
                padding: const EdgeInsets.all(28),
                child: Text(
                  tt(
                    showRemoved
                        ? 'Nothing removed.'
                        : 'Nothing to sort. Share a link, a note or a product from any app '
                              'and choose "Save to Items to sort".',
                  ),
                  textAlign: TextAlign.center,
                  style: theme.textTheme.bodyMedium,
                ),
              )
            else if (!items.any(_matches))
              Padding(
                padding: const EdgeInsets.all(24),
                child: Text(
                  tt('No matching items found.'),
                  textAlign: TextAlign.center,
                ),
              )
            else
              for (final item in items.where(_matches))
                Card(
                  elevation: 0,
                  color: SpaceDesign.of(context).soft,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(20),
                  ),
                  margin: const EdgeInsets.only(bottom: 12),
                  clipBehavior: Clip.antiAlias,
                  child: InkWell(
                    onTap: () => _details(item),
                    child: Padding(
                      padding: const EdgeInsetsDirectional.fromSTEB(
                        14,
                        10,
                        4,
                        8,
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              SpaceArt(
                                item['file_path'] != null
                                    ? (item['file_mime'] == 'application/pdf'
                                          ? 'documents'
                                          : 'photo')
                                    : (item['link']?.toString() ?? '')
                                          .isNotEmpty
                                    ? 'book'
                                    : 'notes',
                                width: 48,
                              ),
                              const SizedBox(width: 12),
                              Expanded(
                                child: Text(
                                  tt(item['title']?.toString() ?? 'Saved item'),
                                  style: theme.textTheme.titleMedium?.copyWith(
                                    fontFamily: OneSpacePhrases.arabic
                                        ? null
                                        : 'Editorial',
                                    fontSize: 21,
                                  ),
                                  maxLines: 2,
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                              _itemMenu(context, item),
                            ],
                          ),
                          if ((item['link']?.toString() ?? '').isNotEmpty)
                            Text(
                              tt(item['link'].toString()),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: theme.textTheme.bodySmall?.copyWith(
                                color: theme.colorScheme.primary,
                              ),
                            ),
                          if (item['file_path'] != null)
                            Padding(
                              padding: const EdgeInsets.only(top: 4),
                              child: ActionChip(
                                avatar: SpaceIcon(
                                  item['file_mime'] == 'application/pdf'
                                      ? Icons.picture_as_pdf_outlined
                                      : Icons.image_outlined,
                                  size: 18,
                                ),
                                label: Text(
                                  tt(
                                    item['file_name']?.toString() ??
                                        (item['file_mime'] == 'application/pdf'
                                            ? 'PDF'
                                            : 'Photo'),
                                  ),
                                  overflow: TextOverflow.ellipsis,
                                ),
                                onPressed: () => _previewFile(item),
                              ),
                            ),
                          if ((item['note']?.toString() ?? '').isNotEmpty)
                            Padding(
                              padding: const EdgeInsets.only(top: 2),
                              child: Text(
                                tt(item['note'].toString()),
                                maxLines: 3,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                          const SizedBox(height: 6),
                          Row(
                            children: [
                              SpaceIcon(
                                item['visibility'] == 'shared'
                                    ? Icons.people_outline
                                    : Icons.lock_outline,
                                size: 16,
                                color: theme.colorScheme.onSurfaceVariant,
                              ),
                              const SizedBox(width: 4),
                              Expanded(
                                child: Text(
                                  tt(
                                    [
                                      item['visibility'] == 'shared'
                                          ? 'Shared'
                                          : 'Only me',
                                      _age(item['created_at']),
                                      if (ShareSuggestions.isStale(
                                        DateTime.tryParse(
                                              item['created_at']?.toString() ??
                                                  '',
                                            ) ??
                                            DateTime.now(),
                                        DateTime.now(),
                                      ))
                                        'still want this?',
                                    ].join(' · '),
                                  ),
                                  style: theme.textTheme.bodySmall,
                                ),
                              ),
                              if (item['archived_at'] == null)
                                TextButton(
                                  onPressed: () => _sort(item),
                                  child: Text(tt('Sort')),
                                ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
          ],
        ),
      ),
    );
  }
}
