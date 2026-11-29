import 'package:material_ui/material_ui.dart';
import 'package:onespace/l10n/phrases.dart';

import '../../core/editor_scaffold.dart';
import 'fin_budget.dart';
import 'fin_combined_screen.dart';
import 'fin_data.dart';
import 'fin_item_editor.dart';
import 'fin_income_editor.dart';
import 'fin_item_screen.dart';
import 'fin_money.dart';
import 'fin_pay_budgets.dart';
import 'fin_display.dart';
import 'fin_fx.dart';
import 'fin_together.dart';
import 'fin_cards_goals_ui.dart';
import 'fin_plan.dart';
import 'fin_widgets.dart';

/// 28 Nov 2026 (A1, D110+): Finances, the fifth tab. Everything here is the
/// signed-in person's own (private by default, A4). Iteration 1: bills,
/// installment plans, confirmations, the Installments view and the Freedom
/// Timeline. Amounts stay in their own currency.
class FinancesScreen extends StatefulWidget {
  const FinancesScreen({super.key, this.refreshToken = 0});
  final int refreshToken;
  @override
  State<FinancesScreen> createState() => _FinancesScreenState();
}

class _FinancesScreenState extends State<FinancesScreen> {
  FinSnapshot? data;
  Object? error;
  bool loading = true;

  @override
  void initState() {
    super.initState();
    FinLockGate.changes.addListener(_lockChanged);
    // D148: show the data kept from a minute ago at once, then refresh.
    data = FinRepo.cached;
    _load(recent: true);
  }

  @override
  void dispose() {
    FinLockGate.changes.removeListener(_lockChanged);
    super.dispose();
  }

  void _lockChanged() {
    if (mounted) setState(() {});
  }

  @override
  void didUpdateWidget(covariant FinancesScreen old) {
    super.didUpdateWidget(old);
    // Tab switches elsewhere in the app bump the token; reuse recent data.
    if (old.refreshToken != widget.refreshToken) _load(recent: true);
  }

  Future<void> _load({bool recent = false}) async {
    setState(() => loading = true);
    try {
      final d = recent ? await FinRepo.recent() : await FinRepo.load();
      if (!mounted) return;
      setState(() { data = d; error = null; loading = false; });
      // A10: new budget levels this month become one alert each (never twice).
      sendNewBudgetAlerts(d).catchError((_) {});
      // Hardening: keep every payment reminder in step (one read, only differences written).
      FinRepo.healReminders(d, translate: tt);
    } catch (e) {
      if (!mounted) return;
      setState(() { error = e; loading = false; });
    }
  }

