import 'package:material_ui/material_ui.dart';
import 'package:onespace/l10n/phrases.dart';

import '../../core/form_kit.dart';
import '../../core/preferred_currency.dart';
import 'fin_budget.dart';
import 'fin_data.dart';
import 'fin_item_screen.dart';
import 'fin_income_editor.dart' show incomeTypeLabel;
import 'fin_money.dart';
import 'fin_plan.dart';
import 'fin_fx.dart';
import 'fin_cards.dart';
import 'fin_together.dart';
import 'fin_widgets.dart';

/// Finances iteration 2 (28 Nov 2026): the Pay tab (income sources, bills
/// grouped by paycheck, reserved funds) and the Budgets tab (budgets with
/// alerts, category totals, the month-end prompt).

const _horizonMonths = 2;

/// The paychecks in the Pay view: from the last pay before today to two months ahead.
List<Paycheck> payWindow(FinSnapshot d) {
  final all = paychecks(d.pairs(d.incomes), d.today, from: d.today.addMonths(-2), until: d.today.addMonths(_horizonMonths));
  final past = all.where((p) => !p.on.isAfter(d.today)).toList();
  final from = past.isEmpty ? d.today : past.last.on;
  return all.where((p) => !p.on.isBefore(from)).toList();
}

/// Open bill and installment payments up to the end of the Pay view.
List<DuePayment> duePayments(FinSnapshot d) => [
      for (final item in d.payables)
        for (final s in paymentStates(item.plan, d.recordsOf(item.id), d.today, until: d.today.addMonths(_horizonMonths)))
          if (s.isOpen && s.status != PayStatus.notDone) DuePayment(item.id, item.title, item.plan.currency, s),
    ];

/// What each reserve had already set aside before [from].
Map<String, Amount> reservedBefore(FinSnapshot d, Day from) {
  final earlier = paychecks(d.pairs(d.incomes), d.today, from: Day(2000, 1, 1), until: from.addDays(-1));
  return {for (final r in d.reserves) r.id: r.reservedSoFar(earlier, from.addDays(-1))};
}

class PayTab extends StatelessWidget {
  const PayTab({super.key, required this.data, required this.open, required this.onAddIncome, required this.reload});
  final FinSnapshot data;
  final Future<void> Function(Widget) open;
  final VoidCallback onAddIncome;
  final Future<void> Function() reload;

