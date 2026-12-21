class OccasionBudgetSummary {
  const OccasionBudgetSummary({
    required this.budget,
    required this.planned,
    required this.spent,
    required this.wishlist,
    required this.currency,
    required this.unpriced,
    required this.foreignCurrency,
  });
  final double? budget;
  final double planned, spent, wishlist;
  final String currency;
  final int unpriced, foreignCurrency;
  double get committed => planned + spent;
  double? get available => budget == null ? null : budget! - committed;
  bool get overBudget => available != null && available! < 0;
  double get progress => budget == null || budget! <= 0
      ? 0
      : (committed / budget!).clamp(0.0, 1.0).toDouble();
}

class OccasionBudgetRules {
  const OccasionBudgetRules._();
  static double? amount(Object? raw) {
    if (raw == null) return null;
    final value = raw is num ? raw.toDouble() : double.tryParse(raw.toString());
    return value == null || !value.isFinite || value < 0 ? null : value;
  }

  static OccasionBudgetSummary summarize(
    Map<String, dynamic> plan,
    List<Map<String, dynamic>> items,
  ) {
    final code = (plan['currency'] ?? 'USD').toString().toUpperCase();
    final budget = amount(plan['budget']);
    double planned = 0, spent = 0, wishlist = 0;
    var unpriced = 0, foreign = 0;
    for (final item in items) {
      if (item['archived_at'] != null || item['status'] == 'cancelled') {
        continue;
      }
      final price = amount(item['unit_price']);
      final actual = amount(item['actual_unit_price']);
      final quantity = (item['quantity'] is num)
          ? (item['quantity'] as num).toInt()
          : 1;
      final n = quantity < 1 ? 1 : quantity;
      if ((item['currency'] ?? code).toString().toUpperCase() != code) {
        foreign++;
        continue;
      }
      final stage = (item['status'] ?? 'wish').toString();
      if (stage == 'purchased') {
        if (actual == null && price == null) {
          unpriced++;
          continue;
        }
        spent += (actual ?? price!) * n;
      } else if (stage == 'planned') {
        if (price == null) {
          unpriced++;
          continue;
        }
        planned += price * n;
      } else if (stage == 'wish' || stage == 'shortlisted') {
        if (price != null) wishlist += price * n;
      }
    }
    return OccasionBudgetSummary(
      budget: budget,
      planned: planned,
      spent: spent,
      wishlist: wishlist,
      currency: code,
      unpriced: unpriced,
      foreignCurrency: foreign,
    );
  }

  static bool isHttpUrl(String value) {
    if (value.trim().isEmpty) return true;
    final uri = Uri.tryParse(value.trim());
    return uri != null &&
        (uri.scheme == 'https' || uri.scheme == 'http') &&
        uri.hasAuthority;
  }
}

/// A saved list refers to existing items. Choosing it only reserves ideas.
/// Gifts that were already reserved or bought stay counted exactly once.
class OccasionGiftSelection {
  OccasionGiftSelection({
    required Map<String, dynamic> plan,
    required List<Map<String, dynamic>> items,
    required Set<String> ids,
  }) {
    final live = items.where(
      (i) =>
          i['archived_at'] == null &&
          const {
            'wish',
            'shortlisted',
            'planned',
            'purchased',
          }.contains(i['status']) &&
          ids.contains(i['id']) &&
          i['plan_id'] == plan['id'],
    );
    chosen = live.toList();
    available = ids.isNotEmpty && chosen.length == ids.length;
    final additions = chosen.where(isOption).toList();
    toReserve = additions.map((i) => i['id'] as String).toList();
    final selected = OccasionBudgetRules.summarize(plan, [
      for (final row in chosen)
        if (isOption(row)) {...row, 'status': 'planned'} else row,
    ]);
    total = selected.committed;
    unpriced = selected.unpriced;
    foreign = selected.foreignCurrency;
    after = OccasionBudgetRules.summarize(plan, [
      for (final row in items.where((item) => item['plan_id'] == plan['id']))
        if (isOption(row) && ids.contains(row['id']))
          {...row, 'status': 'planned'}
        else
          row,
    ]);
  }

  static bool isOption(Map<String, dynamic> row) =>
      row['status'] == 'wish' || row['status'] == 'shortlisted';

  late final List<Map<String, dynamic>> chosen;
  late final List<String> toReserve;
  late final bool available;
  late final double total;
  late final int unpriced, foreign;
  late final OccasionBudgetSummary after;
}
