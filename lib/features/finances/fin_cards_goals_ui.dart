import 'package:material_ui/material_ui.dart';
import 'package:onespace/l10n/phrases.dart';

import '../../core/form_kit.dart';
import '../../core/preferred_currency.dart';
import 'fin_cards.dart';
import 'fin_data.dart';
import 'fin_display.dart';
import 'fin_money.dart';
import 'fin_plan.dart';
import 'fin_widgets.dart';

/// Finances iteration 4 (28 Nov 2026): credit cards, savings goals, accounts
/// and wallets, categories and providers, and the Today card.

Widget _title(BuildContext context, String text) => Padding(padding: const EdgeInsets.only(bottom: 6, top: 4),
  child: Text(text, style: Theme.of(context).textTheme.titleSmall?.copyWith(
    color: Theme.of(context).colorScheme.primary, fontWeight: FontWeight.w700)));

String cardStatusLabel(CardStatus s) => tt(switch (s) {
      CardStatus.paidInFull => 'Paid in full',
      CardStatus.minimumMet => 'Minimum paid',
      CardStatus.belowMinimum => 'Minimum not paid yet',
      CardStatus.overdue => 'Overdue',
      CardStatus.nothingDue => 'Nothing to pay',
    });

Color cardStatusColor(BuildContext context, CardStatus s) => switch (s) {
      CardStatus.paidInFull || CardStatus.nothingDue => Colors.green.shade700,
      CardStatus.minimumMet => Colors.orange.shade800,
      CardStatus.belowMinimum => Theme.of(context).colorScheme.primary,
      CardStatus.overdue => Theme.of(context).colorScheme.error,
    };

Day _day(DateTime d) => Day(d.year, d.month, d.day);
DateTime _dt(Day d) => DateTime(d.year, d.month, d.day);

Future<bool> _textPrompt(BuildContext context, {required String title, required String label, String initial = '',
    required Future<void> Function(String) onSave, TextInputType? keyboard}) async {
  final c = TextEditingController(text: initial);
  final ok = await showDialog<bool>(context: context, builder: (ctx) => AlertDialog(scrollable: true,
    title: Text(title), content: TextField(controller: c, autofocus: true, keyboardType: keyboard, maxLength: 120,
      decoration: InputDecoration(labelText: label)),
    actions: [
      TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text(tt('Cancel'))),
      FilledButton(onPressed: () => Navigator.pop(ctx, true), child: Text(tt('Save'))),
    ]));
  if (ok != true || c.text.trim().isEmpty) return false;
  try {
    await onSave(c.text.trim());
    return true;
  } catch (_) {
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(tt('Could not save. Check your connection and try again.'))));
    }
    return false;
  }
}

// ---------------------------------------------------------------------------
// Cards tab

class CardsTab extends StatelessWidget {
  const CardsTab({super.key, required this.data, required this.reload});
  final FinSnapshot data;
  final Future<void> Function() reload;
  @override
  Widget build(BuildContext context) {
    final d = data;
    final cards = d.cards;
    final view = FxView(d);
    if (cards.isEmpty) {
      return ListView(children: [
        FinEmpty(icon: Icons.credit_card_outlined, title: tt('No cards yet'),
          text: tt('Add a credit card, then enter each statement: balance, minimum and due date. OneSpace reminds you before it is due.')),
        Center(child: FilledButton.icon(onPressed: () async {
          if (await showCardEditor(context, data: d) == true) await reload();
        }, icon: const Icon(Icons.add), label: Text(tt('Add a card')))),
      ]);
    }
    final owed = CurrencyTotals();
    for (final c in cards) {
      final s = d.statementsOf(c.id).firstOrNull;
      if (s != null) owed.add(c.plan.currency, s.leftToFull);
    }
    return ListView(padding: const EdgeInsets.fromLTRB(16, 12, 16, 120), children: [
      FigureTile(caption: tt('Left on card statements'), value: view.big(owed), sub: view.small(owed), icon: Icons.credit_card_outlined),
      const SizedBox(height: 12),
      for (final c in cards) Builder(builder: (context) {
        final s = d.statementsOf(c.id).firstOrNull;
        final u = s == null ? null : utilization(s.statement.balance, c.creditLimit);
        return Card(margin: const EdgeInsets.only(bottom: 8), child: ListTile(
          leading: const Icon(Icons.credit_card),
          title: Text(c.title),
          subtitle: s == null ? Text(tt('No statement yet')) : Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('${tt('Statement')} ${dayText(context, s.statement.statementOn)} · ${money(s.statement.balance, c.plan.currency)}'),
            Text('${tt('Due')} ${dayText(context, s.statement.dueOn)} · ${tt('minimum')} ${money(s.statement.minimum, c.plan.currency)}'),
            Text(cardStatusLabel(s.status), style: TextStyle(color: cardStatusColor(context, s.status), fontWeight: FontWeight.w600)),
            if (u != null) Text(tt('{}% of the limit used').replaceFirst('{}', '$u')),
          ]),
          trailing: const Icon(Icons.chevron_right),
          onTap: () async {
            await Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => CardScreen(cardId: c.id)));
            await reload();
          },
        ));
      }),
      Center(child: TextButton.icon(onPressed: () async {
        if (await showCardEditor(context, data: d) == true) await reload();
      }, icon: const Icon(Icons.add), label: Text(tt('Add a card')))),
    ]);
  }
}

Future<bool?> showCardEditor(BuildContext context, {required FinSnapshot data, FinItem? existing}) =>
    showModalBottomSheet<bool>(context: context, isScrollControlled: true, showDragHandle: true,
      builder: (_) => _CardEditor(data: data, existing: existing));

