import 'package:material_ui/material_ui.dart';
import 'package:onespace/l10n/phrases.dart';

import '../../core/editor_scaffold.dart';
import '../../core/form_kit.dart';
import '../../core/preferred_currency.dart';
import 'fin_data.dart';
import 'fin_money.dart';
import 'fin_plan.dart';

/// D140 (owner feedback, 28 Nov 2026: "the income form is the same as the
/// bills"): income has its own form, in income words, with what matters for
/// a pay — the kind of income, who pays it, the account it lands in, the
/// take-home amount (same every time or varying), when it is paid, when it
/// ends and an expected yearly raise. No categories, payment links, balloon
/// payments or "support to someone" here.
class IncomeEditor extends StatefulWidget {
  const IncomeEditor({super.key, this.existing});
  final FinItem? existing;
  @override
  State<IncomeEditor> createState() => _IncomeEditorState();
}

/// A7: weekly, every two weeks, twice a month, monthly — and a one-time pay
/// (a bonus or a one-off job).
const _payFrequencies = <Frequency, String>{
  Frequency.monthly: 'Every month',
  Frequency.semimonthly: 'Twice a month',
  Frequency.biweekly: 'Every two weeks',
  Frequency.weekly: 'Every week',
  Frequency.once: 'One time (bonus or one-off)',
};

const _incomeIcons = <String, IconData>{
  'salary': Icons.badge_outlined,
  'freelance': Icons.laptop_mac_outlined,
  'business': Icons.storefront_outlined,
  'rental': Icons.home_work_outlined,
  'pension': Icons.elderly_outlined,
  'benefits': Icons.volunteer_activism_outlined,
  'support': Icons.family_restroom_outlined,
  'investment': Icons.trending_up,
  'other': Icons.savings_outlined,
};

class _IncomeEditorState extends State<IncomeEditor> with FormChangeTracker {
  final title = TextEditingController();
  final payer = TextEditingController();
  final amount = TextEditingController();
  final raise = TextEditingController();
  final count = TextEditingController();
  final notes = TextEditingController();
  String type = 'salary';
  String currency = PreferredCurrency.code;
  bool varies = false;
  Frequency frequency = Frequency.monthly;
  DateTime? nextPay;
  int secondDay = 15;
  EndKind endKind = EndKind.never;
  DateTime? endOn;
  bool remind = true;
  bool fromPartner = false;
  String? accountId;
  FinSnapshot? data;
  bool saving = false;
  String? problem;

  bool get locked => widget.existing != null && (data?.recordsOf(widget.existing!.id).isNotEmpty ?? false);

  @override
  void initState() {
    super.initState();
    final e = widget.existing;
    if (e != null) {
      final o = e.plan;
      title.text = o.title;
      payer.text = e.payer ?? '';
      amount.text = o.amount.toInput();
      type = e.incomeType ?? (e.fromPartnerSupport ? 'support' : 'other');
      currency = o.currency;
      varies = o.amountKind == AmountKind.estimated;
      frequency = _payFrequencies.containsKey(o.frequency) ? o.frequency : Frequency.monthly;
      nextPay = DateTime(o.firstDue.year, o.firstDue.month, o.firstDue.day);
      secondDay = o.secondDueDay ?? 15;
      endKind = o.endKind;
      if (o.endOn != null) endOn = DateTime(o.endOn!.year, o.endOn!.month, o.endOn!.day);
      if (o.paymentCount != null) count.text = '${o.paymentCount}';
      if (o.changeKind == ChangeKind.byPercent) raise.text = Amount.units(o.changePercent.units).toInput();
      remind = e.remindersOn;
      fromPartner = e.fromPartnerSupport;
      accountId = e.intoAccountId;
      notes.text = e.notes;
    } else {
      PreferredCurrency.load().then((c) { if (mounted && widget.existing == null) setState(() => currency = c); });
    }
    data ??= FinRepo.cached; // D148
    FinRepo.recent().then((d) { if (mounted) setState(() => data = d); }).catchError((_) {});
  }

  @override
  void dispose() {
    for (final c in [title, payer, amount, raise, count, notes]) {
      c.dispose();
    }
    super.dispose();
  }

  @override
  String get signature => [title.text, payer.text, amount.text, raise.text, count.text, notes.text, type, currency, varies,
    frequency, nextPay, secondDay, endKind, endOn, remind, fromPartner, accountId].join('|');

  bool get complete => title.text.trim().isNotEmpty && (Amount.tryParse(amount.text)?.isNegative == false) && nextPay != null &&
      (frequency == Frequency.once || endKind != EndKind.onDate || endOn != null) &&
      (frequency == Frequency.once || endKind != EndKind.afterCount || (int.tryParse(count.text.trim()) ?? 0) > 0);

