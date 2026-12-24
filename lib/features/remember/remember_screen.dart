import 'package:onespace/theme/space_design.dart';
import 'package:onespace/theme/motion.dart';
import 'package:onespace/theme/space_icon.dart';

import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:onespace/l10n/phrases.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../core/saved_reads.dart';
import '../../core/account_content_scope.dart';
import '../../core/current_space_cache.dart';
import '../hubs/feature_tiles.dart';
import '../contacts/contact_cards_screen.dart';
import '../counters/counters_screen.dart';
import '../hubs/experience.dart';
import '../memories/memories_screen.dart';
import '../memories/memory_cover.dart';
import '../notes/notes_screen.dart';
import '../places/places_screen.dart';
import '../share_in/items_to_sort_screen.dart';
import '../sharing/share_grant_watcher.dart';

String _copy(String en, String ar) => OneSpacePhrases.arabic ? ar : en;

enum LibraryView { all, photos, notes, places }

/// Only a short excerpt is retained while Library is visible. Image references
/// are protected object paths, never permanent public URLs.
class LibraryEntry {
  const LibraryEntry({
    required this.kind,
    required this.id,
    required this.title,
    required this.date,
    this.excerpt = '',
    this.path,
    this.otherPath,
    this.private = false,
  });
  final LibraryView kind;
  final String id, title, excerpt;
  final String? path, otherPath;
  final DateTime date;
  final bool private;

  Widget destination() => switch (kind) {
    LibraryView.notes => NotesScreen(initialNoteId: id),
    LibraryView.places => PlacesScreen(initialId: id),
    LibraryView.photos ||
    LibraryView.all => MemoriesScreen(initialMemoryId: id),
  };
}

class RememberScreen extends StatefulWidget {
  const RememberScreen({
    super.key,
    required this.active,
    required this.refreshToken,
    required this.onOpen,
  });
  final bool active;
  final int refreshToken;
  final ValueChanged<Widget> onOpen;
  @override
  State<RememberScreen> createState() => _RememberScreenState();
}

