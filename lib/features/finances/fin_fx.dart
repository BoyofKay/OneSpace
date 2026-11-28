/// OneSpace Finances iteration 3 (28 Nov 2026, D122, D123, D112–D114, D137+):
/// exact currency conversion, partner shares and the couple view. Pure:
/// no Flutter, no database, no doubles.
library;

import 'fin_money.dart';
import 'fin_plan.dart';

// ---------------------------------------------------------------------------
// Exchange rates (A13). Rates are units of a currency per 1 USD, as stored
// once a day by the database (fin_fx_rates). Each rate is kept as an exact
// fraction, so converting is a whole-number calculation rounded once.

class Rate {
  const Rate(this.num, this.den);
  final BigInt num, den;

  /// Parses "3.75", "0.31285055", "1.2e-5" exactly. Null for anything else.
  static Rate? parse(Object? value) {
    final s = value?.toString().trim() ?? '';
    final m = RegExp(r'^(\d+)(?:\.(\d+))?(?:[eE]([-+]?\d+))?$').firstMatch(s);
    if (m == null) return null;
    final frac = m.group(2) ?? '';
    var num = BigInt.parse('${m.group(1)}$frac');
    var den = BigInt.from(10).pow(frac.length);
    final exp = int.tryParse(m.group(3) ?? '0') ?? 0;
    if (exp.abs() > 30) return null;
    if (exp > 0) num *= BigInt.from(10).pow(exp);
    if (exp < 0) den *= BigInt.from(10).pow(-exp);
    if (num == BigInt.zero) return null;
    return Rate(num, den);
  }
}

class FxRates {
  FxRates(this.day, Map<String, Rate> rates) : _rates = {...rates, 'USD': Rate(BigInt.one, BigInt.one)};
  final Day day;
  final Map<String, Rate> _rates;

  static FxRates? fromDb(Map<String, dynamic>? row) {
    if (row == null || row['rates'] is! Map) return null;
    final out = <String, Rate>{};
    (row['rates'] as Map).forEach((k, v) {
      final r = Rate.parse(v);
      if (r != null && RegExp(r'^[A-Z]{3}$').hasMatch(k.toString())) out[k.toString()] = r;
    });
    return FxRates(Day.parse(row['day'].toString()), out);
  }

  bool has(String currency) => _rates.containsKey(currency.toUpperCase());

  /// [amount] in [from] expressed in [to], rounded once to [to]'s decimals.
  /// Null when a rate is missing.
  Amount? convert(Amount amount, String from, String to) {
    final f = from.toUpperCase(), t = to.toUpperCase();
    final decimals = currencyDecimals(t);
    if (f == t) return amount.rounded(decimals);
    final rf = _rates[f], rt = _rates[t];
    if (rf == null || rt == null) return null;
    // amount / rf * rt  =  amount × (rt.num × rf.den) / (rt.den × rf.num)
    return amount.mulDiv(rt.num * rf.den, rt.den * rf.num, decimals);
  }

  /// One total in [to] for amounts in several currencies; currencies without
  /// a rate are listed in [ConvertedTotal.missing] and left out of the total.
  ConvertedTotal total(CurrencyTotals totals, String to) {
    var sum = Amount.zero;
    final missing = <String>[];
    var converted = false;
    for (final c in totals.currencies) {
      final v = convert(totals.of(c), c, to);
      if (v == null) {
        missing.add(c);
      } else {
        sum += v;
        if (c != to.toUpperCase()) converted = true;
      }
    }
    return ConvertedTotal(to.toUpperCase(), sum, converted, missing);
  }
}

class ConvertedTotal {
  const ConvertedTotal(this.currency, this.amount, this.approximate, this.missing);
  final String currency;
  final Amount amount;

  /// True when at least one amount was converted (shown with "≈").
  final bool approximate;
  final List<String> missing;
}

// ---------------------------------------------------------------------------
// Partner shares (A3, A4): an item shared as split or joint gives the partner
// a fixed amount or a percentage of every payment.

enum ShareRole { view, split, joint }

ShareRole shareRoleFromKey(String? k) =>
    ShareRole.values.firstWhere((r) => r.name == k, orElse: () => ShareRole.view);

class ShareRule {
  const ShareRule({required this.role, this.amount, this.percent});
  final ShareRole role;
  final Amount? amount;

  /// Percent of each payment, as an exact Amount (e.g. 50 or 33.3333).
  final Amount? percent;

  bool get paysPart => role != ShareRole.view;

