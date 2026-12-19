import 'package:onespace/theme/space_icon.dart';
import 'package:onespace/features/coordinate/plan_palette.dart';
import 'package:onespace/theme/scene.dart';

import '../profile/account_surfaces.dart';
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
    _load();
  }

  Future<void> _load() async {
    if (mounted) {
      setState(() {
        loading = true;
        error = null;
        items = const [];
        spaceId = null;
        personalReady = false;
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
        loading = false;
      });
    } catch (_) {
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

  /// R55: open an attached photo/PDF through a short-lived signed link.
  Future<void> _openFile(Map<String, dynamic> item) async {
    try {
      final selectedBucket = OneSpaceEnv.usesLegacyBackend
          ? 'onespace-share-in'
          : (item['file_bucket_id']?.toString() ?? 'onespace-share-in');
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

  String query = '';
  bool _matches(Map<String, dynamic> item) {
    final q = query.trim().toLowerCase();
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
    final me = db.auth.currentUser?.id;
    return Scaffold(
      appBar: AppBar(
        title: Text(tt('Library')),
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
      floatingActionButton: FloatingActionButton.extended(
        heroTag: 'add-sort-item',
        onPressed: _add,
        icon: const SpaceIcon(Icons.add),
        label: Text(tt('Add item')),
      ),
      body: RefreshIndicator(
        onRefresh: _load,
        child: ListView(
          padding: const EdgeInsetsDirectional.fromSTEB(12, 4, 12, 96),
          children: [
            SceneHeader(
              title: tt('Items to sort'),
              icon: Icons.inbox_outlined,
              detail: loading || error != null
                  ? null
                  : showRemoved
                  ? tt('Removed')
                  : OneSpacePhrases.arabic
                  ? 'عدد العناصر: ${MaterialLocalizations.of(context).formatDecimal(items.where(_matches).length)}'
                  : (items.where(_matches).length == 1
                        ? '1 saved item'
                        : '${items.where(_matches).length} saved items'),
            ),
            const SizedBox(height: 14),
            TextField(
              onChanged: (v) => setState(() => query = v),
              decoration: InputDecoration(
                prefixIcon: SpaceIcon(Icons.search),
                labelText: tt('Search items to sort'),
              ),
            ),
            const SizedBox(height: 10),
            if (showRemoved)
              FilterShowingLine(
                labels: const ['Removed'],
                onClear: () {
                  setState(() => showRemoved = false);
                  _load();
                },
              ),
            if (loading)
              const Padding(
                padding: EdgeInsets.all(32),
                child: Center(child: CircularProgressIndicator()),
              )
            else if (error != null)
              PlanNotice(message: tt(error!), onRetry: _load)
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
                  color:
                      (item['visibility'] == 'shared'
                              ? theme.colorScheme.secondary
                              : theme.colorScheme.primary)
                          .withValues(alpha: .08),

                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(23),
                  ),
                  margin: const EdgeInsets.only(bottom: 12),
                  child: Padding(
                    padding: const EdgeInsetsDirectional.fromSTEB(14, 10, 4, 8),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            AccountGlyph(
                              item['visibility'] == 'shared'
                                  ? Icons.people_outline
                                  : Icons.lock_outline,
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
                            PopupMenuButton<String>(
                              tooltip: tt('More'),
                              onSelected: (choice) {
                                switch (choice) {
                                  case 'share':
                                    _update(item, {
                                      'visibility': 'shared',
                                    }, 'Now visible to both of you.');
                                  case 'private':
                                    _update(item, {
                                      'visibility': 'private',
                                    }, 'Now only you can see it.');
                                  case 'remove':
                                    _update(
                                      item,
                                      {
                                        'archived_at': DateTime.now()
                                            .toUtc()
                                            .toIso8601String(),
                                      },
                                      'Removed. Restore it from the filter panel.',
                                    );
                                  case 'restore':
                                    _update(item, {
                                      'archived_at': null,
                                    }, 'Restored.');
                                  case 'sort':
                                    _sort(item);
                                  case 'log':
                                    openChangeLog(
                                      context,
                                      kind: 'sort_item',
                                      recordId: item['id'].toString(),
                                      recordTitle: item['title']?.toString(),
                                    );
                                }
                              },
                              itemBuilder: (_) => [
                                if (OneSpaceEnv.usesLegacyBackend &&
                                    item['created_by'] == me)
                                  item['visibility'] == 'shared'
                                      ? iconMenuItem(
                                          'private',
                                          MenuIcons.private,
                                          'Make it only mine',
                                        )
                                      : iconMenuItem(
                                          'share',
                                          MenuIcons.share,
                                          'Share with my partner',
                                        ),
                                if (item['archived_at'] == null)
                                  iconMenuItem(
                                    'sort',
                                    Icons.drive_file_move_outlined,
                                    'Sort',
                                  ),
                                const PopupMenuDivider(),
                                if (item['archived_at'] == null)
                                  iconMenuItem(
                                    'remove',
                                    MenuIcons.remove,
                                    'Remove',
                                  )
                                else
                                  iconMenuItem(
                                    'restore',
                                    MenuIcons.restore,
                                    'Restore',
                                  ),
                                iconMenuItem(
                                  'log',
                                  MenuIcons.changeLog,
                                  'Change log',
                                ),
                              ],
                            ),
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
                              onPressed: () => _openFile(item),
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
                              FilledButton.tonal(
                                onPressed: () => _sort(item),
                                child: Text(tt('Sort')),
                              ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ),
          ],
        ),
      ),
    );
  }
}
