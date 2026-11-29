import 'package:material_ui/material_ui.dart';
import 'package:onespace/l10n/phrases.dart';

import '../../core/editor_scaffold.dart';
import '../../core/form_kit.dart';
import '../../core/preferred_currency.dart';
import 'fin_data.dart';
import 'fin_money.dart';
import 'fin_plan.dart';
import 'fin_widgets.dart';
import 'fin_fx.dart';

/// Add or edit a bill or an installment plan (iteration 1).
///
/// Bills: fixed, estimated or budget-controlled; one time or recurring;
/// end by date, by count or never; due day; category; paid automatically.
/// Installments: fixed, rising or falling by an amount or a percentage,
/// balloon final payment, provider, and the opening position for plans that
/// started before today (A16: how many payments are already made).
const _billFrequencies = {Frequency.once, Frequency.weekly, Frequency.monthly, Frequency.everyMonths};
const _planFrequencies = {Frequency.weekly, Frequency.biweekly, Frequency.monthly, Frequency.everyMonths};

class FinItemEditor extends StatefulWidget {
  const FinItemEditor({super.key, required this.kind, this.existing});
  final ObligationKind kind;
  final FinItem? existing;
  @override
  State<FinItemEditor> createState() => _FinItemEditorState();
}

class _FinItemEditorState extends State<FinItemEditor> with FormChangeTracker {
  bool get isBill => widget.kind == ObligationKind.bill;
  bool get isIncome => widget.kind == ObligationKind.income;
  /// Bills and income both allow open-ended schedules and one-time items.
  bool get openEnded => isBill || isIncome;
  final title = TextEditingController();
  final amount = TextEditingController();
  final changeValue = TextEditingController();
  final balloon = TextEditingController();
  final count = TextEditingController();
  final paidBefore = TextEditingController(text: '0');
  final notes = TextEditingController();
  final link = TextEditingController();
  final supportTo = TextEditingController();
  bool isSupport = false;
  bool supportPartner = false;
  bool fromPartnerSupport = false;
  bool letPartnerSee = true;
  String currency = PreferredCurrency.code;
  AmountKind amountKind = AmountKind.fixed;
  Frequency frequency = Frequency.monthly;
  int interval = 2;
  int secondDay = 15;
  DateTime? firstDue;
  EndKind endKind = EndKind.never;
  DateTime? endOn;
  ChangeKind changeKind = ChangeKind.none;
  bool rising = true;
  int changeEvery = 12;
  bool autoPaid = false;
  bool remindersOn = true;
  int reminderDays = 2;
  String? providerId;
  String? categoryId;
  String? categoryKey; // a starter category not saved yet
  FinSnapshot? data;
  bool saving = false;
  String? problem;
  bool paidBeforeTouched = false;

  /// Hardening (0329): once payments are confirmed the schedule and currency
  /// are locked, so confirmed records are never renumbered or re-priced (A9).
  bool get locked => widget.existing != null && (data?.recordsOf(widget.existing!.id).isNotEmpty ?? false);

  /// The highest confirmed payment number (the plan cannot end before it).
  int get lastConfirmed => widget.existing == null ? 0
      : (data?.recordsOf(widget.existing!.id) ?? const <Confirmation>[]).fold(0, (m, r) => r.number > m ? r.number : m);

  Widget _lockable(Widget child) => locked
      ? IgnorePointer(child: Opacity(opacity: 0.55, child: child))
      : child;

