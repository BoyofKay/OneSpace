import 'package:material_ui/material_ui.dart';
import 'package:onespace/l10n/phrases.dart';

import '../../core/form_kit.dart';
import '../../core/preferred_currency.dart';
import '../auth/device_unlock.dart';
import 'fin_display.dart';
import 'fin_cards_goals_ui.dart' show AccountsScreen, ListsScreen;
import 'fin_data.dart';
import 'fin_fx.dart';
import 'fin_money.dart';
import 'fin_plan.dart';
import 'fin_widgets.dart';

/// Finances iteration 3 (28 Nov 2026): sharing with the partner (A3–A5),
/// transfers (A14), the couple view, Finances settings (A19, A20) and the
/// biometric lock.

Widget _title(BuildContext context, String text) => Padding(padding: const EdgeInsets.only(bottom: 6, top: 4),
  child: Text(text, style: Theme.of(context).textTheme.titleSmall?.copyWith(
    color: Theme.of(context).colorScheme.primary, fontWeight: FontWeight.w700)));

String shareRuleText(ShareRule r, String currency) => switch (r.role) {
      ShareRole.view => tt('Can see it'),
      ShareRole.split || ShareRole.joint =>
        '${r.role == ShareRole.split ? tt('Split') : tt('Jointly funded')} · '
        '${r.percent != null ? '${r.percent!.toInput()}%' : money(r.amount ?? Amount.zero, currency)}',
    };

/// The partner's open share payments (accepted split or joint shares).
List<(SharedWithMe, PaymentState)> openShares(FinSnapshot d, {required Day until}) => [
      for (final s in d.sharedWithMe)
        if (s.active && s.rule.paysPart)
          for (final st in shareStates(s.item!.plan, s.rule, d.shareRecords[s.id] ?? const [], d.today,
              sharedFrom: s.sharedFrom, until: until))
            if (st.isOpen && st.expected.isPositive) (s, st),
    ];

// ---------------------------------------------------------------------------
// Together tab

class TogetherTab extends StatelessWidget {
  const TogetherTab({super.key, required this.data, required this.reload});
  final FinSnapshot data;
  final Future<void> Function() reload;

  @override
  Widget build(BuildContext context) {
    final d = data;
    final theme = Theme.of(context);
    final view = FxView(d);
    final pending = d.sharedWithMe.where((s) => s.pending).toList();
    final active = d.sharedWithMe.where((s) => s.active).toList();
    final ended = d.sharedWithMe.where((s) => !s.pending && !s.active).toList();
    final mine = [for (final m in d.myShares) if (d.item(m.itemId) != null) (m, d.item(m.itemId)!)];
    // Couple view: my bills and plans + the ones my partner shares with me;
    // support between us is left out so it is counted once (A14).
    final lines = <CoupleLine>[
      for (final i in d.payables)
        if (!i.paused && i.plan.frequency != Frequency.once)
          CoupleLine(title: i.title, currency: i.plan.currency, mine: true, internalSupport: i.supportPartner,
            monthly: monthlyEquivalent(i.plan.expectedAmount(1, d.today), i.plan.frequency, i.plan.intervalMonths, i.plan.decimals)),
      for (final s in active)
        if (!s.item!.isIncome && !s.item!.paused && s.item!.plan.frequency != Frequency.once)
          CoupleLine(title: s.title, currency: s.currency, mine: false, internalSupport: s.item!.supportPartner,
            monthly: monthlyEquivalent(s.item!.plan.expectedAmount(1, d.today), s.item!.plan.frequency,
              s.item!.plan.intervalMonths, s.item!.plan.decimals)),
    ];
    final couple = coupleMonthly(lines);
    return ListView(padding: const EdgeInsets.fromLTRB(16, 12, 16, 120), children: [
      if (d.partnerId == null) Card(child: ListTile(leading: const Icon(Icons.people_outline),
        title: Text(tt('Sharing needs your partner')),
        subtitle: Text(tt('Once your partner has joined, you can share a bill or plan with them, one item at a time.')))),
      if (pending.isNotEmpty) ...[
        _title(context, tt('Waiting for your answer')),
        for (final s in pending) Card(margin: const EdgeInsets.only(bottom: 8), child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(s.title, style: theme.textTheme.titleMedium),
            Text('${d.partnerName ?? tt('Your partner')}: ${shareRuleText(s.rule, s.currency)}'),
            if (s.rule.paysPart) Text(tt('If you accept, your part counts in your own plan and you mark your own payments.'),
              style: theme.textTheme.bodySmall),
            const SizedBox(height: 8),
            Row(children: [
              TextButton(onPressed: () => _answer(context, s, false), child: Text(tt('Decline'))),
              const Spacer(),
              FilledButton(onPressed: () => _answer(context, s, true), child: Text(tt('Accept'))),
            ]),
          ]))),
      ],
      _title(context, tt('Together each month')),
      FigureTile(caption: tt('What the two of you pay (shared items and mine)'), value: view.big(couple),
        sub: view.small(couple, withPartner: true), icon: Icons.people_outline),
      Padding(padding: const EdgeInsets.only(top: 4, bottom: 8), child: Text(
        tt('Support between the two of you is counted once. Items your partner has not shared are not included.'),
        style: theme.textTheme.bodySmall)),
      if (active.isNotEmpty) ...[
        _title(context, tt('Shared with me')),
        for (final s in active) _SharedCard(share: s, data: d, reload: reload),
      ],
      if (mine.isNotEmpty) ...[
        _title(context, tt('I share')),
        for (final (m, item) in mine) Card(margin: const EdgeInsets.only(bottom: 8), child: ListTile(
          leading: Icon(m.pending ? Icons.hourglass_top : Icons.check_circle_outline),
          title: Text(item.title),
          subtitle: Text('${shareRuleText(m.rule, item.plan.currency)} · '
            '${m.pending ? tt('Waiting for your partner') : m.granteeId == d.partnerId ? tt('Accepted') : tt('Ended')}'),
          trailing: TextButton(onPressed: () async {
            await FinRepo.stopSharing(m.id);
            await reload();
          }, child: Text(tt('Stop'))),
        )),
      ],
      if (ended.isNotEmpty) ...[
        _title(context, tt('Ended')),
        Text(tt('You keep a record of what you paid yourself.'), style: theme.textTheme.bodySmall),
        for (final s in ended) Card(margin: const EdgeInsets.only(top: 8), child: ListTile(
          leading: const Icon(Icons.history),
          title: Text(s.title),
          subtitle: Text('${tt('You paid')}: ${money((d.shareRecords[s.id] ?? const <Confirmation>[])
            .fold(Amount.zero, (a, r) => a + r.paid), s.currency)}'),
        )),
      ],
      if (view.ratesNote() != null) Padding(padding: const EdgeInsets.only(top: 12),
        child: Text(view.ratesNote()!, style: theme.textTheme.bodySmall)),
    ]);
  }

  Future<void> _answer(BuildContext context, SharedWithMe s, bool accept) async {
    try {
      await FinRepo.answerShare(s.id, accept);
    } catch (_) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(tt('This request is no longer open.'))));
      }
    }
    await reload();
  }
}