  Future<void> _push(Widget screen) async {
    await Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => screen));
    if (mounted) await _load();
  }

  void _addBill() => _push(const FinItemEditor(kind: ObligationKind.bill));
  void _addPlan() => _push(const FinItemEditor(kind: ObligationKind.installment));
  void _addIncome() => _push(const IncomeEditor());
  void _fastAdd() => _push(const FastInstallmentEditor());
  void _combined() {
    final d = data;
    if (d == null) return;
    _push(CombinedPaymentScreen(data: d));
  }

  @override
  Widget build(BuildContext context) {
    final d = data;
    Widget body;
    if (d == null && loading) {
      body = const Center(child: CircularProgressIndicator());
    } else if (d == null) {
      body = ListView(children: [
        FinEmpty(icon: Icons.cloud_off_outlined, title: tt('Could not load Finances'),
          text: tt('Check your connection and pull down to try again.')),
        Center(child: FilledButton(onPressed: _load, child: Text(tt('Try again')))),
      ]);
    } else {
      // D150 (owner, 29 Nov 2026): one calm home instead of nine tabs. Every
      // former tab is still one tap away as its own page.
      body = _refresh(FinancesHome(data: d, open: _push, onChanged: _load, sections: _sections(d)));
      // A20: Finances asks for the phone's fingerprint, face or PIN when locked.
      body = FinLockGate(data: d, child: body);
    }
    return Scaffold(
      appBar: PreferredSize(preferredSize: const Size.fromHeight(48), child: Material(
        color: Theme.of(context).colorScheme.surface,
        child: Row(children: [
          const Spacer(),
          IconButton(tooltip: d != null && !FinLockGate.isOpen(d) ? tt('Finances is locked') : tt('Finances settings'),
            icon: const Icon(Icons.settings_outlined),
            onPressed: d == null || !FinLockGate.isOpen(d) ? null : () => showFinSettings(context, data: d, reload: _load)),
        ]))),
      body: body,
      // Audit (D141): nothing of Finances opens while it is locked.
      // D143: also hidden while loading, before the lock can be checked.
      floatingActionButton: d == null || !FinLockGate.isOpen(d) ? null : AddFabMenu(label: 'Add', options: [
        AddFabOption('Add a bill', Icons.receipt_long_outlined, _addBill),
        AddFabOption('Add income', Icons.savings_outlined, _addIncome),
        AddFabOption('Add an installment plan', Icons.credit_score_outlined, _addPlan),
        AddFabOption('Quick add installments', Icons.bolt_outlined, _fastAdd),
        AddFabOption('Record a combined payment', Icons.call_split_outlined, _combined),
        AddFabOption('Add a card', Icons.credit_card_outlined, () async {
          final dd = data;
          if (dd != null && await showCardEditor(context, data: dd) == true) await _load();
        }),
        AddFabOption('Add a savings goal', Icons.savings_outlined, () async {
          final dd = data;
          if (dd != null && await showGoalEditor(context, data: dd) == true) await _load();
        }),
        AddFabOption('Record a transfer', Icons.swap_horiz, () async {
          final dd = data;
          if (dd != null && await showTransferEditor(context, data: dd) == true) await _load();
        }),
      ]),
    );
  }

  /// D150: the former tabs, each now its own page opened from the home.
  List<FinSection> _sections(FinSnapshot d) => [
    FinSection('income', tt('Income'), Icons.savings_outlined,
      (d, reload, open) => PayTab(data: d, open: open, onAddIncome: () => open(const IncomeEditor()), reload: reload)),
    FinSection('bills', tt('Bills'), Icons.receipt_long_outlined,
      (d, reload, open) => _BillsList(data: d, open: open, onAdd: () => open(const FinItemEditor(kind: ObligationKind.bill)))),
    FinSection('installments', tt('Installments'), Icons.credit_score_outlined,
      (d, reload, open) => _InstallmentsView(data: d, open: open,
        onAdd: () => open(const FinItemEditor(kind: ObligationKind.installment)),
        onCombined: () => open(CombinedPaymentScreen(data: d)))),
    FinSection('cards', tt('Cards'), Icons.credit_card_outlined, (d, reload, open) => CardsTab(data: d, reload: reload)),
    FinSection('savings', tt('Savings'), Icons.flag_outlined, (d, reload, open) => SavingsTab(data: d, reload: reload)),
    FinSection('budgets', tt('Budgets'), Icons.donut_large, (d, reload, open) => BudgetsTab(data: d, reload: reload)),
    FinSection('together', tt('Together'), Icons.people_outline, (d, reload, open) => TogetherTab(data: d, reload: reload)),
    FinSection('freedom', tt('Freedom timeline'), Icons.timeline, (d, reload, open) => _FreedomTimeline(data: d, open: open)),
  ];

  Widget _refresh(Widget child) => RefreshIndicator(onRefresh: _load, child: child);
}

/// The open payments of all active items, with their item.
List<(FinItem, PaymentState)> _openPayments(FinSnapshot d, {required Day until}) {
  final out = <(FinItem, PaymentState)>[];
  for (final item in d.payables) {
    for (final s in paymentStates(item.plan, d.recordsOf(item.id), d.today, until: until)) {
      if (s.isOpen) out.add((item, s));
    }
  }
  out.sort((a, b) => a.$2.occurrence.due.compareTo(b.$2.occurrence.due));
  return out;
}

/// D150: one former tab, opened as its own page from the home.
class FinSection {
  const FinSection(this.key, this.title, this.icon, this.build);
  final String key, title;
  final IconData icon;
  final Widget Function(FinSnapshot data, Future<void> Function() reload, Future<void> Function(Widget) open) build;
}

/// A former tab as a full page. It keeps its own copy of the data and
/// refreshes it after anything opened from it (as the tabs did).
class _SectionPage extends StatefulWidget {
  const _SectionPage({required this.section, required this.initial});
  final FinSection section;
  final FinSnapshot initial;
  @override
  State<_SectionPage> createState() => _SectionPageState();
}

class _SectionPageState extends State<_SectionPage> {
  late FinSnapshot data = widget.initial;

  Future<void> _reload() async {
    try {
      final d = await FinRepo.load();
      if (mounted) setState(() => data = d);
    } catch (_) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(tt('Could not load. Check your connection and try again.'))));
    }
  }

  Future<void> _open(Widget screen) async {
    await Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => screen));
    if (mounted) await _reload();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: Text(widget.section.title)),
    body: FinLockGate(data: data, child: RefreshIndicator(onRefresh: _reload,
      child: widget.section.build(data, _reload, _open))),
  );
}

/// This month's money, in and out (D150, owner: income first, switch to
/// what goes out).
class MonthMoney {
  final inExpected = CurrencyTotals(), inReceived = CurrencyTotals();
  final outTotal = CurrencyTotals(), outPaid = CurrencyTotals(), outLeft = CurrencyTotals();
  Paycheck? nextPay;
}

