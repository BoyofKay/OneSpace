import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:onespace/l10n/phrases.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../core/account_content_scope.dart';
import '../../core/current_space_cache.dart';
import '../contacts/contact_cards_screen.dart';
import '../counters/counters_screen.dart';
import '../hubs/experience.dart';
import '../memories/memories_screen.dart';
import '../memories/memory_view_screen.dart';
import '../notes/notes_screen.dart';
import '../places/places_screen.dart';
import '../quick_add/quick_add_sheet.dart';
import '../search/global_search_screen.dart';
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
    this.private = false,
  });
  final LibraryView kind;
  final String id, title, excerpt;
  final String? path;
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
    required this.onAdd,
  });
  final bool active;
  final int refreshToken;
  final ValueChanged<Widget> onOpen;
  final ValueChanged<QuickAddKind> onAdd;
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
    CurrentSpaceCache.paired.addListener(_reset);
    if (widget.active) _load();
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

  void _clear() {
    ++_generation;
    for (final sub in _grants) {
      unawaited(sub.cancel());
    }
    _grants.clear();
    _entries = const [];
    _failed = false;
    _loading = false;
  }

  void _reset() {
    if (!mounted) return;
    setState(_clear);
    if (widget.active) _load();
  }

  @override
  void dispose() {
    CurrentSpaceCache.paired.removeListener(_reset);
    WidgetsBinding.instance.removeObserver(this);
    _clear();
    super.dispose();
  }

  Future<void> _load() async {
    if (!mounted || !widget.active) return;
    setState(() {
      _clear();
      _loading = true;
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
      if (space != null) {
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
      Future<List<Map<String, dynamic>>> latest(
        String table,
        String fields,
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
          return [];
        }
      }

      final groups = await Future.wait([
        latest('notes', 'title,body'),
        latest('memories', 'title'),
        latest('places', 'name,city,country'),
      ]);
      if (!valid()) return;
      final covers = <String, String>{};
      if (groups[1].isNotEmpty) {
        try {
          final images = await db
              .from('memory_photos')
              .select('memory_id,object_path')
              .inFilter('memory_id', groups[1].map((e) => e['id']).toList())
              .isFilter('archived_at', null)
              .order('display_order')
              .limit(32)
              .timeout(const Duration(seconds: 10));
          for (final image in images) {
            final path = image['object_path']?.toString() ?? '';
            if (path.isNotEmpty) {
              covers.putIfAbsent(image['memory_id'].toString(), () => path);
            }
          }
        } catch (_) {
          incomplete = true;
        }
      }
      if (!valid()) return;
      final result = <LibraryEntry>[];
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
              path: covers[id],
              private: row['visibility'] == 'private',
            ),
          );
        }
      }
      result.sort((a, b) => b.date.compareTo(a.date));
      setState(() {
        _entries = result;
        _loading = false;
        _failed = incomplete;
      });
    } catch (_) {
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
      setState(() => _private = !_private);
      _reset();
    },
    onOpen: widget.onOpen,
    onAdd: widget.onAdd,
  );
}