class _SharedCard extends StatelessWidget {
  const _SharedCard({required this.share, required this.data, required this.reload});
  final SharedWithMe share;
  final FinSnapshot data;
  final Future<void> Function() reload;
  @override
  Widget build(BuildContext context) {
    final s = share;
    final item = s.item!;
    final next = s.rule.paysPart
        ? shareStates(item.plan, s.rule, data.shareRecords[s.id] ?? const [], data.today,
            sharedFrom: s.sharedFrom, until: data.today.addMonths(3)).where((x) => x.isOpen).firstOrNull
        : null;
    final ownerNext = nextOpen(item.plan, s.ownerRecords, data.today);
    return Card(margin: const EdgeInsets.only(bottom: 8), child: ListTile(
      title: Text(s.title),
      subtitle: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text('${frequencyText(item.plan)} · ${shareRuleText(s.rule, s.currency)}'),
        if (next != null) Row(children: [
          Flexible(child: Text('${tt('Your part')}: ${money(next.remaining, s.currency)} · ${dayText(context, next.occurrence.due)}  ')),
          StatusChip(next.status),
        ])
        else if (!s.rule.paysPart && ownerNext != null)
          Text('${tt('Next')}: ${dayText(context, ownerNext.occurrence.due)} · ${money(ownerNext.expected, s.currency)}'),
        // Gap 10: support from my partner can become my income in one tap.
        if (item.supportPartner && !data.incomes.any((i) => i.fromPartnerSupport && i.title == s.title))
          Align(alignment: AlignmentDirectional.centerStart, child: TextButton.icon(
            icon: const Icon(Icons.savings_outlined, size: 18),
            label: Text(tt('Add as my income')),
            onPressed: () async {
              await FinRepo.addIncomeFromSupport(s);
              await reload();
              if (context.mounted) {
                ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(tt('Added to your income, marked as support from your partner.'))));
              }
            })),
      ]),
      trailing: PopupMenuButton<String>(
        onSelected: (_) => showShareRecordsSheet(context, share: s, records: data.shareRecords[s.id] ?? const [], reload: reload),
        itemBuilder: (_) => [PopupMenuItem(value: 'records', child: Text(tt('My payments')))]),
      onTap: next == null ? null : () async {
        if (await showSharePaySheet(context, share: s, state: next) == true) await reload();
      },
    ));
  }
}

/// Standalone "Shared with me" screen (opened from a notification).
class FinSharedScreen extends StatefulWidget {
  const FinSharedScreen({super.key});
  @override
  State<FinSharedScreen> createState() => _FinSharedScreenState();
}