MonthMoney monthMoney(FinSnapshot d) {
  final m = MonthMoney();
  final from = monthStart(d.today);
  final to = from.addMonths(1).addDays(-1);
  bool inMonth(Day day) => !day.isBefore(from) && !day.isAfter(to);
  for (final p in paychecks(d.pairs(d.incomes), d.today, from: from, until: to)) {
    m.inExpected.add(p.currency, p.state.expected);
    if (p.state.records.isNotEmpty) m.inReceived.add(p.currency, p.state.paid);
  }
  m.nextPay = paychecks(d.pairs(d.incomes), d.today, from: d.today, until: d.today.addMonths(3))
      .where((p) => p.state.isOpen).firstOrNull;
  for (final item in d.payables) {
    final cur = item.plan.currency;
    for (final s in paymentStates(item.plan, d.recordsOf(item.id), d.today, until: to)) {
      if (!inMonth(s.occurrence.due)) continue;
      if (const {PayStatus.paidBefore, PayStatus.nothingDue, PayStatus.skipped}.contains(s.status)) continue;
      final left = ownerOpenAmount(s, d.activeRuleOf(item.id), cur);
      m.outPaid.add(cur, s.paid);
      m.outLeft.add(cur, left);
      m.outTotal..add(cur, s.paid)..add(cur, left);
    }
  }
  for (final (sh, st) in openShares(d, until: to)) {
    if (!inMonth(st.occurrence.due)) continue;
    m.outLeft.add(sh.currency, st.remaining);
    m.outTotal.add(sh.currency, st.remaining);
  }
  for (final c in d.cards) {
    final st = d.openStatementOf(c.id);
    if (st == null || !inMonth(st.statement.dueOn)) continue;
    m.outLeft.add(c.plan.currency, st.leftToMinimum);
    m.outTotal.add(c.plan.currency, st.leftToMinimum);
  }
  return m;
}

/// Share of [part] in [whole] (0..100), in my currency; null when it cannot be told.
int? sharePercent(FinSnapshot d, CurrencyTotals part, CurrencyTotals whole) {
  if (whole.isEmpty) return null;
  final fx = d.fx;
  if (fx == null) {
    final cs = whole.currencies.toList();
    if (cs.length != 1) return null;
    return budgetPercent(part.of(cs.first), whole.of(cs.first)).clamp(0, 100);
  }
  final w = fx.total(whole, d.home), p = fx.total(part, d.home);
  if (w.missing.isNotEmpty || w.amount.isZero) return null;
  return budgetPercent(p.amount, w.amount).clamp(0, 100);
}

class FinancesHome extends StatefulWidget {
  const FinancesHome({required this.data, required this.open, required this.onChanged, required this.sections});
  final FinSnapshot data;
  final Future<void> Function(Widget) open;
  final VoidCallback onChanged;
  final List<FinSection> sections;
  @override
  State<FinancesHome> createState() => _FinancesHomeState();
}

List<(Widget, Widget?)> _pairs(List<Widget> tiles) => [
  for (var i = 0; i < tiles.length; i += 2) (tiles[i], i + 1 < tiles.length ? tiles[i + 1] : null),
];

class _FinancesHomeState extends State<FinancesHome> {
  /// Coming in first (owner); the choice is kept while the app runs.
  static bool _showOut = false;
  bool _allNeeds = false;

  void _openSection(String key) {
    final s = widget.sections.firstWhere((x) => x.key == key);
    widget.open(_SectionPage(section: s, initial: widget.data));
  }