/// The same presentation is used by signed-in Library and fixture rendering.
class LibraryJournal extends StatefulWidget {
  const LibraryJournal({
    super.key,
    required this.entries,
    required this.onOpen,
    required this.onAdd,
    required this.onRefresh,
    required this.onPrivate,
    this.onlyMine = false,
    this.loading = false,
    this.failed = false,
  });
  final List<LibraryEntry> entries;
  final ValueChanged<Widget> onOpen;
  final ValueChanged<QuickAddKind> onAdd;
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
    final c = theme.colorScheme;
    final filtered = widget.entries
        .where(
          (e) =>
              view == LibraryView.all ||
              (view == e.kind &&
                  (view != LibraryView.photos || e.path != null)),
        )
        .toList();
    final hero = filtered.where((e) => e.path != null).firstOrNull;
    final rows = filtered.where((e) => e != hero).take(6).toList();
    final tabTitles = [
      tt('All'),
      _copy('Photos', 'الصور'),
      tt('Notes'),
      _copy('Places', 'الأماكن'),
    ];
    final large = MediaQuery.textScalerOf(context).scale(16) > 20;
    final heading = Row(
      children: [
        Expanded(
          child: Semantics(
            header: true,
            child: Text(
              tt('Library'),
              style: TextStyle(
                fontFamily: 'Editorial',
                fontSize: large ? 32 : 50,
                height: 1.15,
                letterSpacing: OneSpacePhrases.arabic ? 0 : -1.6,
                fontWeight: FontWeight.w700,
                color: c.onSurface,
              ),
            ),
          ),
        ),
        IconButton.outlined(
          tooltip: tt('Search our space'),
          icon: const Icon(Icons.search_rounded),
          onPressed: () => widget.onOpen(const GlobalSearchScreen()),
        ),
        const SizedBox(width: 8),
        IconButton.outlined(
          isSelected: widget.onlyMine,
          tooltip: _copy('Only my private items', 'عناصري الخاصة فقط'),
          icon: const Icon(Icons.lock_outline_rounded),
          selectedIcon: const Icon(Icons.lock_rounded),
          onPressed: widget.onPrivate,
        ),
      ],
    );
    final tabs = DefaultTabController(
      length: 4,
      child: TabBar(
        onTap: (i) => setState(() => view = LibraryView.values[i]),
        isScrollable: large,
        tabAlignment: large ? TabAlignment.start : TabAlignment.fill,
        labelPadding: EdgeInsets.symmetric(horizontal: large ? 12 : 2),
        labelStyle: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
        unselectedLabelStyle: const TextStyle(
          fontSize: 16,
          fontWeight: FontWeight.w400,
        ),
        unselectedLabelColor: c.onSurface,
        indicatorSize: TabBarIndicatorSize.tab,
        indicatorColor: c.primary,
        indicatorWeight: 3,
        dividerColor: c.outlineVariant,
        tabs: [
          for (final title in tabTitles)
            Tab(
              child: Builder(
                builder: (context) => RichText(
                  text: TextSpan(
                    text: title,
                    style: DefaultTextStyle.of(context).style,
                  ),
                ),
              ),
            ),
        ],
      ),
    );
    final lead = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        heading,
        const SizedBox(height: 5),
        tabs,
        const SizedBox(height: 14),
        if (widget.onlyMine)
          Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: Text(
              _copy('Showing your private items', 'عرض عناصرك الخاصة'),
              style: theme.textTheme.labelLarge,
            ),
          ),
        if (widget.loading) const LinearProgressIndicator(),
        if (view == LibraryView.all || view == LibraryView.photos)
          _Cover(
            entry: hero,
            onTap: () => hero == null
                ? widget.onAdd(QuickAddKind.memory)
                : widget.onOpen(hero.destination()),
          ),
        if (widget.failed)
          TextButton.icon(
            onPressed: widget.onRefresh,
            icon: const Icon(Icons.refresh),
            label: Text(tt('Could not load the preview.')),
          ),
      ],
    );
    final recent = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (rows.isNotEmpty) ...[
          Semantics(
            header: true,
            child: Text(
              _copy('Recently saved', 'حُفظ مؤخرًا'),
              style: TextStyle(
                fontFamily: 'Editorial',
                fontSize: 28,
                height: 1.1,
                fontWeight: FontWeight.w600,
                color: c.onSurface,
              ),
            ),
          ),
          const SizedBox(height: 12),
          LayoutBuilder(
            builder: (context, box) {
              final single = large || box.maxWidth < 305;
              return Column(
                children: [
                  for (int i = 0; i < rows.length; i += single ? 1 : 2)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 8),
                      child: IntrinsicHeight(
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            for (
                              int j = 0;
                              j < (single ? 1 : 2) && i + j < rows.length;
                              j++
                            ) ...[
                              if (j > 0) const SizedBox(width: 8),
                              Expanded(
                                flex: i % 4 == 0
                                    ? (j == 0 ? 46 : 54)
                                    : (j == 0 ? 56 : 44),
                                child: _Record(
                                  entry: rows[i + j],
                                  height: i % 4 == 0 ? 148 : 119,
                                  onTap: () =>
                                      widget.onOpen(rows[i + j].destination()),
                                ),
                              ),
                            ],
                          ],
                        ),
                      ),
                    ),
                ],
              );
            },
          ),
        ] else if (!widget.loading &&
            !widget.failed &&
            hero == null &&
            view != LibraryView.all)
          Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: Text(
              _copy('Nothing saved here yet.', 'لم تحفظ شيئًا هنا بعد.'),
            ),
          ),
        _Collections(onOpen: widget.onOpen),
      ],
    );
    return RefreshIndicator(
      onRefresh: widget.onRefresh,
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsetsDirectional.fromSTEB(16, 16, 16, 110),
        children: [HomePanes(lead: lead, support: recent)],
      ),
    );
  }
}

