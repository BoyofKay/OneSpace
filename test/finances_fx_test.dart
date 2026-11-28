import 'package:flutter_test/flutter_test.dart';
import 'package:onespace/features/finances/fin_fx.dart';
import 'package:onespace/features/finances/fin_money.dart';
import 'package:onespace/features/finances/fin_plan.dart';

/// 28 Nov 2026, Finances iteration 3: exact conversion, shares, transfers, couple view.
Amount a(String s) => Amount.parse(s);

FxRates fx() => FxRates.fromDb({
      'day': '2026-11-27',
      'rates': {'SAR': '3.75', 'EUR': '0.91129239', 'KWD': '0.31285055', 'JPY': '159.32453595', 'EGP': '54.82524554',
        'XYZ': 'abc', 'TINY': '1e-3', 'BTC': '1.2e-5'},
    })!;

void main() {
  group('Rates', () {
    test('parse exactly, including exponents; junk is ignored', () {
      final r = Rate.parse('1.2e-5')!;
      expect(r.num, BigInt.from(12));
      expect(r.den, BigInt.from(1000000));
      expect(Rate.parse('abc'), isNull);
      expect(Rate.parse('0'), isNull);
      expect(fx().has('XYZ'), isFalse);
      expect(fx().has('TINY'), isFalse); // not a 3-letter code
      expect(fx().has('USD'), isTrue);
    });
    test('convert through USD, rounded once to the target currency', () {
      final f = fx();
      expect(f.convert(a('100'), 'USD', 'SAR'), a('375'));
      expect(f.convert(a('375'), 'SAR', 'USD'), a('100'));
      expect(f.convert(a('1000'), 'SAR', 'EUR'), a('243.01')); // 1000/3.75*0.91129239 = 243.0113
      expect(f.convert(a('1000'), 'SAR', 'KWD'), a('83.427')); // 3 decimals
      expect(f.convert(a('1000'), 'SAR', 'JPY'), a('42487')); // 0 decimals (42486.5429…)
      expect(f.convert(a('12.345'), 'USD', 'USD'), a('12.35'));
      expect(f.convert(a('1'), 'USD', 'ABC'), isNull);
    });
    test('one total in my currency, approximate when converted; missing rates listed', () {
      final t = CurrencyTotals()..add('USD', a('100'))..add('SAR', a('375'))..add('ABC', a('9'));
      final c = fx().total(t, 'SAR');
      expect(c.amount, a('750'));
      expect(c.approximate, isTrue);
      expect(c.missing, ['ABC']);
      final same = fx().total(CurrencyTotals()..add('SAR', a('10')), 'SAR');
      expect(same.approximate, isFalse);
    });
  });

  group('Partner shares (A3, A4)', () {
    final rent = Obligation(id: 'rent', kind: ObligationKind.bill, title: 'Rent', currency: 'USD', amount: a('1000.01'),
        firstDue: Day(2026, 1, 1), endKind: EndKind.afterCount, paymentCount: 6);
    test('percent and fixed amount, never more than the payment', () {
      const half = ShareRule(role: ShareRole.split, percent: null);
      expect(half.partnerPart(a('100'), 'USD'), Amount.zero);
      final pct = ShareRule(role: ShareRole.split, percent: a('50'));
      expect(pct.partnerPart(a('1000.01'), 'USD'), a('500.01')); // 500.005 → 500.01
      expect(pct.ownerPart(a('1000.01'), 'USD'), a('500'));
      final third = ShareRule(role: ShareRole.joint, percent: a('33.3333'));
      expect(third.partnerPart(a('90'), 'USD'), a('30'));
      final fixed = ShareRule(role: ShareRole.split, amount: a('300'));
      expect(fixed.partnerPart(a('250'), 'USD'), a('250'));
      expect(const ShareRule(role: ShareRole.view).partnerPart(a('100'), 'USD'), Amount.zero);
    });
    test('the partner owns their share payments; earlier payments are not owed', () {
      final rule = ShareRule(role: ShareRole.split, percent: a('40'));
      final recs = [Confirmation(id: 'x', number: 3, due: Day(2026, 3, 1), expected: a('400'), kind: ConfirmKind.done)];
      final s = shareStates(rent, rule, recs, Day(2026, 4, 15), sharedFrom: Day(2026, 3, 1));
      expect(s.map((e) => e.occurrence.number), [3, 4, 5, 6]);
      expect(s.first.status, PayStatus.paid);
      expect(s[1].status, PayStatus.overdue);
      expect(s[1].expected, a('400'));
    });
    test("the owner's open part while shared, and the whole amount after separation", () {
      final rule = ShareRule(role: ShareRole.split, percent: a('50'));
      final st = paymentStates(rent, const [], Day(2026, 1, 1)).first;
      expect(ownerOpenAmount(st, rule, 'USD'), a('500'));
      expect(ownerOpenAmount(st, null, 'USD'), a('1000.01'));
    });
  });

  group('Transfers (A14)', () {
    test('own money is not spending, only the fee; support is spending', () {
      final own = transferSpending(kind: TransferKind.own, fromCurrency: 'USD', fromAmount: a('1000'), feeCurrency: 'USD', fee: a('5'));
      expect(own.of('USD'), a('5'));
      final support = transferSpending(kind: TransferKind.support, fromCurrency: 'SAR', fromAmount: a('2000'));
      expect(support.of('SAR'), a('2000'));
    });
    test('bank rate and its difference from the market rate', () {
      expect(bankRate(a('1000'), a('3740')), '3.740000');
      expect(bankRate(a('1000'), null), isNull);
      expect(bankRateDifference(fx(), a('1000'), 'USD', a('3740'), 'SAR'), '-0.27');
      expect(bankRateDifference(fx(), a('1000'), 'USD', a('3750'), 'SAR'), '0.00');
    });
  });

  group('Couple view', () {
    test('support between partners counts once', () {
      final t = coupleMonthly([
        CoupleLine(title: 'Rent', currency: 'USD', monthly: _a1000, mine: true),
        CoupleLine(title: 'Support to Sam', currency: 'USD', monthly: _a300, mine: true, internalSupport: true),
        CoupleLine(title: 'Phone', currency: 'USD', monthly: _a50, mine: false),
      ]);
      expect(t.of('USD'), a('1050'));
    });
  });
}

final _a1000 = Amount.whole(1000);
final _a300 = Amount.whole(300);
final _a50 = Amount.whole(50);