  @override
  Widget build(BuildContext context) {
    final d = widget.data;
    final theme = Theme.of(context);
    final view = FxView(d);
    final in7 = d.today.addDays(7);
    final in30 = d.today.addDays(30);
    final open30 = _openPayments(d, until: in30);
    // Hardening: "Not done" stays here until it is paid or corrected (it is still owed).
    final needs = open30.where((e) => const {PayStatus.overdue, PayStatus.dueToday, PayStatus.awaitingMark, PayStatus.partial,
      PayStatus.notDone}.contains(e.$2.status) && !e.$2.occurrence.due.isAfter(d.today)).toList();
    final coming = open30.where((e) => e.$2.occurrence.due.isAfter(d.today) && !e.$2.occurrence.due.isAfter(in7)).toList();
    final shares = openShares(d, until: in7);
    final cardDue = [
      for (final c in d.cards)
        if (d.openStatementOf(c.id) case final st? when !st.statement.dueOn.isAfter(in7)) (c, st),
    ];
    final incomeWaiting = [
      for (final item in d.incomes)
        for (final s in paymentStates(item.plan, d.recordsOf(item.id), d.today, until: d.today))
          if (s.isOpen && s.status != PayStatus.notDone && s.occurrence.number > item.plan.paidBeforeCount) (item, s),
    ];
    final alerts = budgetLines(d, d.today).where((l) => l.level >= 70).toList();
    final m = monthMoney(d);
    final timeline = freedomTimeline([for (final i in d.installments) (i.plan, d.recordsOf(i.id))], d.today);
    final free = debtFree(timeline);
    final waitingShares = d.sharedWithMe.where((s) => s.pending).length;
    final bestBudget = budgetLines(d, d.today).fold<int?>(null, (a, l) => a == null || l.percent > a ? l.percent : a);
    final owedOnCards = cardBalances(d);
    final billsThisMonth = d.bills.length;

    Widget tile(String key, String line, Color tint) {
      final s = widget.sections.firstWhere((x) => x.key == key);
      return Card(margin: EdgeInsets.zero, child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: () => _openSection(key),
        child: Padding(padding: const EdgeInsets.all(14), child: Column(
          crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
          Container(width: 36, height: 36, decoration: BoxDecoration(color: tint.withValues(alpha: 0.14),
            borderRadius: BorderRadius.circular(12)), child: Icon(s.icon, size: 20, color: tint)),
          const SizedBox(height: 10),
          Text(s.title, style: theme.textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w700)),
          Text(line, maxLines: 2, overflow: TextOverflow.ellipsis,
            style: theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.onSurfaceVariant)),
        ])),
      ));
    }

    final nextPayText = m.nextPay == null ? tt('None expected')
        : '${money(m.nextPay!.amount, m.nextPay!.currency)} · ${dayText(context, m.nextPay!.on)}';
    final empty = d.active.isEmpty && d.goals.isEmpty;

    return ListView(padding: const EdgeInsets.fromLTRB(16, 8, 16, 120), children: [
      if (empty)
        FinEmpty(icon: Icons.account_balance_wallet_outlined, title: tt('Your finances, privately'),
          text: tt('Add your bills and installment plans. Everything here is private to you until you choose to share it.'))
      else
        _MoneyCard(
          showOut: _showOut,
          onSwitch: (v) => setState(() => _showOut = v),
          inTitle: d.incomes.isEmpty ? tt('No income added') : '${view.big(m.inReceived)} ${tt('received')}',
          inSub: d.incomes.isEmpty ? tt('Income is optional') : '${tt('of')} ${view.big(m.inExpected)} ${tt('expected this month')}',
          inPercent: sharePercent(d, m.inReceived, m.inExpected),
          inFoot: '${tt('Next pay')} · $nextPayText',
          outTitle: '${view.big(m.outPaid)} ${tt('paid')}',
          outSub: '${tt('of')} ${view.big(m.outTotal)} ${tt('this month')} · ${view.big(m.outLeft)} ${tt('left to pay')}',
          outPercent: sharePercent(d, m.outPaid, m.outTotal),
          outFoot: free.lastDay == null ? tt('No installment plans')
              : '${tt('Debt-free on')} ${dayText(context, free.lastDay!)}${owedOnCards.isEmpty ? '' : ' · ${tt('Cards not included')}'}',
          onAddIncome: d.incomes.isEmpty ? () => widget.open(const IncomeEditor()) : null,
        ),
      if (needs.isNotEmpty || incomeWaiting.isNotEmpty || alerts.isNotEmpty) ...[
        const SizedBox(height: 18),
        _Header(tt('Needs you')),
        // A short list keeps the home calm; the rest is one tap away.
        for (final (item, s) in [...incomeWaiting, ...needs].take(_allNeeds ? 1 << 30 : 3))
          _PaymentTile(item: item, state: s, data: d, open: widget.open, onChanged: widget.onChanged),
        if (!_allNeeds && incomeWaiting.length + needs.length > 3)
          Align(alignment: AlignmentDirectional.centerStart, child: TextButton(
            onPressed: () => setState(() => _allNeeds = true),
            child: Text(tt('Show all ({})').replaceFirst('{}', '${incomeWaiting.length + needs.length}')))),
        for (final l in alerts) Card(margin: const EdgeInsets.only(bottom: 8), child: ListTile(
          leading: Icon(l.level > 100 ? Icons.error_outline : Icons.donut_large,
            color: l.level > 100 ? theme.colorScheme.error : Colors.orange.shade800),
          title: Text(l.level > 100 ? tt('Budget exceeded: {}').replaceFirst('{}', l.name)
              : tt('Budget {}% used: {}').replaceFirst('{}', '${l.percent}').replaceFirst('{}', l.name)),
          subtitle: Text('${money(l.spent, l.budget.currency)} / ${money(l.budget.amount, l.budget.currency)}'),
          onTap: () => _openSection('budgets'),
        )),
      ],
      if (!empty) ...[
        const SizedBox(height: 18),
        _Header(tt('Coming up · next 7 days')),
        if (coming.isEmpty && shares.isEmpty && cardDue.isEmpty)
          Padding(padding: const EdgeInsets.symmetric(vertical: 8), child: Text(tt('Nothing due in the next 7 days.'))),
        for (final (item, s) in coming) _PaymentTile(item: item, state: s, data: d, open: widget.open, onChanged: widget.onChanged),
        for (final (c, st) in cardDue) Card(margin: const EdgeInsets.only(bottom: 8), child: ListTile(
          leading: const Icon(Icons.credit_card),
          title: Text(c.title, maxLines: 1, overflow: TextOverflow.ellipsis),
          subtitle: Text('${dayText(context, st.statement.dueOn)} · ${tt('minimum')} ${money(st.leftToMinimum, c.plan.currency)}'),
          trailing: const Icon(Icons.chevron_right),
          onTap: () => widget.open(CardScreen(cardId: c.id)),
        )),
        for (final (sh, st) in shares) Card(margin: const EdgeInsets.only(bottom: 8), child: ListTile(
          leading: const Icon(Icons.people_outline),
          title: Text(sh.title, maxLines: 1, overflow: TextOverflow.ellipsis),
          subtitle: Text('${dayText(context, st.occurrence.due)} · ${tt('Your part')} ${money(st.remaining, sh.currency)}'),
          trailing: const Icon(Icons.chevron_right),
          onTap: () async {
            if (await showSharePaySheet(context, share: sh, state: st) == true) widget.onChanged();
          },
        )),
      ],
      const SizedBox(height: 18),
      // Two tiles per row; each row grows with its text (no fixed tile size,
      // so larger phone text never overflows).
      for (final pair in _pairs([
        tile('income', d.incomes.isEmpty ? tt('Add your income') : nextPayText, const Color(0xFF1F6B45)),
        tile('bills', billsThisMonth == 0 ? tt('No bills yet') : tt('{} bills').replaceFirst('{}', '$billsThisMonth'), const Color(0xFF244C73)),
        tile('installments', d.installments.isEmpty ? tt('No plans yet') : '${tt('Left to pay')}: ${view.big(free.remaining)}', const Color(0xFF9A4A12)),
        tile('cards', d.cards.isEmpty ? tt('No cards yet') : owedOnCards.isEmpty ? tt('Nothing to clear') : '${tt('To clear')}: ${view.big(owedOnCards)}', const Color(0xFF6B2F80)),
        tile('savings', d.goals.isEmpty ? tt('No goals yet') : tt('{} goals').replaceFirst('{}', '${d.goals.where((g) => !g.archived).length}'), const Color(0xFF1F6B45)),
        tile('budgets', bestBudget == null ? tt('No budgets yet') : tt('Up to {}% used').replaceFirst('{}', '$bestBudget'), const Color(0xFFB45309)),
      ])) Padding(padding: const EdgeInsets.only(bottom: 10), child: IntrinsicHeight(child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Expanded(child: pair.$1), const SizedBox(width: 10), Expanded(child: pair.$2 ?? const SizedBox()),
      ]))),
      const SizedBox(height: 14),
      _Header(tt('More')),
      Card(margin: EdgeInsets.zero, child: Column(children: [
        ListTile(leading: const Icon(Icons.people_outline), title: Text(widget.sections.firstWhere((x) => x.key == 'together').title),
          subtitle: waitingShares == 0 ? null : Text(tt('{} waiting for your answer').replaceFirst('{}', '$waitingShares')),
          trailing: const Icon(Icons.chevron_right), onTap: () => _openSection('together')),
        const Divider(height: 1),
        ListTile(leading: const Icon(Icons.timeline), title: Text(widget.sections.firstWhere((x) => x.key == 'freedom').title),
          trailing: const Icon(Icons.chevron_right), onTap: () => _openSection('freedom')),
      ])),
    ]);
  }
}

