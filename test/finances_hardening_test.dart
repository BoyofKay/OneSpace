import 'package:flutter_test/flutter_test.dart';
import 'package:onespace/features/finances/fin_budget.dart';
import 'package:onespace/features/finances/fin_money.dart';
import 'package:onespace/features/finances/fin_plan.dart';

/// 28 Nov 2026 (D136): hardening after the review of Finances iterations 1 and 2.
Amount a(String s) => Amount.parse(s);

Obligation bill({Day? pausedOn, String amount = '20', ChangeKind change = ChangeKind.none, String? changeAmount}) => Obligation(
      id: 'tv', kind: ObligationKind.bill, title: 'TV', currency: 'USD', amount: a(amount),
      firstDue: Day(2026, 1, 10), pausedOn: pausedOn, changeKind: change,
      changeAmount: changeAmount == null ? null : a(changeAmount), changeEveryMonths: 1,
      endKind: EndKind.afterCount, paymentCount: 12);

Confirmation rec(int n, Day due, ConfirmKind k, {String expected = '20', String? actual}) =>
    Confirmation(id: '$n$k', number: n, due: due, expected: a(expected), kind: k, actual: actual == null ? null : a(actual));

void main() {
  group('Amounts typed with a decimal comma', () {
    test('12,50 is twelve and a half, never 1250', () {
      expect(a('12,50'), a('12.50'));
      expect(a('12,5'), a('12.5'));
      expect(a('1.234,56'), a('1234.56'));
      expect(a('1,234.56'), a('1234.56'));
      expect(a('1,234'), a('1234'));
      expect(a('1,234,567'), a('1234567'));
      expect(a('1.234.567'), a('1234567'));
      expect(a('٢٥٠٫٧٥'), a('250.75'));
      expect(a('1 250,00'), a('1250'));
      expect(Amount.tryParse('1,2,3.4'), isNull);
      expect(Amount.tryParse('12,'), a('12'));
    });
  });

  group('Pause and resume (subscriptions paused but kept)', () {
    test('payments inside the pause are recorded as skipped, never overdue', () {
      final open = bill();
      final skipped = skippedDuringPause(open, [rec(1, Day(2026, 1, 10), ConfirmKind.done)], Day(2026, 2, 1), Day(2026, 5, 1));
      expect(skipped.map((o) => o.due.toDb()), ['2026-02-10', '2026-03-10', '2026-04-10']);
      final recs = [
        rec(1, Day(2026, 1, 10), ConfirmKind.done),
        for (final o in skipped) rec(o.number, o.due, ConfirmKind.skipped),
      ];
      final s = paymentStates(open, recs, Day(2026, 5, 20));
      expect(s.take(5).map((e) => e.status),
          [PayStatus.paid, PayStatus.skipped, PayStatus.skipped, PayStatus.skipped, PayStatus.overdue]);
      expect(s[1].remaining, Amount.zero);
      expect(s[1].settled, isTrue);
      expect(s[1].acceptsPayment, isFalse);
      expect(nextOpen(open, recs, Day(2026, 5, 20))!.occurrence.number, 5);
    });
    test('while paused nothing is expected from the pause day', () {
      expect(occurrences(bill(pausedOn: Day(2026, 3, 1))).length, 2);
    });
    test('skipped payments are not spending', () {
      final paid = paidEntries([(bill(), [rec(2, Day(2026, 2, 10), ConfirmKind.skipped)])]);
      expect(paid, isEmpty);
    });
  });

  group('Zero-amount payments settle by themselves', () {
    test('a plan that falls to zero has nothing left to pay', () {
      final o = bill(amount: '40', change: ChangeKind.byAmount, changeAmount: '-20');
      final s = paymentStates(o, const [], Day(2026, 12, 31));
      expect(s[2].occurrence.expected, Amount.zero);
      expect(s[2].status, PayStatus.nothingDue);
      expect(s[2].remaining, Amount.zero);
      expect(s[0].status, PayStatus.overdue);
    });
  });

  group('A settled payment takes no more payments', () {
    test('done, fully paid in parts, or skipped', () {
      final o = bill();
      final today = Day(2026, 6, 1);
      expect(paymentStates(o, [rec(1, Day(2026, 1, 10), ConfirmKind.done)], today)[0].acceptsPayment, isFalse);
      expect(paymentStates(o, [
        rec(1, Day(2026, 1, 10), ConfirmKind.partial, actual: '15'),
        rec(1, Day(2026, 1, 10), ConfirmKind.partial, actual: '5'),
      ], today)[0].acceptsPayment, isFalse);
      expect(paymentStates(o, [rec(1, Day(2026, 1, 10), ConfirmKind.partial, actual: '15')], today)[0].acceptsPayment, isTrue);
      expect(paymentStates(o, [rec(1, Day(2026, 1, 10), ConfirmKind.notDone)], today)[0].acceptsPayment, isTrue);
    });
  });

  group('Reminder times', () {
    test('09:00 on the day, or a few minutes from now when that has passed', () {
      final now = DateTime(2026, 3, 10, 14, 30);
      expect(reminderMoment(Day(2026, 3, 12), now), DateTime(2026, 3, 12, 9));
      expect(reminderMoment(Day(2026, 3, 10), now), DateTime(2026, 3, 10, 14, 35));
      expect(reminderMoment(Day(2026, 3, 1), now), DateTime(2026, 3, 10, 14, 35));
      expect(reminderMoment(Day(2026, 3, 10), DateTime(2026, 3, 10, 8)), DateTime(2026, 3, 10, 9));
    });
  });

  group('Reserves only use pays that arrived', () {
    test('a pay marked not received carries no earmark', () {
      final job = Obligation(id: 'job', kind: ObligationKind.income, title: 'Job', currency: 'USD', amount: a('3000'),
          firstDue: Day(2026, 1, 25), autoPaid: true);
      final pays = paychecks([(job, [rec(2, Day(2026, 2, 25), ConfirmKind.notDone, expected: '3000')])], Day(2026, 4, 1),
          from: Day(2026, 1, 1), until: Day(2026, 3, 31));
      final r = Reserve(id: 'r', title: 'r', currency: 'USD', target: a('1000'), perPay: a('100'), startOn: Day(2026, 1, 1));
      expect(r.reservedSoFar(pays, Day(2026, 4, 1)), a('200'));
      final g = groupByPaycheck(pays, const [], reserves: [r]);
      expect([for (final x in g) x.reservedTotal.of('USD')], [a('100'), Amount.zero, a('100')]);
    });
  });
}
