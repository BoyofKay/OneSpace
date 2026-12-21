import 'package:onespace/theme/space_design.dart';
import 'package:onespace/theme/space_icon.dart';

import '../plans/plan_surfaces.dart';

import 'package:material_ui/material_ui.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/item_menu.dart';
import '../coordinate/activity_detail_screen.dart';
import 'occasion_budget_rules.dart';
import 'occasion_planning_insights.dart';
import 'occasion_budget_item_editor.dart';
import 'occasion_combination_planner.dart';
import 'occasion_rules.dart';

import 'package:onespace/l10n/phrases.dart';

const budgetStages = <String, String>{
  'wish': 'Wishlist',
  'shortlisted': 'Considering',
  'planned': 'Reserved',
  'purchased': 'Purchased',
  'cancelled': 'Excluded',
};

/// Embedded in Occasion detail: live wishlist, commitments, spending and history.
class OccasionBudgetWorkspace extends StatefulWidget {
  const OccasionBudgetWorkspace({
    super.key,
    required this.plan,
    required this.onEditPlan,
  });
  final Map<String, dynamic> plan;
  final VoidCallback onEditPlan;
  @override
  State<OccasionBudgetWorkspace> createState() =>
      _OccasionBudgetWorkspaceState();
}

enum _Step { options, lists, gifts }

class _OccasionBudgetWorkspaceState extends State<OccasionBudgetWorkspace> {
  final _anchors = {for (final step in _Step.values) step: GlobalKey()};
  _Step? _selected;
  late Future<List<Map<String, dynamic>>> _lists;
  bool _showAll = false;
  bool _collapsed = false;

  void _loadLists() {
    _lists = db
        .from('occasion_proposals')
        .select('id,title,notes,status,occasion_proposal_items(item_id)')
        .eq('plan_id', widget.plan['id'])
        .order('created_at', ascending: false);
  }

  void _reveal(_Step step) {
    setState(() {
      _selected = step;
      _collapsed = false;
      _showAll = false;
      if (step == _Step.lists) _loadLists();
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final anchor = _anchors[step]?.currentContext;
      if (mounted && anchor != null) {
        Scrollable.ensureVisible(
          anchor,
          duration: MediaQuery.disableAnimationsOf(context)
              ? Duration.zero
              : const Duration(milliseconds: 220),
          alignment: .10,
        );
      }
    });
  }

  final db = Supabase.instance.client;
  late Stream<List<Map<String, dynamic>>> stream;
  bool busy = false;
  String? error;
  @override
  void initState() {
    super.initState();
    _attach();
    _loadLists();
  }

  void _attach() {
    final planId = widget.plan['id'].toString();
    const pageSize = 250;
    var needsPaging = false;
    stream = db
        .from('occasion_budget_items')
        .stream(primaryKey: ['id'])
        .eq('plan_id', planId)
        .order('created_at', ascending: false)
        .limit(pageSize)
        .asyncMap((rows) async {
          // A full stream can hide older purchases. On large plans use it
          // as an invalidation signal, and verify every page before summing.
          needsPaging = needsPaging || rows.length == pageSize;
          if (!needsPaging) return rows;
          final all = <Map<String, dynamic>>[];
          var expected = -1;
          do {
            final page = await db
                .from('occasion_budget_items')
                .select()
                .eq('plan_id', planId)
                .order('created_at', ascending: false)
                .order('id')
                .range(all.length, all.length + pageSize - 1)
                .count(CountOption.exact);
            if (expected < 0) expected = page.count;
            if (expected != page.count ||
                (page.data.isEmpty && all.length < expected)) {
              throw StateError('Gift data changed while loading');
            }
            all.addAll(page.data);
          } while (all.length < expected);
          if (all.length != expected ||
              all.map((i) => i['id']).toSet().length != all.length) {
            throw StateError('Incomplete gift data');
          }
          return all;
        });
  }

  @override
  void didUpdateWidget(covariant OccasionBudgetWorkspace old) {
    super.didUpdateWidget(old);
    if (old.plan['id'] != widget.plan['id']) {
      _selected = null;
      _collapsed = false;
      _attach();
    }
    if (old.plan != widget.plan) _loadLists();
  }

