import 'package:onespace/theme/art_material.dart';
import 'package:onespace/theme/motion.dart';
import 'package:onespace/theme/space_icon.dart';

import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:onespace/l10n/phrases.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../core/account_content_scope.dart';
import '../../core/current_space_cache.dart';
import 'folio.dart';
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
        latest('memories', 'title,memory_type'),
        latest('places', 'name,city,country'),
      ]);
      if (!valid()) return;
      final covers = <String, MemoryCover?>{};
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
              path: i == 1 ? covers[id]?.path : null,
              otherPath: i == 1 ? covers[id]?.otherPath : null,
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
    final c = theme.colorScheme;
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
    final large = MediaQuery.textScalerOf(context).scale(16) > 20;
    final lead = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(
              child: Semantics(
                header: true,
                child: Text(
                  tt('Library'),
                  style: theme.textTheme.headlineLarge?.copyWith(
                    fontFamily: OneSpacePhrases.arabic ? null : 'Editorial',
                    fontSize: large ? 32 : 42,
                    height: 1.08,
                    letterSpacing: OneSpacePhrases.arabic ? 0 : -1.4,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ),
            if (!large)
              ExcludeSemantics(
                child: TweenAnimationBuilder<double>(
                  key: ValueKey(SpaceMotion.still(context)),
                  duration: folioMotion(context, 600),
                  curve: SpaceMotion.settle,
                  tween: Tween(
                    begin: SpaceMotion.still(context) ? 1.0 : 0.0,
                    end: 1.0,
                  ),
                  builder: (context, value, _) => CustomPaint(
                    size: const Size(116, 77),
                    painter: _OpenBook(c, value, OneSpacePhrases.arabic),
                  ),
                ),
              ),
          ],
        ),
        _Collections(onOpen: widget.onOpen),
      ],
    );
    final recent = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // This filter only scopes the recent entries, never the full
        // collections or a destination opened from those collections.
        Row(
          children: [
            Expanded(
              child: Semantics(
                header: true,
                child: Text(
                  _copy('Recently saved', 'حُفظ مؤخرًا'),
                  style: theme.textTheme.headlineSmall?.copyWith(
                    fontFamily: OneSpacePhrases.arabic ? null : 'Editorial',
                    fontSize: 26,
                    height: 1.1,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ),
            IconButton.filledTonal(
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
        const SizedBox(height: 8),
        Wrap(
          spacing: 6,
          runSpacing: 4,
          children: [
            for (final item in LibraryView.values)
              ChoiceChip(
                selected: item == view,
                showCheckmark: false,
                label: Builder(
                  builder: (context) => RichText(
                    textScaler: MediaQuery.textScalerOf(context),
                    text: TextSpan(
                      text: tabTitles[item.index],
                      style: DefaultTextStyle.of(context).style,
                    ),
                  ),
                ),
                labelStyle: theme.textTheme.labelLarge?.copyWith(
                  color: item == view ? c.onPrimary : c.onSurface,
                  fontWeight: FontWeight.w600,
                ),
                selectedColor: c.primary,
                backgroundColor: c.surfaceContainerHigh,
                side: BorderSide.none,
                shape: const StadiumBorder(),
                labelPadding: const EdgeInsets.symmetric(horizontal: 4),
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
        if (rows.isNotEmpty) ...[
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
        ] else if (!widget.loading && !widget.failed)
          Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: Text(
              _copy('Nothing saved here yet.', 'لم تحفظ شيئًا هنا بعد.'),
            ),
          ),
      ],
    );
    return RefreshIndicator(
      onRefresh: widget.onRefresh,
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsetsDirectional.fromSTEB(17, 10, 17, 40),
        children: [HomePanes(lead: lead, support: recent)],
      ),
    );
  }
}

/// A small open journal drawn directly on the canvas. The leaves unfold
/// once on entry and use the active theme inks, including in dark mode.
class _OpenBook extends CustomPainter {
  const _OpenBook(this.colors, this.progress, this.rtl);
  final ColorScheme colors;
  final double progress;
  final bool rtl;

  @override
  void paint(Canvas canvas, Size size) {
    final ink = colors.primary;
    final shade = colors.tertiary;
    final paper = Color.lerp(const Color(0xfffff9eb), colors.primary, .055)!;
    final edge = Color.lerp(paper, shade, .33)!;
    final cover = Color.lerp(ink, const Color(0xff28225c), .26)!;
    final ribbon = Color.lerp(const Color(0xffff9750), colors.tertiary, .19)!;
    Paint paint(Color color) => Paint()..color = color;
    canvas.save();
    canvas.scale(size.width / 116, size.height / 77);
    canvas.translate(58, 40);
    if (rtl) canvas.scale(-1, 1);
    canvas.rotate(-.10);
    ArtMaterial.shadow(canvas, const Rect.fromLTWH(-55, 11, 110, 24), cover);
    ArtMaterial.panel(canvas, const Rect.fromLTWH(-50, -17, 100, 42), 5, cover);
    ArtMaterial.panel(canvas, const Rect.fromLTWH(-7, -12, 14, 39), 3, cover);
    for (final side in [-1.0, 1.0]) {
      canvas.save();
      canvas.scale(side, 1);
      for (int i = 0; i < 3; i++) {
        final lift = (i + 1) * (1.1 + 2.7 * progress);
        final end = 47.0 - 1.7 * i;
        final page = Path()
          ..moveTo(0, -14)
          ..quadraticBezierTo(19, -20 - lift, end, -16 - lift)
          ..lineTo(end, 21 - lift * .55)
          ..quadraticBezierTo(21, 16 - lift, 0, 22)
          ..close();
        final sheet = Color.lerp(edge, paper, i / 2)!;
        canvas.drawPath(
          page,
          Paint()
            ..shader = LinearGradient(
              colors: [
                Color.lerp(sheet, cover, .32)!,
                sheet,
                Colors.white,
                sheet,
              ],
              stops: const [0, .17, .66, 1],
            ).createShader(page.getBounds()),
        );
        canvas.drawPath(
          page,
          paint(ink.withValues(alpha: .26))
            ..style = PaintingStyle.stroke
            ..strokeWidth = .75,
        );
      }
      if (side < 0) {
        canvas.save();
        canvas.translate(20, -5);
        canvas.rotate(.10 - progress * .18);
        ArtMaterial.panel(
          canvas,
          const Rect.fromLTWH(-14, -10, 28, 20),
          1.5,
          ink,
        );
        ArtMaterial.bead(canvas, const Offset(5, -4), 3.4, ribbon);
        canvas.drawPath(
          Path()
            ..moveTo(-14, 8)
            ..lineTo(-3, -4)
            ..lineTo(4, 3)
            ..lineTo(9, 0)
            ..lineTo(14, 8)
            ..close(),
          paint(edge),
        );
        canvas.drawPath(
          Path()
            ..moveTo(-14, 10)
            ..lineTo(-14, 5)
            ..lineTo(-7, 1)
            ..lineTo(1, 7)
            ..lineTo(7, 4)
            ..lineTo(14, 9)
            ..lineTo(14, 10)
            ..close(),
          paint(cover),
        );
        canvas.restore();
      }
      for (int row = side < 0 ? 3 : 0; row < 4; row++) {
        final y = -9.0 + row * 5.2;
        canvas.drawPath(
          Path()
            ..moveTo(7, y)
            ..quadraticBezierTo(17, y - 4, row == 3 ? 24 : 36, y - 3),
          paint(cover.withValues(alpha: .46))
            ..style = PaintingStyle.stroke
            ..strokeWidth = 1.3
            ..strokeCap = StrokeCap.round,
        );
      }
      canvas.restore();
    }
    canvas.drawPath(
      Path()
        ..moveTo(11, -24)
        ..lineTo(19, -26)
        ..lineTo(19, 2)
        ..lineTo(15, -2)
        ..lineTo(11, 4)
        ..close(),
      ArtMaterial.paper(const Rect.fromLTWH(11, -26, 8, 30), ribbon),
    );
    canvas.restore();
  }

  @override
  bool shouldRepaint(_OpenBook old) =>
      colors != old.colors || progress != old.progress || rtl != old.rtl;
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
    final kind = note
        ? FolioKind.page
        : entry.kind == LibraryView.places
        ? FolioKind.map
        : FolioKind.story;
    final text = photo ? Colors.white : c.onSurface;
    return Semantics(
      button: true,
      child: Material(
        clipBehavior: Clip.antiAlias,
        borderRadius: BorderRadius.circular(21),
        color: Color.alphaBlend(
          folioAccent(c, kind).withValues(alpha: .17),
          c.surface,
        ),
        child: Stack(
          children: [
            if (photo) ...[
              Positioned.fill(
                child: IgnorePointer(
                  child: MemoryCoverPhoto(
                    path: entry.path!,
                    otherPath: entry.otherPath,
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
                    FolioMark(kind, size: 42),
                    Text(
                      entry.title,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontFamily: 'Editorial',
                        fontWeight: FontWeight.w600,
                        fontSize: 20,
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
                        SpaceIcon(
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
      (tt('Memories'), FolioKind.story, const MemoriesScreen()),
      (tt('Notes'), FolioKind.page, const NotesScreen()),
      (tt('Our places'), FolioKind.map, const PlacesScreen()),
      (tt('Contact cards'), FolioKind.people, const ContactCardsScreen()),
      (tt('Counters'), FolioKind.time, const CountersScreen()),
      (tt('Items to sort'), FolioKind.inbox, const ItemsToSortScreen()),
    ];
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SizedBox(height: 12),
        Semantics(
          header: true,
          child: Text(
            tt('Collections'),
            style: const TextStyle(
              fontFamily: 'Editorial',
              fontSize: 26,
              height: 1.1,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
        const SizedBox(height: 12),
        LayoutBuilder(
          builder: (context, box) {
            final scale = MediaQuery.textScalerOf(context).scale(16) / 16;
            final count = ((box.maxWidth + 8) / (111 * scale.clamp(1, 2)))
                .floor()
                .clamp(1, 3);
            return Column(
              children: [
                for (var index = 0; index < routes.length; index += count)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: IntrinsicHeight(
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          for (final route
                              in routes.skip(index).take(count)) ...[
                            if (route != routes[index])
                              const SizedBox(width: 8),
                            Expanded(
                              child: Semantics(
                                button: true,
                                child: FolioSheet(
                                  kind: route.$2,
                                  padding: const EdgeInsets.fromLTRB(
                                    4,
                                    2,
                                    4,
                                    12,
                                  ),
                                  onTap: () => onOpen(route.$3),
                                  child: Column(
                                    mainAxisAlignment: MainAxisAlignment.center,
                                    children: [
                                      FolioMark(route.$2, size: 60),
                                      Text(
                                        route.$1,
                                        textAlign: TextAlign.center,
                                        style: theme.textTheme.labelLarge
                                            ?.copyWith(
                                              fontWeight: FontWeight.w700,
                                            ),
                                      ),
                                    ],
                                  ),
                                ),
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
      ],
    );
  }
}
