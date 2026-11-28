/// OneSpace Finances iteration 4 (28 Nov 2026, D139+): credit cards, savings
/// goals, rates of past days and budgets across currencies. Pure: no
/// Flutter, no database, no doubles.
library;

import 'fin_budget.dart';
import 'fin_fx.dart';
import 'fin_money.dart';
import 'fin_plan.dart';

// ---------------------------------------------------------------------------
// Credit cards

class CardStatement {
  const CardStatement({required this.id, required this.statementOn, required this.dueOn, required this.balance,
    required this.minimum, this.charges, this.reversesId});
  final String id;
  final Day statementOn, dueOn;
  final Amount balance, minimum;

  /// Interest and fees on this statement.
  final Amount? charges;
  final String? reversesId;
}

class CardPayment {
  const CardPayment({required this.id, required this.statementId, required this.paidOn, required this.amount,
    this.toCharges, this.reversesId});
  final String id, statementId;
  final Day paidOn;
  final Amount amount;

  /// What the owner said went to charges; null = not said.
  final Amount? toCharges;
  final String? reversesId;
}

enum CardStatus { paidInFull, minimumMet, belowMinimum, overdue, nothingDue }

/// One statement with its payments (reversed ones left out).
class StatementState {
  StatementState(this.statement, this.payments, Day today)
      : paid = payments.fold(Amount.zero, (a, p) => a + p.amount),
        _today = today;
  final CardStatement statement;
  final List<CardPayment> payments;
  final Amount paid;
  final Day _today;

  Amount get leftToFull => _floor(statement.balance - paid);
  Amount get leftToMinimum => _floor(statement.minimum - paid);

  CardStatus get status {
    if (!statement.balance.isPositive) return CardStatus.nothingDue;
    if (leftToFull.isZero) return CardStatus.paidInFull;
    if (leftToMinimum.isZero) return CardStatus.minimumMet;
    return _today.isAfter(statement.dueOn) ? CardStatus.overdue : CardStatus.belowMinimum;
  }

  /// How much of each payment went to charges: what the owner said, or —
  /// when not said — charges first, in date order, until the statement's
  /// charges are covered.
  List<(CardPayment, Amount)> chargesShare() {
    var left = statement.charges ?? Amount.zero;
    final sorted = [...payments]..sort((a, b) => a.paidOn.compareTo(b.paidOn));
    final out = <(CardPayment, Amount)>[];
    for (final p in sorted) {
      final share = p.toCharges ?? p.amount.min(left.isNegative ? Amount.zero : left);
      left -= share;
      out.add((p, share));
    }
    return out;
  }

  Amount get paidToCharges => chargesShare().fold(Amount.zero, (a, e) => a + e.$2);
}

Amount _floor(Amount a) => a.isNegative ? Amount.zero : a;

/// Statements and payments after reversals cancel the entries they point to.
(List<CardStatement>, List<CardPayment>) liveCardEntries(List<CardStatement> statements, List<CardPayment> payments) {
  final deadS = {for (final s in statements) if (s.reversesId != null) s.reversesId};
  final deadP = {for (final p in payments) if (p.reversesId != null) p.reversesId};
  final live = [for (final s in statements) if (s.reversesId == null && !deadS.contains(s.id)) s];
  final ids = {for (final s in live) s.id};
  return (live, [for (final p in payments) if (p.reversesId == null && !deadP.contains(p.id) && ids.contains(p.statementId)) p]);
}

List<StatementState> statementStates(List<CardStatement> statements, List<CardPayment> payments, Day today) {
  final (s, p) = liveCardEntries(statements, payments);
  final out = [for (final st in s) StatementState(st, [for (final x in p) if (x.statementId == st.id) x], today)];
  out.sort((a, b) => b.statement.statementOn.compareTo(a.statement.statementOn));
  return out;
}

/// The card's minimum for a balance: the larger of the fixed minimum and the
/// percentage, never more than the balance.
Amount suggestedMinimum(Amount balance, {Amount? percent, Amount? fixed, required String currency}) {
  final d = currencyDecimals(currency);
  final byPct = percent == null ? Amount.zero : balance.mulDiv(percent.units, BigInt.from(100) * BigInt.from(10000), d);
  final m = byPct.max(fixed ?? Amount.zero);
  return m.min(balance).rounded(d);
}

/// Balance as a whole percent of the limit (rounded down), or null without a limit.
int? utilization(Amount balance, Amount? limit) {
  if (limit == null || !limit.isPositive) return null;
  return (balance.units * BigInt.from(100) ~/ limit.units).toInt();
}

// ---------------------------------------------------------------------------
// Savings goals (A6: each partner logs their own portion; no joint pot)

class GoalContribution {
  const GoalContribution({required this.id, required this.goalId, required this.by, required this.currency,
    required this.amount, required this.on, this.reversesId});
  final String id, goalId, by, currency;
  final Amount amount;
  final Day on;
  final String? reversesId;
}