  Future<void> edit([Map<String, dynamic>? row]) async {
    final saved = await Navigator.of(context).push<bool>(
      MaterialPageRoute<bool>(
        builder: (_) => OccasionBudgetItemEditor(
          plan: widget.plan,
          existing: row,
          initialStatus: 'wish',
        ),
      ),
    );
    if (mounted && saved == true) {
      setState(_attach);
      if (row == null) _reveal(_Step.options);
    }
  }

  Future<void> purchase(Map<String, dynamic> row) async {
    final saved = await Navigator.of(context).push<bool>(
      MaterialPageRoute<bool>(
        builder: (_) => OccasionPurchaseEditor(plan: widget.plan, item: row),
      ),
    );
    if (mounted && saved == true) setState(_attach);
  }

  Future<void> setStage(Map<String, dynamic> item, String stage) async {
    if (busy) return;
    setState(() {
      busy = true;
      error = null;
    });
    try {
      final saved = await updateGiftIfCurrent(
        original: item,
        planId: widget.plan['id'].toString(),
        changes: {'status': stage},
      );
      if (!saved) {
        if (mounted) {
          setState(_attach);
          showGiftConflict(context);
        }
        return;
      }
      if (mounted) {
        setState(_attach);
        if (stage == 'planned') _reveal(_Step.gifts);
        if (stage == 'wish') _reveal(_Step.options);
      }
    } on PostgrestException catch (e) {
      if (mounted) setState(() => error = e.message);
    } catch (_) {
      if (mounted) setState(() => error = 'Could not update this item.');
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> setRemoved(Map<String, dynamic> item) async {
    if (busy) return;
    setState(() {
      busy = true;
      error = null;
    });
    try {
      final saved = await updateGiftIfCurrent(
        original: item,
        planId: widget.plan['id'].toString(),
        changes: {
          'archived_at': item['archived_at'] == null
              ? DateTime.now().toUtc().toIso8601String()
              : null,
        },
      );
      if (mounted) {
        setState(_attach);
        if (!saved) showGiftConflict(context);
      }
    } on PostgrestException catch (e) {
      if (mounted) setState(() => error = e.message);
    } catch (_) {
      if (mounted) setState(() => error = 'Could not update this item.');
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> openLink(String link) async {
    final uri = Uri.tryParse(link);
    if (uri == null || !['http', 'https'].contains(uri.scheme)) return;
    try {
      await launchUrl(uri, mode: LaunchMode.externalApplication);
    } catch (_) {}
  }

  Future<void> compareCombinations(List<Map<String, dynamic>> items) async {
    final saved = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (_) => SizedBox(
        height: MediaQuery.sizeOf(context).height * .88,
        child: OccasionCombinationPlanner(plan: widget.plan, items: items),
      ),
    );
    if (saved == true && mounted) _reveal(_Step.lists);
  }

  Future<void> _useList(Map<String, dynamic> proposal) async {
    if (busy) return;
    setState(() {
      busy = true;
      error = null;
    });
    final messenger = ScaffoldMessenger.of(context);
    try {
      await db.rpc(
        'use_occasion_proposal',
        params: {
          'p_plan_id': widget.plan['id'],
          'p_proposal_id': proposal['id'],
        },
      );
      if (!mounted) return;
      _attach();
      _loadLists();
      _reveal(_Step.gifts);
      messenger.showSnackBar(
        SnackBar(
          content: Text(
            OneSpacePhrases.arabic
                ? 'تم حجز الهدايا. يمكنك الآن تسجيل الشراء ومتابعة التوصيل.'
                : 'Gifts reserved. You can now record purchases and track delivery.',
          ),
        ),
      );
    } catch (_) {
      if (!mounted) return;
      messenger.showSnackBar(
        SnackBar(content: Text(tt('Could not use this list. Try again.'))),
      );
      _attach();
      _loadLists();
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  String money(Map<String, dynamic> item) {
    final price = (item['unit_price'] as num?)?.toDouble();
    final paid = (item['actual_unit_price'] as num?)?.toDouble();
    final q = (item['quantity'] as num?)?.toInt() ?? 1;
    final each = item['status'] == 'purchased' ? (paid ?? price) : price;
    if (each == null) return '';
    return '${item['currency']} ${each.toStringAsFixed(each % 1 == 0 ? 0 : 2)}${q > 1 ? ' × $q' : ''}';
  }

  Widget itemCard(Map<String, dynamic> item) {
    final theme = Theme.of(context), colors = theme.colorScheme;
    final status = (item['status'] ?? 'wish').toString();
    final removed = item['archived_at'] != null;
    final original = DateTime.tryParse(
      widget.plan['occasion_on']?.toString() ?? '',
    );
    final occasion = original == null
        ? null
        : OccasionRules.nextDate(
            original: original,
            annual: widget.plan['annual'] == true,
            today: DateTime.now(),
          );
    final arrives = DateTime.tryParse(
      item['estimated_delivery']?.toString() ?? '',
    );
    final late =
        arrives != null && occasion != null && arrives.isAfter(occasion);
    final link = (item['source_url'] ?? '').toString();
    return PlanPanel(
      accent: removed
          ? null
          : late
          ? colors.error
          : status == 'purchased'
          ? colors.tertiary
          : null,
      margin: const EdgeInsets.only(bottom: 6),
      child: Padding(
        padding: const EdgeInsetsDirectional.fromSTEB(12, 8, 4, 10),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        tt(item['title'].toString()),
                        style: theme.textTheme.titleMedium?.copyWith(
                          decoration: removed || status == 'cancelled'
                              ? TextDecoration.lineThrough
                              : null,
                        ),
                      ),
                      Text(
                        tt(
                          [
                            budgetStages[status] ?? 'Wishlist',
                            if (money(item).isNotEmpty) money(item),
                            if ((item['merchant'] ?? '').toString().isNotEmpty)
                              item['merchant'].toString(),
                            if (item['preference_score'] != null)
                              '★ ${item['preference_score']}',
                            if (item['product_rating'] != null)
                              'Shop ${item['product_rating']}/5',
                            if (removed) 'Removed',
                          ].join(' · '),
                        ),
                        style: theme.textTheme.bodySmall,
                      ),
                    ],
                  ),
                ),
                AnchoredMenuButton<String>(
                  tooltip: tt('More'),
                  onSelected: (v) {
                    switch (v) {
                      case 'reserve':
                        setStage(item, 'planned');
                      case 'ideas':
                        setStage(item, 'wish');
                      case 'undo':
                        setStage(item, 'planned');
                      case 'exclude':
                        setStage(item, 'cancelled');
                      case 'link':
                        openLink(link);
                      case 'edit':
                        edit(item);
                      case 'remove':
                        setRemoved(item);
                    }
                  },
                  itemBuilder: (_) => [
                    if (!removed &&
                        (status == 'wish' || status == 'shortlisted'))
                      iconMenuItem(
                        'reserve',
                        Icons.bookmark_add_outlined,
                        'Reserve',
                      ),
                    if (!removed && status == 'purchased')
                      iconMenuItem('undo', MenuIcons.reopen, 'Undo purchase'),
                    if (!removed &&
                        (status == 'planned' || status == 'cancelled'))
                      iconMenuItem(
                        'ideas',
                        Icons.lightbulb_outline,
                        'Back to ideas',
                      ),
                    if (!removed &&
                        status != 'cancelled' &&
                        status != 'purchased')
                      iconMenuItem('exclude', MenuIcons.cancel, 'Exclude'),
                    if (link.isNotEmpty)
                      iconMenuItem(
                        'link',
                        Icons.open_in_new,
                        'Open product link',
                      ),
                    if (!removed) iconMenuItem('edit', MenuIcons.edit, 'Edit'),
                    iconMenuItem(
                      'remove',
                      removed ? MenuIcons.restore : MenuIcons.remove,
                      removed ? 'Restore' : 'Remove',
                    ),
                  ],
                ),
              ],
            ),
            if ((status == 'planned' || status == 'purchased') &&
                ((item['order_number'] ?? '').toString().isNotEmpty ||
                    arrives != null ||
                    item['order_status'] != 'not_ordered'))
              Text(
                tt(
                  [
                    if (item['order_status'] != null &&
                        item['order_status'] != 'not_ordered')
                      (item['order_status']).toString().replaceAll('_', ' '),
                    if ((item['order_number'] ?? '').toString().isNotEmpty)
                      '#${item['order_number']}',
                    if (arrives != null)
                      'Arrives ${item['estimated_delivery']}',
                    if (late) 'after the occasion',
                  ].join(' · '),
                ),
                style: TextStyle(color: late ? colors.error : null),
              ),
            if ((item['notes'] ?? '').toString().isNotEmpty)
              Text(
                tt(item['notes'].toString()),
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.bodySmall,
              ),
            if (!removed && (status == 'planned' || status == 'purchased'))
              TextButton.icon(
                onPressed: busy ? null : () => purchase(item),
                icon: SpaceIcon(
                  status == 'planned'
                      ? Icons.shopping_bag_outlined
                      : Icons.local_shipping_outlined,
                  size: 18,
                ),
                label: Text(
                  tt(
                    status == 'planned'
                        ? 'Mark as purchased'
                        : 'Order and delivery',
                  ),
                ),
              ),
            if (item['source_activity_id'] != null)
              TextButton.icon(
                icon: const SpaceIcon(Icons.hub_outlined, size: 16),
                label: Text(tt('Source Activity')),
                onPressed: () => Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (_) => ActivityScreen(
                      id: item['source_activity_id'].toString(),
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget group(String title, IconData icon, List<Map<String, dynamic>> rows) {
    if (rows.isEmpty) return const SizedBox.shrink();
    final theme = Theme.of(context);
    return PlanPanel(
      margin: const EdgeInsets.only(bottom: 8),
      color: theme.colorScheme.surfaceContainerLow,
      child: ExpansionTile(
        key: ValueKey(title),
        leading: PlanSymbol(child: SpaceIcon(icon)),
        shape: const Border(),
        collapsedShape: const Border(),
        title: Text(
          '${tt(title)} (${rows.length})',
          style: theme.textTheme.titleMedium,
        ),
        childrenPadding: const EdgeInsets.fromLTRB(8, 0, 8, 8),
        children: [for (final r in rows) itemCard(r)],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context), colors = theme.colorScheme;
    return StreamBuilder<List<Map<String, dynamic>>>(
      stream: stream,
      builder: (context, snapshot) {
        if (snapshot.hasError) {
          return Text(
            tt('Could not load the gifts. Reopen the occasion to retry.'),
            style: TextStyle(color: colors.error),
          );
        }
        if (!snapshot.hasData) return const LinearProgressIndicator();
        final data = snapshot.data ?? const <Map<String, dynamic>>[];
        final budget = OccasionBudgetRules.summarize(widget.plan, data);
        final live = data.where((r) => r['archived_at'] == null).toList();
        List<Map<String, dynamic>> of(Set<String> s) =>
            live.where((r) => s.contains(r['status'])).toList();
        final ideas = of({'wish', 'shortlisted'}),
            reserved = of({'planned'}),
            bought = of({'purchased'}),
            excluded = of({'cancelled'});
        final removed = data.where((r) => r['archived_at'] != null).toList();
        final budgetHints = OccasionPlanningInsights.suggest(
          plan: widget.plan,
          budget: budget,
          items: data,
          today: DateTime.now(),
        );
        final ar = OneSpacePhrases.arabic;
        final d = SpaceDesign.of(context);
        final closed =
            widget.plan['archived_at'] != null ||
            {'celebrated', 'cancelled'}.contains(widget.plan['status']);
        String currency(double? value) => value == null
            ? tt('Not set')
            : '${budget.currency} ${value.toStringAsFixed(value % 1 == 0 ? 0 : 2)}';
        return FutureBuilder<List<Map<String, dynamic>>>(
          future: _lists,
          builder: (context, saved) {
            final lists = saved.data ?? const <Map<String, dynamic>>[];
            final gifts = reserved.length + bought.length;
            final active =
                _selected ??
                (gifts > 0
                    ? _Step.gifts
                    : lists.isNotEmpty
                    ? _Step.lists
                    : _Step.options);
            Widget step(
              _Step stage,
              String title,
              String art,
              String summary,
              List<Widget> Function() children,
            ) {
              final open = !_collapsed && active == stage;
              return PlanPanel(
                key: _anchors[stage],
                color: open
                    ? d.soft
                    : d.tint(switch (stage) {
                        _Step.options => 'amber',
                        _Step.lists => 'blue',
                        _Step.gifts => 'rose',
                      }),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    ListTile(
                      contentPadding: const EdgeInsetsDirectional.fromSTEB(
                        12,
                        6,
                        12,
                        6,
                      ),
                      leading: SpaceArt(art, width: 48),
                      title: Text(title, style: d.title(19)),
                      subtitle: Text(
                        summary,
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: d.sub,
                        ),
                      ),
                      selected: open,
                      trailing: SpaceIcon(
                        open
                            ? Icons.keyboard_arrow_up
                            : Icons.keyboard_arrow_down,
                      ),
                      onTap: open
                          ? () => setState(() => _collapsed = true)
                          : () => _reveal(stage),
                    ),
                    if (open)
                      Padding(
                        padding: const EdgeInsetsDirectional.fromSTEB(
                          12,
                          0,
                          12,
                          12,
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: children(),
                        ),
                      ),
                  ],
                ),
              );
            }

            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (error != null)
                  Text(tt(error!), style: TextStyle(color: colors.error)),
                PlanPanel(
                  color: d.tint('jade'),
                  child: ExpansionTile(
                    shape: const Border(),
                    collapsedShape: const Border(),
                    leading: const SpaceArt('budget', width: 44),
                    title: Text(tt('Occasion budget'), style: d.title(19)),
                    subtitle: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          budget.budget == null
                              ? tt('Not set')
                              : ar
                              ? 'المتبقي ${currency(budget.available)} من ${currency(budget.budget)}'
                              : '${currency(budget.available)} left of ${currency(budget.budget)}',
                          style: theme.textTheme.bodyMedium?.copyWith(
                            color: budget.overBudget ? d.danger : d.ink,
                          ),
                        ),
                        if (budget.budget != null)
                          PlanProgress(
                            budget.progress,
                            color: budget.overBudget ? d.danger : d.green,
                          ),
                      ],
                    ),
                    childrenPadding: const EdgeInsets.fromLTRB(12, 0, 12, 10),
                    children: [
                      PlanFields(
                        children: [
                          _BudgetStat(
                            label: tt('Wishlist (not deducted)'),
                            amount: currency(budget.wishlist),
                            icon: Icons.favorite_outline,
                          ),
                          _BudgetStat(
                            label: tt('Reserved'),
                            amount: currency(budget.planned),
                            icon: Icons.bookmark_border,
                          ),
                          _BudgetStat(
                            accent: d.green,
                            label: tt('Spent'),
                            amount: currency(budget.spent),
                            icon: Icons.receipt_long_outlined,
                          ),
                        ],
                      ),
                      if (!closed) ...[
                        for (final hint in budgetHints.where(
                          (h) => h.action != 'purchase',
                        ))
                          Padding(
                            padding: const EdgeInsets.only(top: 6),
                            child: Text(
                              hint.message,
                              style: theme.textTheme.bodySmall?.copyWith(
                                color: hint.code == 'over_budget'
                                    ? d.danger
                                    : d.sub,
                              ),
                            ),
                          ),
                        TextButton.icon(
                          onPressed: widget.onEditPlan,
                          icon: const SpaceIcon(Icons.edit_outlined, size: 17),
                          label: Text(
                            budget.budget == null
                                ? tt('Set a budget')
                                : ar
                                ? 'تعديل الميزانية'
                                : 'Edit budget',
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
                step(
                  _Step.options,
                  ar ? 'خيارات الهدايا' : 'Gift options',
                  'activities',
                  ideas.isEmpty
                      ? (ar
                            ? 'أضف أفكارك وأسعارها'
                            : 'Collect ideas and prices')
                      : ar
                      ? 'خيارات للمقارنة · ${ideas.length}'
                      : '${ideas.length} to consider',
                  () => [
                    if (!closed)
                      Align(
                        alignment: AlignmentDirectional.centerStart,
                        child: TextButton.icon(
                          onPressed: busy ? null : () => edit(),
                          icon: const SpaceIcon(Icons.add),
                          label: Text(tt('Add a gift option')),
                        ),
                      ),
                    for (final item in ideas.take(_showAll ? ideas.length : 3))
                      itemCard(item),
                    if (ideas.length > 3)
                      TextButton(
                        onPressed: () => setState(() => _showAll = !_showAll),
                        child: Text(
                          _showAll
                              ? ar
                                    ? 'عرض أقل'
                                    : 'Show less'
                              : ar
                              ? 'عرض كل الخيارات (${ideas.length})'
                              : 'Show all options (${ideas.length})',
                        ),
                      ),
                    if (!closed && ideas.isNotEmpty)
                      for (final hint in budgetHints.where(
                        (h) => h.code == 'approaching',
                      ))
                        Padding(
                          padding: const EdgeInsetsDirectional.fromSTEB(
                            8,
                            4,
                            8,
                            10,
                          ),
                          child: Text(
                            hint.message,
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: d.amber,
                            ),
                          ),
                        ),
                    if (!closed && ideas.isNotEmpty)
                      FilledButton.tonalIcon(
                        onPressed: busy
                            ? null
                            : () => compareCombinations(data),
                        icon: const SpaceIcon(Icons.compare_arrows),
                        label: Text(
                          tt('Compare and save gift lists'),
                          textAlign: TextAlign.center,
                        ),
                      ),
                    group('Excluded', Icons.block, excluded),
                    group('Removed', Icons.delete_outline, removed),
                  ],
                ),
                step(
                  _Step.lists,
                  tt('Saved gift lists'),
                  'tasks',
                  lists.isEmpty
                      ? (ar
                            ? 'قارن واختر مجموعة هدايا'
                            : 'Compare and choose a combination')
                      : ar
                      ? 'قوائم محفوظة · ${lists.length}'
                      : '${lists.length} saved',
                  () => [
                    if (saved.connectionState == ConnectionState.waiting)
                      const LinearProgressIndicator()
                    else if (saved.hasError)
                      TextButton.icon(
                        onPressed: () => setState(_loadLists),
                        icon: const SpaceIcon(Icons.refresh),
                        label: Text(
                          ar
                              ? 'تعذّر تحميل القوائم. أعد المحاولة'
                              : 'Could not load lists. Retry',
                        ),
                      )
                    else ...[
                      for (final list in lists)
                        _GiftList(
                          key: ValueKey(list['id']),
                          plan: widget.plan,
                          proposal: list,
                          items: data,
                          closed: closed,
                          busy: busy,
                          onUse: () => _useList(list),
                          onView: () => _reveal(_Step.gifts),
                        ),
                      if (!closed)
                        TextButton.icon(
                          onPressed: busy
                              ? null
                              : ideas.isEmpty
                              ? () => edit()
                              : () => compareCombinations(data),
                          icon: const SpaceIcon(Icons.add),
                          label: Text(
                            ideas.isEmpty
                                ? tt('Add a gift option')
                                : ar
                                ? 'تكوين قائمة جديدة'
                                : 'Build a gift list',
                          ),
                        ),
                    ],
                  ],
                ),
                step(
                  _Step.gifts,
                  tt('Gifts'),
                  'occasions',
                  gifts == 0
                      ? (ar
                            ? 'شراء الهدايا وتجهيزها'
                            : 'Buy and prepare your gifts')
                      : ar
                      ? 'لشراء ${reserved.length} · تم شراء ${bought.length}'
                      : '${reserved.length} to buy · ${bought.length} purchased',
                  () => [
                    if (gifts == 0) ...[
                      Text(
                        ar
                            ? 'اختر قائمة محفوظة لحجز الهدايا هنا.'
                            : 'Choose a saved list to reserve its gifts here.',
                      ),
                      if (!closed)
                        TextButton(
                          onPressed: () => _reveal(
                            lists.isEmpty ? _Step.options : _Step.lists,
                          ),
                          child: Text(
                            lists.isNotEmpty
                                ? tt('Saved gift lists')
                                : ar
                                ? 'خيارات الهدايا'
                                : 'Gift options',
                          ),
                        ),
                    ],
                    if (reserved.isNotEmpty)
                      PlanChapter(
                        Icons.shopping_bag_outlined,
                        ar ? 'للشراء' : 'To buy',
                      ),
                    for (final row in reserved) itemCard(row),
                    if (bought.isNotEmpty)
                      PlanChapter(
                        Icons.local_shipping_outlined,
                        tt('Purchased'),
                      ),
                    for (final row in bought) itemCard(row),
                    if (!closed && gifts > 0)
                      Align(
                        alignment: AlignmentDirectional.centerStart,
                        child: TextButton.icon(
                          onPressed: widget.onEditPlan,
                          icon: const SpaceIcon(Icons.notifications_outlined),
                          label: Text(
                            ar
                                ? 'تغيير موعد بدء التحضير'
                                : 'Change when preparation starts',
                          ),
                        ),
                      ),
                  ],
                ),
              ],
            );
          },
        );
      },
    );
  }
}

class _BudgetStat extends StatelessWidget {
  const _BudgetStat({
    required this.label,
    required this.amount,
    required this.icon,
    this.accent,
  });
  final Color? accent;
  final String label, amount;
  final IconData icon;
  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.all(10),
    decoration: BoxDecoration(
      color: Theme.of(context).colorScheme.surface.withValues(alpha: .65),
      borderRadius: BorderRadius.circular(16),
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            SpaceIcon(
              icon,
              size: 15,
              color: accent ?? Theme.of(context).colorScheme.primary,
            ),
            const SizedBox(width: 5),
            Expanded(
              child: Text(
                tt(label),
                style: Theme.of(context).textTheme.labelSmall,
              ),
            ),
          ],
        ),
        Text(
          tt(amount),
          style: Theme.of(context).textTheme.titleSmall
              ?.copyWith(fontWeight: FontWeight.bold),
        ),
      ],
    ),
  );
}

