/// OneSpace Finances iteration 2 (28 Nov 2026, D116, D119–D121, D127):
/// pure, exact calculations for income, paychecks, budgets, reserved funds
/// and category totals. Like fin_plan.dart: no Flutter, no database, no doubles.
library;

import 'fin_money.dart';
import 'fin_plan.dart';

// ---------------------------------------------------------------------------
// Months

/// The first day of [d]'s month.
Day monthStart(Day d) => Day(d.year, d.month, 1);

/// The last day of [d]'s month.
Day monthEnd(Day d) => Day(d.year, d.month, Day.daysInMonth(d.year, d.month));

bool sameMonth(Day a, Day b) => a.year == b.year && a.month == b.month;

// ---------------------------------------------------------------------------
// Paychecks (A7): every expected pay of every income source.

class Paycheck {
  const Paycheck(this.sourceId, this.sourceTitle, this.state, this.currency);
  final String sourceId, sourceTitle, currency;
  final PaymentState state;
  Day get on => state.occurrence.due;

  /// What arrived (confirmed) or, until then, what is expected.
  Amount get amount => state.records.isEmpty ? state.expected : state.paid;
}

/// The pays of [sources] from [from] up to [until] (inclusive), in date order.
List<Paycheck> paychecks(List<(Obligation, List<Confirmation>)> sources, Day today,
    {required Day from, required Day until}) {
  final out = <Paycheck>[];
  for (final (o, recs) in sources) {
    if (o.pausedOn != null && !o.pausedOn!.isAfter(from)) continue;
    for (final s in paymentStates(o, recs, today, until: until)) {
      if (s.occurrence.due.isBefore(from)) continue;
      out.add(Paycheck(o.id, o.title, s, o.currency));
    }
  }
  out.sort((a, b) {
    final c = a.on.compareTo(b.on);
    return c != 0 ? c : a.sourceTitle.compareTo(b.sourceTitle);
  });
  return out;
}

/// One bill or installment payment waiting to be paid from a paycheck.
class DuePayment {
  const DuePayment(this.itemId, this.title, this.currency, this.state);
  final String itemId, title, currency;
  final PaymentState state;
  Day get due => state.occurrence.due;
}

/// Bills grouped by paycheck: everything due from one pay day up to the day
/// before the next pay day. [pay] is null for the group before the first pay
/// in the window ("before your next pay").
class PaycheckGroup {
  PaycheckGroup(this.pay, this.until);
  final Paycheck? pay;

  /// The last day this pay covers (the day before the next pay), or null for
  /// the last group.
  final Day? until;
  final List<DuePayment> payments = [];
  final List<(Reserve, Amount)> reserved = [];

  /// Income of the group, per currency (one pay, so one currency).
  CurrencyTotals get income {
    final t = CurrencyTotals();
    if (pay != null) t.add(pay!.currency, pay!.amount);
    return t;
  }

  /// What is still to pay in this group, per currency.
  CurrencyTotals get toPay {
    final t = CurrencyTotals();
    for (final p in payments) {
      t.add(p.currency, p.state.remaining);
    }
    return t;
  }

  CurrencyTotals get reservedTotal {
    final t = CurrencyTotals();
    for (final (r, a) in reserved) {
      t.add(r.currency, a);
    }
    return t;
  }

  /// Income minus bills minus reserved, per currency. A currency with no
  /// income in this group shows as negative (it must come from elsewhere);
  /// no conversion and no per-currency warning (A13, A15).
  CurrencyTotals get left {
    final t = CurrencyTotals();
    final i = income, p = toPay, r = reservedTotal;
    for (final c in {...i.currencies, ...p.currencies, ...r.currencies}) {
      t.add(c, i.of(c) - p.of(c) - r.of(c));
    }
    return t;
  }
}

/// Groups [payments] under [pays] (both may be in any order). Every payment
/// goes to the latest pay on or before its due day; payments before the
/// first pay go to a leading group without a pay. Reserves are earmarked on
/// each pay of their source (or every pay when they name no source) until
/// their target is reached; [alreadyReserved] is what was set aside before
/// the first pay in [pays].
List<PaycheckGroup> groupByPaycheck(List<Paycheck> pays, List<DuePayment> payments,
    {List<Reserve> reserves = const [], Map<String, Amount> alreadyReserved = const {}}) {
  final running = <String, Amount>{...alreadyReserved};
  final sortedPays = [...pays]..sort((a, b) => a.on.compareTo(b.on));
  final sortedPayments = [...payments]..sort((a, b) => a.due.compareTo(b.due));
  final groups = <PaycheckGroup>[];
  final early = sortedPayments.where((p) => sortedPays.isEmpty || p.due.isBefore(sortedPays.first.on)).toList();
  if (early.isNotEmpty || sortedPays.isEmpty) {
    final g = PaycheckGroup(null, sortedPays.isEmpty ? null : sortedPays.first.on.addDays(-1));
    g.payments.addAll(early);
    groups.add(g);
  }
  for (var i = 0; i < sortedPays.length; i++) {
    final pay = sortedPays[i];
    final next = i + 1 < sortedPays.length ? sortedPays[i + 1].on : null;
    final g = PaycheckGroup(pay, next?.addDays(-1));
    g.payments.addAll(sortedPayments.where((p) => !p.due.isBefore(pay.on) && (next == null || p.due.isBefore(next))));
    for (final r in reserves) {
      final a = r.perPayFor(pay, reservedBefore: running[r.id]);
      if (a.isPositive) {
        g.reserved.add((r, a));
        running[r.id] = (running[r.id] ?? Amount.zero) + a;
      }
    }
    groups.add(g);
  }
  return groups;
}

