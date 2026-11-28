import 'package:flutter_test/flutter_test.dart';
import 'package:onespace/features/finances/fin_budget.dart';
import 'package:onespace/features/finances/fin_cards.dart';
import 'package:onespace/features/finances/fin_fx.dart';
import 'package:onespace/features/finances/fin_money.dart';
import 'package:onespace/features/finances/fin_plan.dart';

/// 28 Nov 2026, Finances iteration 4: cards, goals, past-day rates, budgets across currencies.
Amount a(String s) => Amount.parse(s);

void main() {
  final st = CardStatement(id: 's1', statementOn: Day(2026, 12, 1), dueOn: Day(2026, 12, 20), balance: a('1200'),
      minimum: a('36'), charges: a('25'));

  group('Credit cards', () {
    test('status: below minimum, minimum met, paid in full, overdue', () {
      expect(StatementState(st, const [], Day(2026, 12, 10)).status, CardStatus.belowMinimum);
      expect(StatementState(st, const [], Day(2026, 12, 21)).status, CardStatus.overdue);
      final p1 = CardPayment(id: 'p1', statementId: 's1', paidOn: Day(2026, 12, 5), amount: a('100'));
      final s = StatementState(st, [p1], Day(2026, 12, 21));
      expect(s.status, CardStatus.minimumMet);
      expect(s.leftToFull, a('1100'));
      expect(s.leftToMinimum, Amount.zero);
      final full = StatementState(st, [p1, CardPayment(id: 'p2', statementId: 's1', paidOn: Day(2026, 12, 9), amount: a('1100'))],
          Day(2026, 12, 21));
      expect(full.status, CardStatus.paidInFull);
    });
    test('the share of each payment that went to charges: as said, otherwise charges first', () {
      final s = StatementState(st, [
        CardPayment(id: 'b', statementId: 's1', paidOn: Day(2026, 12, 9), amount: a('100')),
        CardPayment(id: 'a', statementId: 's1', paidOn: Day(2026, 12, 5), amount: a('10')),
      ], Day(2026, 12, 10));
      final shares = s.chargesShare();
      expect(shares.map((e) => '${e.$1.id}:${e.$2.toInput()}'), ['a:10', 'b:15']);
      expect(s.paidToCharges, a('25'));
      final said = StatementState(st, [CardPayment(id: 'c', statementId: 's1', paidOn: Day(2026, 12, 5), amount: a('100'), toCharges: a('5'))],
          Day(2026, 12, 10));
      expect(said.chargesShare().single.$2, a('5'));
    });
    test('reversals cancel statements and payments', () {
      final p = CardPayment(id: 'p', statementId: 's1', paidOn: Day(2026, 12, 5), amount: a('100'));
      final undo = CardPayment(id: 'u', statementId: 's1', paidOn: Day(2026, 12, 6), amount: a('100'), reversesId: 'p');
      final states = statementStates([st], [p, undo], Day(2026, 12, 10));
      expect(states.single.paid, Amount.zero);
      final gone = statementStates([st, CardStatement(id: 'x', statementOn: Day(2026, 12, 2), dueOn: Day(2026, 12, 20),
          balance: a('1'), minimum: a('1'), reversesId: 's1')], [p], Day(2026, 12, 10));
      expect(gone, isEmpty);
    });
    test('suggested minimum and utilization', () {
      expect(suggestedMinimum(a('1200'), percent: a('3'), fixed: a('25'), currency: 'USD'), a('36'));
      expect(suggestedMinimum(a('500'), percent: a('3'), fixed: a('25'), currency: 'USD'), a('25'));
      expect(suggestedMinimum(a('10'), percent: a('3'), fixed: a('25'), currency: 'USD'), a('10'));
      expect(utilization(a('1200'), a('5000')), 24);
      expect(utilization(a('1200'), null), isNull);
    });
  });

  group('Savings goals (A6)', () {
    test("each partner's own portion, reversals, currencies and the monthly need", () {
      final fx = FxRates.fromDb({'day': '2026-11-27', 'rates': {'SAR': '3.75'}})!;
      final history = FxHistory({fx.day: fx}, fx);
      final p = goalProgress(target: a('3000'), currency: 'USD', convert: history.convertOn, contributions: [
        GoalContribution(id: '1', goalId: 'g', by: 'me', currency: 'USD', amount: a('200'), on: Day(2026, 11, 28)),
        GoalContribution(id: '2', goalId: 'g', by: 'kay', currency: 'SAR', amount: a('375'), on: Day(2026, 11, 28)),
        GoalContribution(id: '3', goalId: 'g', by: 'me', currency: 'USD', amount: a('50'), on: Day(2026, 11, 29)),
        GoalContribution(id: '4', goalId: 'g', by: 'me', currency: 'USD', amount: a('50'), on: Day(2026, 11, 30), reversesId: '3'),
        GoalContribution(id: '5', goalId: 'g', by: 'kay', currency: 'XYZ', amount: a('1'), on: Day(2026, 11, 30)),
      ]);
      expect(p.byPerson['me'], a('200'));
      expect(p.byPerson['kay'], a('100'));
      expect(p.total, a('300'));
      expect(p.remaining, a('2700'));
      expect(p.percent, 10);
      expect(p.missing, ['XYZ']);
      expect(p.perMonth(Day(2026, 12, 1), Day(2027, 6, 1)), a('450'));
      expect(p.perMonth(Day(2026, 12, 1), null), isNull);
    });
  });

  group('Rates of past days and budgets across currencies', () {
    final nov = FxRates.fromDb({'day': '2026-11-01', 'rates': {'EUR': '0.90'}})!;
    final dec = FxRates.fromDb({'day': '2026-12-01', 'rates': {'EUR': '0.80'}})!;
    final h = FxHistory({nov.day: nov, dec.day: dec}, dec);
    test('each day uses its own (or the nearest earlier) rate', () {
      expect(h.convertOn(a('90'), 'EUR', 'USD', Day(2026, 11, 15)), a('100'));
      expect(h.convertOn(a('80'), 'EUR', 'USD', Day(2026, 12, 15)), a('100'));
      expect(h.convertOn(a('80'), 'EUR', 'USD', Day(2026, 1, 1)), a('100')); // before any stored day: latest
    });
    test('a USD budget counts EUR spending at the rate of its day', () {
      final b = Budget(id: 'b', scope: BudgetScope.overall, currency: 'USD', amount: a('500'));
      final spent = budgetSpentAcross(b, Day(2026, 11, 1), [
        SpentEntry('x', 'food', 'USD', a('100'), Day(2026, 11, 3)),
        SpentEntry('y', 'food', 'EUR', a('90'), Day(2026, 11, 20)),
        SpentEntry('z', 'food', 'GBP', a('5'), Day(2026, 11, 20)),
        SpentEntry('old', 'food', 'USD', a('999'), Day(2026, 10, 20)),
      ], [SpendingTotal('food', Day(2026, 11, 1), 'EUR', a('45'), DateTime(2026, 11, 25))], h);
      expect(spent.amount, a('250'));
      expect(spent.approximate, isTrue);
      expect(spent.missing, ['GBP']);
    });
  });
}
