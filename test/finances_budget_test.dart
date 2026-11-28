import 'package:flutter_test/flutter_test.dart';
import 'package:onespace/features/finances/fin_budget.dart';
import 'package:onespace/features/finances/fin_money.dart';
import 'package:onespace/features/finances/fin_plan.dart';

/// 28 Nov 2026, Finances iteration 2: income, paychecks, budgets, reserves,
/// category totals — exact and tested.
Amount a(String s) => Amount.parse(s);

Obligation income({String id = 'job', String amount = '3000', Day? first, Frequency f = Frequency.monthly,
    int? secondDay, String currency = 'USD'}) => Obligation(
      id: id, kind: ObligationKind.income, title: id, currency: currency, amount: a(amount),
      firstDue: first ?? Day(2026, 1, 25), frequency: f, secondDueDay: secondDay, autoPaid: true);

Obligation bill({String id = 'rent', String amount = '1000', Day? first, String? category, AmountKind kind = AmountKind.fixed,
    String currency = 'USD'}) => Obligation(
      id: id, kind: ObligationKind.bill, title: id, currency: currency, amount: a(amount),
      firstDue: first ?? Day(2026, 1, 1), category: category, amountKind: kind);

Confirmation rec(int n, Day due, String expected, ConfirmKind k, {String? actual}) =>
    Confirmation(id: '$n$k$actual', number: n, due: due, expected: a(expected), kind: k, actual: actual == null ? null : a(actual));