class _FinSharedScreenState extends State<FinSharedScreen> {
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
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: Text(tt('Together'))),
    body: data == null ? const Center(child: CircularProgressIndicator())
        : FinLockGate(data: data!, child: RefreshIndicator(onRefresh: _load, child: TogetherTab(data: data!, reload: _load))),
  );
}

// ---------------------------------------------------------------------------
// Share an item (owner)

Future<bool?> showShareSheet(BuildContext context, {required FinSnapshot data, required FinItem item}) =>
    showModalBottomSheet<bool>(context: context, isScrollControlled: true, showDragHandle: true,
      builder: (_) => _ShareSheet(data: data, item: item));

class _ShareSheet extends StatefulWidget {
  const _ShareSheet({required this.data, required this.item});
  final FinSnapshot data;
  final FinItem item;
  @override
  State<_ShareSheet> createState() => _ShareSheetState();
}

class _ShareSheetState extends State<_ShareSheet> {
  ShareRole role = ShareRole.view;
  bool byPercent = true;
  final value = TextEditingController(text: '50');
  bool saving = false;
  String? problem;

  @override
  void dispose() {
    value.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    ShareRule rule = const ShareRule(role: ShareRole.view);
    if (role != ShareRole.view) {
      final v = Amount.tryParse(value.text);
      if (v == null || !v.isPositive || (byPercent && v > Amount.whole(100))) {
        setState(() => problem = tt(byPercent ? 'Enter a percentage between 0 and 100.' : 'Enter the amount, for example 125.50'));
        return;
      }
      rule = byPercent ? ShareRule(role: role, percent: v.rounded(4))
          : ShareRule(role: role, amount: v.rounded(currencyDecimals(widget.item.plan.currency)));
    }
    setState(() { saving = true; problem = null; });
    try {
      await FinRepo.shareItem(widget.item.id, rule);
      if (mounted) Navigator.pop(context, true);
    } catch (e) {
      if (mounted) {
        setState(() { saving = false; problem = tt(e.toString().contains('partner first')
            ? 'Connect with your partner first.' : 'Could not save. Check your connection and try again.'); });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final cur = widget.item.plan.currency;
    final income = widget.item.isIncome;
    return SafeArea(child: SingleChildScrollView(
      padding: EdgeInsets.fromLTRB(20, 0, 20, 20 + MediaQuery.viewInsetsOf(context).bottom),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(tt('Share with your partner'), style: Theme.of(context).textTheme.titleLarge),
        Text(widget.item.title),
        const SizedBox(height: 12),
        ChoiceRow<ShareRole>(label: 'How', selected: role, onSelected: (r) => setState(() => role = r ?? role),
          options: income ? const {ShareRole.view: 'Can see it'}
              : const {ShareRole.view: 'Can see it', ShareRole.split: 'Split', ShareRole.joint: 'Jointly funded'}),
        if (role != ShareRole.view) ...[
          ChoiceRow<bool>(label: 'Their part', selected: byPercent, onSelected: (v) => setState(() => byPercent = v ?? byPercent),
            options: {true: 'A percentage', false: '${tt('A fixed amount')} ($cur)'}),
          TextField(controller: value, keyboardType: const TextInputType.numberWithOptions(decimal: true),
            decoration: InputDecoration(labelText: byPercent ? tt('Percent') : '${tt('Amount')} ($cur)',
              suffixText: byPercent ? '%' : null, border: const OutlineInputBorder())),
          const SizedBox(height: 8),
          Text(tt('You stay the owner. Your partner accepts first; then their part counts in their own plan and they mark their own payments.'),
            style: Theme.of(context).textTheme.bodySmall),
        ],
        Padding(padding: const EdgeInsets.only(top: 8), child: Text(
          tt('Your partner is told the name of the item, never an amount. You can stop sharing at any time.'),
          style: Theme.of(context).textTheme.bodySmall)),
        if (problem != null) Padding(padding: const EdgeInsets.only(top: 8),
          child: Text(problem!, style: TextStyle(color: Theme.of(context).colorScheme.error))),
        const SizedBox(height: 12),
        SizedBox(width: double.infinity, child: FilledButton(onPressed: saving ? null : _save, child: Text(tt('Share')))),
      ])));
  }
}

// ---------------------------------------------------------------------------
// The partner pays their own share (A3)

Future<bool?> showSharePaySheet(BuildContext context, {required SharedWithMe share, required PaymentState state}) =>
    showModalBottomSheet<bool>(context: context, isScrollControlled: true, showDragHandle: true,
      builder: (_) => _SharePaySheet(share: share, state: state));

class _SharePaySheet extends StatefulWidget {
  const _SharePaySheet({required this.share, required this.state});
  final SharedWithMe share;
  final PaymentState state;
  @override
  State<_SharePaySheet> createState() => _SharePaySheetState();
}