class _CardEditor extends StatefulWidget {
  const _CardEditor({required this.data, this.existing});
  final FinSnapshot data;
  final FinItem? existing;
  @override
  State<_CardEditor> createState() => _CardEditorState();
}

class _CardEditorState extends State<_CardEditor> {
  final name = TextEditingController();
  final limit = TextEditingController();
  final minPct = TextEditingController(text: '3');
  final minAmt = TextEditingController();
  late String currency = widget.data.home;
  int dueDay = 25, statementDay = 1;
  bool saving = false;
  String? problem;

  @override
  void initState() {
    super.initState();
    final e = widget.existing;
    if (e != null) {
      name.text = e.title;
      limit.text = e.creditLimit?.toInput() ?? '';
      minPct.text = e.minPercent?.toInput() ?? '';
      minAmt.text = e.minAmount?.toInput() ?? '';
      currency = e.plan.currency;
      dueDay = e.plan.dueDay;
      statementDay = e.statementDay ?? 1;
    }
  }

  @override
  void dispose() {
    for (final c in [name, limit, minPct, minAmt]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _save() async {
    if (name.text.trim().isEmpty) {
      setState(() => problem = tt('Give the card a name.'));
      return;
    }
    final pct = Amount.tryParse(minPct.text);
    if (pct != null && pct > Amount.whole(100)) {
      setState(() => problem = tt('Enter a percentage between 0 and 100.'));
      return;
    }
    setState(() { saving = true; problem = null; });
    final t = FinRepo.today();
    var first = Day(t.year, t.month, dueDay.clamp(1, Day.daysInMonth(t.year, t.month)));
    if (first.isBefore(t)) first = first.addMonths(1, dayOfMonth: dueDay);
    final dec = currencyDecimals(currency);
    try {
      await FinRepo.saveItem({
        if (widget.existing == null) 'kind': 'card',
        'title': name.text.trim(), 'currency': currency, 'amount': Amount.zero.toDb(),
        if (widget.existing == null) 'first_due_on': first.toDb(),
        if (widget.existing == null) 'due_day': dueDay,
        'frequency': 'monthly', 'end_kind': 'never', 'statement_day': statementDay,
        'credit_limit': Amount.tryParse(limit.text)?.rounded(dec).toDb(),
        'min_percent': pct?.rounded(4).toDb(),
        'min_amount': Amount.tryParse(minAmt.text)?.rounded(dec).toDb(),
      }, id: widget.existing?.id);
      if (mounted) Navigator.pop(context, true);
    } catch (_) {
      if (mounted) setState(() { saving = false; problem = tt('Could not save. Check your connection and try again.'); });
    }
  }

  @override
  Widget build(BuildContext context) => SafeArea(child: SingleChildScrollView(
    padding: EdgeInsets.fromLTRB(20, 0, 20, 20 + MediaQuery.viewInsetsOf(context).bottom),
    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Text(tt(widget.existing == null ? 'New card' : 'Edit card'), style: Theme.of(context).textTheme.titleLarge),
      const SizedBox(height: 12),
      TextField(controller: name, maxLength: 120, decoration: InputDecoration(labelText: tt('Card name *'),
        hintText: tt('For example the bank and the last 4 digits'), border: const OutlineInputBorder())),
      Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Expanded(child: TextField(controller: limit, keyboardType: const TextInputType.numberWithOptions(decimal: true),
          decoration: InputDecoration(labelText: tt('Credit limit (optional)'), border: const OutlineInputBorder()))),
        const SizedBox(width: 10),
        Expanded(child: IgnorePointer(ignoring: widget.existing != null, child: ChoicePickerField<String>(label: tt('Currency'), shownAs: (c) => c,
          selected: currency, icon: Icons.payments_outlined, options: PreferredCurrency.choices(OneSpacePhrases.lang),
          onSelected: (c) => setState(() => currency = c ?? currency)))),
      ]),
      Row(children: [
        Expanded(child: ChoicePickerField<int>(label: tt('Statement day'), selected: statementDay, icon: Icons.receipt_outlined,
          options: {for (var i = 1; i <= 31; i++) i: '$i'}, onSelected: (v) => setState(() => statementDay = v ?? statementDay))),
        const SizedBox(width: 10),
        Expanded(child: IgnorePointer(ignoring: widget.existing != null, child: ChoicePickerField<int>(label: tt('Payment due day'),
          selected: dueDay, icon: Icons.event_outlined,
          options: {for (var i = 1; i <= 31; i++) i: '$i'}, onSelected: (v) => setState(() => dueDay = v ?? dueDay)))),
      ]),
      _title(context, tt('Minimum payment')),
      Row(children: [
        Expanded(child: TextField(controller: minPct, keyboardType: const TextInputType.numberWithOptions(decimal: true),
          decoration: InputDecoration(labelText: tt('Percent of the balance'), suffixText: '%', border: const OutlineInputBorder()))),
        const SizedBox(width: 10),
        Expanded(child: TextField(controller: minAmt, keyboardType: const TextInputType.numberWithOptions(decimal: true),
          decoration: InputDecoration(labelText: '${tt('At least')} ($currency)', border: const OutlineInputBorder()))),
      ]),
      Padding(padding: const EdgeInsets.only(top: 6), child: Text(
        tt('Used to suggest the minimum when you enter a statement; you can always type the one on the statement.'),
        style: Theme.of(context).textTheme.bodySmall)),
      if (problem != null) Padding(padding: const EdgeInsets.only(top: 8),
        child: Text(problem!, style: TextStyle(color: Theme.of(context).colorScheme.error))),
      const SizedBox(height: 12),
      SizedBox(width: double.infinity, child: FilledButton(onPressed: saving ? null : _save, child: Text(tt('Save')))),
    ])));
}

