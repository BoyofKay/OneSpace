import '../profile/account_surfaces.dart';
import '../contacts/contact_cards_screen.dart';
import '../share_in/items_to_sort_screen.dart';

import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../coordinate/activity_detail_screen.dart';
import '../calendar/calendar_screen.dart';
import '../notes/notes_screen.dart';
import '../plans/plans_screen.dart';
import '../reminders/reminders_screen.dart';
import '../connect/couple_letters_screen.dart';
import '../connect/shared_experiences_screen.dart';
import '../trips/trips_screen.dart';
import '../occasions/occasions_screen.dart';
import '../memories/memories_screen.dart';
import '../../core/current_space_cache.dart';
import '../../core/app_env.dart';
import 'global_search_rules.dart';

import 'package:onespace/l10n/phrases.dart';

/// A single RLS-filtered search surface. No cross-space indexing or copying.
class GlobalSearchScreen extends StatefulWidget {
  const GlobalSearchScreen({super.key, this.initialQuery = ''});

  /// R60: "search for …" by voice.
  final String initialQuery;
  @override
  State<GlobalSearchScreen> createState() => _GlobalSearchScreenState();
}

class _GlobalSearchScreenState extends State<GlobalSearchScreen> {
  final db = Supabase.instance.client;
  late final query = TextEditingController(text: widget.initialQuery);
  @override
  void initState() {
    super.initState();
    if (widget.initialQuery.trim().isNotEmpty) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) search(widget.initialQuery);
      });
    }
  }

  Timer? debounce;
  int version = 0;
  bool busy = false;
  bool waiting = false;
  String? error;
  List<_Hit> hits = [];
  String section = 'All';
  @override
  void dispose() {
    debounce?.cancel();
    query.dispose();
    version++;
    super.dispose();
  }

  Future<void> search(String value) async {
    final request = ++version;
    waiting = false;
    final term = GlobalSearchRules.normalize(value);
    if (!GlobalSearchRules.canSearch(term)) {
      if (mounted) {
        setState(() {
          hits = [];
          busy = false;
          error = null;
        });
      }
      return;
    }
    setState(() {
      busy = true;
      error = null;
      hits = [];
    });
    try {
      final account = db.auth.currentUser?.id;
      if (account == null) throw StateError('Sign in first');
      final id = await CurrentSpaceCache.instance.get();
      if (id == null && OneSpaceEnv.usesLegacyBackend) {
        throw StateError('Connect your shared space first');
      }
      if (!mounted ||
          request != version ||
          db.auth.currentUser?.id != account) {
        return;
      }
      // D142 (system audit): one server call instead of 21 requests. The
      // function runs as the signed-in person, so row security still decides
      // what is found; couple-only sections need the current couple space.
      const failedCategories = 0;
      final rows = await db
          .rpc(
            'search_everything',
            params: {'p_term': term, 'p_section': section, 'p_couple': id},
          )
          .timeout(const Duration(seconds: 12));
      if (!mounted ||
          request != version ||
          db.auth.currentUser?.id != account) {
        return;
      }
      // Section order, then the server's order inside a section (newest
      // activities first, calendar by date); Dart's sort is not stable.
      final all = (rows as List).cast<Map<String, dynamic>>().toList();
      final order = List<int>.generate(all.length, (i) => i)
        ..sort((x, y) {
          final c = ((all[x]['ord'] as num?) ?? 0).compareTo(
            (all[y]['ord'] as num?) ?? 0,
          );
          return c != 0 ? c : x.compareTo(y);
        });
      final output = <_Hit>[
        for (final i in order)
          for (final row in [all[i]])
            _Hit(
              row['kind']?.toString() ?? '',
              row['title']?.toString() ?? '',
              row['id']?.toString() ?? '',
            ),
      ];
      setState(() {
        final seen = <String>{};
        hits = output
            .where(
              (hit) =>
                  hit.id.isNotEmpty &&
                  hit.title.isNotEmpty &&
                  seen.add('${hit.kind}:${hit.id}'),
            )
            .toList();
        busy = false;
        error = failedCategories == 0 ? null : 'Some sections are temporarily unavailable. Showing the results we found.';
      });
    } catch (_) {
      if (mounted && request == version) {
        setState(() {
          busy = false;
          error = 'Search could not finish. Please try again.';
        });
      }
    }
  }

  void openHit(_Hit hit) {
    Widget target;
    switch (hit.kind) {
      case 'Activity':
        target = ActivityScreen(id: hit.id);
        break;
      case 'Tag':
        target = ActivityScreen(id: hit.id);
        break;
      case 'Calendar':
        target = CalendarScreen(initialEventId: hit.id);
        break;
      case 'To-do':
        target = PlansScreen(focusTaskId: hit.id);
        break;
      case 'Reminder':
        target = RemindersScreen(initialReminderId: hit.id);
        break;
      case 'Note':
        target = NotesScreen(initialNoteId: hit.id);
        break;
      case 'Trip':
      case 'Trip item':
      case 'Travel document':
        target = TripsScreen(initialTripId: hit.id);
        break;
      case 'Experience':
        target = SharedExperiencesScreen(initialExperienceId: hit.id);
        break;
      case 'Occasion':
        target = OccasionsScreen(initialPlanId: hit.id);
        break;
      case 'Memory':
        target = MemoriesScreen(initialMemoryId: hit.id);
        break;
      case 'Contact':
        target = const ContactCardsScreen();
        break;
      case 'Item to sort':
        target = const ItemsToSortScreen();
        break;
      default:
        target = const CoupleLettersScreen();
    }
    Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => target));
  }

  void _filter(String next) {
    debounce?.cancel();
    setState(() => section = next);
    search(query.text);
  }

  void _queryChanged(String value) {
    version++;
    debounce?.cancel();
    setState(() {
      hits = [];
      busy = false;
      waiting = GlobalSearchRules.canSearch(value);
      error = null;
    });
    if (waiting) {
      debounce = Timer(const Duration(milliseconds: 500), () {
        if (mounted) search(value);
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final filtered = hits
        .where((hit) => section == 'All' || hit.kind == section)
        .toList();
    final ready = GlobalSearchRules.canSearch(query.text);
    final fields = SearchCategories(selected: section, onSelected: _filter);
    return Scaffold(
      appBar: AppBar(
        title: Text(tt('Search our space')),
        actions: [
          PopupMenuButton<String>(
            tooltip: tt('Filter search results'),
            icon: Badge(
              isLabelVisible: section != 'All',
              child: const Icon(Icons.tune_rounded),
            ),
            initialValue: section,
            onSelected: _filter,
            itemBuilder: (_) => [
              for (final category in SearchCategories.kinds)
                PopupMenuItem(value: category, child: Text(tt(category))),
            ],
          ),
        ],
      ),
      body: SafeArea(
        child: Align(
          alignment: Alignment.topCenter,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 860),
            child: ListView(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
              keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
              children: [
                TextField(
                  controller: query,
                  autofocus: true,
                  maxLength: GlobalSearchRules.maxQueryLength,
                  onSubmitted: (value) {
                    debounce?.cancel();
                    search(value);
                  },
                  onChanged: _queryChanged,
                  textInputAction: TextInputAction.search,
                  decoration: InputDecoration(
                    filled: true,
                    fillColor:
                        theme.cardTheme.color ?? theme.colorScheme.surface,
                    prefixIcon: const Icon(Icons.search_rounded),
                    counterText: '',
                    hintText: tt(
                      'Reminders, activities, trips, notes and more',
                    ),
                    hintMaxLines: 1,
                    suffixIcon: query.text.isEmpty
                        ? null
                        : IconButton(
                            tooltip: tt('Clear search'),
                            icon: const Icon(Icons.close_rounded),
                            onPressed: () {
                              query.clear();
                              debounce?.cancel();
                              search('');
                            },
                          ),
                  ),
                ),
                const SizedBox(height: 12),
                if (!ready) ...[
                  Text(
                    tt('Type at least two characters to search.'),
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                  const SizedBox(height: 16),
                  AccountSectionTitle(tt('Filter search results')),
                  fields,
                ] else ...[
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          tt(section),
                          style: theme.textTheme.titleMedium,
                        ),
                      ),
                      if (section != 'All')
                        TextButton.icon(
                          icon: const Icon(Icons.close, size: 16),
                          label: Text(tt('All')),
                          onPressed: () => _filter('All'),
                        ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  if (busy || waiting) const LinearProgressIndicator(),
                  if (error != null) ...[
                    Text(
                      tt(error!),
                      style: TextStyle(color: theme.colorScheme.error),
                    ),
                    TextButton(
                      onPressed: busy ? null : () => search(query.text),
                      child: Text(tt('Retry')),
                    ),
                  ],
                  if (!busy && !waiting && filtered.isEmpty && error == null)
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 40),
                      child: Column(
                        children: [
                          const AccountGlyph(Icons.search_off_rounded),
                          const SizedBox(height: 12),
                          Text(
                            tt('No matching items found.'),
                            textAlign: TextAlign.center,
                          ),
                        ],
                      ),
                    ),
                  if (filtered.isNotEmpty)
                    Material(
                      type: MaterialType.transparency,
                      clipBehavior: Clip.antiAlias,
                      child: Column(
                        children: [
                          for (final (index, hit) in filtered.indexed) ...[
                            if (index > 0) const Divider(indent: 72),
                            ListTile(
                              leading: AccountGlyph(
                                SearchCategories.icon(hit.kind),
                              ),
                              title: Text(
                                hit.title,
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                              ),
                              subtitle: Text(tt(hit.kind)),
                              trailing: const Icon(
                                Icons.arrow_forward_ios_rounded,
                                size: 15,
                              ),
                              onTap: () => openHit(hit),
                            ),
                          ],
                        ],
                      ),
                    ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Categories change the same server-side scope as the toolbar filter.
class SearchCategories extends StatelessWidget {
  const SearchCategories({
    super.key,
    required this.selected,
    required this.onSelected,
  });
  final String selected;
  final ValueChanged<String> onSelected;
  static const kinds = [
    'All',
    'Activity',
    'Calendar',
    'To-do',
    'Note',
    'Letter',
    'Tag',
    'Trip',
    'Experience',
    'Trip item',
    'Travel document',
    'Occasion',
    'Contact',
    'Item to sort',
    'Reminder',
    'Memory',
  ];
  static IconData icon(String kind) => switch (kind) {
    'All' => Icons.grid_view_rounded,
    'Activity' => Icons.hub_outlined,
    'Calendar' => Icons.event_outlined,
    'To-do' => Icons.checklist_outlined,
    'Reminder' => Icons.alarm_outlined,
    'Note' => Icons.note_outlined,
    'Memory' => Icons.photo_library_outlined,
    'Tag' => Icons.sell_outlined,
    'Occasion' => Icons.card_giftcard_outlined,
    'Travel document' => Icons.attach_file,
    'Trip' || 'Trip item' => Icons.flight_outlined,
    'Contact' => Icons.contacts_outlined,
    'Item to sort' => Icons.inbox_outlined,
    'Experience' => Icons.movie_outlined,
    _ => Icons.mail_outline,
  };
  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, box) {
      final theme = Theme.of(context);
      final columns =
          (box.maxWidth /
                  (MediaQuery.textScalerOf(context).scale(16) > 22 ? 230 : 142))
              .floor()
              .clamp(1, 4);
      return Wrap(
        spacing: 10,
        runSpacing: 10,
        children: [
          for (final kind in kinds)
            SizedBox(
              width: (box.maxWidth - (columns - 1) * 10) / columns,
              child: Semantics(
                selected: kind == selected,
                button: true,
                child: Material(
                  clipBehavior: Clip.antiAlias,
                  borderRadius: BorderRadius.circular(50),
                  color: kind == selected
                      ? theme.colorScheme.primary
                      : Color.alphaBlend(
                          theme.colorScheme.primary.withValues(alpha: .04),
                          theme.colorScheme.surface,
                        ),
                  child: InkWell(
                    onTap: () => onSelected(kind),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 15,
                      ),
                      child: Row(
                        children: [
                          Icon(
                            icon(kind),
                            size: 20,
                            color: kind == selected
                                ? theme.colorScheme.onPrimary
                                : theme.colorScheme.primary,
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              tt(kind),
                              style: theme.textTheme.labelLarge?.copyWith(
                                color: kind == selected
                                    ? theme.colorScheme.onPrimary
                                    : theme.colorScheme.onSurface,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
        ],
      );
    },
  );
}

class _Hit {
  const _Hit(this.kind, this.title, this.id);
  final String kind, title, id;
}