class _SharePaySheetState extends State<_SharePaySheet> {
  ConfirmKind kind = ConfirmKind.done;
  late final amount = TextEditingController(text: widget.state.remaining.toInput());
  bool saving = false;
  String? problem;

  @override
  void dispose() {
    amount.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    Amount? actual;
    if (kind != ConfirmKind.notDone) {
      actual = Amount.tryParse(amount.text)?.rounded(currencyDecimals(widget.share.currency));
      if (actual == null || !actual.isPositive) {
        setState(() => problem = tt('Enter the amount, for example 125.50'));
        return;
      }
      if (kind == ConfirmKind.partial && actual >= widget.state.remaining) kind = ConfirmKind.done;
    }
    setState(() { saving = true; problem = null; });
    try {
      await FinRepo.confirmShare(widget.share, widget.state, kind, actual: actual);
      if (mounted) Navigator.pop(context, true);
    } catch (e) {
      if (mounted) {
        setState(() { saving = false; problem = tt(e.toString().contains('already settled')
            ? 'This payment is already settled. Add a correction instead.'
            : 'Could not save. Check your connection and try again.'); });
      }
    }
  }

  @override
  Widget build(BuildContext context) => SafeArea(child: SingleChildScrollView(
    padding: EdgeInsets.fromLTRB(20, 0, 20, 20 + MediaQuery.viewInsetsOf(context).bottom),
    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Text(widget.share.title, style: Theme.of(context).textTheme.titleLarge),
      Text('${tt('Your part')} · ${dayText(context, widget.state.occurrence.due)} · '
        '${money(widget.state.expected, widget.share.currency)}'),
      const SizedBox(height: 12),
      ChoiceRow<ConfirmKind>(label: 'Was it paid?', selected: kind, onSelected: (k) => setState(() => kind = k ?? kind),
        options: const {ConfirmKind.done: 'Done', ConfirmKind.partial: 'Partly paid', ConfirmKind.notDone: 'Not done'}),
      if (kind != ConfirmKind.notDone) TextField(controller: amount,
        keyboardType: const TextInputType.numberWithOptions(decimal: true),
        decoration: InputDecoration(labelText: '${tt('Amount paid')} (${widget.share.currency}) *', border: const OutlineInputBorder())),
      Padding(padding: const EdgeInsets.only(top: 8), child: Text(tt('This record is yours and stays with you.'),
        style: Theme.of(context).textTheme.bodySmall)),
      if (problem != null) Padding(padding: const EdgeInsets.only(top: 8),
        child: Text(problem!, style: TextStyle(color: Theme.of(context).colorScheme.error))),
      const SizedBox(height: 12),
      SizedBox(width: double.infinity, child: FilledButton(onPressed: saving ? null : _save, child: Text(tt('Save')))),
    ])));
}

// ---------------------------------------------------------------------------
// Transfers (A14)

Future<bool?> showTransferEditor(BuildContext context, {required FinSnapshot data}) =>
    showModalBottomSheet<bool>(context: context, isScrollControlled: true, showDragHandle: true,
      builder: (_) => _TransferEditor(data: data));

class _TransferEditor extends StatefulWidget {
  const _TransferEditor({required this.data});
  final FinSnapshot data;
  @override
  State<_TransferEditor> createState() => _TransferEditorState();
}

class _TransferEditorState extends State<_TransferEditor> {
  TransferKind kind = TransferKind.own;
  final fromAmount = TextEditingController();
  final toAmount = TextEditingController();
  final fee = TextEditingController();
  final recipient = TextEditingController();
  final note = TextEditingController();
  late String fromCurrency = widget.data.home;
  String? toCurrency;
  String? fromAccount, toAccount;
  DateTime on = DateTime.now();
  bool saving = false;
  String? problem;
  late Map<String, FinAccount> accounts = {...widget.data.accounts};