/// One card: its statements, payments and the share of each payment that
/// went to charges.
class CardScreen extends StatefulWidget {
  const CardScreen({super.key, required this.cardId});
  final String cardId;
  @override
  State<CardScreen> createState() => _CardScreenState();
}

class _CardScreenState extends State<CardScreen> {
  FinSnapshot? data;
  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final d = await FinRepo.load();
      if (mounted) setState(() => data = d);
      FinRepo.healReminders(d, translate: tt);
    } catch (_) {}
  }

  @override
  Widget build(BuildContext context) {
    final d = data;
    final card = d?.item(widget.cardId);
    if (d == null || card == null) {
      return Scaffold(appBar: AppBar(), body: Center(child: d == null
          ? const CircularProgressIndicator() : Text(tt('This item is no longer available.'))));
    }
    final cur = card.plan.currency;
    final states = d.statementsOf(card.id);
    final theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(title: Text(card.title), actions: [
        PopupMenuButton<String>(onSelected: (c) async {
          if (c == 'edit' && await showCardEditor(context, data: d, existing: card) == true) await _load();
          if (c == 'archive') {
            await FinRepo.setArchived(card.id, true);
            if (context.mounted) Navigator.pop(context);
          }
        }, itemBuilder: (_) => [
          PopupMenuItem(value: 'edit', child: Text(tt('Edit'))),
          PopupMenuItem(value: 'archive', child: Text(tt('Archive'))),
        ]),
      ]),
      floatingActionButton: FloatingActionButton.extended(onPressed: () async {
        if (await showStatementSheet(context, card: card) == true) await _load();
      }, icon: const Icon(Icons.add), label: Text(tt('Add statement'))),
      body: RefreshIndicator(onRefresh: _load, child: ListView(padding: const EdgeInsets.fromLTRB(16, 12, 16, 120), children: [
        if (card.creditLimit != null) Text('${tt('Credit limit')}: ${money(card.creditLimit!, cur)}'),
        Text([
          if (card.statementDay != null) '${tt('Statement day')} ${card.statementDay}',
          '${tt('Payment due day')} ${card.plan.dueDay}',
        ].join(' · '), style: theme.textTheme.bodySmall),
        const SizedBox(height: 8),
        if (states.isEmpty) Text(tt('Enter your first statement: the balance, the minimum and the due date.')),
        for (final s in states) Card(margin: const EdgeInsets.only(bottom: 10), child: Padding(padding: const EdgeInsets.all(14),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              Expanded(child: Text('${tt('Statement')} ${dayText(context, s.statement.statementOn)}', style: theme.textTheme.titleSmall)),
              Text(money(s.statement.balance, cur), style: const TextStyle(fontWeight: FontWeight.w800)),
            ]),
            Text('${tt('Due')} ${dayText(context, s.statement.dueOn)} · ${tt('minimum')} ${money(s.statement.minimum, cur)}'
              '${(s.statement.charges ?? Amount.zero).isPositive ? ' · ${tt('charges')} ${money(s.statement.charges!, cur)}' : ''}'),
            Text(cardStatusLabel(s.status), style: TextStyle(color: cardStatusColor(context, s.status), fontWeight: FontWeight.w600)),
            Text('${tt('Paid')}: ${money(s.paid, cur)} · ${tt('Left')}: ${money(s.leftToFull, cur)}'
              '${s.leftToMinimum.isPositive ? ' (${tt('minimum')} ${money(s.leftToMinimum, cur)})' : ''}'),
            for (final (p, share) in s.chargesShare()) Padding(padding: const EdgeInsets.only(top: 4), child: Row(children: [
              const Icon(Icons.subdirectory_arrow_right, size: 16),
              Expanded(child: Text('${dayText(context, p.paidOn)} · ${money(p.amount, cur)} · '
                '${tt('to charges')} ${money(share, cur)}${p.toCharges == null ? ' (${tt('estimated')})' : ''}')),
              IconButton(tooltip: tt('Cancel this payment'), icon: const Icon(Icons.undo, size: 18), onPressed: () async {
                if (!await confirmFinCancel(context, 'Cancel this payment?') || !context.mounted) return;
                if (await finTry(context, () => FinRepo.reverseCardPayment(card, p))) await _load();
              }),
            ])),
            const SizedBox(height: 6),
            Row(children: [
              TextButton(onPressed: () async {
                if (!await confirmFinCancel(context, 'Remove this statement?') || !context.mounted) return;
                if (await finTry(context, () => FinRepo.reverseStatement(card, s.statement))) await _load();
              }, child: Text(tt('Remove statement'))),
              const Spacer(),
              if (s.leftToFull.isPositive) FilledButton.tonal(onPressed: () async {
                if (await showCardPaymentSheet(context, card: card, state: s) == true) await _load();
              }, child: Text(tt('Record payment'))),
            ]),
          ]))),
      ])),
    );
  }
}

Future<bool?> showStatementSheet(BuildContext context, {required FinItem card}) =>
    showModalBottomSheet<bool>(context: context, isScrollControlled: true, showDragHandle: true,
      builder: (_) => _StatementSheet(card: card));

class _StatementSheet extends StatefulWidget {
  const _StatementSheet({required this.card});
  final FinItem card;
  @override
  State<_StatementSheet> createState() => _StatementSheetState();
}