class _RememberScreenState extends State<RememberScreen>
    with WidgetsBindingObserver {
  int _generation = 0;
  bool _private = false, _loading = false, _failed = false;
  List<LibraryEntry> _entries = const [];
  final _grants = <StreamSubscription>[];
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _pairing = PairingWatch(_startOver);
    if (widget.active) unawaited(SavedReads.open(_load));
  }

  @override
  void didUpdateWidget(covariant RememberScreen old) {
    super.didUpdateWidget(old);
    if (old.active != widget.active ||
        old.refreshToken != widget.refreshToken) {
      _reset();
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _reset();
  }

  late final PairingWatch _pairing;

  /// Closes what a load started; the entries on screen stay (D232).
  void _stop() {
    ++_generation;
    for (final sub in _grants) {
      unawaited(sub.cancel());
    }
    _grants.clear();
    _failed = false;
    _loading = false;
  }

  void _clear() {
    _stop();
    _entries = const [];
  }

  /// A partner joined or left: nothing of before may stay on screen.
  void _startOver() {
    if (!mounted) return;
    setState(_clear);
    if (widget.active) _load();
  }

  void _reset() {
    if (!mounted) return;
    if (widget.active) {
      _load();
    } else {
      setState(_stop);
    }
  }

  @override
  void dispose() {
    _pairing.dispose();
    WidgetsBinding.instance.removeObserver(this);
    _clear();
    super.dispose();
  }

  Future<void> _load() async {
    if (!mounted || !widget.active) return;
    setState(() {
      _stop();
      _loading = _entries.isEmpty;
    });
    final token = _generation;
    final db = Supabase.instance.client;
    final uid = db.auth.currentUser?.id;
    bool valid() =>
        mounted &&
        widget.active &&
        token == _generation &&
        uid != null &&
        uid == db.auth.currentUser?.id;
    try {
      final space = await CurrentSpaceCache.instance.get();
      if (!valid()) return;
      final scope = await AccountContentScope.load(db, legacySpaceId: space);
      if (!valid()) return;
      if (!scope.accountOwned && space == null) throw StateError('No space');
      if (space != null && !SavedReads.showing) {
        for (final type in ['note', 'memory']) {
          _grants.add(
            watchObjectShares(
              client: db,
              spaceId: space,
              objectType: type,
              onChanged: () {
                if (valid()) _reset();
              },
            ),
          );
        }
      }
      var incomplete = false;
      final missing = <LibraryView>{};
      Future<List<Map<String, dynamic>>> latest(
        String table,
        String fields,
        LibraryView kind,
      ) async {
        try {
          var query = db
              .from(table)
              .select('id,visibility,updated_at,$fields')
              .isFilter('archived_at', null);
          if (!scope.accountOwned) query = query.eq('space_id', space!);
          if (_private) {
            query = query.eq('visibility', 'private').eq('created_by', uid!);
          }
          return await query
              .order('updated_at', ascending: false)
              .limit(8)
              .timeout(const Duration(seconds: 12));
        } catch (_) {
          incomplete = true;
          missing.add(kind);
          return [];
        }
      }

      final groups = await Future.wait([
        latest('notes', 'title,body', LibraryView.notes),
        latest('memories', 'title,memory_type', LibraryView.photos),
        latest('places', 'name,city,country', LibraryView.places),
      ]);
      if (!valid() || (SavedReads.showing && incomplete)) return;
      final covers = <String, MemoryCover?>{};
      var coversMissing = false;
      if (groups[1].isNotEmpty) {
        try {
          final images = await db
              .from('memory_photos')
              .select('memory_id,object_path,created_by,display_order')
              .inFilter('memory_id', groups[1].map((e) => e['id']).toList())
              .isFilter('archived_at', null)
              .order('display_order')
              .timeout(const Duration(seconds: 10));
          for (final memory in groups[1]) {
            covers[memory['id'].toString()] = memoryCover(
              memory: memory,
              photos: images,
              viewer: uid!,
            );
          }
        } catch (_) {
          incomplete = coversMissing = true;
        }
      }
      if (!valid()) return;
      final before = {
        if (coversMissing)
          for (final entry in _entries)
            if (entry.kind == LibraryView.photos) entry.id: entry,
      };
      final result = <LibraryEntry>[
        // What could not be refreshed stays as it was.
        for (final entry in _entries)
          if (missing.contains(entry.kind)) entry,
      ];
      for (final (i, rows) in groups.indexed) {
        for (final row in rows) {
          final date = DateTime.tryParse(row['updated_at']?.toString() ?? '');
          if (date == null || row['id'] is! String) continue;
          final id = row['id'] as String;
          final excerpt = i == 0
              ? (row['body'] ?? '')
                    .toString()
                    .trim()
                    .characters
                    .take(110)
                    .toString()
              : i == 2
              ? [
                  row['city'],
                  row['country'],
                ].whereType<String>().where((s) => s.isNotEmpty).join(', ')
              : '';
          result.add(
            LibraryEntry(
              kind: [
                LibraryView.notes,
                LibraryView.photos,
                LibraryView.places,
              ][i],
              id: id,
              title: (row['name'] ?? row['title'] ?? '').toString(),
              date: date.toLocal(),
              excerpt: excerpt,
              path: i == 1 ? covers[id]?.path ?? before[id]?.path : null,
              otherPath: i == 1
                  ? covers[id]?.otherPath ?? before[id]?.otherPath
                  : null,
              private: row['visibility'] == 'private',
            ),
          );
        }
      }
      result.sort((a, b) => b.date.compareTo(a.date));
      setState(() {
        _entries = result;
        _loading = false;
        _failed = incomplete && !SavedReads.showing;
      });
    } catch (_) {
      if (SavedReads.showing) return;
      if (valid()) {
        setState(() {
          _loading = false;
          _failed = true;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) => LibraryJournal(
    entries: _entries,
    loading: _loading,
    failed: _failed,
    onlyMine: _private,
    onRefresh: _load,
    onPrivate: () {
      // The other list must not stay on screen under the new choice.
      setState(() {
        _private = !_private;
        _clear();
      });
      unawaited(SavedReads.open(_load));
    },
    onOpen: widget.onOpen,
  );
}

/// The same presentation is used by signed-in Library and fixture rendering.
class LibraryJournal extends StatefulWidget {
  const LibraryJournal({
    super.key,
    required this.entries,
    required this.onOpen,
    required this.onRefresh,
    required this.onPrivate,
    this.onlyMine = false,
    this.loading = false,
    this.failed = false,
  });
  final List<LibraryEntry> entries;
  final ValueChanged<Widget> onOpen;
  final Future<void> Function() onRefresh;
  final VoidCallback onPrivate;
  final bool onlyMine, loading, failed;
  @override
  State<LibraryJournal> createState() => _LibraryJournalState();
}

class _LibraryJournalState extends State<LibraryJournal> {
  LibraryView view = LibraryView.all;
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final filtered = widget.entries
        .where(
          (e) =>
              view == LibraryView.all ||
              (view == e.kind &&
                  (view != LibraryView.photos || e.path != null)),
        )
        .toList();
    // Keep the latest photo in its chronological position. A separate
    // featured cover previously displayed it twice in the Photos filter.
    final rows = filtered.take(6).toList();
    final tabTitles = [
      tt('All'),
      _copy('Photos', 'الصور'),
      tt('Notes'),
      _copy('Places', 'الأماكن'),
    ];
    final design = SpaceDesign.of(context);
    final lead = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [_Collections(onOpen: widget.onOpen)],
    );
    final recent = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // This filter only scopes the recent entries, never the full
        // collections or a destination opened from those collections.
        Row(
          children: [
            Expanded(child: HubHeading(_copy('Recently saved', 'حُفظ مؤخرًا'))),
            IconButton(
              color: widget.onlyMine ? design.link : design.sub,
              iconSize: 21,
              isSelected: widget.onlyMine,
              tooltip: widget.onlyMine
                  ? _copy('Show all recent items', 'عرض كل العناصر الأخيرة')
                  : _copy('Only my private items', 'عناصري الخاصة فقط'),
              icon: const SpaceIcon(Icons.lock_outline_rounded),
              selectedIcon: const SpaceIcon(Icons.lock_rounded),
              onPressed: widget.onPrivate,
            ),
          ],
        ),
        if (widget.onlyMine)
          Text(
            _copy('Showing your private items', 'عرض عناصرك الخاصة'),
            style: theme.textTheme.labelLarge,
          ),
        Wrap(
          spacing: 8,
          runSpacing: 2,
          children: [
            for (final item in LibraryView.values)
              ChoiceChip(
                selected: item == view,
                showCheckmark: false,
                label: Builder(
                  builder: (context) => AnimatedContainer(
                    duration: SpaceMotion.still(context)
                        ? Duration.zero
                        : SpaceMotion.tap,
                    padding: const EdgeInsets.symmetric(vertical: 7),
                    decoration: BoxDecoration(
                      border: Border(
                        bottom: BorderSide(
                          color: item == view
                              ? design.link
                              : Colors.transparent,
                          width: 3,
                        ),
                      ),
                    ),
                    child: RichText(
                      textScaler: MediaQuery.textScalerOf(context),
                      text: TextSpan(
                        text: tabTitles[item.index],
                        style: theme.textTheme.labelLarge?.copyWith(
                          fontSize: 15,
                          letterSpacing: -.1,
                          color: item == view ? design.link : design.sub,
                          fontWeight: item == view
                              ? FontWeight.w700
                              : FontWeight.w400,
                        ),
                      ),
                    ),
                  ),
                ),
                elevation: 0,
                selectedColor: Colors.transparent,
                backgroundColor: Colors.transparent,
                side: BorderSide.none,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(8),
                ),
                labelPadding: const EdgeInsets.symmetric(horizontal: 3),
                padding: const EdgeInsets.symmetric(horizontal: 1),
                onSelected: (_) => setState(() => view = item),
              ),
          ],
        ),
        const SizedBox(height: 10),
        if (widget.loading)
          const Center(
            child: SizedBox.square(
              dimension: 20,
              child: CircularProgressIndicator(strokeWidth: 2),
            ),
          ),
        if (widget.failed)
          TextButton.icon(
            onPressed: widget.onRefresh,
            icon: const SpaceIcon(Icons.refresh),
            label: Text(tt('Could not load the preview.')),
          ),
        if (rows.isNotEmpty)
          ...rows.map(
            (entry) => _Record(
              entry: entry,
              onTap: () => widget.onOpen(entry.destination()),
            ),
          )
        else if (!widget.loading && !widget.failed)
          Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: Text(
              _copy('Nothing saved here yet.', 'لم تحفظ شيئًا هنا بعد.'),
            ),
          ),
      ],
    );
    return SpacePaper(
      'library',
      child: RefreshIndicator(
        onRefresh: widget.onRefresh,
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsetsDirectional.fromSTEB(18, 8, 18, 22),
          children: [
            HubHeader(tt('Library'), onOpen: widget.onOpen),
            const SizedBox(height: 14),
            HomePanes(lead: lead, support: recent),
          ],
        ),
      ),
    );
  }
}

