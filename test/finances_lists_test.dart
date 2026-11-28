import 'package:flutter_test/flutter_test.dart';
import 'package:onespace/features/finances/fin_data.dart';

/// D140 (owner feedback, 28 Nov 2026): bills, installment plans and income
/// offer their own lists, not the same dropdowns.
void main() {
  test('bill, installment and income lists are different', () {
    final bills = finBillCategories.keys.toSet();
    final plans = finInstallmentCategories.keys.toSet();
    final income = finIncomeTypes.keys.toSet();
    expect(bills.intersection(plans), isEmpty);
    expect(finBillCategories.values.toSet().intersection(finInstallmentCategories.values.toSet()), isEmpty);
    expect(finIncomeTypes.values.toSet().intersection({...finBillCategories.values, ...finInstallmentCategories.values}), isEmpty);
    expect(income, containsAll(['salary', 'freelance', 'pension']));
    expect(plans, containsAll(['car_loan', 'mortgage', 'personal_loan']));
    // Every starter category, old ones included, still has a name.
    expect(finBuiltInCategories.keys, containsAll([...bills, ...plans, 'loans']));
  });
}