  Future<void> _save() async {
    final dec = currencyDecimals(currency);
    final a = Amount.parse(amount.text).rounded(dec);
    final r = Amount.tryParse(raise.text);
    if (r != null && (r.isNegative || r > Amount.whole(100))) {
      setState(() => problem = tt('Enter a percentage between 0 and 100.'));
      return;
    }
    final first = Day(nextPay!.year, nextPay!.month, nextPay!.day);
    if (frequency == Frequency.semimonthly && secondDay == first.day) {
      setState(() => problem = tt('Choose two different days of the month.'));
      return;
    }
    final n = int.tryParse(count.text.trim());
    if (endKind == EndKind.afterCount && frequency != Frequency.once && (n == null || n < 1 || n > 2400)) {
      setState(() => problem = tt('The number of payments must be between 1 and 2400.'));
      return;
    }
    setState(() { saving = true; problem = null; });
    final plan = Obligation(id: 'preview', kind: ObligationKind.income, title: title.text.trim(), currency: currency,
      amount: a, firstDue: first, frequency: frequency, secondDueDay: frequency == Frequency.semimonthly ? secondDay : null,
      endKind: frequency == Frequency.once ? EndKind.never : endKind,
      endOn: endOn == null ? null : Day(endOn!.year, endOn!.month, endOn!.day), paymentCount: n, autoPaid: true);
    try {
      final values = <String, dynamic>{
        if (widget.existing == null) 'kind': 'income',
        'title': plan.title,
        'notes': notes.text.trim(),
        'income_type': type,
        'payer': payer.text.trim().isEmpty ? null : payer.text.trim(),
        'into_account_id': accountId,
        'currency': currency,
        'amount': a.toDb(),
        'amount_kind': varies ? 'estimated' : 'fixed',
        'first_due_on': first.toDb(),
        'frequency': frequencyKey(frequency),
        'interval_months': 1,
        'due_day': first.day,
        'second_due_day': plan.secondDueDay,
        // An expected raise: the same percentage once a year (A7, D140).
        'change_kind': r == null || r.isZero ? 'none' : 'percent',
        'change_percent': (r == null || r.isZero ? Amount.zero : r.rounded(4)).toDb(),
        'change_amount': Amount.zero.toDb(),
        'change_every_months': 12,
        'end_kind': endKindKey(plan.endKind),
        'end_on': plan.endKind == EndKind.onDate ? plan.endOn?.toDb() : null,
        'payment_count': plan.endKind == EndKind.afterCount ? n : null,
        // A pay that started before today: earlier pays count as received before tracking.
        if (widget.existing == null) 'paid_before_count': suggestedPaidBefore(plan, FinRepo.today()),
        'auto_paid': true,
        'reminders_on': remind,
        'from_partner_support': fromPartner,
      };
      final id = await FinRepo.saveItem(values, id: widget.existing?.id);
      final fresh = await FinRepo.load();
      final item = fresh.item(id);
      if (item != null) await FinRepo.syncReminder(item, fresh.recordsOf(id), translate: tt);
      markClean();
      if (mounted) Navigator.pop(context, true);
    } catch (e) {
      final locked = e.toString().contains('locked');
      if (mounted) {
        setState(() { saving = false; problem = tt(locked
            ? 'Payments are confirmed, so the schedule and currency are locked. To change them, let this one end and add a new one.'
            : 'Could not save. Check your connection and try again.'); });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final today = FinRepo.today();
    final theme = Theme.of(context);
    final accounts = {for (final a in data?.accounts.values ?? const <FinAccount>[]) a.id: '${a.name} (${a.currency})'};
    Widget lockable(Widget w) => locked ? IgnorePointer(child: Opacity(opacity: 0.55, child: w)) : w;
    return EditorScaffold(
      title: widget.existing == null ? 'New income' : 'Edit income',
      isNew: widget.existing == null,
      isChanged: () => changed,
      isComplete: () => complete,
      saving: saving,
      onSave: _save,
      listenTo: [title, payer, amount, raise, count, notes],
      body: ListView(padding: const EdgeInsets.fromLTRB(16, 16, 16, 24), children: [
        ChoicePickerField<String>(label: tt('Kind of income'), selected: type, icon: Icons.savings_outlined,
          icons: _incomeIcons, options: finIncomeTypes, onSelected: (v) => setState(() {
            type = v ?? type;
            if (title.text.trim().isEmpty) title.text = tt(finIncomeTypes[type]!);
          })),
        TextField(controller: title, maxLength: 120, textCapitalization: TextCapitalization.sentences,
          decoration: InputDecoration(labelText: tt('Name *'), hintText: tt('For example my salary'),
            border: const OutlineInputBorder())),
        TextField(controller: payer, maxLength: 80,
          decoration: InputDecoration(labelText: tt('Paid by (optional)'), hintText: tt('For example the employer or the tenant'),
            border: const OutlineInputBorder())),
        const FormSection('How much'),
        Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Expanded(child: TextField(controller: amount, keyboardType: const TextInputType.numberWithOptions(decimal: true),
            decoration: InputDecoration(labelText: tt('Take-home amount *'), helperText: tt('What arrives in your account'),
              border: const OutlineInputBorder()))),
          const SizedBox(width: 10),
          Expanded(child: lockable(ChoicePickerField<String>(label: tt('Currency'), shownAs: (c) => c, selected: currency, icon: Icons.payments_outlined,
            options: PreferredCurrency.choices(OneSpacePhrases.lang), onSelected: (c) => setState(() => currency = c ?? currency)))),
        ]),
        const SizedBox(height: 8),
        ChoiceRow<bool>(label: 'The amount is', selected: varies, onSelected: (v) => setState(() => varies = v ?? varies),
          options: const {false: 'The same every time', true: 'It varies (an estimate)'}),
        TextField(controller: raise, keyboardType: const TextInputType.numberWithOptions(decimal: true),
          decoration: InputDecoration(labelText: tt('Expected raise each year (optional)'), suffixText: '%',
            border: const OutlineInputBorder())),
        const SizedBox(height: 6),
        const FormSection('When you are paid'),
        if (locked) Padding(padding: const EdgeInsets.only(bottom: 10), child: Text(
          tt('Payments are confirmed, so the schedule and currency are locked. To change them, let this one end and add a new one.'),
          style: TextStyle(color: theme.colorScheme.primary))),
        lockable(Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          ChoiceRow<Frequency>(label: 'How often', selected: frequency,
            onSelected: (f) => setState(() => frequency = f ?? frequency), options: _payFrequencies),
          DateField(label: tt(frequency == Frequency.once ? 'Payday' : widget.existing == null ? 'Next payday' : 'First payday'),
            value: nextPay, required: true, first: DateTime(today.year - 40), last: DateTime(today.year + 30),
            onChanged: (v) => setState(() => nextPay = v)),
          if (frequency == Frequency.semimonthly) ChoicePickerField<int>(label: tt('Second payday of the month'),
            selected: secondDay, icon: Icons.event_repeat_outlined,
            options: {for (var i = 1; i <= 31; i++) i: '$i'}, onSelected: (v) => setState(() => secondDay = v ?? secondDay)),
        ])),
        if (frequency != Frequency.once) ...[
          ChoiceRow<EndKind>(label: 'Until', selected: endKind, onSelected: (k) => setState(() => endKind = k ?? endKind),
            options: const {EndKind.never: 'Ongoing', EndKind.onDate: 'A date (contract end)', EndKind.afterCount: 'A number of pays'}),
          if (endKind == EndKind.onDate) DateField(label: tt('Last pay on or before'), value: endOn, required: true,
            first: DateTime(today.year - 40), last: DateTime(today.year + 40), onChanged: (v) => setState(() => endOn = v)),
          if (endKind == EndKind.afterCount) Padding(padding: const EdgeInsets.only(bottom: 14), child: TextField(controller: count,
            keyboardType: TextInputType.number,
            decoration: InputDecoration(labelText: tt('Number of pays *'), border: const OutlineInputBorder()))),
        ],
        const FormSection('More'),
        if (accounts.isNotEmpty) ChoicePickerField<String>(label: tt('Paid into (optional)'), selected: accountId,
          noneLabel: 'Not saying', icon: Icons.account_balance_outlined, options: accounts,
          onSelected: (v) => setState(() => accountId = v)),
        SwitchListTile(contentPadding: EdgeInsets.zero, value: remind, onChanged: (v) => setState(() => remind = v),
          title: Text(tt('Ask me the day after payday if it arrived')),
          subtitle: Text(tt('Reminders show the name only, never the amount.'))),
        if (data?.partnerId != null) CheckboxListTile(contentPadding: EdgeInsets.zero, value: fromPartner,
          onChanged: (v) => setState(() {
            fromPartner = v ?? false;
            if (fromPartner) type = 'support';
          }),
          title: Text(tt('This is support from my partner')),
          subtitle: Text(tt('The couple view then counts it once.'))),
        TextField(controller: notes, maxLength: 2000, minLines: 2, maxLines: 5,
          decoration: InputDecoration(labelText: tt('Notes'), border: const OutlineInputBorder())),
        if (problem != null) Padding(padding: const EdgeInsets.only(top: 10),
          child: Text(problem!, style: TextStyle(color: theme.colorScheme.error))),
        Padding(padding: const EdgeInsets.only(top: 8), child: Text(
          tt('Private to you. Sharing with your partner comes later and will always be your choice.'),
          style: theme.textTheme.bodySmall)),
      ]),
    );
  }
}

/// The kind of income as a label (for lists and the item screen).
String incomeTypeLabel(String? key) => tt(finIncomeTypes[key] ?? 'Other income');