/// The month card: Coming in / Going out (D150).
class _MoneyCard extends StatelessWidget {
  const _MoneyCard({required this.showOut, required this.onSwitch, required this.inTitle, required this.inSub,
    required this.inPercent, required this.inFoot, required this.outTitle, required this.outSub,
    required this.outPercent, required this.outFoot, this.onAddIncome});
  final bool showOut;
  final ValueChanged<bool> onSwitch;
  final String inTitle, inSub, inFoot, outTitle, outSub, outFoot;
  final int? inPercent, outPercent;
  final VoidCallback? onAddIncome;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final on = theme.colorScheme.onPrimary;
    final percent = showOut ? outPercent : inPercent;
    Widget seg(String label, bool value) => Expanded(child: Material(
      color: showOut == value ? on : Colors.transparent,
      borderRadius: BorderRadius.circular(20),
      child: InkWell(borderRadius: BorderRadius.circular(20), onTap: () => onSwitch(value),
        child: Container(constraints: const BoxConstraints(minHeight: 40), alignment: Alignment.center,
          child: Text(label, style: TextStyle(fontWeight: FontWeight.w600,
            color: showOut == value ? theme.colorScheme.primary : on)))),
    ));
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(color: theme.colorScheme.primary, borderRadius: BorderRadius.circular(24)),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Container(padding: const EdgeInsets.all(3),
          decoration: BoxDecoration(color: on.withValues(alpha: 0.16), borderRadius: BorderRadius.circular(22)),
          child: Row(children: [seg(tt('Coming in'), false), seg(tt('Going out'), true)])),
        const SizedBox(height: 16),
        Text(showOut ? outTitle : inTitle, style: theme.textTheme.headlineSmall?.copyWith(color: on, fontWeight: FontWeight.w700)),
        const SizedBox(height: 4),
        Text(showOut ? outSub : inSub, style: theme.textTheme.bodyMedium?.copyWith(color: on.withValues(alpha: 0.9))),
        if (percent != null) ...[
          const SizedBox(height: 14),
          ClipRRect(borderRadius: BorderRadius.circular(5), child: LinearProgressIndicator(
            value: percent / 100, minHeight: 10, color: on, backgroundColor: on.withValues(alpha: 0.25))),
        ],
        const SizedBox(height: 12),
        if (!showOut && onAddIncome != null)
          FilledButton.tonal(onPressed: onAddIncome, child: Text(tt('Add income')))
        else
          Text(showOut ? outFoot : inFoot, style: theme.textTheme.bodyMedium?.copyWith(color: on, fontWeight: FontWeight.w600)),
      ]),
    );
  }
}