class _StatementSheetState extends State<_StatementSheet> {
  final balance = TextEditingController();
  final minimum = TextEditingController();
  final charges = TextEditingController();
  late DateTime statementOn, dueOn;
  bool minTouched = false, saving = false;
  String? problem;

  @override
  void initState() {
    super.initState();
    final t = FinRepo.today();
    final sd = widget.card.statementDay ?? t.day;
    var s = Day(t.year, t.month, sd.clamp(1, Day.daysInMonth(t.year, t.month)));
    if (s.isAfter(t)) s = s.addMonths(-1, dayOfMonth: sd);
    var due = Day(s.year, s.month, widget.card.plan.dueDay.clamp(1, Day.daysInMonth(s.year, s.month)));
    if (due.isBefore(s)) due = due.addMonths(1, dayOfMonth: widget.card.plan.dueDay);
    statementOn = _dt(s);
    dueOn = _dt(due);
  }

  @override
  void dispose() {
    for (final c in [balance, minimum, charges]) {
      c.dispose();
    }
    super.dispose();
  }

  void _suggest() {
    if (minTouched) return;
    final b = Amount.tryParse(balance.text);
    if (b == null) return;
    minimum.text = suggestedMinimum(b, percent: widget.card.minPercent, fixed: widget.card.minAmount,
      currency: widget.card.plan.currency).toInput();
  }

  Future<void> _save() async {
    final dec = widget.card.plan.decimals;
    final b = Amount.tryParse(balance.text)?.rounded(dec), m = Amount.tryParse(minimum.text)?.rounded(dec);
    final ch = Amount.tryParse(charges.text)?.rounded(dec);
    if (b == null || b.isNegative || m == null || m.isNegative) {
      setState(() => problem = tt('Enter the balance and the minimum.'));
      return;
    }
    if (m > b) {
      setState(() => problem = tt('The minimum cannot be more than the balance.'));
      return;
    }
    if (dueOn.isBefore(statementOn)) {
      setState(() => problem = tt('The due date must be on or after the statement date.'));
      return;
    }
    setState(() { saving = true; problem = null; });
    try {
      await FinRepo.addStatement(widget.card, statementOn: _day(statementOn), dueOn: _day(dueOn), balance: b, minimum: m,
        charges: ch);
      if (mounted) Navigator.pop(context, true);
    } catch (_) {
      if (mounted) setState(() { saving = false; problem = tt('Could not save. Check your connection and try again.'); });
    }
  }

  @override
  Widget build(BuildContext context) {
    final cur = widget.card.plan.currency;
    return SafeArea(child: SingleChildScrollView(
      padding: EdgeInsets.fromLTRB(20, 0, 20, 20 + MediaQuery.viewInsetsOf(context).bottom),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(tt('New statement'), style: Theme.of(context).textTheme.titleLarge),
        const SizedBox(height: 12),
        DateField(label: tt('Statement date'), value: statementOn, required: true, onChanged: (v) => setState(() => statementOn = v ?? statementOn)),
        DateField(label: tt('Payment due'), value: dueOn, required: true, onChanged: (v) => setState(() => dueOn = v ?? dueOn)),
        TextField(controller: balance, onChanged: (_) => setState(_suggest),
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          decoration: InputDecoration(labelText: '${tt('Statement balance')} ($cur) *', border: const OutlineInputBorder())),
        const SizedBox(height: 10),
        TextField(controller: minimum, onChanged: (_) => minTouched = true,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          decoration: InputDecoration(labelText: '${tt('Minimum payment')} ($cur) *', border: const OutlineInputBorder())),
        const SizedBox(height: 10),
        TextField(controller: charges, keyboardType: const TextInputType.numberWithOptions(decimal: true),
          decoration: InputDecoration(labelText: '${tt('Interest and fees on this statement (optional)')} ($cur)',
            border: const OutlineInputBorder())),
        Padding(padding: const EdgeInsets.only(top: 6), child: Text(tt('A saved statement is not changed later; remove it and add it again if it was wrong.'),
          style: Theme.of(context).textTheme.bodySmall)),
        if (problem != null) Padding(padding: const EdgeInsets.only(top: 8),
          child: Text(problem!, style: TextStyle(color: Theme.of(context).colorScheme.error))),
        const SizedBox(height: 12),
        SizedBox(width: double.infinity, child: FilledButton(onPressed: saving ? null : _save, child: Text(tt('Save')))),
      ])));
  }
}

Future<bool?> showCardPaymentSheet(BuildContext context, {required FinItem card, required StatementState state}) =>
    showModalBottomSheet<bool>(context: context, isScrollControlled: true, showDragHandle: true,
      builder: (_) => _CardPaymentSheet(card: card, state: state));

class _CardPaymentSheet extends StatefulWidget {
  const _CardPaymentSheet({required this.card, required this.state});
  final FinItem card;
  final StatementState state;
  @override
  State<_CardPaymentSheet> createState() => _CardPaymentSheetState();
}

class _CardPaymentSheetState extends State<_CardPaymentSheet> {
  late final amount = TextEditingController(text: widget.state.leftToMinimum.isPositive
      ? widget.state.leftToMinimum.toInput() : widget.state.leftToFull.toInput());
  final toCharges = TextEditingController();
  DateTime paidOn = DateTime.now();
  bool saving = false;
  String? problem;

