import 'package:onespace/l10n/phrases.dart';

import 'fin_data.dart';
import 'fin_money.dart';
import 'fin_widgets.dart';

/// A13 (28 Nov 2026): amounts in several currencies are shown as one total in
/// my own currency (largest, with "≈" when converted with the latest daily
/// rate), the original currencies smaller underneath, and — where it helps —
/// the same total in my partner's currency. Without rates, or for a currency
/// without a rate, the originals are shown as before. Amounts are never
/// changed by a conversion; it is display only.
class FxView {
  const FxView(this.d);
  final FinSnapshot d;

  /// The big line: one total in my currency.
  String big(CurrencyTotals t) {
    final fx = d.fx;
    if (t.isEmpty) return money(Amount.zero, d.home);
    if (fx == null) return moneyTotals(t);
    final c = fx.total(t, d.home);
    if (c.missing.isNotEmpty && c.amount.isZero) return moneyTotals(t);
    return '${c.approximate ? '≈ ' : ''}${money(c.amount, d.home)}';
  }

  /// The small line: the originals when anything was converted, plus my
  /// partner's currency when [withPartner] and it differs from mine.
  String? small(CurrencyTotals t, {bool withPartner = false}) {
    final fx = d.fx;
    if (fx == null || t.isEmpty) return null;
    final parts = <String>[];
    final c = fx.total(t, d.home);
    if (c.approximate || c.missing.isNotEmpty) parts.add(moneyTotals(t));
    if (c.missing.isNotEmpty) parts.add(tt('No rate yet for {}').replaceFirst('{}', c.missing.join(', ')));
    final pc = d.partnerCurrency;
    if (withPartner && pc != null && pc != d.home) {
      final p = fx.total(t, pc);
      if (p.missing.isEmpty) parts.add('≈ ${money(p.amount, pc)}');
    }
    return parts.isEmpty ? null : parts.join(' · ');
  }

  /// One amount: in its own currency, plus "≈ in my currency" when different.
  String one(Amount a, String currency) {
    final base = money(a, currency);
    final fx = d.fx;
    if (fx == null || currency == d.home) return base;
    final c = fx.convert(a, currency, d.home);
    return c == null ? base : '$base (≈ ${money(c, d.home)})';
  }

  /// When the rates were last updated, for a footnote.
  String? ratesNote() {
    final fx = d.fx;
    if (fx == null) return null;
    return tt('Converted with the daily rate of {}').replaceFirst('{}', fx.day.toDb());
  }
}