  @override
  void initState() {
    super.initState();
    final e = widget.existing;
    if (!openEnded) endKind = EndKind.afterCount;
    if (isIncome) autoPaid = true;
    if (e != null) {
      final o = e.plan;
      title.text = o.title;
      amount.text = o.amount.toInput();
      currency = o.currency;
      amountKind = o.amountKind;
      frequency = o.frequency;
      if (o.frequency == Frequency.everyMonths) interval = o.intervalMonths;
      secondDay = o.secondDueDay ?? 15;
      firstDue = DateTime(o.firstDue.year, o.firstDue.month, o.firstDue.day);
      endKind = o.endKind;
      if (o.endOn != null) endOn = DateTime(o.endOn!.year, o.endOn!.month, o.endOn!.day);
      if (o.paymentCount != null) count.text = '${o.paymentCount}';
      paidBefore.text = '${o.paidBeforeCount}';
      changeKind = o.changeKind;
      changeEvery = o.changeEveryMonths;
      if (o.changeKind == ChangeKind.byAmount) {
        rising = !o.changeAmount.isNegative;
        changeValue.text = (rising ? o.changeAmount : -o.changeAmount).toInput();
      } else if (o.changeKind == ChangeKind.byPercent) {
        final p = Amount.units(o.changePercent.units);
        rising = !p.isNegative;
        changeValue.text = (rising ? p : -p).toInput();
      }
      if (o.balloon != null) balloon.text = o.balloon!.toInput();
      autoPaid = o.autoPaid;
      remindersOn = e.remindersOn;
      reminderDays = e.reminderDaysBefore;
      providerId = e.providerId;
      categoryId = e.categoryId;
      notes.text = e.notes;
      link.text = e.paymentLink ?? '';
      supportTo.text = e.supportTo ?? '';
      isSupport = e.supportTo != null;
      supportPartner = e.supportPartner;
      fromPartnerSupport = e.fromPartnerSupport;
    } else {
      PreferredCurrency.load().then((c) { if (mounted && widget.existing == null) setState(() => currency = c); });
    }
    data ??= FinRepo.cached; // D148
    FinRepo.recent().then((d) { if (mounted) setState(() => data = d); }).catchError((_) {});
  }

  @override
  void dispose() {
    for (final c in [title, amount, changeValue, balloon, count, paidBefore, notes, link, supportTo]) {
      c.dispose();
    }
    super.dispose();
  }

  @override
  String get signature => [title.text, amount.text, changeValue.text, balloon.text, count.text, paidBefore.text,
    notes.text, link.text, supportTo.text, isSupport, supportPartner, fromPartnerSupport, currency, amountKind, frequency, interval, secondDay, firstDue, endKind, endOn, changeKind, rising,
    changeEvery, autoPaid, remindersOn, reminderDays, providerId, categoryId, categoryKey].join('|');

  Amount? get _amount => Amount.tryParse(amount.text);
  int? get _count => int.tryParse(count.text.trim());
  int get _paidBefore => int.tryParse(paidBefore.text.trim()) ?? 0;

  String? get _link {
    final t = link.text.trim();
    if (t.isEmpty) return null;
    return RegExp(r'^https?://', caseSensitive: false).hasMatch(t) ? t : 'https://$t';
  }

  bool get complete =>
      title.text.trim().isNotEmpty && _amount != null && !_amount!.isNegative && firstDue != null &&
      (frequency == Frequency.once || endKind != EndKind.afterCount || (_count != null && _count! > 0)) &&
      (frequency == Frequency.once || endKind != EndKind.onDate || endOn != null);

  /// The plan as it would be saved, for the preview and the opening position.
  Obligation? _preview() {
    if (!complete) return null;
    final d = firstDue!;
    final dec = currencyDecimals(currency);
    final cv = Amount.tryParse(changeValue.text);
    return Obligation(
      id: 'preview', kind: widget.kind, title: title.text.trim(), currency: currency,
      amount: _amount!.rounded(dec), firstDue: Day(d.year, d.month, d.day),
      frequency: frequency, intervalMonths: frequency == Frequency.everyMonths ? interval : 1,
      secondDueDay: frequency == Frequency.semimonthly ? secondDay : null,
      amountKind: amountKind,
      changeKind: cv == null ? ChangeKind.none : changeKind,
      changeAmount: changeKind == ChangeKind.byAmount && cv != null ? (rising ? cv : -cv).rounded(dec) : null,
      changePercent: changeKind == ChangeKind.byPercent && cv != null ? Percent.parse((rising ? cv : -cv).toDb()) : null,
      changeEveryMonths: changeEvery,
      balloon: Amount.tryParse(balloon.text)?.rounded(dec),
      endKind: frequency == Frequency.once ? EndKind.never : endKind,
      endOn: endOn == null ? null : Day(endOn!.year, endOn!.month, endOn!.day),
      paymentCount: frequency == Frequency.once ? null : _count,
      paidBeforeCount: _paidBefore,
      autoPaid: autoPaid,
    );
  }