  @override
  void dispose() {
    for (final c in [fromAmount, toAmount, fee, recipient, note]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _newAccount() async {
    final name = TextEditingController();
    var cur = widget.data.home;
    final ok = await showDialog<bool>(context: context, builder: (ctx) => StatefulBuilder(builder: (ctx, set) =>
      AlertDialog(scrollable: true, title: Text(tt('New account or wallet')), content: Column(mainAxisSize: MainAxisSize.min, children: [
        TextField(controller: name, maxLength: 80, decoration: InputDecoration(labelText: tt('Name *'),
          hintText: tt('For example main bank or cash'))),
        ChoicePickerField<String>(label: tt('Currency'), shownAs: (c) => c, selected: cur, icon: Icons.payments_outlined,
          options: PreferredCurrency.choices(OneSpacePhrases.lang), onSelected: (c) => set(() => cur = c ?? cur)),
      ]), actions: [
        TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text(tt('Cancel'))),
        FilledButton(onPressed: () => Navigator.pop(ctx, true), child: Text(tt('Add'))),
      ])));
    if (ok != true || name.text.trim().isEmpty) return;
    try {
      final a = await FinRepo.addAccount(name.text, cur, 'bank');
      setState(() => accounts[a.id] = a);
    } catch (_) {}
  }

  Future<void> _save() async {
    final from = Amount.tryParse(fromAmount.text);
    final to = Amount.tryParse(toAmount.text);
    final f = Amount.tryParse(fee.text);
    if (from == null || !from.isPositive) {
      setState(() => problem = tt('Enter the amount, for example 125.50'));
      return;
    }
    if (kind == TransferKind.support && recipient.text.trim().isEmpty) {
      setState(() => problem = tt('Say who received the support.'));
      return;
    }
    setState(() { saving = true; problem = null; });
    try {
      final tc = toCurrency ?? fromCurrency;
      await FinRepo.addTransfer({
        'kind': kind.name,
        'on_date': Day.fromDateTime(on).toDb(),
        'from_account_id': fromAccount,
        'to_account_id': kind == TransferKind.own ? toAccount : null,
        'from_currency': fromCurrency,
        'from_amount': from.rounded(currencyDecimals(fromCurrency)).toDb(),
        'to_currency': to == null ? null : tc,
        'to_amount': to?.rounded(currencyDecimals(tc)).toDb(),
        'fee_currency': f == null || f.isZero ? null : fromCurrency,
        'fee_amount': f == null || f.isZero ? null : f.rounded(currencyDecimals(fromCurrency)).toDb(),
        'recipient': kind == TransferKind.support ? recipient.text.trim() : null,
        'note': note.text.trim(),
      });
      if (mounted) Navigator.pop(context, true);
    } catch (_) {
      if (mounted) setState(() { saving = false; problem = tt('Could not save. Check your connection and try again.'); });
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final from = Amount.tryParse(fromAmount.text);
    final to = Amount.tryParse(toAmount.text);
    final tc = toCurrency ?? fromCurrency;
    final rate = from == null ? null : bankRate(from, to);
    final diff = from == null || widget.data.fx == null || tc == fromCurrency
        ? null : bankRateDifference(widget.data.fx!, from, fromCurrency, to, tc);
    final accountOptions = {for (final a in accounts.values) a.id: '${a.name} (${a.currency})'};
    final currencies = PreferredCurrency.choices(OneSpacePhrases.lang);
    return SafeArea(child: SingleChildScrollView(
      padding: EdgeInsets.fromLTRB(20, 0, 20, 20 + MediaQuery.viewInsetsOf(context).bottom),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(tt('Record a transfer'), style: theme.textTheme.titleLarge),
        const SizedBox(height: 12),
        ChoiceRow<TransferKind>(label: 'What kind', selected: kind, onSelected: (k) => setState(() => kind = k ?? kind),
          options: const {TransferKind.own: 'Between my own accounts', TransferKind.support: 'Support to someone'}),
        Text(tt(kind == TransferKind.own
            ? 'Moving your own money is not spending; only the fee counts.'
            : 'Support counts as money going out. If you send it regularly, add it as a bill and confirm it there instead, so it is not counted twice.'),
          style: theme.textTheme.bodySmall),
        const SizedBox(height: 10),
        if (kind == TransferKind.support) TextField(controller: recipient, maxLength: 80,
          decoration: InputDecoration(labelText: tt('Who received it *'), border: const OutlineInputBorder())),
        Row(children: [
          Expanded(child: ChoicePickerField<String>(label: tt('From (optional)'), selected: fromAccount, noneLabel: 'Not saying',
            icon: Icons.account_balance_outlined, options: accountOptions, onSelected: (v) => setState(() {
              fromAccount = v;
              final a = accounts[v];
              if (a != null) fromCurrency = a.currency;
            }))),
          IconButton(tooltip: tt('New account or wallet'), onPressed: _newAccount, icon: const Icon(Icons.add_card_outlined)),
        ]),
        if (kind == TransferKind.own) ChoicePickerField<String>(label: tt('To (optional)'), selected: toAccount,
          noneLabel: 'Not saying', icon: Icons.account_balance_wallet_outlined, options: accountOptions,
          onSelected: (v) => setState(() {
            toAccount = v;
            final a = accounts[v];
            if (a != null) toCurrency = a.currency;
          })),
        Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Expanded(child: TextField(controller: fromAmount, onChanged: (_) => setState(() {}),
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            decoration: InputDecoration(labelText: tt('Amount sent *'), border: const OutlineInputBorder()))),
          const SizedBox(width: 10),
          Expanded(child: ChoicePickerField<String>(label: tt('Currency'), shownAs: (c) => c, selected: fromCurrency, icon: Icons.payments_outlined,
            options: currencies, onSelected: (c) => setState(() => fromCurrency = c ?? fromCurrency))),
        ]),
        Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Expanded(child: TextField(controller: toAmount, onChanged: (_) => setState(() {}),
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            decoration: InputDecoration(labelText: tt('Amount received (optional)'), border: const OutlineInputBorder()))),
          const SizedBox(width: 10),
          Expanded(child: ChoicePickerField<String>(label: tt('Currency'), shownAs: (c) => c, selected: tc, icon: Icons.payments_outlined,
            options: currencies, onSelected: (c) => setState(() => toCurrency = c))),
        ]),
        if (rate != null && tc != fromCurrency) Padding(padding: const EdgeInsets.only(bottom: 10), child: Text(
          '${tt('Bank rate')}: 1 $fromCurrency = $rate $tc'
          '${diff == null ? '' : ' · ${tt('compared with the daily rate')}: $diff%'}',
          style: theme.textTheme.bodySmall)),
        TextField(controller: fee, keyboardType: const TextInputType.numberWithOptions(decimal: true),
          decoration: InputDecoration(labelText: '${tt('Fee (optional)')} ($fromCurrency)', border: const OutlineInputBorder())),
        const SizedBox(height: 10),
        DateField(label: tt('Date'), value: on, required: true, onChanged: (v) => setState(() => on = v ?? on)),
        TextField(controller: note, maxLength: 300, decoration: InputDecoration(labelText: tt('Note'), border: const OutlineInputBorder())),
        if (problem != null) Text(problem!, style: TextStyle(color: theme.colorScheme.error)),
        const SizedBox(height: 8),
        SizedBox(width: double.infinity, child: FilledButton(onPressed: saving ? null : _save, child: Text(tt('Save')))),
      ])));
  }
}

