import 'package:onespace/theme/space_icon.dart';
import 'package:onespace/features/coordinate/plan_palette.dart';
import 'package:onespace/theme/scene.dart';

import '../plans/plan_surfaces.dart';

import 'dart:async';

import '../../core/item_menu.dart';
import '../../core/editor_scaffold.dart';

import 'package:material_ui/material_ui.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../core/current_space_cache.dart';
import '../../core/account_content_scope.dart';
import '../../core/scoped_stream.dart';
import '../../core/app_env.dart';
import '../../core/record_list_top_actions.dart';
import '../../core/status_look.dart';
import 'activity_detail_screen.dart';
import 'new_activity_screen.dart';
import 'coordinate_activity_filters.dart';

import 'package:onespace/l10n/phrases.dart';

import 'activity_countdown_rules.dart';

// Keep navigation imports from Remember and other existing features working.
export 'activity_detail_screen.dart' show ActivityScreen;

/// The shared-life workspace: active work, items needing attention and a
/// searchable history. There is no requirement to assign a task or deadline.
class CoordinateScreen extends StatefulWidget {
  const CoordinateScreen({super.key});

  @override
  State<CoordinateScreen> createState() => _CoordinateScreenState();
}

class _CoordinateScreenState extends State<CoordinateScreen> {
  final db = Supabase.instance.client;
  String? space;
  AccountContentScope? contentScope;
  Stream<List<Map<String, dynamic>>>? items;
  String? error;
  bool loading = true;
  CoordinateActivityView selected = CoordinateActivityView.active;
  bool showArchived = false;
  String search = '';

  @override
  void initState() {
    super.initState();
    load();
  }

  /// R66: "N days remaining" per Activity, from its countdown dates.
  Map<String, int> countdowns = const {};

  Future<void> _loadCountdowns() async {
    try {
      final rows = await db
          .from('activity_components')
          .select('activity_id,kind,payload')
          .inFilter('kind', ['countdown', 'date'])
          .isFilter('archived_at', null)
          .limit(500);
      final now = DateTime.now();
      final map = <String, int>{};
      for (final r in rows) {
        final p = r['payload'] is Map ? r['payload'] as Map : const {};
        if (r['kind'] == 'date' && p['countdown'] != true) continue;
        final days = ActivityCountdownRules.remaining(
          p['value']?.toString(),
          repeatYearly: p['repeat_yearly'] == true,
          now: now,
        );
        if (days == null || days < 0) continue;
        final id = r['activity_id'].toString();
        if (!map.containsKey(id) || days < map[id]!) map[id] = days;
      }
      if (mounted) setState(() => countdowns = map);
    } catch (_) {}
  }

  Future<void> load() async {
    try {
      final legacy = await CurrentSpaceCache.instance.get();
      final scopes = await AccountContentScope.load(db, legacySpaceId: legacy);
      if (!mounted) return;
      setState(() {
        contentScope = scopes;
        space = scopes.sharedSpaceId;
        loading = false;
        error = null;
        // QA: RLS is the union of account-owned + current-couple rows; listen
        // to exactly those two scopes (D147), not to every couple's changes.
        items = scopes.accountOwned
            ? scopedTableStream(
                db,
                'activities',
                memberSpaceId: scopes.memberSpaceId,
                privateSpaceId: scopes.privateSpaceId,
                orderBy: 'updated_at',
              )
            : (space == null
                  ? null
                  : db
                        .from('activities')
                        .stream(primaryKey: ['id'])
                        .eq('space_id', space!)
                        .order('updated_at', ascending: false));
      });
      unawaited(_loadCountdowns());
    } catch (_) {
      if (mounted) {
        setState(() {
          loading = false;
          error = 'Unable to load the shared workspace.';
        });
      }
    }
  }

  /// R51: a new Activity opens as a full draft page (no dialog).
  Future<void> create() async {
    final scopes = contentScope;
    if (scopes == null || !scopes.canCreatePrivate) return;
    await Navigator.of(context).push<void>(
      MaterialPageRoute<void>(builder: (_) => NewActivityScreen(scope: scopes)),
    );
    if (mounted) await load();
  }

  String updated(Object? raw) {
    final d = DateTime.tryParse(raw?.toString() ?? '')?.toLocal();
    if (d == null) return '';
    return MaterialLocalizations.of(context).formatShortMonthDay(d);
  }