  /// The partner's part of one payment of [expected]: never more than the
  /// payment, rounded once to the currency's decimals.
  Amount partnerPart(Amount expected, String currency) {
    if (!paysPart) return Amount.zero;
    final d = currencyDecimals(currency);
    final Amount part;
    if (amount != null) {
      part = amount!.min(expected);
    } else if (percent != null) {
      part = expected.mulDiv(percent!.units, BigInt.from(100) * BigInt.from(10000), d);
    } else {
      part = Amount.zero;
    }
    final r = part.rounded(d);
    return r.isNegative ? Amount.zero : r.min(expected);
  }

  /// What stays with the owner of the item.
  Amount ownerPart(Amount expected, String currency) => expected - partnerPart(expected, currency);
}

/// The partner's own expected payments for a shared item: the same dates as
/// the item, each for the partner's part only.
List<Occurrence> shareOccurrences(Obligation item, ShareRule rule, {Day? until}) => [
      for (final o in occurrences(item, until: until)) Occurrence(o.number, o.due, rule.partnerPart(o.expected, item.currency)),
    ];

/// Paid / partial / open for the partner's share (records = the partner's own
/// share payments, A3). Payments made before the share started are not owed.
List<PaymentState> shareStates(Obligation item, ShareRule rule, List<Confirmation> shareRecords, Day today,
    {Day? sharedFrom, Day? until}) {
  final occs = shareOccurrences(item, rule, until: until)
      .where((o) => sharedFrom == null || !o.due.isBefore(sharedFrom))
      .toList();
  return statesOf(occs, shareRecords, today);
}

/// The owner's own expected payments while a share is active: the part that
/// is still theirs. When sharing ends (separation, A5) the owner's forecast
/// goes back to the whole amount simply because no rule is passed any more.
Amount ownerOpenAmount(PaymentState state, ShareRule? activeRule, String currency) {
  if (activeRule == null || !activeRule.paysPart) return state.remaining;
  final own = activeRule.ownerPart(state.expected, currency) - state.paid;
  return own.isNegative ? Amount.zero : own;
}

// ---------------------------------------------------------------------------
// Transfers (A14)

enum TransferKind { own, support }

/// What a transfer adds to spending: moving your own money is not spending —
/// only its fee is; support to someone else is spending (plus any fee).
CurrencyTotals transferSpending({required TransferKind kind, required String fromCurrency, required Amount fromAmount,
    String? feeCurrency, Amount? fee}) {
  final t = CurrencyTotals();
  if (kind == TransferKind.support) t.add(fromCurrency, fromAmount);
  if (fee != null && feeCurrency != null && fee.isPositive) t.add(feeCurrency, fee);
  return t;
}

/// The bank's rate actually used (units of the received currency per 1 unit
/// sent), as text with 6 decimals; null when one side is missing.
String? bankRate(Amount from, Amount? to) {
  if (to == null || !from.isPositive || !to.isPositive) return null;
  return _scaledText(to.units, from.units, 6);
}

/// How the bank's rate compares with the day's market rate, in percent with
/// 2 decimals (negative = you received less than the market rate). Null when
/// a rate or an amount is missing.
String? bankRateDifference(FxRates fx, Amount from, String fromCurrency, Amount? to, String? toCurrency) {
  if (to == null || toCurrency == null) return null;
  final market = fx.convert(from, fromCurrency, toCurrency);
  if (market == null || !market.isPositive) return null;
  return _scaledText((to - market).units * BigInt.from(100), market.units, 2);
}

/// num / den as text with [decimals] decimals, rounded half away from zero.
String _scaledText(BigInt num, BigInt den, int decimals) {
  final neg = num.isNegative != den.isNegative && num != BigInt.zero;
  final n = num.abs() * BigInt.from(10).pow(decimals), d = den.abs();
  var q = n ~/ d;
  if ((n - q * d) * BigInt.two >= d) q += BigInt.one;
  final digits = q.toString().padLeft(decimals + 1, '0');
  final whole = digits.substring(0, digits.length - decimals);
  final frac = digits.substring(digits.length - decimals);
  return '${neg ? '-' : ''}$whole${decimals > 0 ? '.$frac' : ''}';
}

// ---------------------------------------------------------------------------
// The couple view (A14, A5): what the two of you pay each month, counting
// support between you once.

class CoupleLine {
  const CoupleLine({required this.title, required this.currency, required this.monthly, required this.mine,
    this.internalSupport = false});
  final String title, currency;
  final Amount monthly;
  final bool mine;

  /// Support from one partner to the other: money that stays inside the
  /// couple. The couple view leaves it out, so household spending is not
  /// counted twice (once as the sender's bill, again as what the receiver
  /// spends from it).
  final bool internalSupport;
}

CurrencyTotals coupleMonthly(List<CoupleLine> lines) {
  final t = CurrencyTotals();
  for (final l in lines) {
    if (!l.internalSupport) t.add(l.currency, l.monthly);
  }
  return t;
}