  @override
  void dispose() {
    amount.dispose();
    toCharges.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final dec = widget.card.plan.decimals;
    final a = Amount.tryParse(amount.text)?.rounded(dec);
    final ch = Amount.tryParse(toCharges.text)?.rounded(dec);
    if (a == null || !a.isPositive) {
      setState(() => problem = tt('Enter the amount, for example 125.50'));
      return;
    }
    if (ch != null && ch > a) {
      setState(() => problem = tt('The part for charges cannot be more than the payment.'));
      return;
    }
    setState(() { saving = true; problem = null; });
    try {
      await FinRepo.addCardPayment(widget.card, widget.state.statement.id, paidOn: _day(paidOn), amount: a, toCharges: ch);
      if (mounted) Navigator.pop(context, true);
    } catch (_) {
      if (mounted) setState(() { saving = false; problem = tt('Could not save. Check your connection and try again.'); });
    }
  }

  @override
  Widget build(BuildContext context) {
    final cur = widget.card.plan.currency;
    final s = widget.state;
    return SafeArea(child: SingleChildScrollView(
      padding: EdgeInsets.fromLTRB(20, 0, 20, 20 + MediaQuery.viewInsetsOf(context).bottom),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(tt('Card payment'), style: Theme.of(context).textTheme.titleLarge),
        Text('${tt('Left')}: ${money(s.leftToFull, cur)} · ${tt('minimum')} ${money(s.leftToMinimum, cur)}'),
        const SizedBox(height: 12),
        Wrap(spacing: 8, children: [
          if (s.leftToMinimum.isPositive) ActionChip(label: Text(tt('Minimum')), onPressed: () => setState(() => amount.text = s.leftToMinimum.toInput())),
          ActionChip(label: Text(tt('Full balance')), onPressed: () => setState(() => amount.text = s.leftToFull.toInput())),
        ]),
        const SizedBox(height: 8),
        TextField(controller: amount, keyboardType: const TextInputType.numberWithOptions(decimal: true),
          decoration: InputDecoration(labelText: '${tt('Amount paid')} ($cur) *', border: const OutlineInputBorder())),
        const SizedBox(height: 10),
        TextField(controller: toCharges, keyboardType: const TextInputType.numberWithOptions(decimal: true),
          decoration: InputDecoration(labelText: '${tt('Of which went to charges (optional)')} ($cur)',
            helperText: tt('Leave empty and OneSpace counts charges first.'), border: const OutlineInputBorder())),
        const SizedBox(height: 10),
        DateField(label: tt('Paid on'), value: paidOn, required: true, onChanged: (v) => setState(() => paidOn = v ?? paidOn)),
        if (problem != null) Text(problem!, style: TextStyle(color: Theme.of(context).colorScheme.error)),
        const SizedBox(height: 8),
        SizedBox(width: double.infinity, child: FilledButton(onPressed: saving ? null : _save, child: Text(tt('Save')))),
      ])));
  }
}

// ---------------------------------------------------------------------------
// Savings tab (A2, A6)

class SavingsTab extends StatelessWidget {
  const SavingsTab({super.key, required this.data, required this.reload});
  final FinSnapshot data;
  final Future<void> Function() reload;

  GoalProgress progressOf(FinGoal g) => goalProgress(target: g.target, currency: g.currency,
      contributions: [for (final c in data.contributions) if (c.goalId == g.id) c], convert: data.history?.convertOn);

  @override
  Widget build(BuildContext context) {
    final d = data;
    final theme = Theme.of(context);
    final visible = d.goals.where((g) => !g.archived).toList();
    final seen = {for (final g in d.goals) g.id};
    // Goals I contributed to but can no longer see (for example after a separation).
    final ended = {for (final c in d.contributions) if (c.by == d.me && !seen.contains(c.goalId)) c.goalId};
    return ListView(padding: const EdgeInsets.fromLTRB(16, 12, 16, 120), children: [
      Text(tt('Each of you logs your own portion toward a goal. There is no joint pot and no money moves.'),
        style: theme.textTheme.bodySmall),
      const SizedBox(height: 8),
      if (visible.isEmpty) FinEmpty(icon: Icons.savings_outlined, title: tt('No savings goals yet'),
        text: tt('A holiday, a deposit, an emergency fund: add a goal and log what you put aside.')),
      for (final g in visible) Builder(builder: (context) {
        final p = progressOf(g);
        final mineGoal = g.ownerId == d.me;
        final per = p.perMonth(d.today, g.targetOn);
        return Card(margin: const EdgeInsets.only(bottom: 10), child: InkWell(
          borderRadius: BorderRadius.circular(12),
          onTap: () async {
            if (await showGoalSheet(context, data: d, goal: g) == true) await reload();
          },
          child: Padding(padding: const EdgeInsets.all(14), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              Expanded(child: Text(g.title, style: theme.textTheme.titleMedium)),
              if (g.shared) Icon(Icons.people_outline, size: 18, color: theme.colorScheme.primary),
            ]),
            if (!mineGoal) Text(tt('Shared by your partner'), style: theme.textTheme.bodySmall),
            const SizedBox(height: 8),
            LinearProgressIndicator(value: (p.percent.clamp(0, 100)) / 100, minHeight: 6, borderRadius: BorderRadius.circular(3)),
            const SizedBox(height: 6),
            Text('${money(p.total, g.currency)} / ${money(g.target, g.currency)} · ${p.percent}%'),
            Text([
              '${tt('Me')}: ${money(p.byPerson[d.me] ?? Amount.zero, g.currency)}',
              for (final e in p.byPerson.entries) if (e.key != d.me) '${d.partnerName ?? tt('Partner')}: ${money(e.value, g.currency)}',
            ].join(' · '), style: theme.textTheme.bodySmall),
            if (g.targetOn != null) Text(p.reached ? tt('Reached!')
                : '${tt('By')} ${dayText(context, g.targetOn!)}${per == null ? '' : ' · ${money(per, g.currency)} ${tt('per month')}'}',
              style: theme.textTheme.bodySmall),
          ])),
        ));
      }),
      Center(child: TextButton.icon(onPressed: () async {
        if (await showGoalEditor(context, data: d) == true) await reload();
      }, icon: const Icon(Icons.add), label: Text(tt('Add a goal')))),
      if (ended.isNotEmpty) ...[
        _title(context, tt('Goals you no longer see')),
        for (final id in ended) Card(child: ListTile(leading: const Icon(Icons.history),
          title: Text(FinRepo.goalTitle(id)),
          subtitle: Text('${tt('You put aside')}: ${moneyTotals(() {
            final t = CurrencyTotals();
            final dead = {for (final c in d.contributions) if (c.reversesId != null) c.reversesId};
            for (final c in d.contributions) {
              if (c.goalId == id && c.by == d.me && c.reversesId == null && !dead.contains(c.id)) t.add(c.currency, c.amount);
            }
            return t;
          }())}'))),
      ],
    ]);
  }
}