  @override
  Widget build(BuildContext context) {
    final d = data;
    final theme = Theme.of(context);
    final pays = payWindow(d);
    final groups = groupByPaycheck(pays, duePayments(d), reserves: d.reserves,
        alreadyReserved: pays.isEmpty ? const {} : reservedBefore(d, pays.first.on));
    final allPays = paychecks(d.pairs(d.incomes), d.today, from: Day(2000, 1, 1), until: d.today.addMonths(36));
    return ListView(padding: const EdgeInsets.fromLTRB(16, 12, 16, 120), children: [
      _title(context, tt('Income')),
      if (d.incomes.isEmpty) Card(child: ListTile(
        leading: const Icon(Icons.savings_outlined),
        title: Text(tt('Income is optional')),
        subtitle: Text(tt('Add your salary or other income to see your bills grouped by paycheck.')),
        trailing: TextButton(onPressed: onAddIncome, child: Text(tt('Add income'))),
      )),
      for (final i in d.incomes) Card(margin: const EdgeInsets.only(bottom: 8), child: ListTile(
        leading: const Icon(Icons.savings_outlined),
        title: Text(i.title),
        subtitle: Text([incomeTypeLabel(i.incomeType), frequencyText(i.plan), if (i.payer != null) i.payer!,
          if (i.paused) tt('Paused')].join(' · ')),
        trailing: Text(money(i.plan.amount, i.plan.currency), style: const TextStyle(fontWeight: FontWeight.w700)),
        onTap: () => open(FinItemScreen(itemId: i.id)),
      )),
      const SizedBox(height: 12),
      _title(context, tt('Bills by paycheck')),
      if (groups.isEmpty) Text(tt('Nothing due in the next two months.')),
      for (final g in groups) Card(margin: const EdgeInsets.only(bottom: 10), child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            Icon(g.pay == null ? Icons.hourglass_top : Icons.payments_outlined, color: theme.colorScheme.primary),
            const SizedBox(width: 8),
            Expanded(child: Text(g.pay == null
                ? tt(pays.isEmpty ? 'Before your next pay' : 'Earlier and still open')
                : '${g.pay!.sourceTitle} · ${dayText(context, g.pay!.on)}',
              style: theme.textTheme.titleSmall)),
            if (g.pay != null) Text(money(g.pay!.amount, g.pay!.currency), style: const TextStyle(fontWeight: FontWeight.w700)),
          ]),
          if (g.pay != null) Padding(padding: const EdgeInsets.only(left: 32), child: StatusChip(g.pay!.state.status, income: true)),
          const Divider(),
          if (g.payments.isEmpty && g.reserved.isEmpty) Text(tt('No bills from this pay.')),
          for (final p in g.payments) InkWell(
            onTap: () => open(FinItemScreen(itemId: p.itemId)),
            child: Padding(padding: const EdgeInsets.symmetric(vertical: 4), child: Row(children: [
              Expanded(child: Text('${dayText(context, p.due)} · ${p.title}', maxLines: 1, overflow: TextOverflow.ellipsis)),
              Text(money(p.state.remaining, p.currency)),
            ]))),
          for (final (r, amount) in g.reserved) Padding(padding: const EdgeInsets.symmetric(vertical: 4), child: Row(children: [
            Icon(Icons.bookmark_outline, size: 16, color: theme.colorScheme.primary),
            const SizedBox(width: 4),
            Expanded(child: Text('${tt('Reserved')}: ${r.title}', maxLines: 1, overflow: TextOverflow.ellipsis)),
            Text(money(amount, r.currency)),
          ])),
          const Divider(),
          Text('${tt('Left')}: ${moneyTotals(g.left)}', style: TextStyle(fontWeight: FontWeight.w700,
            color: g.left.asMap.values.any((a) => a.isNegative) ? theme.colorScheme.error : Colors.green.shade700)),
        ]))),
      const SizedBox(height: 12),
      Row(children: [
        Expanded(child: _title(context, tt('Reserved funds'))),
        TextButton.icon(onPressed: () async {
          if (await showReserveEditor(context, data: d) == true) await reload();
        }, icon: const Icon(Icons.add, size: 18), label: Text(tt('Reserve'))),
      ]),
      Text(tt('Set money aside from each pay for a bigger bill later. Nothing is moved; it is only earmarked.'),
        style: theme.textTheme.bodySmall),
      const SizedBox(height: 6),
      for (final r in d.reserves) Card(margin: const EdgeInsets.only(bottom: 8), child: ListTile(
        title: Text(r.title),
        subtitle: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          LinearProgressIndicator(value: _fraction(r.reservedSoFar(allPays, d.today), r.target), minHeight: 6,
            borderRadius: BorderRadius.circular(3)),
          const SizedBox(height: 4),
          Text('${money(r.reservedSoFar(allPays, d.today), r.currency)} / ${money(r.target, r.currency)} · '
            '${money(r.perPay, r.currency)} ${tt('per pay')}'),
          if (r.neededOn != null) Text(r.shortOnNeededDay(allPays).isPositive
              ? '${tt('Short on')} ${dayText(context, r.neededOn!)}: ${money(r.shortOnNeededDay(allPays), r.currency)}'
              : '${tt('Ready by')} ${dayText(context, r.neededOn!)}',
            style: TextStyle(color: r.shortOnNeededDay(allPays).isPositive ? theme.colorScheme.error : Colors.green.shade700)),
        ]),
        onTap: () async {
          if (await showReserveEditor(context, data: d, existing: r) == true) await reload();
        },
      )),
      const SizedBox(height: 12),
      TransfersSection(data: d, reload: reload),
    ]);
  }
}