class TransfersSection extends StatelessWidget {
  const TransfersSection({super.key, required this.data, required this.reload});
  final FinSnapshot data;
  final Future<void> Function() reload;
  @override
  Widget build(BuildContext context) {
    final list = data.liveTransfers.take(20).toList();
    final theme = Theme.of(context);
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Row(children: [
        Expanded(child: _title(context, tt('Transfers'))),
        TextButton.icon(onPressed: () async {
          if (await showTransferEditor(context, data: data) == true) await reload();
        }, icon: const Icon(Icons.add, size: 18), label: Text(tt('Transfer'))),
      ]),
      if (list.isEmpty) Text(tt('Money moved between your accounts, and support you send, appear here.'),
        style: theme.textTheme.bodySmall),
      for (final t in list) Card(margin: const EdgeInsets.only(bottom: 8), child: ListTile(
        leading: Icon(t.kind == TransferKind.own ? Icons.swap_horiz : Icons.volunteer_activism_outlined),
        title: Text(t.kind == TransferKind.own
            ? '${data.accounts[t.fromAccountId]?.name ?? tt('My money')} → ${data.accounts[t.toAccountId]?.name ?? tt('My money')}'
            : '${tt('Support to')} ${t.recipient ?? ''}'),
        subtitle: Text([
          dayText(context, t.on),
          money(t.fromAmount, t.fromCurrency),
          if (t.toAmount != null && t.toCurrency != null && t.toCurrency != t.fromCurrency) '→ ${money(t.toAmount!, t.toCurrency!)}',
          if (t.fee != null && t.fee!.isPositive) '${tt('Fee')} ${money(t.fee!, t.feeCurrency ?? t.fromCurrency)}',
        ].join(' · ')),
        trailing: PopupMenuButton<String>(onSelected: (_) async {
          if (!await confirmFinCancel(context, 'Cancel this transfer?') || !context.mounted) return;
          if (await finTry(context, () => FinRepo.reverseTransfer(t))) await reload();
        }, itemBuilder: (_) => [PopupMenuItem(value: 'reverse', child: Text(tt('Cancel this transfer')))]),
      )),
    ]);
  }
}

// ---------------------------------------------------------------------------
// Settings (A19, A20) and the lock

Future<void> showFinSettings(BuildContext context, {required FinSnapshot data, required Future<void> Function() reload}) =>
    showModalBottomSheet<void>(context: context, isScrollControlled: true, showDragHandle: true,
      builder: (_) => _FinSettings(data: data, reload: reload));

class _FinSettings extends StatefulWidget {
  const _FinSettings({required this.data, required this.reload});
  final FinSnapshot data;
  final Future<void> Function() reload;
  @override
  State<_FinSettings> createState() => _FinSettingsState();
}

class _FinSettingsState extends State<_FinSettings> {
  late bool showAmounts = widget.data.showAmounts;
  late bool lock = widget.data.biometricLock;
  late bool monthEnd = widget.data.monthEndPrompt;
  String? note;