Future<bool?> showGoalEditor(BuildContext context, {required FinSnapshot data, FinGoal? existing}) =>
    showModalBottomSheet<bool>(context: context, isScrollControlled: true, showDragHandle: true,
      builder: (_) => _GoalEditor(data: data, existing: existing));

class _GoalEditor extends StatefulWidget {
  const _GoalEditor({required this.data, this.existing});
  final FinSnapshot data;
  final FinGoal? existing;
  @override
  State<_GoalEditor> createState() => _GoalEditorState();
}

class _GoalEditorState extends State<_GoalEditor> {
  final title = TextEditingController();
  final target = TextEditingController();
  late String currency = widget.data.home;
  DateTime? by;
  bool shared = false, saving = false;
  String? problem;

  @override
  void initState() {
    super.initState();
    final g = widget.existing;
    if (g != null) {
      title.text = g.title;
      target.text = g.target.toInput();
      currency = g.currency;
      if (g.targetOn != null) by = _dt(g.targetOn!);
      shared = g.shared;
    }
  }

  @override
  void dispose() {
    title.dispose();
    target.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final t = Amount.tryParse(target.text);
    if (title.text.trim().isEmpty || t == null || !t.isPositive) {
      setState(() => problem = tt('Fill in the name and the target.'));
      return;
    }
    setState(() { saving = true; problem = null; });
    try {
      await FinRepo.saveGoal({
        'title': title.text.trim(), 'currency': currency, 'target_amount': t.rounded(currencyDecimals(currency)).toDb(),
        'target_on': by == null ? null : _day(by!).toDb(), 'shared_with_partner': shared,
      }, id: widget.existing?.id);
      if (mounted) Navigator.pop(context, true);
    } catch (_) {
      if (mounted) setState(() { saving = false; problem = tt('Could not save. Check your connection and try again.'); });
    }
  }

  @override
  Widget build(BuildContext context) => SafeArea(child: SingleChildScrollView(
    padding: EdgeInsets.fromLTRB(20, 0, 20, 20 + MediaQuery.viewInsetsOf(context).bottom),
    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Text(tt(widget.existing == null ? 'New savings goal' : 'Edit goal'), style: Theme.of(context).textTheme.titleLarge),
      const SizedBox(height: 12),
      TextField(controller: title, maxLength: 120, decoration: InputDecoration(labelText: tt('Goal *'),
        hintText: tt('For example a holiday or an emergency fund'), border: const OutlineInputBorder())),
      Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Expanded(child: TextField(controller: target, keyboardType: const TextInputType.numberWithOptions(decimal: true),
          decoration: InputDecoration(labelText: tt('Target *'), border: const OutlineInputBorder()))),
        const SizedBox(width: 10),
        Expanded(child: ChoicePickerField<String>(label: tt('Currency'), shownAs: (c) => c, selected: currency, icon: Icons.payments_outlined,
          options: PreferredCurrency.choices(OneSpacePhrases.lang), onSelected: (c) => setState(() => currency = c ?? currency))),
      ]),
      DateField(label: tt('Reach it by (optional)'), value: by, onChanged: (v) => setState(() => by = v)),
      if (widget.data.partnerId != null) SwitchListTile(contentPadding: EdgeInsets.zero, value: shared,
        onChanged: (v) => setState(() => shared = v), title: Text(tt('Save toward it together')),
        subtitle: Text(tt('Your partner can see the goal and log their own portion. Each portion stays with its owner.'))),
      if (problem != null) Text(problem!, style: TextStyle(color: Theme.of(context).colorScheme.error)),
      const SizedBox(height: 12),
      Row(children: [
        if (widget.existing != null) TextButton(onPressed: saving ? null : () async {
          await FinRepo.archiveGoal(widget.existing!.id);
          if (context.mounted) Navigator.pop(context, true);
        }, child: Text(tt('Archive'))),
        const Spacer(),
        FilledButton(onPressed: saving ? null : _save, child: Text(tt('Save'))),
      ]),
    ])));
}

/// A goal: everyone's portions, and add my own.
Future<bool?> showGoalSheet(BuildContext context, {required FinSnapshot data, required FinGoal goal}) =>
    showModalBottomSheet<bool>(context: context, isScrollControlled: true, showDragHandle: true,
      builder: (_) => _GoalSheet(data: data, goal: goal));

class _GoalSheet extends StatefulWidget {
  const _GoalSheet({required this.data, required this.goal});
  final FinSnapshot data;
  final FinGoal goal;
  @override
  State<_GoalSheet> createState() => _GoalSheetState();
}