  Future<void> _save() async {
    final p = _preview();
    if (p == null) return;
    if (p.paymentCount != null && (p.paymentCount! > 2400 || p.paymentCount! < 1)) {
      setState(() => problem = tt('The number of payments must be between 1 and 2400.'));
      return;
    }
    if (p.paymentCount != null && p.paymentCount! < lastConfirmed) {
      setState(() => problem = tt('Payment {} is already confirmed; the plan cannot end before it.')
          .replaceFirst('{}', '$lastConfirmed'));
      return;
    }
    if (p.frequency == Frequency.semimonthly && p.secondDueDay == p.dueDay) {
      setState(() => problem = tt('Choose two different days of the month.'));
      return;
    }
    if (p.changeKind == ChangeKind.byPercent && Amount.units(p.changePercent.units) > Amount.whole(1000)) {
      setState(() => problem = tt('A change can be at most 1000%.'));
      return;
    }
    if (p.paymentCount != null && p.paidBeforeCount > p.paymentCount!) {
      setState(() => problem = tt('Payments already made cannot be more than all payments.'));
      return;
    }
    if (p.changeKind == ChangeKind.byPercent && !rising && Amount.units(p.changePercent.units) <= Amount.whole(-100)) {
      setState(() => problem = tt('A fall must be less than 100%.'));
      return;
    }
    final l = _link;
    if (l != null && (l.length > 500 || Uri.tryParse(l)?.host.isEmpty != false)) {
      setState(() => problem = tt('Enter a web address, for example https://bank.example/pay'));
      return;
    }
    setState(() { saving = true; problem = null; });
    try {
      var cat = categoryId;
      if (categoryKey != null) cat = await FinRepo.ensureBuiltInCategory(categoryKey!, data?.categories ?? const {});
      final values = <String, dynamic>{
        if (widget.existing == null) 'kind': isIncome ? 'income' : isBill ? 'bill' : 'installment',
        'title': p.title,
        'notes': notes.text.trim(),
        'category_id': cat,
        'provider_id': providerId,
        'currency': p.currency,
        'amount': p.amount.toDb(),
        'amount_kind': isBill || isIncome ? amountKindKey(amountKind) : 'fixed',
        'payment_link': isIncome ? null : l,
        // A14: support to someone else is planned like a recurring bill.
        'support_to': isBill && isSupport && supportTo.text.trim().isNotEmpty ? supportTo.text.trim() : null,
        'support_partner': isBill && isSupport && supportTo.text.trim().isNotEmpty && supportPartner,
        'from_partner_support': isIncome && fromPartnerSupport,
        'first_due_on': p.firstDue.toDb(),
        'frequency': frequencyKey(p.frequency),
        'interval_months': p.intervalMonths,
        'due_day': p.dueDay,
        'second_due_day': p.secondDueDay,
        'change_kind': changeKindKey(p.changeKind),
        'change_amount': p.changeAmount.toDb(),
        'change_percent': p.changePercent.toDb(),
        'change_every_months': p.changeEveryMonths,
        'balloon_amount': isBill ? null : p.balloon?.toDb(),
        'end_kind': endKindKey(p.endKind),
        'end_on': p.endKind == EndKind.onDate ? p.endOn?.toDb() : null,
        'payment_count': p.endKind == EndKind.afterCount ? p.paymentCount : null,
        // Income that started before today: earlier pays are simply received before tracking.
        'paid_before_count': isIncome && widget.existing == null ? suggestedPaidBefore(p, FinRepo.today()) : p.paidBeforeCount,
        'auto_paid': isIncome || p.autoPaid,
        'reminders_on': remindersOn,
        'reminder_days_before': reminderDays,
      };
      final id = await FinRepo.saveItem(values, id: widget.existing?.id);
      // Gap 10: support to my partner is shown to them, so they can log it as income.
      if (widget.existing == null && isBill && isSupport && supportPartner && letPartnerSee) {
        try {
          await FinRepo.shareItem(id, const ShareRule(role: ShareRole.view));
        } catch (_) {/* not connected yet: the bill is saved anyway */}
      }
      final fresh = await FinRepo.load();
      final item = fresh.item(id);
      if (item != null) await FinRepo.syncReminder(item, fresh.recordsOf(id), translate: tt);
      markClean();
      if (mounted) Navigator.pop(context, true);
    } catch (e) {
      // The database guards the schedule once payments are confirmed (0329).
      final text = e.toString();
      final reason = text.contains('locked')
          ? 'Payments are confirmed, so the schedule and currency are locked. To change them, let this one end and add a new one.'
          : text.contains('cannot end before')
              ? 'A confirmed payment comes after this end; choose a later end.'
              : 'Could not save. Check your connection and try again.';
      if (mounted) setState(() { saving = false; problem = tt(reason); });
    }
  }