class _GiftList extends StatelessWidget {
  const _GiftList({
    super.key,
    required this.plan,
    required this.proposal,
    required this.items,
    required this.closed,
    required this.busy,
    required this.onUse,
    required this.onView,
  });
  final Map<String, dynamic> plan, proposal;
  final List<Map<String, dynamic>> items;
  final bool closed, busy;
  final VoidCallback onUse, onView;

  @override
  Widget build(BuildContext context) {
    final d = SpaceDesign.of(context);
    final ar = OneSpacePhrases.arabic;
    final ids = <String>{
      for (final link
          in (proposal['occasion_proposal_items'] as List? ?? const []))
        link['item_id'].toString(),
    };
    final selection = OccasionGiftSelection(plan: plan, items: items, ids: ids);
    final projected = selection.after;
    final used =
        proposal['status'] == 'approved' && selection.toReserve.isEmpty;
    final incomplete = selection.unpriced > 0 || selection.foreign > 0;
    final title = proposal['title'].toString();
    final notes = (proposal['notes'] ?? '').toString();
    String price(double amount) =>
        '${projected.currency} ${amount.toStringAsFixed(2)}';
    return PlanPanel(
      color: d.tint('blue'),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 12, 12, 4),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(title, style: Theme.of(context).textTheme.titleMedium),
            const SizedBox(height: 4),
            Text(selection.chosen.map((i) => i['title']).join(' · ')),
            if (notes.isNotEmpty)
              Text(notes, style: Theme.of(context).textTheme.bodySmall),
            if (!selection.available)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Text(
                  ar
                      ? 'تتضمن هذه القائمة خيارًا محذوفًا أو مستبعدًا.'
                      : 'This list contains a removed or excluded option.',
                  style: TextStyle(color: d.danger),
                ),
              )
            else ...[
              const SizedBox(height: 6),
              Text(
                tt('Estimated total: ') + price(selection.total),
                style: Theme.of(context).textTheme.titleSmall,
              ),
              if (incomplete)
                Text(
                  ar
                      ? 'الإجمالي لا يشمل الأسعار الناقصة والعملات الأخرى.'
                      : 'Missing prices and other currencies are excluded.',
                ),
              if (!used && projected.available != null)
                Text(
                  ar
                      ? 'المتبقي بعد الاختيار ${price(projected.available!)}'
                      : '${price(projected.available!)} left after selection',
                  style: TextStyle(
                    color: projected.overBudget ? d.danger : d.sub,
                  ),
                ),
              if (!used && projected.committed > selection.total)
                Text(
                  ar
                      ? 'تبقى حجوزاتك ومشترياتك السابقة.'
                      : 'Your other reservations and purchases stay in Gifts.',
                  style: Theme.of(context).textTheme.bodySmall,
                ),
              if (!closed || used)
                Align(
                  alignment: AlignmentDirectional.centerEnd,
                  child: TextButton.icon(
                    onPressed: busy
                        ? null
                        : used
                        ? onView
                        : onUse,
                    icon: SpaceIcon(
                      used
                          ? Icons.check_circle_outline
                          : Icons.playlist_add_check,
                    ),
                    label: Text(
                      used
                          ? '${tt('In use')} · ${tt('Gifts')}'
                          : tt('Use this list'),
                    ),
                  ),
                ),
            ],
          ],
        ),
      ),
    );
  }
}