double _fraction(Amount part, Amount whole) {
  // Display only: a progress bar needs a fraction; money stays exact elsewhere.
  if (!whole.isPositive) return 0;
  final permille = (part.units * BigInt.from(1000) ~/ whole.units).toInt().clamp(0, 1000);
  return permille / 1000;
}

Widget _title(BuildContext context, String text) => Padding(padding: const EdgeInsets.only(bottom: 6, top: 4),
  child: Text(text, style: Theme.of(context).textTheme.titleSmall?.copyWith(
    color: Theme.of(context).colorScheme.primary, fontWeight: FontWeight.w700)));

// ---------------------------------------------------------------------------
// Reserve editor

Future<bool?> showReserveEditor(BuildContext context, {required FinSnapshot data, Reserve? existing}) =>
    showModalBottomSheet<bool>(context: context, isScrollControlled: true, showDragHandle: true,
      builder: (_) => _ReserveEditor(data: data, existing: existing));

class _ReserveEditor extends StatefulWidget {
  const _ReserveEditor({required this.data, this.existing});
  final FinSnapshot data;
  final Reserve? existing;
  @override
  State<_ReserveEditor> createState() => _ReserveEditorState();
}

class _ReserveEditorState extends State<_ReserveEditor> {
  final title = TextEditingController();
  final target = TextEditingController();
  final perPay = TextEditingController();
  String currency = PreferredCurrency.code;
  String? sourceId;
  String? forItemId;
  DateTime? neededOn;
  bool saving = false;
  String? problem;

  @override
  void initState() {
    super.initState();
    final r = widget.existing;
    if (r != null) {
      title.text = r.title;
      target.text = r.target.toInput();
      perPay.text = r.perPay.toInput();
      currency = r.currency;
      sourceId = r.sourceId;
      forItemId = r.itemId;
      if (r.neededOn != null) neededOn = DateTime(r.neededOn!.year, r.neededOn!.month, r.neededOn!.day);
    } else if (widget.data.incomes.length == 1) {
      sourceId = widget.data.incomes.first.id;
      currency = widget.data.incomes.first.plan.currency;
    }
  }

  @override
  void dispose() {
    title.dispose();
    target.dispose();
    perPay.dispose();
    super.dispose();
  }

  /// A suggestion for the amount per pay: the target spread over the pays until it is needed.
  Amount? _suggestion() {
    final t = Amount.tryParse(target.text);
    if (t == null || neededOn == null) return null;
    final d = widget.data;
    final needed = Day(neededOn!.year, neededOn!.month, neededOn!.day);
    final pays = paychecks(d.pairs(d.incomes.where((i) => sourceId == null || i.id == sourceId).toList()), d.today,
        from: d.today, until: needed).where((p) => p.currency == currency).length;
    if (pays == 0) return null;
    return suggestedPerPay(t, pays, currencyDecimals(currency));
  }

  Future<void> _save() async {
    final t = Amount.tryParse(target.text), p = Amount.tryParse(perPay.text);
    if (title.text.trim().isEmpty || t == null || !t.isPositive || p == null || !p.isPositive) {
      setState(() => problem = tt('Fill in the name, the target and the amount per pay.'));
      return;
    }
    setState(() { saving = true; problem = null; });
    final dec = currencyDecimals(currency);
    try {
      await FinRepo.saveReserve({
        'title': title.text.trim(), 'currency': currency, 'target_amount': t.rounded(dec).toDb(),
        'per_pay_amount': p.rounded(dec).toDb(),
        if (widget.existing == null) 'start_on': FinRepo.today().toDb(),
        'needed_on': neededOn == null ? null : Day(neededOn!.year, neededOn!.month, neededOn!.day).toDb(),
        'source_item_id': sourceId, 'for_item_id': forItemId,
      }, id: widget.existing?.id);
      if (mounted) Navigator.pop(context, true);
    } catch (_) {
      if (mounted) setState(() { saving = false; problem = tt('Could not save. Check your connection and try again.'); });
    }
  }