void main() {
  final today = Day(2026, 3, 10);

  group('Months', () {
    test('start, end, same month', () {
      expect(monthStart(Day(2026, 2, 17)), Day(2026, 2, 1));
      expect(monthEnd(Day(2026, 2, 17)), Day(2026, 2, 28));
      expect(monthEnd(Day(2028, 2, 3)), Day(2028, 2, 29));
      expect(sameMonth(Day(2026, 2, 1), Day(2026, 2, 28)), isTrue);
      expect(sameMonth(Day(2026, 2, 1), Day(2025, 2, 1)), isFalse);
    });
  });

  group('Income and paychecks (A7)', () {
    test('expected pays; a confirmed actual replaces the expected one for that pay only', () {
      final job = income();
      final pays = paychecks([(job, [rec(2, Day(2026, 2, 25), '3000', ConfirmKind.done, actual: '3120.50')])], today,
          from: Day(2026, 1, 1), until: Day(2026, 4, 30));
      expect(pays.map((p) => p.on.toDb()), ['2026-01-25', '2026-02-25', '2026-03-25', '2026-04-25']);
      expect(pays[1].amount, a('3120.50'));
      expect(pays[2].amount, a('3000'));
      expect(pays[0].state.status, PayStatus.awaitingMark); // arrived? waiting for the mark
    });
    test('several sources, every two weeks and twice a month, in date order', () {
      final a1 = income(id: 'main', first: Day(2026, 3, 1), f: Frequency.semimonthly, secondDay: 15);
      final a2 = income(id: 'side', amount: '200', first: Day(2026, 3, 6), f: Frequency.biweekly);
      final pays = paychecks([(a1, const <Confirmation>[]), (a2, const <Confirmation>[])], today,
          from: Day(2026, 3, 1), until: Day(2026, 3, 31));
      expect(pays.map((p) => '${p.sourceId}@${p.on.day}'), ['main@1', 'side@6', 'main@15', 'side@20']);
    });
    test('a partly received pay counts what arrived', () {
      final pays = paychecks([(income(), [rec(1, Day(2026, 1, 25), '3000', ConfirmKind.partial, actual: '1500')])], today,
          from: Day(2026, 1, 1), until: Day(2026, 1, 31));
      expect(pays.single.amount, a('1500'));
      expect(pays.single.state.status, PayStatus.partial);
    });
  });

  group('Bills grouped by paycheck', () {
    test('each payment goes to the latest pay on or before its due day', () {
      final pays = paychecks([(income(first: Day(2026, 3, 1), f: Frequency.semimonthly, secondDay: 15), const <Confirmation>[])],
          today, from: Day(2026, 3, 1), until: Day(2026, 3, 31));
      DuePayment due(String id, int day, String amt) => DuePayment(id, id, 'USD',
          PaymentState(Occurrence(1, Day(2026, 3, day), a(amt)), PayStatus.upcoming, Amount.zero, const []));
      final groups = groupByPaycheck(pays, [due('rent', 1, '1000'), due('phone', 14, '50'), due('car', 15, '400'), due('gym', 28, '30')]);
      expect(groups.length, 2);
      expect(groups[0].pay!.on, Day(2026, 3, 1));
      expect(groups[0].until, Day(2026, 3, 14));
      expect(groups[0].payments.map((p) => p.itemId), ['rent', 'phone']);
      expect(groups[1].payments.map((p) => p.itemId), ['car', 'gym']);
      expect(groups[0].toPay.of('USD'), a('1050'));
      expect(groups[0].left.of('USD'), a('1950'));
    });
    test('payments before the first pay get their own group; no pays at all is one group', () {
      final pays = paychecks([(income(first: Day(2026, 3, 25)), const <Confirmation>[])], today,
          from: Day(2026, 3, 1), until: Day(2026, 3, 31));
      final early = DuePayment('rent', 'rent', 'USD',
          PaymentState(Occurrence(1, Day(2026, 3, 1), a('1000')), PayStatus.overdue, Amount.zero, const []));
      final g = groupByPaycheck(pays, [early]);
      expect(g.first.pay, isNull);
      expect(g.first.payments.single.itemId, 'rent');
      expect(g.first.left.of('USD'), a('-1000'));
      expect(groupByPaycheck(const [], [early]).single.payments.length, 1);
    });
    test('reserves are earmarked per pay until the target is reached', () {
      final pays = paychecks([(income(first: Day(2026, 1, 25)), const <Confirmation>[])], today,
          from: Day(2026, 1, 1), until: Day(2026, 6, 30));
      final insurance = Reserve(id: 'ins', title: 'Insurance', currency: 'USD', target: a('500'), perPay: a('200'),
          startOn: Day(2026, 1, 1), neededOn: Day(2026, 4, 1));
      final g = groupByPaycheck(pays, const [], reserves: [insurance]);
      expect([for (final x in g) x.reservedTotal.of('USD')], [a('200'), a('200'), a('100'), Amount.zero, Amount.zero, Amount.zero]);
      expect(g[0].left.of('USD'), a('2800'));
      expect(insurance.reservedSoFar(pays, today), a('400'));
      expect(insurance.remaining(pays, today), a('100'));
      expect(insurance.reachedOn(pays), Day(2026, 3, 25));
      expect(insurance.shortOnNeededDay(pays), Amount.zero);
      final late = Reserve(id: 'x', title: 'x', currency: 'USD', target: a('500'), perPay: a('100'),
          startOn: Day(2026, 1, 1), neededOn: Day(2026, 3, 1));
      expect(late.shortOnNeededDay(pays), a('300'));
    });
    test('a reserve tied to one source or another currency is not earmarked elsewhere', () {
      final pays = paychecks([(income(id: 'main'), const <Confirmation>[]), (income(id: 'eur', currency: 'EUR'), const <Confirmation>[])],
          today, from: Day(2026, 1, 1), until: Day(2026, 1, 31));
      final r = Reserve(id: 'r', title: 'r', currency: 'USD', target: a('1000'), perPay: a('50'), startOn: Day(2026, 1, 1), sourceId: 'main');
      expect(r.reservedSoFar(pays, today), a('50'));
    });
    test('suggested amount per pay rounds up to a whole coin', () {
      expect(suggestedPerPay(a('1000'), 3, 2), a('333.34'));
      expect(suggestedPerPay(a('900'), 3, 2), a('300'));
      expect(suggestedPerPay(a('100'), 3, 0), a('34'));
      expect(suggestedPerPay(a('100'), 0, 2), a('100'));
    });
  });

  group('Budgets and alerts (A10)', () {
    test('levels 70, 80, 90, 100 and exceeded, exact', () {
      expect(budgetLevel(a('69.99'), a('100')), 0);
      expect(budgetLevel(a('70'), a('100')), 70);
      expect(budgetLevel(a('89.99'), a('100')), 80);
      expect(budgetLevel(a('90'), a('100')), 90);
      expect(budgetLevel(a('100'), a('100')), 100);
      expect(budgetLevel(a('100.01'), a('100')), 101);
      expect(budgetLevel(a('1'), Amount.zero), 101);
      expect(budgetPercent(a('33.33'), a('100')), 33);
    });
    test('one alert per level per month; a jump sends only the highest', () {
      expect(alertToSend(0, {}), isNull);
      expect(alertToSend(90, {}), 90);
      expect(alertToSend(90, {70}), 90);
      expect(alertToSend(80, {90}), isNull);
      expect(alertToSend(101, {70, 80, 90, 100}), 101);
      expect(alertToSend(100, {100}), isNull);
    });
    test('category, item and overall budgets use what was actually paid plus entered totals (A12)', () {
      final rent = bill(category: 'home');
      final power = bill(id: 'power', amount: '120', category: 'home', kind: AmountKind.budget);
      final phone = bill(id: 'phone', amount: '50');
      final paid = paidEntries([
        (rent, [rec(3, Day(2026, 3, 1), '1000', ConfirmKind.done)]),
        (power, [rec(3, Day(2026, 3, 1), '120', ConfirmKind.done, actual: '131.20'),
                 rec(2, Day(2026, 2, 1), '120', ConfirmKind.done)]),
        (phone, [rec(3, Day(2026, 3, 1), '50', ConfirmKind.notDone)]),
        (income(), [rec(2, Day(2026, 2, 25), '3000', ConfirmKind.done)]),
      ]);
      expect(paid.length, 3); // not-done and income are not spending
      final totals = [
        SpendingTotal('food', Day(2026, 3, 1), 'USD', a('180'), DateTime(2026, 3, 5)),
        SpendingTotal('food', Day(2026, 3, 1), 'USD', a('240.75'), DateTime(2026, 3, 9)),
        SpendingTotal('food', Day(2026, 2, 1), 'USD', a('999'), DateTime(2026, 2, 28)),
      ];
      final march = categoryTotals(Day(2026, 3, 1), paid, totals);
      expect(march['home']!.total.of('USD'), a('1131.20'));
      expect(march['food']!.total.of('USD'), a('240.75')); // the latest entry counts
      final budgets = withBillBudgets([
        Budget(id: 'b1', scope: BudgetScope.category, currency: 'USD', amount: a('300'), categoryId: 'food'),
        Budget(id: 'b2', scope: BudgetScope.overall, currency: 'USD', amount: a('1500')),
      ], [rent, power, phone]);
      expect(budgets.length, 3);
      final food = budgets[0], overall = budgets[1], powerBudget = budgets[2];
      expect(budgetSpent(food, march, paid, Day(2026, 3, 1)), a('240.75'));
      expect(budgetLevel(budgetSpent(food, march, paid, Day(2026, 3, 1)), food.amount), 80);
      expect(budgetSpent(overall, march, paid, Day(2026, 3, 1)), a('1371.95'));
      expect(budgetSpent(powerBudget, march, paid, Day(2026, 3, 1)), a('131.20'));
      expect(budgetLevel(a('131.20'), powerBudget.amount), 101);
    });
    test('no rollover: last month does not count', () {
      final paid = paidEntries([(bill(category: 'home'), [rec(2, Day(2026, 2, 1), '1000', ConfirmKind.done)])]);
      final march = categoryTotals(Day(2026, 3, 1), paid, const []);
      expect(march['home'], isNull);
    });
  });
}