class _Header extends StatelessWidget {
  const _Header(this.text);
  final String text;
  @override
  Widget build(BuildContext context) => Padding(padding: const EdgeInsets.only(bottom: 6, top: 4),
    child: Text(text, style: Theme.of(context).textTheme.titleSmall?.copyWith(
      color: Theme.of(context).colorScheme.primary, fontWeight: FontWeight.w700)));
}

/// One expected payment; tapping it opens the confirmation (A8).
class _PaymentTile extends StatelessWidget {
  const _PaymentTile({required this.item, required this.state, required this.data, required this.open, required this.onChanged});
  final VoidCallback onChanged;
  final FinItem item;
  final PaymentState state;
  final FinSnapshot data;
  final Future<void> Function(Widget) open;
  @override
  Widget build(BuildContext context) => Card(margin: const EdgeInsets.only(bottom: 8), child: ListTile(
    leading: Icon(item.isIncome ? Icons.savings_outlined : item.isBill ? Icons.receipt_long_outlined : Icons.credit_score_outlined),
    title: Text(item.title, maxLines: 1, overflow: TextOverflow.ellipsis),
    subtitle: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Text('${dayText(context, state.occurrence.due)} · ${money(state.remaining, item.plan.currency)}'),
      StatusChip(state.status, income: item.isIncome),
    ]),
    trailing: const Icon(Icons.chevron_right),
    onTap: () async {
      // Hardening: after saving, stay on the overview and refresh it (it used to jump into the item).
      final saved = state.status == PayStatus.notDone
          ? await showRecordSheet(context, item: item, state: state)
          : await showConfirmSheet(context, item: item, state: state, records: data.recordsOf(item.id));
      if (saved == true) onChanged();
    },
  ));
}

class _BillsList extends StatelessWidget {
  const _BillsList({required this.data, required this.open, required this.onAdd});
  final FinSnapshot data;
  final Future<void> Function(Widget) open;
  final VoidCallback onAdd;
  @override
  Widget build(BuildContext context) {
    final bills = data.bills;
    if (bills.isEmpty) {
      return ListView(children: [
        FinEmpty(icon: Icons.receipt_long_outlined, title: tt('No bills yet'),
          text: tt('Rent, utilities, phone, insurance, subscriptions: add each bill once and OneSpace reminds you before it is due.')),
        Center(child: FilledButton.icon(onPressed: onAdd, icon: const Icon(Icons.add), label: Text(tt('Add a bill')))),
      ]);
    }
    final monthly = CurrencyTotals();
    for (final b in bills) {
      if (b.paused || b.plan.frequency == Frequency.once) continue;
      monthly.add(b.plan.currency, monthlyEquivalent(b.plan.expectedAmount(1, data.today), b.plan.frequency,
        b.plan.intervalMonths, b.plan.decimals));
    }
    return ListView(padding: const EdgeInsets.fromLTRB(16, 16, 16, 120), children: [
      FigureTile(caption: tt('Bills per month (about)'), value: FxView(data).big(monthly), sub: FxView(data).small(monthly),
        icon: Icons.calendar_month_outlined),
      const SizedBox(height: 14),
      for (final b in bills) _ItemTile(item: b, data: data, open: open),
    ]);
  }
}