  @override
  Widget build(BuildContext context) {
    final d = widget.data;
    final suggestion = _suggestion();
    return SafeArea(child: SingleChildScrollView(
      padding: EdgeInsets.fromLTRB(20, 0, 20, 20 + MediaQuery.viewInsetsOf(context).bottom),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(tt(widget.existing == null ? 'New reserve' : 'Edit reserve'), style: Theme.of(context).textTheme.titleLarge),
        const SizedBox(height: 12),
        TextField(controller: title, maxLength: 120, onChanged: (_) => setState(() {}),
          decoration: InputDecoration(labelText: tt('What is it for? *'), hintText: tt('For example yearly insurance'),
            border: const OutlineInputBorder())),
        Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Expanded(child: TextField(controller: target, keyboardType: const TextInputType.numberWithOptions(decimal: true),
            onChanged: (_) => setState(() {}),
            decoration: InputDecoration(labelText: tt('Target *'), border: const OutlineInputBorder()))),
          const SizedBox(width: 10),
          Expanded(child: ChoicePickerField<String>(label: tt('Currency'), shownAs: (c) => c, selected: currency, icon: Icons.payments_outlined,
            options: PreferredCurrency.choices(OneSpacePhrases.lang), onSelected: (c) => setState(() => currency = c ?? currency))),
        ]),
        DateField(label: tt('Needed by'), value: neededOn, onChanged: (v) => setState(() => neededOn = v)),
        if (d.incomes.isNotEmpty) ChoicePickerField<String>(label: tt('From which pay'), selected: sourceId,
          noneLabel: 'Every pay', icon: Icons.savings_outlined,
          options: {for (final i in d.incomes) i.id: i.title}, onSelected: (v) => setState(() => sourceId = v)),
        if (d.payables.isNotEmpty) ChoicePickerField<String>(label: tt('For which bill (optional)'), selected: forItemId,
          noneLabel: 'Nothing in particular', icon: Icons.receipt_long_outlined,
          options: {for (final i in d.payables) i.id: i.title}, onSelected: (v) => setState(() => forItemId = v)),
        TextField(controller: perPay, keyboardType: const TextInputType.numberWithOptions(decimal: true),
          onChanged: (_) => setState(() {}),
          decoration: InputDecoration(labelText: '${tt('Set aside per pay')} ($currency) *', border: const OutlineInputBorder())),
        if (suggestion != null) TextButton(onPressed: () => setState(() => perPay.text = suggestion.toInput()),
          child: Text('${tt('Suggested')}: ${money(suggestion, currency)}')),
        if (d.incomes.isEmpty) Padding(padding: const EdgeInsets.only(top: 8), child: Text(
          tt('Add your income first, so OneSpace knows when you are paid.'), style: Theme.of(context).textTheme.bodySmall)),
        if (problem != null) Padding(padding: const EdgeInsets.only(top: 8),
          child: Text(problem!, style: TextStyle(color: Theme.of(context).colorScheme.error))),
        const SizedBox(height: 12),
        Row(children: [
          if (widget.existing != null) TextButton(onPressed: saving ? null : () async {
            await FinRepo.archiveReserve(widget.existing!.id);
            if (context.mounted) Navigator.pop(context, true);
          }, child: Text(tt('Remove'))),
          const Spacer(),
          FilledButton(onPressed: saving ? null : _save, child: Text(tt('Save'))),
        ]),
      ])));
  }
}

// ---------------------------------------------------------------------------
// Budgets tab

class BudgetLine {
  BudgetLine(this.key, this.name, this.budget, this.spent, {this.approximate = false});
  final bool approximate;
  final String key, name;
  final Budget budget;
  final Amount spent;
  int get level => budgetLevel(spent, budget.amount);
  int get percent => budgetPercent(spent, budget.amount);
}