class GoalProgress {
  GoalProgress({required this.target, required this.currency, required this.byPerson, required this.missing});
  final Amount target;
  final String currency;

  /// Each person's own portion, in the goal's currency.
  final Map<String, Amount> byPerson;

  /// Contributions in a currency without a rate (left out of the totals).
  final List<String> missing;

  Amount get total => byPerson.values.fold(Amount.zero, (a, b) => a + b);
  Amount get remaining => _floor(target - total);
  bool get reached => remaining.isZero;
  int get percent => target.isPositive ? (total.units * BigInt.from(100) ~/ target.units).toInt().clamp(0, 999) : 0;

  /// What is still needed each month to reach the target by [targetOn]
  /// (whole months from [today], at least one), or null without a date.
  Amount? perMonth(Day today, Day? targetOn) {
    if (targetOn == null || reached) return null;
    final months = today.wholeMonthsUntil(targetOn).clamp(1, 1200);
    return remaining.mulDiv(BigInt.one, BigInt.from(months), currencyDecimals(currency));
  }
}

/// Progress of one goal. Contributions in another currency are converted
/// with the rate of their own day when [convert] is given (display only).
GoalProgress goalProgress({required Amount target, required String currency, required List<GoalContribution> contributions,
    Amount? Function(Amount, String from, String to, Day on)? convert}) {
  final dead = {for (final c in contributions) if (c.reversesId != null) c.reversesId};
  final by = <String, Amount>{};
  final missing = <String>{};
  for (final c in contributions) {
    if (c.reversesId != null || dead.contains(c.id)) continue;
    Amount? v = c.currency == currency ? c.amount : convert?.call(c.amount, c.currency, currency, c.on);
    if (v == null) {
      missing.add(c.currency);
      continue;
    }
    by[c.by] = (by[c.by] ?? Amount.zero) + v;
  }
  return GoalProgress(target: target, currency: currency, byPerson: by, missing: missing.toList()..sort());
}

// ---------------------------------------------------------------------------
// Rates of past days (gap 4): a confirmed record is converted with the rate of
// its own day (or the nearest earlier stored day); the latest rate is the
// fallback for days that are not loaded.

class FxHistory {
  FxHistory(this.byDay, this.latest);
  final Map<Day, FxRates> byDay;
  final FxRates? latest;

  FxRates? ratesOn(Day day) {
    FxRates? best;
    for (final e in byDay.entries) {
      if (!e.key.isAfter(day) && (best == null || e.key.isAfter(best.day))) best = e.value;
    }
    return best ?? latest;
  }

  Amount? convertOn(Amount amount, String from, String to, Day day) {
    if (from.toUpperCase() == to.toUpperCase()) return amount.rounded(currencyDecimals(to));
    return ratesOn(day)?.convert(amount, from, to);
  }
}

// ---------------------------------------------------------------------------
// Budgets across currencies (gap 5): spending in other currencies is counted
// in the budget's currency, each entry at the rate of its own day.

class ConvertedSpend {
  const ConvertedSpend(this.amount, this.approximate, this.missing);
  final Amount amount;
  final bool approximate;
  final List<String> missing;
}

ConvertedSpend budgetSpentAcross(Budget b, Day month, List<SpentEntry> paid, List<SpendingTotal> totals, FxHistory? fx) {
  var sum = Amount.zero;
  var approx = false;
  final missing = <String>{};
  void add(Amount a, String currency, Day on) {
    if (currency == b.currency) {
      sum += a;
      return;
    }
    final v = fx?.convertOn(a, currency, b.currency, on);
    if (v == null) {
      missing.add(currency);
    } else {
      sum += v;
      approx = true;
    }
  }

  for (final e in paid) {
    if (!sameMonth(e.on, month)) continue;
    final matches = switch (b.scope) {
      BudgetScope.overall => true,
      BudgetScope.category => e.categoryId == b.categoryId,
      BudgetScope.item => e.itemId == b.itemId,
    };
    if (matches) add(e.amount, e.currency, e.on);
  }
  if (b.scope != BudgetScope.item) {
    // The latest "spent so far" per category and currency counts (A12).
    final latest = <String, SpendingTotal>{};
    for (final t in totals) {
      if (!sameMonth(t.month, month)) continue;
      if (b.scope == BudgetScope.category && t.categoryId != b.categoryId) continue;
      final k = '${t.categoryId}|${t.currency}';
      if (latest[k] == null || t.enteredAt.isAfter(latest[k]!.enteredAt)) latest[k] = t;
    }
    for (final t in latest.values) {
      add(t.amount, t.currency, monthEnd(month));
    }
  }
  return ConvertedSpend(sum, approx, missing.toList()..sort());
}