class _GoalSheetState extends State<_GoalSheet> {
  final amount = TextEditingController();
  late String currency = widget.goal.currency;
  DateTime on = DateTime.now();
  bool saving = false;
  String? problem;

  @override
  void dispose() {
    amount.dispose();
    super.dispose();
  }

  Future<void> _add() async {
    final a = Amount.tryParse(amount.text)?.rounded(currencyDecimals(currency));
    if (a == null || !a.isPositive) {
      setState(() => problem = tt('Enter the amount, for example 125.50'));
      return;
    }
    setState(() { saving = true; problem = null; });
    try {
      await FinRepo.contribute(widget.goal, amount: a, currency: currency, on: _day(on));
      if (mounted) Navigator.pop(context, true);
    } catch (_) {
      if (mounted) setState(() { saving = false; problem = tt('Could not save. Check your connection and try again.'); });
    }
  }

  @override
  Widget build(BuildContext context) {
    final d = widget.data, g = widget.goal;
    final dead = {for (final c in d.contributions) if (c.reversesId != null) c.reversesId};
    final list = [for (final c in d.contributions) if (c.goalId == g.id && c.reversesId == null && !dead.contains(c.id)) c]
      ..sort((a, b) => b.on.compareTo(a.on));
    return SafeArea(child: SingleChildScrollView(
      padding: EdgeInsets.fromLTRB(20, 0, 20, 20 + MediaQuery.viewInsetsOf(context).bottom),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Expanded(child: Text(g.title, style: Theme.of(context).textTheme.titleLarge)),
          if (g.ownerId == d.me) IconButton(tooltip: tt('Edit'), icon: const Icon(Icons.edit_outlined), onPressed: () async {
            final ok = await showGoalEditor(context, data: d, existing: g);
            if (ok == true && context.mounted) Navigator.pop(context, true);
          }),
        ]),
        const SizedBox(height: 8),
        Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Expanded(child: TextField(controller: amount, keyboardType: const TextInputType.numberWithOptions(decimal: true),
            decoration: InputDecoration(labelText: tt('I put aside *'), border: const OutlineInputBorder()))),
          const SizedBox(width: 10),
          Expanded(child: ChoicePickerField<String>(label: tt('Currency'), shownAs: (c) => c, selected: currency, icon: Icons.payments_outlined,
            options: PreferredCurrency.choices(OneSpacePhrases.lang), onSelected: (c) => setState(() => currency = c ?? currency))),
        ]),
        DateField(label: tt('Date'), value: on, required: true, onChanged: (v) => setState(() => on = v ?? on)),
        if (problem != null) Text(problem!, style: TextStyle(color: Theme.of(context).colorScheme.error)),
        SizedBox(width: double.infinity, child: FilledButton(onPressed: saving ? null : _add, child: Text(tt('Add my portion')))),
        const SizedBox(height: 12),
        for (final c in list) ListTile(contentPadding: EdgeInsets.zero, dense: true,
          title: Text('${money(c.amount, c.currency)} · ${dayText(context, c.on)}'),
          subtitle: Text(c.by == d.me ? tt('Me') : (d.partnerName ?? tt('Partner'))),
          trailing: c.by == d.me ? IconButton(tooltip: tt('Cancel this entry'), icon: const Icon(Icons.undo), onPressed: () async {
            if (!await confirmFinCancel(context, 'Cancel this entry?') || !context.mounted) return;
            if (await finTry(context, () => FinRepo.reverseContribution(c)) && context.mounted) Navigator.pop(context, true);
          }) : null),
      ])));
  }
}

// ---------------------------------------------------------------------------
// Accounts and wallets (gap 6), categories and providers (gap 7)

class AccountsScreen extends StatefulWidget {
  const AccountsScreen({super.key});
  @override
  State<AccountsScreen> createState() => _AccountsScreenState();
}

class _AccountsScreenState extends State<AccountsScreen> {
  FinSnapshot? data;
  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final d = await FinRepo.load();
      if (mounted) setState(() => data = d);
    } catch (_) {}
  }

  @override
  Widget build(BuildContext context) {
    final d = data;
    return Scaffold(
      appBar: AppBar(title: Text(tt('Accounts and wallets'))),
      floatingActionButton: FloatingActionButton.extended(icon: const Icon(Icons.add), label: Text(tt('Add')), onPressed: () async {
        var cur = d?.home ?? 'USD';
        final ok = await _textPrompt(context, title: tt('New account or wallet'), label: tt('Name *'),
          onSave: (name) async => await FinRepo.addAccount(name, cur, 'bank'));
        if (ok) await _load();
      }),
      body: d == null ? const Center(child: CircularProgressIndicator()) : ListView(padding: const EdgeInsets.all(16), children: [
        Text(tt('Optional. Add the accounts you move money between; the balance is what you last checked.'),
          style: Theme.of(context).textTheme.bodySmall),
        const SizedBox(height: 8),
        for (final a in d.accounts.values) Card(child: ListTile(
          leading: const Icon(Icons.account_balance_outlined),
          title: Text('${a.name} (${a.currency})'),
          subtitle: Text(a.balance == null ? tt('No balance yet')
              : '${money(a.balance!, a.currency)} · ${tt('checked')} ${dayText(context, a.balanceOn ?? d.today)}'),
          trailing: PopupMenuButton<String>(onSelected: (c) async {
            var ok = false;
            if (c == 'balance') {
              ok = await _textPrompt(context, title: tt('Balance now'), label: '${tt('Balance')} (${a.currency})',
                initial: a.balance?.toInput() ?? '', keyboard: const TextInputType.numberWithOptions(decimal: true),
                onSave: (v) async {
                  final amt = Amount.tryParse(v);
                  if (amt == null) throw const FormatException('amount');
                  await FinRepo.updateAccount(a.id, balance: amt.rounded(currencyDecimals(a.currency)));
                });
            } else if (c == 'rename') {
              ok = await _textPrompt(context, title: tt('Rename'), label: tt('Name *'), initial: a.name,
                onSave: (v) => FinRepo.updateAccount(a.id, name: v));
            } else if (c == 'archive') {
              await FinRepo.updateAccount(a.id, archive: true);
              ok = true;
            }
            if (ok) await _load();
          }, itemBuilder: (_) => [
            PopupMenuItem(value: 'balance', child: Text(tt('Update balance'))),
            PopupMenuItem(value: 'rename', child: Text(tt('Rename'))),
            PopupMenuItem(value: 'archive', child: Text(tt('Archive'))),
          ]),
        )),
      ]),
    );
  }
}