/// Every budget of [month] with what it has used, in its own currency.
/// What was actually spent: bills and plans as paid, plus transfer fees and
/// support sent (A14; moving your own money is not spending).
List<SpentEntry> spentEntries(FinSnapshot d) => [
      ...paidEntries(d.pairs(d.payables)),
      for (final t in d.liveTransfers)
        for (final c in transferSpending(kind: t.kind, fromCurrency: t.fromCurrency, fromAmount: t.fromAmount,
            feeCurrency: t.feeCurrency, fee: t.fee).currencies)
          SpentEntry('transfer:${t.id}', null, c, transferSpending(kind: t.kind, fromCurrency: t.fromCurrency,
            fromAmount: t.fromAmount, feeCurrency: t.feeCurrency, fee: t.fee).of(c), t.on),
      // Iteration 4: card interest and fees are spending; paying the card is not
      // (the purchases were already counted where they were made).
      for (final c in d.cards)
        for (final s in d.statementsOf(c.id))
          for (final (p, share) in s.chargesShare())
            if (share.isPositive) SpentEntry(c.id, c.categoryId, c.plan.currency, share, p.paidOn),
    ];

List<BudgetLine> budgetLines(FinSnapshot d, Day month) {
  final paid = spentEntries(d);
  final cats = categoryTotals(month, paid, d.spendingTotals);
  final out = <BudgetLine>[];
  for (final b in withBillBudgets(d.budgets, [for (final i in d.payables) i.plan])) {
    final name = switch (b.scope) {
      BudgetScope.overall => tt('Overall'),
      BudgetScope.category => tt(d.categories[b.categoryId]?.label ?? 'Category'),
      BudgetScope.item => d.item(b.itemId ?? '')?.title ?? tt('Item'),
    };
    // Gap 5: spending in other currencies counts too, at the rate of its own day.
    final across = budgetSpentAcross(b, month, paid, d.spendingTotals, d.history);
    out.add(BudgetLine(b.id, name, b, d.history == null ? budgetSpent(b, cats, paid, month) : across.amount,
      approximate: across.approximate));
  }
  out.sort((a, b) => b.percent.compareTo(a.percent));
  return out;
}

/// Sends this month's new budget alerts (A10). Safe to call on every load:
/// each level is recorded once per budget and month by the database.
Future<void> sendNewBudgetAlerts(FinSnapshot d) async {
  final month = monthStart(d.today);
  for (final line in budgetLines(d, d.today)) {
    final sent = d.alerts['${line.key}|${month.toDb()}'] ?? const <int>{};
    final level = alertToSend(line.level, sent);
    if (level != null) await FinRepo.sendBudgetAlert(line.key, month, level, line.name, translate: tt);
  }
}

class BudgetsTab extends StatefulWidget {
  const BudgetsTab({super.key, required this.data, required this.reload});
  final FinSnapshot data;
  final Future<void> Function() reload;
  @override
  State<BudgetsTab> createState() => _BudgetsTabState();
}

class _BudgetsTabState extends State<BudgetsTab> {
  int monthsBack = 0;