  Future<void> _newProvider() async {
    final r = await showFormPage(context, title: 'New provider', saveLabel: 'Add',
      fields: const [FormFieldSpec('Provider name', required: true, maxLength: 80, hint: 'For example a bank or a shop')]);
    if (r == null || r.first.trim().isEmpty) return;
    try {
      final p = await FinRepo.addProvider(r.first);
      final d = await FinRepo.load();
      if (mounted) setState(() { data = d; providerId = p.id; });
    } catch (_) {}
  }

  Future<void> _newCategory() async {
    final r = await showFormPage(context, title: 'New category', saveLabel: 'Add',
      fields: const [FormFieldSpec('Category name', required: true, maxLength: 60)]);
    if (r == null || r.first.trim().isEmpty) return;
    try {
      final id = await FinRepo.addCategory(r.first);
      final d = await FinRepo.load();
      if (mounted) setState(() { data = d; categoryId = id; categoryKey = null; });
    } catch (_) {}
  }

  @override
  Widget build(BuildContext context) {
    final d = data;
    final preview = _preview();
    final today = FinRepo.today();
    final suggested = preview == null ? 0 : suggestedPaidBefore(preview, today);
    // Hardening: prefill "payments already made" once the plan is complete
    // enough to count them (until the owner types their own number).
    if (!paidBeforeTouched && widget.existing == null && !isIncome && suggested > 0 && paidBefore.text != '$suggested') {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && !paidBeforeTouched) setState(() => paidBefore.text = '$suggested');
      });
    }
    final startedBefore = firstDue != null && Day(firstDue!.year, firstDue!.month, firstDue!.day).isBefore(today);
    // Category choices: saved ones (custom and starter) + starter ones not saved yet.
    final savedKeys = {for (final c in d?.categories.values ?? const <FinCategory>[]) if (c.builtInKey != null) c.builtInKey};
    // D140: each kind offers its own starter categories (custom ones show for both).
    final kindList = isBill ? finBillCategories : finInstallmentCategories;
    final catOptions = <String, String>{
      for (final c in d?.categories.values ?? const <FinCategory>[])
        if (c.builtInKey == null || kindList.containsKey(c.builtInKey) || c.id == categoryId) 'id:${c.id}': c.label,
      for (final e in kindList.entries) if (!savedKeys.contains(e.key)) 'key:${e.key}': e.value,
    };
    final catSelected = categoryKey != null ? 'key:$categoryKey' : categoryId != null ? 'id:$categoryId' : null;
    final provOptions = {for (final p in d?.providers.values ?? const <FinProvider>[]) p.id: p.name};
    final next = preview?.isFinite == true ? occurrences(preview!) : (preview == null ? <Occurrence>[] : occurrences(preview, limit: 3));
    return EditorScaffold(
      title: isIncome ? (widget.existing != null ? 'Edit income' : 'New income')
          : widget.existing != null ? (isBill ? 'Edit bill' : 'Edit installment plan') : (isBill ? 'New bill' : 'New installment plan'),
      isNew: widget.existing == null,
      isChanged: () => changed,
      isComplete: () => complete,
      saving: saving,
      onSave: _save,
      listenTo: [title, amount, changeValue, balloon, count, paidBefore, notes, link, supportTo],
      body: ListView(padding: const EdgeInsets.fromLTRB(16, 16, 16, 24), children: [
        TextField(controller: title, maxLength: 120, textCapitalization: TextCapitalization.sentences,
          decoration: InputDecoration(labelText: isIncome ? tt('Income name *') : tt(isBill ? 'Bill name *' : 'Plan name *'),
            hintText: isIncome ? tt('For example salary or freelance work') : tt(isBill ? 'For example electricity or rent' : 'For example car or new phone'),
            border: const OutlineInputBorder())),
        Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Expanded(child: TextField(controller: amount, keyboardType: const TextInputType.numberWithOptions(decimal: true),
            decoration: InputDecoration(labelText: isIncome ? tt('Expected amount *') : tt(isBill ? 'Amount *' : 'Payment amount *'),
              border: const OutlineInputBorder()))),
          const SizedBox(width: 10),
          Expanded(child: _lockable(ChoicePickerField<String>(label: tt('Currency'), shownAs: (c) => c, selected: currency, icon: Icons.payments_outlined,
            options: PreferredCurrency.choices(OneSpacePhrases.lang), onSelected: (c) => setState(() => currency = c ?? currency)))),
        ]),
        if (isBill) ChoiceRow<AmountKind>(label: 'The amount is', selected: amountKind,
          onSelected: (k) => setState(() => amountKind = k ?? amountKind),
          options: const {AmountKind.fixed: 'Fixed', AmountKind.estimated: 'An estimate', AmountKind.budget: 'A budget limit'}),
        if (isIncome) ChoiceRow<AmountKind>(label: 'The amount is', selected: amountKind,
          onSelected: (k) => setState(() => amountKind = k ?? amountKind),
          options: const {AmountKind.fixed: 'Fixed', AmountKind.estimated: 'An estimate'}),
        if (!openEnded) Row(children: [
          Expanded(child: ChoicePickerField<String>(label: tt('Provider'), selected: providerId, noneLabel: 'No provider',
            icon: Icons.storefront_outlined, options: provOptions, onSelected: (p) => setState(() => providerId = p))),
          IconButton(tooltip: tt('New provider'), onPressed: _newProvider, icon: const Icon(Icons.add_business_outlined)),
        ]),
        if (!isIncome) Row(children: [
          Expanded(child: ChoicePickerField<String>(label: tt('Category'), selected: catSelected, noneLabel: 'No category',
            icon: Icons.category_outlined, options: catOptions, onSelected: (v) => setState(() {
              if (v == null) { categoryId = null; categoryKey = null; }
              else if (v.startsWith('key:')) { categoryKey = v.substring(4); categoryId = null; }
              else { categoryId = v.substring(3); categoryKey = null; }
            }))),
          IconButton(tooltip: tt('New category'), onPressed: _newCategory, icon: const Icon(Icons.create_new_folder_outlined)),
        ]),
        const FormSection('When'),
        if (locked) Padding(padding: const EdgeInsets.only(bottom: 10), child: Text(
          tt('Payments are confirmed, so the schedule and currency are locked. To change them, let this one end and add a new one.'),
          style: TextStyle(color: Theme.of(context).colorScheme.primary))),
        _lockable(Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        ChoiceRow<Frequency>(label: 'How often', selected: frequency, onSelected: (f) => setState(() {
          frequency = f ?? frequency;
          if (frequency == Frequency.once) endKind = EndKind.never;
          if (!openEnded && frequency != Frequency.once && endKind == EndKind.never) endKind = EndKind.afterCount;
        }), options: {
          // D140: bills and installment plans offer the schedules that fit them
          // (the current one always stays available when editing).
          for (final e in frequencyLabels.entries)
            if ((isBill ? _billFrequencies : _planFrequencies).contains(e.key) || e.key == frequency) e.key: e.value,
        }),
        if (frequency == Frequency.everyMonths) ChoiceRow<int>(label: 'Every', selected: interval,
          onSelected: (v) => setState(() => interval = v ?? interval),
          options: {
            for (final e in (isBill
                ? const {2: '2 months', 3: '3 months', 4: '4 months', 6: '6 months', 12: '12 months'}
                : const {2: '2 months', 3: '3 months', 6: '6 months'}).entries) e.key: e.value,
            if (![2, 3, 4, 6, 12].contains(interval) || (!isBill && ![2, 3, 6].contains(interval))) interval: '$interval months',
          }),
        DateField(label: isIncome ? tt('First pay date') : tt(startedBefore || widget.existing != null ? 'First payment date' : 'First due date'),
          value: firstDue, required: true, first: DateTime(today.year - 40), last: DateTime(today.year + 30),
          onChanged: (v) => setState(() {
            firstDue = v;
            // Hardening: a plan that started before today starts with every payment
            // due so far marked as made (the owner can change it), instead of
            // showing months or years of "overdue".
            final pv = _preview();
            if (!paidBeforeTouched && widget.existing == null && pv != null) {
              paidBefore.text = '${suggestedPaidBefore(pv, FinRepo.today())}';
            }
          })),
        if (frequency == Frequency.semimonthly) ChoicePickerField<int>(label: tt('Second day of the month'),
          selected: secondDay, icon: Icons.event_repeat_outlined,
          options: {for (var i = 1; i <= 31; i++) i: '$i'}, onSelected: (v) => setState(() => secondDay = v ?? secondDay)),
        ])),
        if (frequency == Frequency.monthly || frequency == Frequency.everyMonths || frequency == Frequency.semimonthly)
          Padding(padding: const EdgeInsets.only(bottom: 12), child: Text(firstDue == null ? '' :
            tt('Due on day {} of the month (the last day in shorter months).').replaceFirst('{}', '${firstDue!.day}'),
            style: Theme.of(context).textTheme.bodySmall)),
        if (frequency != Frequency.once) ChoiceRow<EndKind>(label: 'Ends', selected: endKind,
          onSelected: (k) => setState(() => endKind = k ?? endKind),
          options: {if (openEnded) EndKind.never: 'Never', EndKind.onDate: 'On a date', EndKind.afterCount: 'After a number of payments'}),
        if (frequency != Frequency.once && endKind == EndKind.onDate) DateField(label: tt('Last payment on or before'),
          value: endOn, required: true, first: DateTime(today.year - 40), last: DateTime(today.year + 40),
          onChanged: (v) => setState(() => endOn = v)),
        if (frequency != Frequency.once && endKind == EndKind.afterCount) Padding(padding: const EdgeInsets.only(bottom: 14),
          child: TextField(controller: count, keyboardType: TextInputType.number,
            decoration: InputDecoration(labelText: tt('Number of payments in total *'), border: const OutlineInputBorder()))),
        if (startedBefore && frequency != Frequency.once && !isIncome) ...[
          const FormSection('Already paid'),
          Text(tt('This started before today. How many payments are already made? OneSpace does not invent the history; it only marks them as paid before tracking.'),
            style: Theme.of(context).textTheme.bodySmall),
          const SizedBox(height: 8),
          Row(children: [
            Expanded(child: TextField(controller: paidBefore, keyboardType: TextInputType.number,
              onChanged: (_) => paidBeforeTouched = true,
              decoration: InputDecoration(labelText: tt('Payments already made'), border: const OutlineInputBorder()))),
            const SizedBox(width: 8),
            if (suggested > 0 && '$suggested' != paidBefore.text.trim())
              TextButton(onPressed: () => setState(() => paidBefore.text = '$suggested'),
                child: Text(tt('All {} due so far').replaceFirst('{}', '$suggested'))),
          ]),
          const SizedBox(height: 14),
        ],
        if (frequency != Frequency.once) ...[
          const FormSection('Does the amount change?'),
          ChoiceRow<ChangeKind>(label: 'Change', selected: changeKind, onSelected: (k) => setState(() => changeKind = k ?? changeKind),
            options: const {ChangeKind.none: 'Stays the same', ChangeKind.byPercent: 'By a percentage', ChangeKind.byAmount: 'By an amount'}),
          if (changeKind != ChangeKind.none) ...[
            ChoiceRow<bool>(label: 'Direction', selected: rising, onSelected: (v) => setState(() => rising = v ?? rising),
              options: const {true: 'Rises', false: 'Falls'}),
            Row(children: [
              Expanded(child: TextField(controller: changeValue, keyboardType: const TextInputType.numberWithOptions(decimal: true),
                decoration: InputDecoration(labelText: changeKind == ChangeKind.byPercent ? tt('Percent') : '${tt('Amount')} ($currency)',
                  suffixText: changeKind == ChangeKind.byPercent ? '%' : null, border: const OutlineInputBorder()))),
              const SizedBox(width: 10),
              Expanded(child: ChoicePickerField<int>(label: tt('Every'), selected: changeEvery, icon: Icons.update,
                options: const {1: '1 month', 3: '3 months', 6: '6 months', 12: '12 months', 24: '24 months'},
                onSelected: (v) => setState(() => changeEvery = v ?? changeEvery))),
            ]),
          ],
          if (!openEnded) Padding(padding: const EdgeInsets.only(bottom: 14), child: TextField(controller: balloon,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            decoration: InputDecoration(labelText: '${tt('Different final payment (balloon), optional')} ($currency)',
              border: const OutlineInputBorder()))),
        ],
        FormSection(isIncome ? 'Reminders' : 'Paying and reminders'),
        if (!isIncome) SwitchListTile(contentPadding: EdgeInsets.zero, value: autoPaid, onChanged: (v) => setState(() => autoPaid = v),
          title: Text(tt('Paid automatically')),
          subtitle: Text(tt('After the date OneSpace asks you to mark it done.'))),
        SwitchListTile(contentPadding: EdgeInsets.zero, value: remindersOn, onChanged: (v) => setState(() => remindersOn = v),
          title: Text(isIncome ? tt('Ask me the day after if it arrived') : tt('Remind me')),
          subtitle: Text(tt('Reminders show the name only, never the amount.'))),
        if (isBill) SwitchListTile(contentPadding: EdgeInsets.zero, value: isSupport,
          onChanged: (v) => setState(() => isSupport = v),
          title: Text(tt('This is support for someone')),
          subtitle: Text(tt('Money you send regularly to family or your partner.'))),
        if (isBill && isSupport) ...[
          TextField(controller: supportTo, maxLength: 80,
            decoration: InputDecoration(labelText: tt('Who receives it'), border: const OutlineInputBorder())),
          CheckboxListTile(contentPadding: EdgeInsets.zero, value: supportPartner,
            onChanged: (v) => setState(() => supportPartner = v ?? false),
            title: Text(tt('It goes to my partner')),
            subtitle: Text(tt('The couple view then counts it once.'))),
          if (supportPartner && widget.existing == null) CheckboxListTile(contentPadding: EdgeInsets.zero, value: letPartnerSee,
            onChanged: (v) => setState(() => letPartnerSee = v ?? false),
            title: Text(tt('Let my partner see it')),
            subtitle: Text(tt('Your partner can then add it as their income in one tap.'))),
        ],
        if (isIncome) CheckboxListTile(contentPadding: EdgeInsets.zero, value: fromPartnerSupport,
          onChanged: (v) => setState(() => fromPartnerSupport = v ?? false),
          title: Text(tt('This is support from my partner')),
          subtitle: Text(tt('The couple view then counts it once.'))),
        if (!isIncome) Padding(padding: const EdgeInsets.only(bottom: 14), child: TextField(controller: link,
          keyboardType: TextInputType.url, maxLength: 500,
          decoration: InputDecoration(labelText: tt('Payment link (optional)'), hintText: 'https://',
            helperText: tt('Opens your bank or the provider’s payment page.'), border: const OutlineInputBorder()))),
        if (remindersOn && !autoPaid) ChoiceRow<int>(label: 'Remind me before', selected: reminderDays,
          onSelected: (v) => setState(() => reminderDays = v ?? reminderDays),
          options: const {0: 'On the day', 1: '1 day', 2: '2 days', 3: '3 days', 7: '1 week'}),
        TextField(controller: notes, maxLength: 2000, minLines: 2, maxLines: 5,
          decoration: InputDecoration(labelText: tt('Notes'), border: const OutlineInputBorder())),
        if (next.isNotEmpty) ...[
          const FormSection('Preview'),
          if (preview!.isFinite) Text(tt('{} payments, last one on {}').replaceFirst('{}', '${next.length}')
              .replaceFirst('{}', dayText(context, next.last.due))),
          for (final o in next.take(3)) Text('${o.number}. ${dayText(context, o.due)} · ${money(o.expected, currency)}'),
          if (next.length > 4) const Text('…'),
          if (next.length > 3) Text('${next.last.number}. ${dayText(context, next.last.due)} · ${money(next.last.expected, currency)}'),
        ],
        if (problem != null) Padding(padding: const EdgeInsets.only(top: 10),
          child: Text(problem!, style: TextStyle(color: Theme.of(context).colorScheme.error))),
        const SizedBox(height: 8),
        Text(tt('Private to you. Sharing with your partner comes later and will always be your choice.'),
          style: Theme.of(context).textTheme.bodySmall),
      ]),
    );
  }
}