class ListsScreen extends StatefulWidget {
  const ListsScreen({super.key});
  @override
  State<ListsScreen> createState() => _ListsScreenState();
}

class _ListsScreenState extends State<ListsScreen> {
  FinSnapshot? data;
  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final d = await FinRepo.load();
      if (mounted) setState(() => data = d);
    } catch (_) {}
  }

  Widget _row(String label, {required Future<void> Function(String) rename, required Future<void> Function() archive,
      bool canRename = true}) => Card(child: ListTile(
    title: Text(label),
    trailing: PopupMenuButton<String>(onSelected: (c) async {
      var ok = false;
      if (c == 'rename') ok = await _textPrompt(context, title: tt('Rename'), label: tt('Name *'), initial: label, onSave: rename);
      if (c == 'archive') {
        await archive();
        ok = true;
      }
      if (ok) await _load();
    }, itemBuilder: (_) => [
      if (canRename) PopupMenuItem(value: 'rename', child: Text(tt('Rename'))),
      PopupMenuItem(value: 'archive', child: Text(tt('Remove from the list'))),
    ]),
  ));

  @override
  Widget build(BuildContext context) {
    final d = data;
    return Scaffold(
      appBar: AppBar(title: Text(tt('Categories and providers'))),
      body: d == null ? const Center(child: CircularProgressIndicator()) : ListView(padding: const EdgeInsets.all(16), children: [
        Text(tt('Removing one keeps the bills and payments that use it.'), style: Theme.of(context).textTheme.bodySmall),
        _title(context, tt('Categories')),
        for (final c in d.categories.values) _row(tt(c.label), canRename: c.builtInKey == null,
          rename: (v) => FinRepo.renameCategory(c.id, v), archive: () => FinRepo.archiveCategory(c.id)),
        if (d.categories.isEmpty) Text(tt('No categories in use yet.')),
        _title(context, tt('Providers')),
        for (final p in d.providers.values) _row(p.name,
          rename: (v) => FinRepo.renameProvider(p.id, v), archive: () => FinRepo.archiveProvider(p.id)),
        if (d.providers.isEmpty) Text(tt('No providers yet.')),
      ]),
    );
  }
}

// ---------------------------------------------------------------------------
// Today (gap 8): a private Finances line on Today when something needs me.

class FinTodayTile extends StatefulWidget {
  const FinTodayTile({super.key, this.onOpen, this.refreshToken = 0});
  final VoidCallback? onOpen;
  final int refreshToken;
  @override
  State<FinTodayTile> createState() => _FinTodayTileState();
}

class _FinTodayTileState extends State<FinTodayTile> {
  (int overdue, int soon)? counts;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void didUpdateWidget(covariant FinTodayTile old) {
    super.didUpdateWidget(old);
    if (old.refreshToken != widget.refreshToken) _load();
  }

  Future<void> _load() async {
    try {
      // D148: Today reuses Finances data from the last minute.
      final d = await FinRepo.recent();
      var overdue = 0, soon = 0;
      final in3 = d.today.addDays(3);
      for (final i in d.payables) {
        for (final s in paymentStates(i.plan, d.recordsOf(i.id), d.today, until: in3)) {
          if (!s.isOpen || s.occurrence.number <= i.plan.paidBeforeCount) continue;
          if (s.occurrence.due.isBefore(d.today) && s.status != PayStatus.nothingDue) {
            overdue++;
          } else {
            soon++;
          }
        }
      }
      for (final c in d.cards) {
        final s = d.openStatementOf(c.id);
        if (s == null) continue;
        if (s.status == CardStatus.overdue) {
          overdue++;
        } else if (!s.statement.dueOn.isAfter(in3)) {
          soon++;
        }
      }
      if (mounted) setState(() => counts = (overdue, soon));
    } catch (_) {
      // Finances is optional on Today; a problem here never shows an error.
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = counts;
    if (c == null || (c.$1 == 0 && c.$2 == 0)) return const SizedBox.shrink();
    final theme = Theme.of(context);
    return ListTile(
      dense: true,
      contentPadding: const EdgeInsets.symmetric(horizontal: 4),
      leading: Icon(Icons.account_balance_wallet_outlined, color: c.$1 > 0 ? theme.colorScheme.error : null),
      title: Text(c.$1 > 0
          ? tt('{} overdue payments').replaceFirst('{}', '${c.$1}')
          : tt('{} payments due in the next 3 days').replaceFirst('{}', '${c.$2}')),
      subtitle: Text(tt('Finances · only you see this')),
      trailing: const Icon(Icons.chevron_right),
      onTap: widget.onOpen,
    );
  }
}