  @override
  Widget build(BuildContext context) {
    final d = widget.data;
    final theme = Theme.of(context);
    final month = monthStart(d.today).addMonths(-monthsBack);
    final lines = budgetLines(d, month);
    final paid = spentEntries(d);
    final cats = categoryTotals(month, paid, d.spendingTotals);
    final loc = MaterialLocalizations.of(context);
    return ListView(padding: const EdgeInsets.fromLTRB(16, 12, 16, 120), children: [
      Row(children: [
        IconButton(tooltip: tt('Previous month'), onPressed: monthsBack >= 11 ? null : () => setState(() => monthsBack++),
          icon: const Icon(Icons.chevron_left)),
        Expanded(child: Text(loc.formatMonthYear(DateTime(month.year, month.month)), textAlign: TextAlign.center,
          style: theme.textTheme.titleMedium)),
        IconButton(tooltip: tt('Next month'), onPressed: monthsBack == 0 ? null : () => setState(() => monthsBack--),
          icon: const Icon(Icons.chevron_right)),
      ]),
      Text(tt('Each month starts fresh: nothing left over is carried to the next month.'), style: theme.textTheme.bodySmall),
      const SizedBox(height: 10),
      Row(children: [
        Expanded(child: _title(context, tt('Budgets'))),
        TextButton.icon(onPressed: () async {
          if (await showBudgetEditor(context, data: d) == true) await widget.reload();
        }, icon: const Icon(Icons.add, size: 18), label: Text(tt('Budget'))),
      ]),
      if (lines.isEmpty) Text(tt('No budgets yet. Add one for a category, a bill or everything together.')),
      for (final l in lines) Card(margin: const EdgeInsets.only(bottom: 8), child: ListTile(
        title: Row(children: [
          Expanded(child: Text(l.name, maxLines: 1, overflow: TextOverflow.ellipsis)),
          Text('${l.percent}%', style: TextStyle(fontWeight: FontWeight.w800, color: _levelColor(context, l.level))),
        ]),
        subtitle: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          const SizedBox(height: 4),
          LinearProgressIndicator(value: _fraction(l.spent, l.budget.amount), minHeight: 6,
            color: _levelColor(context, l.level), borderRadius: BorderRadius.circular(3)),
          const SizedBox(height: 4),
          Text('${l.approximate ? '≈ ' : ''}${money(l.spent, l.budget.currency)} / ${money(l.budget.amount, l.budget.currency)}'
            '${l.level > 100 ? ' · ${tt('Exceeded')}' : ''}'),
        ]),
        onTap: l.key.startsWith('bill:') ? null : () async {
          if (await showBudgetEditor(context, data: d, existing: l.budget) == true) await widget.reload();
        },
      )),
      const SizedBox(height: 12),
      _title(context, tt('Spending by category')),
      Text(tt('Bills you marked paid count automatically. Add what else you spent in a category whenever you like; the latest total counts.'),
        style: theme.textTheme.bodySmall),
      const SizedBox(height: 6),
      for (final c in d.categories.values) Card(margin: const EdgeInsets.only(bottom: 8), child: ListTile(
        title: Text(tt(c.label)),
        subtitle: Text([
          if (!(cats[c.id]?.fromBills.isEmpty ?? true)) '${tt('Bills')}: ${moneyTotals(cats[c.id]!.fromBills)}',
          if (!(cats[c.id]?.entered.isEmpty ?? true)) '${tt('Other spending')}: ${moneyTotals(cats[c.id]!.entered)}',
        ].join(' · ').ifEmpty(tt('Nothing yet this month'))),
        trailing: Text(cats[c.id] == null ? '' : moneyTotals(cats[c.id]!.total), style: const TextStyle(fontWeight: FontWeight.w700)),
        onTap: () async {
          if (await showSpendingTotalSheet(context, category: c, month: month) == true) await widget.reload();
        },
      )),
      if (d.categories.isEmpty) Text(tt('Categories appear here once you give a bill a category or add a budget.')),
      const SizedBox(height: 12),
      SwitchListTile(contentPadding: EdgeInsets.zero, value: d.monthEndPrompt,
        title: Text(tt('Remind me at the end of each month')),
        subtitle: Text(tt('On the last day of the month, OneSpace asks you to enter what you spent.')),
        onChanged: (v) async {
          await FinRepo.setMonthEndPrompt(v, translate: tt);
          await widget.reload();
        }),
    ]);
  }

  Color _levelColor(BuildContext context, int level) => level > 100
      ? Theme.of(context).colorScheme.error
      : level >= 90 ? Colors.orange.shade800 : level >= 70 ? Colors.amber.shade800 : Colors.green.shade700;
}

extension on String {
  String ifEmpty(String other) => isEmpty ? other : this;
}

// ---------------------------------------------------------------------------
// Budget editor

Future<bool?> showBudgetEditor(BuildContext context, {required FinSnapshot data, Budget? existing}) =>
    showModalBottomSheet<bool>(context: context, isScrollControlled: true, showDragHandle: true,
      builder: (_) => _BudgetEditor(data: data, existing: existing));