/// Quick add for installments: the few things on a statement, nothing else.
/// Monthly payments; the first payment date is worked out from the next one
/// and the payments already made (A16).
class FastInstallmentEditor extends StatefulWidget {
  const FastInstallmentEditor({super.key});
  @override
  State<FastInstallmentEditor> createState() => _FastInstallmentEditorState();
}

class _FastInstallmentEditorState extends State<FastInstallmentEditor> with FormChangeTracker {
  final title = TextEditingController();
  final amount = TextEditingController();
  final total = TextEditingController();
  final made = TextEditingController(text: '0');
  final provider = TextEditingController();
  String currency = PreferredCurrency.code;
  DateTime? nextDue;
  bool saving = false;
  String? problem;

  @override
  void initState() {
    super.initState();
    PreferredCurrency.load().then((c) { if (mounted) setState(() => currency = c); });
  }

  @override
  void dispose() {
    for (final c in [title, amount, total, made, provider]) {
      c.dispose();
    }
    super.dispose();
  }

  @override
  String get signature => [title.text, amount.text, total.text, made.text, provider.text, currency, nextDue].join('|');

  int? get _total => int.tryParse(total.text.trim());
  int get _made => int.tryParse(made.text.trim()) ?? 0;
  bool get complete => title.text.trim().isNotEmpty && Amount.tryParse(amount.text) != null &&
      _total != null && _total! > 0 && nextDue != null;