class _ItemTile extends StatelessWidget {
  const _ItemTile({required this.item, required this.data, required this.open});
  final FinItem item;
  final FinSnapshot data;
  final Future<void> Function(Widget) open;
  @override
  Widget build(BuildContext context) {
    final next = nextOpen(item.plan, data.recordsOf(item.id), data.today);
    final cat = data.categories[item.categoryId];
    final parts = <String>[
      frequencyText(item.plan),
      if (cat != null) tt(cat.label),
      if (item.plan.autoPaid) tt('Paid automatically'),
    ];
    return Card(margin: const EdgeInsets.only(bottom: 8), child: ListTile(
      title: Text(item.title, maxLines: 1, overflow: TextOverflow.ellipsis),
      subtitle: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(parts.join(' · ')),
        if (item.paused) Text(tt('Paused'), style: TextStyle(color: Theme.of(context).colorScheme.primary))
        else if (next != null) Row(children: [
          Flexible(child: Text('${tt('Next')}: ${dayText(context, next.occurrence.due)}  ')),
          StatusChip(next.status),
        ])
        else Text(tt('All paid')),
      ]),
      trailing: Text(money(next?.expected ?? item.plan.amount, item.plan.currency),
        style: const TextStyle(fontWeight: FontWeight.w700)),
      onTap: () => open(FinItemScreen(itemId: item.id)),
    ));
  }
}

/// The Installments view: paid / unpaid / overdue per plan, grouped by provider.
class _InstallmentsView extends StatelessWidget {
  const _InstallmentsView({required this.data, required this.open, required this.onAdd, required this.onCombined});
  final FinSnapshot data;
  final Future<void> Function(Widget) open;
  final VoidCallback onAdd, onCombined;
  @override
  Widget build(BuildContext context) {
    final plans = data.installments;
    if (plans.isEmpty) {
      return ListView(children: [
        FinEmpty(icon: Icons.credit_score_outlined, title: tt('No installment plans yet'),
          text: tt('Car, phone, furniture or a loan: add the plan once, with the payments already made, and see when it ends.')),
        Center(child: FilledButton.icon(onPressed: onAdd, icon: const Icon(Icons.add), label: Text(tt('Add an installment plan')))),
      ]);
    }
    final groups = <String?, List<FinItem>>{};
    for (final p in plans) {
      groups.putIfAbsent(p.providerId, () => []).add(p);
    }
    final keys = groups.keys.toList()
      ..sort((a, b) => (data.providers[a]?.name ?? '\u{FFFF}').compareTo(data.providers[b]?.name ?? '\u{FFFF}'));
    return ListView(padding: const EdgeInsets.fromLTRB(16, 12, 16, 120), children: [
      for (final k in keys) ...[
        Row(children: [
          Expanded(child: _Header(data.providers[k]?.name ?? tt('No provider'))),
          if (groups[k]!.length > 1) TextButton.icon(onPressed: onCombined,
            icon: const Icon(Icons.call_split_outlined, size: 18), label: Text(tt('Combined payment'))),
        ]),
        for (final p in groups[k]!) _PlanCard(item: p, data: data, open: open),
        const SizedBox(height: 8),
      ],
    ]);
  }
}

class _PlanCard extends StatelessWidget {
  const _PlanCard({required this.item, required this.data, required this.open});
  final FinItem item;
  final FinSnapshot data;
  final Future<void> Function(Widget) open;
  @override
  Widget build(BuildContext context) {
    final sum = summarize(item.plan, data.recordsOf(item.id), data.today);
    final total = sum.totalCount ?? sum.states.length;
    final theme = Theme.of(context);
    final cur = item.plan.currency;
    return Card(margin: const EdgeInsets.only(bottom: 8), child: InkWell(
      borderRadius: BorderRadius.circular(12),
      onTap: () => open(FinItemScreen(itemId: item.id)),
      child: Padding(padding: const EdgeInsets.all(14), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Expanded(child: Text(item.title, style: theme.textTheme.titleMedium, maxLines: 1, overflow: TextOverflow.ellipsis)),
          Text(money(item.plan.amount, cur), style: const TextStyle(fontWeight: FontWeight.w700)),
        ]),
        const SizedBox(height: 8),
        LinearProgressIndicator(value: total == 0 ? 0 : sum.paidCount / total, minHeight: 6,
          borderRadius: BorderRadius.circular(3)),
        const SizedBox(height: 8),
        Text(tt('{} of {} paid').replaceFirst('{}', '${sum.paidCount}').replaceFirst('{}', '$total')),
        Wrap(spacing: 12, runSpacing: 4, children: [
          _Count(Icons.schedule, tt('Unpaid'), sum.unpaidCount, theme.colorScheme.onSurfaceVariant),
          if (sum.partialCount > 0) _Count(Icons.timelapse, tt('Partly paid'), sum.partialCount, Colors.orange.shade800),
          if (sum.overdueCount > 0) _Count(Icons.warning_amber_rounded, tt('Overdue'), sum.overdueCount, theme.colorScheme.error),
        ]),
        const SizedBox(height: 4),
        Text('${tt('Left to pay')}: ${money(sum.remainingAmount, cur)}'
          '${sum.endsOn == null ? '' : ' · ${tt('Ends')} ${dayText(context, sum.endsOn!)}'}',
          style: theme.textTheme.bodySmall),
      ])),
    ));
  }
}