class _BudgetEditor extends StatefulWidget {
  const _BudgetEditor({required this.data, this.existing});
  final FinSnapshot data;
  final Budget? existing;
  @override
  State<_BudgetEditor> createState() => _BudgetEditorState();
}

class _BudgetEditorState extends State<_BudgetEditor> {
  BudgetScope scope = BudgetScope.category;
  String? categoryChoice; // 'id:…' or 'key:…'
  String? itemId;
  String currency = PreferredCurrency.code;
  final amount = TextEditingController();
  bool saving = false;
  String? problem;

  @override
  void initState() {
    super.initState();
    final b = widget.existing;
    if (b != null) {
      scope = b.scope;
      categoryChoice = b.categoryId == null ? null : 'id:${b.categoryId}';
      itemId = b.itemId;
      currency = b.currency;
      amount.text = b.amount.toInput();
    }
  }

  @override
  void dispose() {
    amount.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final a = Amount.tryParse(amount.text);
    if (a == null || !a.isPositive) {
      setState(() => problem = tt('Enter the amount, for example 125.50'));
      return;
    }
    if (scope == BudgetScope.category && categoryChoice == null || scope == BudgetScope.item && itemId == null) {
      setState(() => problem = tt('Choose what the budget is for.'));
      return;
    }
    setState(() { saving = true; problem = null; });
    try {
      String? cat;
      if (scope == BudgetScope.category) {
        cat = categoryChoice!.startsWith('key:')
            ? await FinRepo.ensureBuiltInCategory(categoryChoice!.substring(4), widget.data.categories)
            : categoryChoice!.substring(3);
      }
      await FinRepo.saveBudget(scope: scope, currency: currency, amount: a.rounded(currencyDecimals(currency)),
        categoryId: cat, itemId: scope == BudgetScope.item ? itemId : null, replaceId: widget.existing?.id);
      if (mounted) Navigator.pop(context, true);
    } catch (_) {
      if (mounted) {
        setState(() { saving = false; problem = tt('Could not save. There may already be a budget for this; edit that one instead.'); });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final d = widget.data;
    final saved = {for (final c in d.categories.values) if (c.builtInKey != null) c.builtInKey};
    final catOptions = <String, String>{
      for (final c in d.categories.values) 'id:${c.id}': c.label,
      for (final e in finBuiltInCategories.entries) if (!saved.contains(e.key)) 'key:${e.key}': e.value,
    };
    final editing = widget.existing != null;
    return SafeArea(child: SingleChildScrollView(
      padding: EdgeInsets.fromLTRB(20, 0, 20, 20 + MediaQuery.viewInsetsOf(context).bottom),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(tt(editing ? 'Edit budget' : 'New budget'), style: Theme.of(context).textTheme.titleLarge),
        const SizedBox(height: 12),
        if (!editing) ChoiceRow<BudgetScope>(label: 'Budget for', selected: scope,
          onSelected: (s) => setState(() => scope = s ?? scope),
          options: const {BudgetScope.category: 'A category', BudgetScope.item: 'One bill', BudgetScope.overall: 'Everything'}),
        if (!editing && scope == BudgetScope.category) ChoicePickerField<String>(label: tt('Category'), selected: categoryChoice,
          icon: Icons.category_outlined, required: true, options: catOptions, onSelected: (v) => setState(() => categoryChoice = v)),
        if (!editing && scope == BudgetScope.item) ChoicePickerField<String>(label: tt('Bill'), selected: itemId,
          icon: Icons.receipt_long_outlined, required: true,
          options: {for (final i in d.payables) i.id: i.title},
          onSelected: (v) => setState(() {
            itemId = v;
            final it = d.item(v ?? '');
            if (it != null) currency = it.plan.currency;
          })),
        Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Expanded(child: TextField(controller: amount, keyboardType: const TextInputType.numberWithOptions(decimal: true),
            decoration: InputDecoration(labelText: tt('Per month *'), border: const OutlineInputBorder()))),
          const SizedBox(width: 10),
          Expanded(child: ChoicePickerField<String>(label: tt('Currency'), shownAs: (c) => c, selected: currency, icon: Icons.payments_outlined,
            options: PreferredCurrency.choices(OneSpacePhrases.lang), onSelected: (c) => setState(() => currency = c ?? currency))),
        ]),
        Text(tt('You get an alert at 70, 80, 90 and 100% and when it is exceeded, once each per month.'),
          style: Theme.of(context).textTheme.bodySmall),
        if (problem != null) Padding(padding: const EdgeInsets.only(top: 8),
          child: Text(problem!, style: TextStyle(color: Theme.of(context).colorScheme.error))),
        const SizedBox(height: 12),
        Row(children: [
          if (editing) TextButton(onPressed: saving ? null : () async {
            await FinRepo.archiveBudget(widget.existing!.id);
            if (context.mounted) Navigator.pop(context, true);
          }, child: Text(tt('Remove'))),
          const Spacer(),
          FilledButton(onPressed: saving ? null : _save, child: Text(tt('Save'))),
        ]),
      ])));
  }
}