  Future<void> _save() async {
    if (_made >= _total!) {
      setState(() => problem = tt('Payments already made must be fewer than all payments.'));
      return;
    }
    setState(() { saving = true; problem = null; });
    try {
      final next = Day(nextDue!.year, nextDue!.month, nextDue!.day);
      final first = next.addMonths(-_made);
      String? providerId;
      if (provider.text.trim().isNotEmpty) {
        final d = await FinRepo.load();
        final name = provider.text.trim().toLowerCase();
        providerId = d.providers.values.where((p) => p.name.toLowerCase() == name).firstOrNull?.id
            ?? (await FinRepo.addProvider(provider.text)).id;
      }
      final id = await FinRepo.saveItem({
        'kind': 'installment', 'title': title.text.trim(), 'currency': currency,
        'amount': Amount.parse(amount.text).rounded(currencyDecimals(currency)).toDb(),
        'first_due_on': first.toDb(), 'due_day': next.day, 'frequency': 'monthly',
        'end_kind': 'count', 'payment_count': _total, 'paid_before_count': _made, 'provider_id': providerId,
      });
      final fresh = await FinRepo.load();
      final item = fresh.item(id);
      if (item != null) await FinRepo.syncReminder(item, fresh.recordsOf(id), translate: tt);
      markClean();
      if (mounted) Navigator.pop(context, true);
    } catch (_) {
      if (mounted) setState(() { saving = false; problem = tt('Could not save. Check your connection and try again.'); });
    }
  }