  String label(CoordinateActivityView view) => switch (view) {
    CoordinateActivityView.active => 'Active',
    CoordinateActivityView.attention => 'Attention',
    CoordinateActivityView.finished => 'Finished',
    CoordinateActivityView.all => 'All',
  };

  Widget activityTile(Map<String, dynamic> item) {
    final priority = item['priority']?.toString() ?? 'normal';
    final stage = item['stage']?.toString() ?? 'exploring';
    final dueValue = item['due_on']?.toString();
    final dueDate = DateTime.tryParse(dueValue ?? '');
    final due = dueDate == null
        ? dueValue
        : MaterialLocalizations.of(context).formatShortDate(dueDate);
    final body = item['body']?.toString() ?? '';
    final emphasis = priority == 'urgent' || priority == 'high';
    final archived = item['archived_at'] != null;
    return PlanEntry(
      leading: PlanSymbol(
        color: emphasis
            ? Theme.of(context).colorScheme.error
            : Theme.of(context).colorScheme.primary,
        child:
            (archived ? null : StatusLook.mark(item['stage']?.toString())) ??
            SpaceIcon(
              archived
                  ? Icons.inventory_2_outlined
                  : CoordinateActivityFilters.finished(item)
                  ? Icons.check_circle_outline
                  : Icons.hub_outlined,
              color: emphasis
                  ? Theme.of(context).colorScheme.error
                  : Theme.of(context).colorScheme.secondary,
            ),
      ),
      title: Text(
        tt(item['title']?.toString() ?? ''),
        style: StatusLook.title(
          context,
          item['stage']?.toString(),
          Theme.of(context).textTheme.titleLarge
              ?.copyWith(fontWeight: FontWeight.w700),
        ),
      ),
      subtitle: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (body.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 3),
              child: Text(
                tt(body),
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
              ),
            ),
          if (!archived && countdowns[item['id']?.toString()] != null)
            Padding(
              padding: const EdgeInsets.only(top: 5),
              child: Row(
                children: [
                  SpaceIcon(
                    Icons.hourglass_bottom_outlined,
                    size: 15,
                    color: Theme.of(context).colorScheme.primary,
                  ),
                  const SizedBox(width: 4),
                  Expanded(
                    child: Text(
                      tt(
                        countdowns[item['id'].toString()] == 0
                            ? 'Today is the day!'
                            : countdowns[item['id'].toString()] == 1
                            ? '1 day remaining'
                            : '${countdowns[item['id'].toString()]} days remaining',
                      ),
                      style: Theme.of(context).textTheme.labelMedium?.copyWith(
                        color: Theme.of(context).colorScheme.primary,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          const SizedBox(height: 5),
          Text(
            '${archived ? '${tt('Removed')} · ' : ''}'
            '${ActivityScreenWords.word(stage)}'
            '${emphasis ? ' · ${tt('Priority')}: ${ActivityScreenWords.word(priority)}' : ''}'
            '${due == null ? '' : ' · ${tt('Due {}').replaceFirst('{}', due)}'}'
            '${item['updated_at'] == null ? '' : ' · ${updated(item['updated_at'])}'}',
            style: Theme.of(context).textTheme.labelMedium,
          ),
        ],
      ),
      trailing: ItemMenu(
        kind: 'activity',
        recordId: item['id'].toString(),
        title: item['title']?.toString(),
        openLabel: tt('Open'),
        onOpen: () async {
          await Navigator.of(context).push<void>(
            MaterialPageRoute<void>(
              builder: (_) => ActivityScreen(id: item['id'] as String),
            ),
          );
          if (mounted) await load();
        },
        table: 'activities',
        removed: archived,
        onChanged: load,
      ),
      onTap: () async {
        await Navigator.of(context).push<void>(
          MaterialPageRoute<void>(
            builder: (_) => ActivityScreen(id: item['id'] as String),
          ),
        );
        if (mounted) await load();
      },
    );
  }

  Widget activityOverview(List<Map<String, dynamic>> all) {
    final now = DateTime.now();
    final inView = all
        .where((row) => (row['archived_at'] != null) == showArchived)
        .toList();
    final view = showArchived ? CoordinateActivityView.all : selected;
    final shown = CoordinateActivityFilters.visible(inView, view, search, now);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SceneHeader(
          mode: SceneMode.plan,
          icon: Icons.hub_outlined,
          title: tt('Activities'),
          detail: showArchived
              ? tt('Removed')
              : '${tt(label(view))} · ${MaterialLocalizations.of(context).formatDecimal(shown.length)}',
        ),
        if (showArchived)
          Text(
            tt('Removed Activities · Open one to restore it.'),
            style: Theme.of(context).textTheme.bodySmall,
          ),
        const SizedBox(height: 10),
        if (!showArchived)
          PlanTabs(
            options: {
              for (final v in CoordinateActivityView.values) v.name: label(v),
            },
            counts: {
              for (final v in CoordinateActivityView.values)
                v.name: CoordinateActivityFilters.visible(
                  inView,
                  v,
                  search,
                  now,
                ).length,
            },
            value: selected.name,
            onChanged: (v) => setState(
              () => selected = CoordinateActivityView.values.byName(v),
            ),
          ),
        TextField(
          decoration: InputDecoration(
            isDense: true,
            prefixIcon: SpaceIcon(Icons.search),
            labelText: tt('Search activities'),
            filled: true,
            fillColor: Theme.of(context).colorScheme.surfaceContainerLow,
            border: OutlineInputBorder(
              borderSide: BorderSide.none,
              borderRadius: BorderRadius.circular(19),
            ),
            enabledBorder: OutlineInputBorder(
              borderSide: BorderSide.none,
              borderRadius: BorderRadius.circular(19),
            ),
          ),
          onChanged: (text) => setState(() => search = text),
        ),
        const SizedBox(height: 10),
        if (shown.isEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 22),
            child: Text(
              tt(
                search.isNotEmpty
                    ? 'No matching Activities.'
                    : showArchived
                    ? 'No removed Activities to restore.'
                    : selected == CoordinateActivityView.active
                    ? 'No Activities in this view.'
                    : selected == CoordinateActivityView.attention
                    ? 'Nothing urgent or due soon.'
                    : selected == CoordinateActivityView.finished
                    ? 'Completed decisions and experiences will stay here.'
                    : 'No Activities in this view.',
              ),
              textAlign: TextAlign.center,
            ),
          ),
        for (final activity in shown) activityTile(activity),
      ],
    );
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: Text(tt('Plan')),
      actions: [
        RecordListTopActions(
          historyKinds: const ['activity'],
          historyTitle: tt('Activities'),
          showHistory: showArchived,
          onToggleHistory: () => setState(() => showArchived = !showArchived),
          groups: [
            FilterGroupSpec(
              id: 'view',
              label: tt('Activities'),
              options: {
                for (final v in CoordinateActivityView.values) v.name: label(v),
              },
              selected: selected.name,
              defaultValue: CoordinateActivityView.active.name,
            ),
          ],
          onApply: (v) => setState(
            () => selected = CoordinateActivityView.values.byName(v['view']!),
          ),
        ),
      ],
    ),
    floatingActionButton: contentScope?.canCreatePrivate != true
        ? null
        : AddFab(label: tt('Start activity'), onPressed: create),
    body: RefreshIndicator(
      onRefresh: load,
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsetsDirectional.fromSTEB(16, 16, 16, 96),
        children: [
          if (contentScope == null ||
              (OneSpaceEnv.usesLegacyBackend && space == null))
            SceneHeader(
              mode: SceneMode.plan,
              icon: Icons.hub_outlined,
              title: tt('Activities'),
            ),
          if (error != null) PlanNotice(message: tt(error!), onRetry: load),
          if (loading)
            const Padding(
              padding: EdgeInsets.all(28),
              child: Center(child: CircularProgressIndicator()),
            )
          else if (contentScope == null ||
              (OneSpaceEnv.usesLegacyBackend && space == null))
            if (error == null)
              PlanNotice(
                message: tt('Connect your shared space to start coordinating.'),
                icon: Icons.people_outline_rounded,
              )
            else
              const SizedBox.shrink()
          else if (items != null)
            StreamBuilder<List<Map<String, dynamic>>>(
              stream: items,
              builder: (context, snapshot) {
                if (snapshot.hasError) {
                  return Column(
                    children: [
                      SceneHeader(
                        mode: SceneMode.plan,
                        icon: Icons.hub_outlined,
                        title: tt('Activities'),
                      ),
                      PlanNotice(
                        message: tt(
                          'Could not load Activities. Pull down to retry.',
                        ),
                        onRetry: load,
                      ),
                    ],
                  );
                }
                if (!snapshot.hasData) {
                  return const Center(child: CircularProgressIndicator());
                }
                return activityOverview(snapshot.data!);
              },
            ),
        ],
      ),
    ),
  );
}