// ---------------------------------------------------------------------------
// "Spent so far" for a category (A12)

Future<bool?> showSpendingTotalSheet(BuildContext context, {required FinCategory category, required Day month}) =>
    showModalBottomSheet<bool>(context: context, isScrollControlled: true, showDragHandle: true,
      builder: (_) => _SpendingSheet(category: category, month: month));

class _SpendingSheet extends StatefulWidget {
  const _SpendingSheet({required this.category, required this.month});
  final FinCategory category;
  final Day month;
  @override
  State<_SpendingSheet> createState() => _SpendingSheetState();
}

class _SpendingSheetState extends State<_SpendingSheet> {
  final amount = TextEditingController();
  String currency = PreferredCurrency.code;
  bool saving = false;
  String? problem;

  @override
  void dispose() {
    amount.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final a = Amount.tryParse(amount.text);
    if (a == null || a.isNegative) {
      setState(() => problem = tt('Enter the amount, for example 125.50'));
      return;
    }
    setState(() { saving = true; problem = null; });
    try {
      await FinRepo.addSpendingTotal(widget.category.id, widget.month, currency, a.rounded(currencyDecimals(currency)));
      if (mounted) Navigator.pop(context, true);
    } catch (_) {
      if (mounted) setState(() { saving = false; problem = tt('Could not save. Check your connection and try again.'); });
    }
  }

  @override
  Widget build(BuildContext context) {
    final loc = MaterialLocalizations.of(context);
    return SafeArea(child: SingleChildScrollView(
      padding: EdgeInsets.fromLTRB(20, 0, 20, 20 + MediaQuery.viewInsetsOf(context).bottom),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(tt(widget.category.label), style: Theme.of(context).textTheme.titleLarge),
        Text(loc.formatMonthYear(DateTime(widget.month.year, widget.month.month))),
        const SizedBox(height: 12),
        Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Expanded(child: TextField(controller: amount, autofocus: true,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            decoration: InputDecoration(labelText: tt('Spent so far this month (not bills) *'), border: const OutlineInputBorder()))),
          const SizedBox(width: 10),
          Expanded(child: ChoicePickerField<String>(label: tt('Currency'), shownAs: (c) => c, selected: currency, icon: Icons.payments_outlined,
            options: PreferredCurrency.choices(OneSpacePhrases.lang), onSelected: (c) => setState(() => currency = c ?? currency))),
        ]),
        Text(tt('Enter the total so far, not one purchase. A new total replaces the last one for this month.'),
          style: Theme.of(context).textTheme.bodySmall),
        if (problem != null) Padding(padding: const EdgeInsets.only(top: 8),
          child: Text(problem!, style: TextStyle(color: Theme.of(context).colorScheme.error))),
        const SizedBox(height: 12),
        SizedBox(width: double.infinity, child: FilledButton(onPressed: saving ? null : _save, child: Text(tt('Save')))),
      ])));
  }
}