  @override
  Widget build(BuildContext context) => SafeArea(child: SingleChildScrollView(
    padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Text(tt('Finances settings'), style: Theme.of(context).textTheme.titleLarge),
      ListTile(contentPadding: EdgeInsets.zero, leading: const Icon(Icons.payments_outlined),
        title: Text(tt('My currency')), subtitle: Text(tt('{} — change it in Me → Language and currency.').replaceFirst('{}', widget.data.home))),
      SwitchListTile(contentPadding: EdgeInsets.zero, value: showAmounts,
        title: Text(tt('Show amounts in notifications')),
        subtitle: Text(tt('Off: reminders on the lock screen show the name only.')),
        onChanged: (v) async {
          setState(() => showAmounts = v);
          await FinRepo.saveSettings(showAmounts: v);
          await widget.reload();
        }),
      SwitchListTile(contentPadding: EdgeInsets.zero, value: lock,
        title: Text(tt('Lock Finances')),
        subtitle: Text(tt('Ask for your fingerprint, face or phone PIN before Finances opens.')),
        onChanged: (v) async {
          if (v && !await DeviceUnlock.isAvailable()) {
            if (!mounted) return;
            setState(() => note = tt('This phone has no screen lock. Set one up in the phone settings first.'));
            return;
          }
          if (v && !await DeviceUnlock.authenticate(reason: tt('Confirm to lock Finances'))) return;
          // Audit (D141): switching the lock off needs the phone's unlock too.
          if (!v && !await DeviceUnlock.authenticate(reason: tt('Confirm to unlock Finances'))) return;
          if (!mounted) return;
          setState(() => lock = v);
          // D143: a failed save puts the switch back and says so.
          if (!await finTry(context, () => FinRepo.saveSettings(biometricLock: v))) {
            if (mounted) setState(() => lock = !v);
            return;
          }
          FinLockGate.unlockedUntil = DateTime.now().add(FinLockGate.grace);
          await widget.reload();
        }),
      SwitchListTile(contentPadding: EdgeInsets.zero, value: monthEnd,
        title: Text(tt('Remind me at the end of each month')),
        subtitle: Text(tt('On the last day of the month, OneSpace asks you to enter what you spent.')),
        onChanged: (v) async {
          setState(() => monthEnd = v);
          await FinRepo.setMonthEndPrompt(v, translate: tt);
          await widget.reload();
        }),
      if (note != null) Text(note!, style: TextStyle(color: Theme.of(context).colorScheme.error)),
      const Divider(),
      ListTile(contentPadding: EdgeInsets.zero, leading: const Icon(Icons.account_balance_outlined),
        title: Text(tt('Accounts and wallets')), trailing: const Icon(Icons.chevron_right),
        onTap: () async {
          await Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => const AccountsScreen()));
          await widget.reload();
        }),
      ListTile(contentPadding: EdgeInsets.zero, leading: const Icon(Icons.category_outlined),
        title: Text(tt('Categories and providers')), trailing: const Icon(Icons.chevron_right),
        onTap: () async {
          await Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => const ListsScreen()));
          await widget.reload();
        }),
    ])));
}

/// A20: when the owner switched on "Lock Finances", the tab asks for the
/// phone's own fingerprint, face or PIN. Unlocking lasts while the app is in
/// use; after five minutes in the background it locks again.
class FinLockGate extends StatefulWidget {
  const FinLockGate({super.key, required this.data, required this.child});
  final FinSnapshot data;
  final Widget child;
  static DateTime? unlockedUntil;
  static const grace = Duration(minutes: 5);

  /// Audit (D141): the screen around the gate (settings, Add) follows the
  /// lock too, so nothing of Finances opens while it is locked.
  static final ValueNotifier<int> changes = ValueNotifier<int>(0);
  static bool isOpen(FinSnapshot d) {
    if (!d.biometricLock) return true;
    final until = unlockedUntil;
    return until != null && DateTime.now().isBefore(until);
  }
  @override
  State<FinLockGate> createState() => _FinLockGateState();
}

class _FinLockGateState extends State<FinLockGate> with WidgetsBindingObserver {
  bool trying = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      setState(() {});
      FinLockGate.changes.value++;
    }
    if (state == AppLifecycleState.paused && _open) {
      FinLockGate.unlockedUntil = DateTime.now().add(FinLockGate.grace);
    }
  }

  bool get _open => FinLockGate.isOpen(widget.data);

  Future<void> _unlock() async {
    setState(() => trying = true);
    final ok = await DeviceUnlock.authenticate(reason: tt('Unlock Finances'));
    if (!mounted) return;
    if (ok) FinLockGate.unlockedUntil = DateTime.now().add(const Duration(days: 1));
    setState(() => trying = false);
    if (ok) FinLockGate.changes.value++;
  }

  @override
  Widget build(BuildContext context) {
    if (_open) return widget.child;
    return Center(child: Padding(padding: const EdgeInsets.all(24), child: Column(mainAxisSize: MainAxisSize.min, children: [
      Icon(Icons.lock_outline, size: 56, color: Theme.of(context).colorScheme.primary),
      const SizedBox(height: 12),
      Text(tt('Finances is locked'), style: Theme.of(context).textTheme.titleMedium),
      const SizedBox(height: 6),
      Text(tt('Use your fingerprint, face or phone PIN to open it.'), textAlign: TextAlign.center),
      const SizedBox(height: 16),
      FilledButton.icon(onPressed: trying ? null : _unlock, icon: const Icon(Icons.fingerprint), label: Text(tt('Unlock'))),
    ])));
  }
}