// ---------------------------------------------------------------------------
// Reserved funds (A11): an earmark from each pay toward a target. No money moves.

class Reserve {
  const Reserve({
    required this.id,
    required this.title,
    required this.currency,
    required this.target,
    required this.perPay,
    required this.startOn,
    this.sourceId,
    this.neededOn,
    this.itemId,
  });
  final String id, title, currency;
  final Amount target, perPay;
  final Day startOn;

  /// The income source whose pays carry the earmark; null = every pay.
  final String? sourceId;

  /// When the money is needed (e.g. a yearly insurance bill).
  final Day? neededOn;

  /// The bill or plan it is for, if any.
  final String? itemId;

  /// A pay carries the earmark unless it is another source or currency, before
  /// the start, or confirmed as not received (nothing arrived to set aside).
  bool _applies(Paycheck p) =>
      (sourceId == null || sourceId == p.sourceId) && p.currency == currency && !p.on.isBefore(startOn) &&
      p.state.status != PayStatus.notDone;

  /// Earmarked so far: [perPay] on every matching pay from [startOn] up to
  /// [today], never more than the target.
  Amount reservedSoFar(List<Paycheck> pays, Day today) {
    var total = Amount.zero;
    for (final p in pays) {
      if (p.on.isAfter(today) || !_applies(p)) continue;
      total = total + perPay;
      if (total >= target) return target;
    }
    return total;
  }

  /// The earmark on one pay, after [reservedBefore] has already been set aside.
  Amount perPayFor(Paycheck p, {Amount? reservedBefore}) {
    if (!_applies(p)) return Amount.zero;
    final left = target - (reservedBefore ?? Amount.zero);
    if (!left.isPositive) return Amount.zero;
    return perPay.min(left);
  }

  Amount remaining(List<Paycheck> pays, Day today) {
    final r = target - reservedSoFar(pays, today);
    return r.isNegative ? Amount.zero : r;
  }

  /// The pay on which the target will be reached, or null if [pays] (which
  /// should reach far enough) never reach it.
  Day? reachedOn(List<Paycheck> pays) {
    var total = Amount.zero;
    final sorted = [...pays]..sort((a, b) => a.on.compareTo(b.on));
    for (final p in sorted) {
      if (!_applies(p)) continue;
      total = total + perPay;
      if (total >= target) return p.on;
    }
    return null;
  }

  /// Short of the target on the day it is needed (zero when on time).
  Amount shortOnNeededDay(List<Paycheck> pays) {
    if (neededOn == null) return Amount.zero;
    var total = Amount.zero;
    for (final p in pays) {
      if (p.on.isAfter(neededOn!) || !_applies(p)) continue;
      total = total + perPay;
    }
    final short = target - total;
    return short.isNegative ? Amount.zero : short;
  }
}

/// A suggestion for [Reserve.perPay]: the target divided over the matching
/// pays until it is needed, rounded up to the currency's smallest coin.
Amount suggestedPerPay(Amount target, int paysUntilNeeded, int decimals) {
  if (paysUntilNeeded <= 0) return target;
  final exact = target.mulDiv(BigInt.one, BigInt.from(paysUntilNeeded), 4);
  final rounded = exact.rounded(decimals);
  return rounded.times(paysUntilNeeded) < target ? rounded + Amount.parse(_oneCoin(decimals)) : rounded;
}

String _oneCoin(int decimals) => decimals == 0 ? '1' : '0.${'0' * (decimals - 1)}1';

// ---------------------------------------------------------------------------
// Budgets (A10): per category, per item and one optional overall budget.
// Alerts at 70, 80, 90 and 100 % and when exceeded. No rollover.

enum BudgetScope { overall, category, item }

String budgetScopeKey(BudgetScope s) => s.name;
BudgetScope budgetScopeFromKey(String? k) =>
    BudgetScope.values.firstWhere((x) => x.name == k, orElse: () => BudgetScope.category);

class Budget {
  const Budget({required this.id, required this.scope, required this.currency, required this.amount,
    this.categoryId, this.itemId});
  final String id, currency;
  final BudgetScope scope;
  final Amount amount;
  final String? categoryId, itemId;
}

/// The alert levels, in order. 101 means "exceeded" (more than 100 %).
const budgetAlertLevels = [70, 80, 90, 100, 101];

