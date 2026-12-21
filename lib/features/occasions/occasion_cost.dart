import 'package:material_ui/material_ui.dart';

import '../../l10n/phrases.dart';
import '../../theme/space_design.dart';
import 'occasion_budget_rules.dart';

String occasionMoney(String currency, double value) =>
    '$currency ${value.toStringAsFixed(value % 1 == 0 ? 0 : 2)}';

/// Keep the currency and digits in the same order in both reading directions.
class OccasionAmount extends StatelessWidget {
  const OccasionAmount(this.amount, {super.key, this.label, this.color});

  final String amount;
  final String? label;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final design = SpaceDesign.of(context);
    final text = Theme.of(context).textTheme;
    final value = Text(
      amount,
      textDirection: TextDirection.ltr,
      style: text.titleMedium?.copyWith(
        fontWeight: FontWeight.w700,
        fontFeatures: const [FontFeature.tabularFigures()],
        color: color ?? design.ink,
      ),
    );
    if (label == null) return value;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label!, style: text.bodySmall?.copyWith(color: design.sub)),
        value,
      ],
    );
  }
}

/// The prominent amount matches the line total used by the budget. Keep the
/// unit price visible for multiple units, including discounted purchases.
class OccasionGiftCost extends StatelessWidget {
  const OccasionGiftCost(this.item, {super.key, required this.currency});

  final Map<String, dynamic> item;
  final String currency;

  @override
  Widget build(BuildContext context) {
    final paid = item['status'] == 'purchased'
        ? OccasionBudgetRules.amount(item['actual_unit_price'])
        : null;
    final unit = paid ?? OccasionBudgetRules.amount(item['unit_price']);
    final detail = Theme.of(context).textTheme.bodySmall
        ?.copyWith(color: SpaceDesign.of(context).sub);
    if (unit == null) {
      return Text(
        OneSpacePhrases.arabic ? 'السعر غير محدد' : 'Price not set',
        style: detail,
      );
    }
    final code = (item['currency'] ?? currency).toString().toUpperCase();
    final count = (item['quantity'] as num?)?.toInt() ?? 1;
    if (count <= 1) return OccasionAmount(occasionMoney(code, unit));
    return Wrap(
      spacing: 10,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        OccasionAmount(occasionMoney(code, unit * count)),
        Text(
          '$count × ${occasionMoney(code, unit)}',
          textDirection: TextDirection.ltr,
          style: detail,
        ),
      ],
    );
  }
}