/// Gap 1: my own share payments of a shared bill, and a correction (A9).
Future<void> showShareRecordsSheet(BuildContext context, {required SharedWithMe share, required List<Confirmation> records,
    required Future<void> Function() reload}) =>
    showModalBottomSheet<void>(context: context, isScrollControlled: true, showDragHandle: true,
      builder: (_) => _ShareRecords(share: share, records: records, reload: reload));

class _ShareRecords extends StatefulWidget {
  const _ShareRecords({required this.share, required this.records, required this.reload});
  final SharedWithMe share;
  final List<Confirmation> records;
  final Future<void> Function() reload;
  @override
  State<_ShareRecords> createState() => _ShareRecordsState();
}

class _ShareRecordsState extends State<_ShareRecords> {
  Confirmation? correcting;
  ConfirmKind kind = ConfirmKind.done;
  final amount = TextEditingController();
  final reason = TextEditingController();
  bool saving = false;
  String? problem;

  @override
  void dispose() {
    amount.dispose();
    reason.dispose();
    super.dispose();
  }

  String _k(ConfirmKind k) => tt(switch (k) {
        ConfirmKind.done => 'Done',
        ConfirmKind.partial => 'Partly paid',
        ConfirmKind.notDone => 'Not done',
        ConfirmKind.skipped => 'Skipped (paused)',
      });

  Future<void> _save() async {
    Amount? a;
    if (kind != ConfirmKind.notDone) {
      a = Amount.tryParse(amount.text)?.rounded(currencyDecimals(widget.share.currency));
      if (a == null || a.isNegative) {
        setState(() => problem = tt('Enter the amount, for example 125.50'));
        return;
      }
    }
    setState(() { saving = true; problem = null; });
    try {
      await FinRepo.correctShare(correcting!, kind, actual: a, reason: reason.text.trim());
      await widget.reload();
      if (mounted) Navigator.pop(context);
    } catch (_) {
      if (mounted) setState(() { saving = false; problem = tt('Could not save. Check your connection and try again.'); });
    }
  }

  @override
  Widget build(BuildContext context) {
    final cur = widget.share.currency;
    final list = [...widget.records]..sort((a, b) => b.due.compareTo(a.due));
    return SafeArea(child: SingleChildScrollView(
      padding: EdgeInsets.fromLTRB(20, 0, 20, 20 + MediaQuery.viewInsetsOf(context).bottom),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(widget.share.title, style: Theme.of(context).textTheme.titleLarge),
        Text(tt('My payments')),
        if (list.isEmpty) Padding(padding: const EdgeInsets.only(top: 8), child: Text(tt('Nothing recorded yet.'))),
        for (final r in list) Card(child: ListTile(
          title: Text('${dayText(context, r.due)} · ${_k(r.effectiveKind)} · ${money(r.paid, cur)}'),
          subtitle: r.corrections.isEmpty ? null : Text(tt('Corrected')),
          trailing: TextButton(onPressed: () => setState(() {
            correcting = r;
            kind = r.effectiveKind == ConfirmKind.skipped ? ConfirmKind.done : r.effectiveKind;
            amount.text = r.paid.toInput();
          }), child: Text(tt('Correct'))),
        )),
        if (correcting != null) ...[
          const Divider(height: 24),
          ChoiceRow<ConfirmKind>(label: 'Correct status', selected: kind, onSelected: (k) => setState(() => kind = k ?? kind),
            options: const {ConfirmKind.done: 'Done', ConfirmKind.partial: 'Partly paid', ConfirmKind.notDone: 'Not done'}),
          if (kind != ConfirmKind.notDone) Padding(padding: const EdgeInsets.only(bottom: 10), child: TextField(controller: amount,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            decoration: InputDecoration(labelText: '${tt('Correct amount')} ($cur) *', border: const OutlineInputBorder()))),
          TextField(controller: reason, maxLength: 500,
            decoration: InputDecoration(labelText: tt('Reason (optional)'), border: const OutlineInputBorder())),
          if (problem != null) Text(problem!, style: TextStyle(color: Theme.of(context).colorScheme.error)),
          SizedBox(width: double.infinity, child: FilledButton(onPressed: saving ? null : _save, child: Text(tt('Save correction')))),
        ],
      ])));
  }
}