/// The highest alert level reached: 0 (below 70 %), 70, 80, 90, 100, or 101
/// when spending is above the budget. Exact (no rounding): 69.99 % is below 70.
int budgetLevel(Amount spent, Amount budget) {
  if (!budget.isPositive) return spent.isPositive ? 101 : 0;
  if (spent > budget) return 101;
  // spent / budget >= level / 100  ⇔  spent × 100 >= budget × level
  var reached = 0;
  for (final l in const [70, 80, 90, 100]) {
    if (spent.units * BigInt.from(100) >= budget.units * BigInt.from(l)) reached = l;
  }
  return reached;
}

/// Whole percent used, rounded down (for display only).
int budgetPercent(Amount spent, Amount budget) {
  if (!budget.isPositive) return spent.isPositive ? 100 : 0;
  return ((spent.units * BigInt.from(100)) ~/ budget.units).toInt();
}

/// The alerts to send now: every level reached that was not sent yet this
/// month. When spending jumps from 50 % to 95 %, only the highest new level
/// is sent (one message, not three).
int? alertToSend(int level, Set<int> alreadySent) {
  if (level == 0) return null;
  if (alreadySent.any((l) => l >= level)) return null;
  return level;
}

/// A confirmed payment counted in a month: the item, its category and what
/// was actually paid.
class SpentEntry {
  const SpentEntry(this.itemId, this.categoryId, this.currency, this.amount, this.on);
  final String itemId;
  final String? categoryId;
  final String currency;
  final Amount amount;
  final Day on;
}

/// The amounts actually paid on bills and installments, by due month (A12).
/// Uses what was paid (corrections included), not what was expected.
List<SpentEntry> paidEntries(List<(Obligation, List<Confirmation>)> items) {
  final out = <SpentEntry>[];
  for (final (o, recs) in items) {
    if (o.kind != ObligationKind.bill && o.kind != ObligationKind.installment) continue;
    for (final r in recs) {
      final paid = r.paid;
      if (paid.isPositive) out.add(SpentEntry(o.id, o.category, o.currency, paid, r.due));
    }
  }
  return out;
}

/// Category totals for one month (A12): confirmed bill and installment
/// payments in the category, plus the latest "spent so far" total the owner
/// entered for that category and month (other spending, not bills).
class CategoryMonth {
  CategoryMonth(this.categoryId);
  final String? categoryId;
  final CurrencyTotals fromBills = CurrencyTotals();
  final CurrencyTotals entered = CurrencyTotals();

  CurrencyTotals get total {
    final t = CurrencyTotals();
    for (final c in {...fromBills.currencies, ...entered.currencies}) {
      t.add(c, fromBills.of(c) + entered.of(c));
    }
    return t;
  }
}

/// One "spent so far" total entered by the owner. The latest entry for a
/// category, month and currency counts; older ones stay as a history.
class SpendingTotal {
  const SpendingTotal(this.categoryId, this.month, this.currency, this.amount, this.enteredAt);
  final String categoryId, currency;
  final Day month;
  final Amount amount;
  final DateTime enteredAt;
}

Map<String?, CategoryMonth> categoryTotals(Day month, List<SpentEntry> paid, List<SpendingTotal> totals) {
  final out = <String?, CategoryMonth>{};
  for (final e in paid) {
    if (!sameMonth(e.on, month)) continue;
    out.putIfAbsent(e.categoryId, () => CategoryMonth(e.categoryId)).fromBills.add(e.currency, e.amount);
  }
  final latest = <String, SpendingTotal>{};
  for (final t in totals) {
    if (!sameMonth(t.month, month)) continue;
    final key = '${t.categoryId}|${t.currency}';
    final prev = latest[key];
    if (prev == null || t.enteredAt.isAfter(prev.enteredAt)) latest[key] = t;
  }
  for (final t in latest.values) {
    out.putIfAbsent(t.categoryId, () => CategoryMonth(t.categoryId)).entered.add(t.currency, t.amount);
  }
  return out;
}

/// What a budget has used this month, in its own currency.
Amount budgetSpent(Budget b, Map<String?, CategoryMonth> month, List<SpentEntry> paid, Day monthDay) {
  switch (b.scope) {
    case BudgetScope.category:
      return month[b.categoryId]?.total.of(b.currency) ?? Amount.zero;
    case BudgetScope.item:
      return paid.where((e) => e.itemId == b.itemId && e.currency == b.currency && sameMonth(e.on, monthDay))
          .fold(Amount.zero, (a, e) => a + e.amount);
    case BudgetScope.overall:
      return month.values.fold(Amount.zero, (a, m) => a + m.total.of(b.currency));
  }
}

/// The budget-controlled bills (amount kind "budget") act as item budgets of
/// their own amount (A10), unless the owner set a separate item budget.
List<Budget> withBillBudgets(List<Budget> budgets, List<Obligation> items) {
  final own = {for (final b in budgets) if (b.scope == BudgetScope.item) b.itemId};
  return [
    ...budgets,
    for (final o in items)
      if (o.amountKind == AmountKind.budget && !own.contains(o.id) && o.pausedOn == null)
        Budget(id: 'bill:${o.id}', scope: BudgetScope.item, currency: o.currency, amount: o.amount, itemId: o.id),
  ];
}