class _Record extends StatelessWidget {
  const _Record({required this.entry, required this.onTap});
  final LibraryEntry entry;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final design = SpaceDesign.of(context);
    final loc = MaterialLocalizations.of(context);
    final (art, kind) = switch (entry.kind) {
      LibraryView.notes => ('notes', tt('Note')),
      LibraryView.places => ('places', tt('Place')),
      LibraryView.photos || LibraryView.all => ('memories', tt('Memory')),
    };
    final hasPhoto = entry.kind == LibraryView.photos && entry.path != null;
    final date = entry.date.year == DateTime.now().year
        ? loc.formatMediumDate(entry.date)
        : loc.formatShortDate(entry.date);
    final title = entry.title.trim().isNotEmpty
        ? entry.title
        : entry.excerpt.trim().isNotEmpty
        ? entry.excerpt
        : kind;
    return Semantics(
      button: true,
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: BorderRadius.circular(14),
          onTap: onTap,
          child: Container(
            constraints: const BoxConstraints(minHeight: 78),
            padding: const EdgeInsets.symmetric(vertical: 8),
            child: Row(
              children: [
                if (hasPhoto)
                  IgnorePointer(
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(12),
                      child: SizedBox(
                        width: entry.otherPath == null ? 50 : 70,
                        height: 50,
                        child: MemoryCoverPhoto(
                          path: entry.path!,
                          otherPath: entry.otherPath,
                          thumbnail: true,
                          height: 50,
                        ),
                      ),
                    ),
                  )
                else
                  SpaceArt(art, width: 49),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        title,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: design.ink,
                          fontWeight: FontWeight.w700,
                          fontSize: 17,
                          height: 1.25,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Row(
                        children: [
                          if (entry.private) ...[
                            SpaceIcon(
                              Icons.lock_outline_rounded,
                              size: 15,
                              color: design.sub,
                              semanticLabel: tt('Only me'),
                            ),
                            const SizedBox(width: 4),
                          ],
                          Flexible(
                            child: Text(
                              '$kind · $date',
                              style: TextStyle(color: design.sub, fontSize: 14),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                SpaceIcon(Icons.chevron_right, size: 19, color: design.sub),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _Collections extends StatelessWidget {
  const _Collections({required this.onOpen});
  final ValueChanged<Widget> onOpen;
  @override
  Widget build(BuildContext context) {
    final routes = [
      (tt('Memories'), 'memories', 'blue', const MemoriesScreen()),
      (tt('Notes'), 'notes', 'amber', const NotesScreen()),
      (tt('Our places'), 'places', 'jade', const PlacesScreen()),
      (tt('Contact cards'), 'contacts', 'rose', const ContactCardsScreen()),
      (tt('Counters'), 'counters', 'blue', const CountersScreen()),
      (tt('Items to sort'), 'inbox', 'amber', const ItemsToSortScreen()),
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        HubHeading(tt('Collections')),
        const SizedBox(height: 12),
        HubTiles(
          layout: HubLayout.library,
          items: [
            for (final (title, art, tone, page) in routes)
              (title: title, art: art, tone: tone, open: () => onOpen(page)),
          ],
        ),
      ],
    );
  }
}