class _Count extends StatelessWidget {
  const _Count(this.icon, this.label, this.count, this.color);
  final IconData icon;
  final String label;
  final int count;
  final Color color;
  @override
  Widget build(BuildContext context) => Row(mainAxisSize: MainAxisSize.min, children: [
    Icon(icon, size: 16, color: color),
    const SizedBox(width: 4),
    Text('$label: $count', style: TextStyle(color: color)),
  ]);
}

/// Audit (D141): what is still owed on credit cards (the latest statement of
/// each card, less what was paid on it). Plans end on a date; cards do not,
/// so the debt-free date leaves them out and says so.
CurrencyTotals cardBalances(FinSnapshot d) {
  final t = CurrencyTotals();
  for (final c in d.cards) {
    final s = d.statementsOf(c.id).firstOrNull;
    if (s != null && s.leftToFull.isPositive) t.add(c.plan.currency, s.leftToFull);
  }
  return t;
}

Widget _cardsNote(BuildContext context, FinSnapshot d) {
  final owed = cardBalances(d);
  if (owed.isEmpty) return const SizedBox.shrink();
  return Card(margin: const EdgeInsets.only(top: 10), child: ListTile(
    leading: const Icon(Icons.credit_card_outlined),
    title: Text(tt('Credit cards are not in this date')),
    subtitle: Text('${tt('Still on your cards')}: ${FxView(d).big(owed)}'),
  ));
}

/// Freedom Timeline: when each plan ends and the monthly room it frees.
class _FreedomTimeline extends StatelessWidget {
  const _FreedomTimeline({required this.data, required this.open});
  final FinSnapshot data;
  final Future<void> Function(Widget) open;
  @override
  Widget build(BuildContext context) {
    final timeline = freedomTimeline([for (final i in data.installments) (i.plan, data.recordsOf(i.id))], data.today);
    if (timeline.isEmpty) {
      return ListView(padding: const EdgeInsets.fromLTRB(16, 0, 16, 120), children: [
        FinEmpty(icon: Icons.flag_outlined, title: tt('Your Freedom Timeline'),
          text: tt('Add installment plans to see when each one ends and how much room it frees every month.')),
        _cardsNote(context, data),
      ]);
    }
    final free = debtFree(timeline);
    final run = cumulativeRoom(timeline);
    final theme = Theme.of(context);
    return ListView(padding: const EdgeInsets.fromLTRB(16, 16, 16, 120), children: [
      FigureTile(caption: tt('Debt-free on'), value: dayText(context, free.lastDay!), icon: Icons.flag_outlined),
      const SizedBox(height: 10),
      Row(children: [
        Expanded(child: FigureTile(caption: tt('Still to pay'), value: FxView(data).big(free.remaining), sub: FxView(data).small(free.remaining))),
        const SizedBox(width: 10),
        Expanded(child: FigureTile(caption: tt('Room freed every month in the end'), value: FxView(data).big(free.monthlyRoom),
          sub: FxView(data).small(free.monthlyRoom))),
      ]),
      _cardsNote(context, data),
      const SizedBox(height: 16),
      for (var i = 0; i < timeline.length; i++) IntrinsicHeight(child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        SizedBox(width: 28, child: Column(children: [
          Container(width: 14, height: 14, margin: const EdgeInsets.only(top: 18),
            decoration: BoxDecoration(color: theme.colorScheme.primary, shape: BoxShape.circle)),
          if (i < timeline.length - 1) Expanded(child: Container(width: 2, color: theme.colorScheme.outlineVariant)),
        ])),
        Expanded(child: Card(margin: const EdgeInsets.only(bottom: 10), child: ListTile(
          onTap: () => open(FinItemScreen(itemId: timeline[i].obligation.id)),
          title: Text(timeline[i].obligation.title),
          subtitle: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('${tt('Ends')} ${dayText(context, timeline[i].endsOn)} · '
              '${tt('{} payments left').replaceFirst('{}', '${timeline[i].paymentsLeft}')}'),
            Text('${tt('Frees')} ${money(timeline[i].monthlyRoom, timeline[i].obligation.currency)} ${tt('per month')}',
              style: TextStyle(color: Colors.green.shade700, fontWeight: FontWeight.w600)),
            Text('${tt('Freed so far by then')}: ${moneyTotals(run[i])}', style: theme.textTheme.bodySmall),
          ]),
        ))),
      ])),
    ]);
  }
}