class _Cover extends StatelessWidget {
  const _Cover({required this.entry, required this.onTap});
  final LibraryEntry? entry;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) {
    final e = entry;
    return LayoutBuilder(
      builder: (context, box) {
        final height = (box.maxWidth * .62).clamp(175.0, 340.0);
        return Semantics(
          button: true,
          child: Material(
            color: const Color(0xff40302d),
            borderRadius: BorderRadius.circular(14),
            clipBehavior: Clip.antiAlias,
            child: Stack(
              children: [
                Positioned.fill(
                  child: e?.path == null
                      ? Image.asset(
                          'assets/editorial/cairo.jpg',
                          fit: BoxFit.cover,
                          excludeFromSemantics: true,
                          errorBuilder: (_, _, _) => const SizedBox.shrink(),
                        )
                      : IgnorePointer(
                          child: SignedMemoryPhoto(
                            key: ValueKey(e!.path),
                            path: e.path!,
                            height: height,
                          ),
                        ),
                ),
                Positioned.fill(
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                        colors: [
                          Colors.transparent,
                          Colors.black.withValues(alpha: .72),
                        ],
                        stops: const [.33, 1],
                      ),
                    ),
                  ),
                ),
                ConstrainedBox(
                  constraints: BoxConstraints(minHeight: height),
                  child: Padding(
                    padding: const EdgeInsets.all(18),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisAlignment: MainAxisAlignment.end,
                      children: [
                        Text(
                          e?.title ?? _copy('Your memories', 'ذكرياتك'),
                          style: const TextStyle(
                            fontFamily: 'Editorial',
                            color: Colors.white,
                            fontSize: 31,
                            height: 1.1,
                            fontWeight: FontWeight.w600,
                          ),
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                        ),
                        const SizedBox(height: 4),
                        Text(
                          e == null
                              ? _copy('Add a story', 'أضف قصة')
                              : MaterialLocalizations.of(context)
                                    .formatMediumDate(e.date),
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 15,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                Positioned.fill(
                  child: Material(
                    type: MaterialType.transparency,
                    child: InkWell(onTap: onTap),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}

class _Record extends StatelessWidget {
  const _Record({
    required this.entry,
    required this.height,
    required this.onTap,
  });
  final LibraryEntry entry;
  final double height;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) {
    final c = Theme.of(context).colorScheme;
    final photo = entry.path != null;
    final note = entry.kind == LibraryView.notes;
    final dark = Theme.of(context).brightness == Brightness.dark;
    final text = photo ? Colors.white : c.onSurface;
    return Semantics(
      button: true,
      child: Material(
        clipBehavior: Clip.antiAlias,
        borderRadius: BorderRadius.circular(12),
        color: note
            ? (dark ? const Color(0xff403325) : const Color(0xffffedd8))
            : c.surfaceContainerHigh,
        child: Stack(
          children: [
            if (photo) ...[
              Positioned.fill(
                child: IgnorePointer(
                  child: SignedMemoryPhoto(
                    key: ValueKey(entry.path),
                    path: entry.path!,
                    height: height,
                  ),
                ),
              ),
              const Positioned.fill(
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      colors: [Colors.transparent, Color(0xcc130c12)],
                      stops: [.4, 1],
                    ),
                  ),
                ),
              ),
            ],
            Container(
              width: double.infinity,
              constraints: BoxConstraints(minHeight: height),
              padding: const EdgeInsets.all(12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisAlignment: photo
                    ? MainAxisAlignment.end
                    : MainAxisAlignment.start,
                children: [
                  if (!photo) ...[
                    if (!note)
                      Icon(
                        entry.kind == LibraryView.places
                            ? Icons.place_rounded
                            : Icons.auto_stories_outlined,
                        color: c.primary,
                        size: 25,
                      ),
                    Text(
                      entry.title,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontFamily: note ? 'Script' : 'Editorial',
                        fontWeight: FontWeight.w600,
                        fontSize: note ? 23 : 19,
                        color: text,
                        height: 1.15,
                      ),
                    ),
                    if (entry.excerpt.isNotEmpty)
                      Padding(
                        padding: const EdgeInsets.only(top: 6),
                        child: Text(
                          entry.excerpt,
                          maxLines: 3,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 14,
                            color: text,
                            height: 1.3,
                          ),
                        ),
                      ),
                  ] else
                    Text(
                      entry.title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: Colors.white,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      if (entry.private) ...[
                        Icon(
                          Icons.lock_outline,
                          size: 14,
                          color: text,
                          semanticLabel: tt('Only me'),
                        ),
                        const SizedBox(width: 4),
                      ],
                      Expanded(
                        child: Text(
                          MaterialLocalizations.of(context)
                              .formatMediumDate(entry.date)
                              .toUpperCase(),
                          style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w600,
                            letterSpacing: .6,
                            color: text,
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            Positioned.fill(
              child: Material(
                type: MaterialType.transparency,
                child: InkWell(onTap: onTap),
              ),
            ),
          ],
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
      (tt('Notes'), Icons.sticky_note_2_outlined, const NotesScreen()),
      (tt('Memories'), Icons.photo_library_outlined, const MemoriesScreen()),
      (
        tt('Contact cards'),
        Icons.contacts_outlined,
        const ContactCardsScreen(),
      ),
      (tt('Our places'), Icons.place_outlined, const PlacesScreen()),
      (tt('Counters'), Icons.hourglass_bottom_rounded, const CountersScreen()),
      (tt('Items to sort'), Icons.inbox_outlined, const ItemsToSortScreen()),
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SizedBox(height: 10),
        Text(
          tt('Collections'),
          style: const TextStyle(
            fontFamily: 'Editorial',
            fontSize: 25,
            fontWeight: FontWeight.w600,
          ),
        ),
        const SizedBox(height: 8),
        for (final item in routes)
          ListTile(
            contentPadding: const EdgeInsets.symmetric(horizontal: 4),
            leading: Icon(item.$2),
            title: Text(item.$1),
            trailing: const Icon(Icons.chevron_right_rounded),
            onTap: () => onOpen(item.$3),
          ),
      ],
    );
  }
}
