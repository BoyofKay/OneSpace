import 'package:onespace/features/subscriptions/subscription_access.dart';
import 'package:onespace/theme/space_icon.dart';

import 'occasion_budget_rules.dart';
import 'occasion_cost.dart';
import 'occasion_rules.dart';

import '../../core/editor_scaffold.dart' show EditorHeading;

import '../plans/plan_surfaces.dart';

import 'package:material_ui/material_ui.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:onespace/l10n/phrases.dart';

/// Compare and save alternative gift bundles without triggering purchases.
class OccasionCombinationPlanner extends StatefulWidget {
  const OccasionCombinationPlanner({
    super.key,
    required this.plan,
    required this.items,
  });
  final Map<String, dynamic> plan;
  final List<Map<String, dynamic>> items;
  @override
  State<OccasionCombinationPlanner> createState() => _CombinationState();
}

class _CombinationState extends State<OccasionCombinationPlanner> {
  final db = Supabase.instance.client;
  final selected = <String>{};
  final name = TextEditingController(), notes = TextEditingController();
  bool saving = false;
  String? error;
  @override
  void dispose() {
    name.dispose();
    notes.dispose();
    super.dispose();
  }

  Future<void> save() async {
    if (!SubscriptionScope.allowNew(context)) return;
    if (saving || selected.isEmpty) return;
    if (selected.length > 100) {
      setState(
        () => error = OneSpacePhrases.arabic
            ? 'اختر ١٠٠ هدية على الأكثر.'
            : 'Choose up to 100 gifts.',
      );
      return;
    }
    if (name.text.trim().isEmpty) {
      setState(() => error = 'Name this proposed combination.');
      return;
    }
    setState(() {
      saving = true;
      error = null;
    });
    try {
      await db.rpc(
        'save_occasion_proposal',
        params: {
          'p_plan_id': widget.plan['id'],
          'p_title': name.text.trim(),
          'p_item_ids': selected.toList(),
          'p_notes': notes.text.trim(),
        },
      );
      if (mounted) Navigator.of(context).pop(true);
    } on PostgrestException catch (e) {
      if (mounted) setState(() => error = e.message);
    } catch (_) {
      if (mounted) setState(() => error = 'Could not save the combination.');
    } finally {
      if (mounted) setState(() => saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final currency = widget.plan['currency']?.toString() ?? 'USD';
    final ar = OneSpacePhrases.arabic;
    String details(Map<String, dynamic> item) => [
      if ((item['merchant'] ?? '').toString().isNotEmpty)
        item['merchant'].toString(),
      if (item['estimated_delivery'] != null)
        '${ar ? 'الوصول' : 'Arrives'} ${item['estimated_delivery']}',
      if (item['preference_score'] != null)
        '${ar ? 'تقييمي' : 'My score'} ${item['preference_score']}/5',
      if (item['product_rating'] != null)
        '${ar ? 'تقييم المتجر' : 'Shop'} ${item['product_rating']}/5',
    ].join(' · ');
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
    final valid = widget.items
        .where(
          (i) =>
              i['archived_at'] == null &&
              i['plan_id'] == widget.plan['id'] &&
              OccasionGiftSelection.isOption(i),
        )
        .toList();
    final estimate = OccasionGiftSelection(
      plan: widget.plan,
      items: widget.items,
      ids: selected,
    );
    final chosen = estimate.chosen;
    final total = estimate.total;
    final budget = estimate.after.budget;
    final late =
        occasion != null &&
        chosen.any((i) {
          final arrival = DateTime.tryParse(
            i['estimated_delivery']?.toString() ?? '',
          );
          return arrival != null && arrival.isAfter(occasion);
        });
    final foreign = estimate.foreign;
    final unpriced = estimate.unpriced;
    return SafeArea(
      child: ListView(
        padding: EdgeInsetsDirectional.fromSTEB(
          16,
          10,
          16,
          MediaQuery.viewInsetsOf(context).bottom + 24,
        ),
        children: [
          EditorHeading(
            title: tt('Build a proposed gift list'),
            icon: Icons.card_giftcard_outlined,
            detail: tt(
              'Try different combinations before deciding. No orders or budget reservations are created.',
            ),
          ),
          const SizedBox(height: 12),
          for (final item in valid)
            PlanPanel(
              accent: selected.contains(item['id'].toString())
                  ? Theme.of(context).colorScheme.primary
                  : null,
              child: CheckboxListTile(
                controlAffinity: ListTileControlAffinity.leading,
                checkboxShape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(7),
                ),
                value: selected.contains(item['id'].toString()),
                onChanged: saving
                    ? null
                    : (v) => setState(() {
                        if (v == true) {
                          selected.add(item['id'].toString());
                        } else {
                          selected.remove(item['id'].toString());
                        }
                      }),
                title: Text(tt(item['title']?.toString() ?? 'Option')),
                subtitle: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    OccasionGiftCost(item, currency: currency),
                    if (details(item) case final info when info.isNotEmpty)
                      Text(info),
                  ],
                ),
              ),
            ),
          const Divider(),
          Text(
            tt('Selected: ') + chosen.length.toString(),
            style: Theme.of(context).textTheme.titleMedium,
          ),
          Text(
            '${tt('Estimated total: ')}$currency ${total.toStringAsFixed(2)}',
            style: Theme.of(context).textTheme.headlineSmall,
          ),
          if (budget != null && budget > 0)
            PlanProgress(
              estimate.after.progress,
              color: estimate.after.overBudget
                  ? Theme.of(context).colorScheme.error
                  : null,
            ),
          if (budget != null)
            Text(
              ar
                  ? 'المتبقي بعد الحجوزات والمشتريات وهذه القائمة $currency ${estimate.after.available!.toStringAsFixed(2)}'
                  : 'Left after purchases, reservations and this list $currency ${estimate.after.available!.toStringAsFixed(2)}',
              style: TextStyle(
                color: estimate.after.overBudget
                    ? Theme.of(context).colorScheme.error
                    : null,
              ),
            ),
          if (foreign > 0)
            Text(
              ar
                  ? 'عناصر بعملات أخرى لا يشملها الإجمالي · $foreign'
                  : 'Excluded from total due to currency · $foreign',
            ),
          if (unpriced > 0)
            Text(
              ar
                  ? 'عناصر دون سعر · $unpriced'
                  : 'Items without a price · $unpriced',
            ),
          if (late)
            Text(
              tt(
                'Delivery warning: a selected option arrives after the occasion.',
              ),
              style: TextStyle(color: Theme.of(context).colorScheme.error),
            ),
          const SizedBox(height: 12),
          PlanTitleField(
            icon: Icons.bookmark_add_outlined,
            child: TextField(
              controller: name,
              maxLength: 120,
              decoration: InputDecoration(
                labelText: tt('Proposed combination name'),
                border: OutlineInputBorder(),
              ),
            ),
          ),
          TextField(
            controller: notes,
            maxLength: 1000,
            maxLines: 2,
            decoration: InputDecoration(
              labelText: tt('Comparison notes (optional)'),
              border: OutlineInputBorder(),
            ),
          ),
          if (error != null)
            Text(
              tt(error!),
              style: TextStyle(color: Theme.of(context).colorScheme.error),
            ),
          FilledButton.icon(
            onPressed: saving || !estimate.available ? null : save,
            icon: const SpaceIcon(Icons.bookmark_add_outlined),
            label: Text(tt(saving ? 'Saving…' : 'Save proposed list')),
          ),
        ],
      ),
    );
  }
}