  @override
  Widget build(BuildContext context) => EditorScaffold(
    title: 'Quick add installments',
    isNew: true,
    isChanged: () => changed,
    isComplete: () => complete,
    saving: saving,
    onSave: _save,
    listenTo: [title, amount, total, made, provider],
    body: ListView(padding: const EdgeInsets.all(16), children: [
      Text(tt('Monthly installments in one step. You can add details later with Edit.'),
        style: Theme.of(context).textTheme.bodyMedium),
      const SizedBox(height: 14),
      TextField(controller: title, maxLength: 120,
        decoration: InputDecoration(labelText: tt('Plan name *'), border: const OutlineInputBorder())),
      TextField(controller: provider, maxLength: 80,
        decoration: InputDecoration(labelText: tt('Provider'), hintText: tt('For example a bank or a shop'), border: const OutlineInputBorder())),
      Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Expanded(child: TextField(controller: amount, keyboardType: const TextInputType.numberWithOptions(decimal: true),
          decoration: InputDecoration(labelText: tt('Monthly payment *'), border: const OutlineInputBorder()))),
        const SizedBox(width: 10),
        Expanded(child: ChoicePickerField<String>(label: tt('Currency'), shownAs: (c) => c, selected: currency, icon: Icons.payments_outlined,
          options: PreferredCurrency.choices(OneSpacePhrases.lang), onSelected: (c) => setState(() => currency = c ?? currency))),
      ]),
      Row(children: [
        Expanded(child: TextField(controller: total, keyboardType: TextInputType.number,
          decoration: InputDecoration(labelText: tt('Payments in total *'), border: const OutlineInputBorder()))),
        const SizedBox(width: 10),
        Expanded(child: TextField(controller: made, keyboardType: TextInputType.number,
          decoration: InputDecoration(labelText: tt('Already made'), border: const OutlineInputBorder()))),
      ]),
      const SizedBox(height: 14),
      DateField(label: tt('Next payment date'), value: nextDue, required: true, onChanged: (v) => setState(() => nextDue = v)),
      if (problem != null) Text(problem!, style: TextStyle(color: Theme.of(context).colorScheme.error)),
    ]),
  );
}
