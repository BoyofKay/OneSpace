import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:onespace/features/finances/fin_data.dart';
import 'package:onespace/features/finances/fin_plan.dart';
import 'package:onespace/features/finances/finances_screen.dart';

/// D150 (29 Nov 2026): the Finances home — income first with a switch to what
/// goes out, a short "Needs you", and every former tab one tap away.
Map<String, dynamic> _item(String id, String kind, String title, String amount, String first, int day,
        {String end = 'never', int? count}) => {
      'id': id, 'kind': kind, 'title': title, 'currency': 'SAR', 'amount': amount, 'amount_kind': 'fixed',
      'first_due_on': first, 'frequency': 'monthly', 'due_day': day, 'change_kind': 'none', 'end_kind': end,
      'payment_count': count, 'paid_before_count': 0, 'auto_paid': false, 'reminders_on': true,
      'reminder_days_before': 2, 'created_at': '2026-10-01T00:00:00Z',
      if (kind == 'income') 'income_type': 'salary',
    };

Map<String, dynamic> _done(String item, int n, String due, String amount) => {
      'id': '$item$n', 'item_id': item, 'occurrence_no': n, 'due_on': due, 'currency': 'SAR',
      'expected_amount': amount, 'status': 'done', 'actual_amount': amount, 'paid_on': due,
    };

FinSnapshot _sample() => FinSnapshot(
      items: [
        FinItem(_item('sal', 'income', 'Salary', '12000', '2026-10-01', 1)),
        FinItem(_item('rent', 'bill', 'Rent', '900', '2026-10-02', 2)),
        FinItem(_item('net', 'bill', 'Internet', '250', '2026-10-05', 5)),
        FinItem(_item('phone', 'installment', 'ValU phone', '250', '2026-08-03', 3, end: 'count', count: 12)),
      ],
      records: {
        'sal': [FinRepo.confirmationFromRow(_done('sal', 2, '2026-11-01', '12000'), const [])],
        'rent': [FinRepo.confirmationFromRow(_done('rent', 2, '2026-11-02', '900'), const [])],
      },
      providers: const {}, categories: const {}, today: Day(2026, 11, 29), home: 'SAR');

void main() {
  test('this month: income received and expected; paid and left to pay', () {
    final m = monthMoney(_sample());
    expect(m.inExpected.of('SAR'), m.inReceived.of('SAR'));
    expect(m.outPaid.of('SAR').toString(), contains('900'));
    expect(m.nextPay?.on, Day(2026, 12, 1));
  });

  testWidgets('income first, switch to going out; needs-you is short; tiles open pages', (tester) async {
    tester.view.physicalSize = const Size(1170, 6000);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    final opened = <String>[];
    final keys = ['income', 'bills', 'installments', 'cards', 'savings', 'budgets', 'together', 'freedom'];
    await tester.pumpWidget(MaterialApp(home: Scaffold(body: FinancesHome(
      data: _sample(), open: (w) async => opened.add(w.runtimeType.toString()), onChanged: () {},
      sections: [for (final k in keys) FinSection(k, 'T-$k', Icons.circle, (d, r, o) => const SizedBox())]))));
    await tester.pumpAndSettle();
    expect(find.textContaining('received'), findsOneWidget);
    await tester.tap(find.text('Going out'));
    await tester.pumpAndSettle();
    expect(find.textContaining('left to pay'), findsOneWidget);
    expect(find.textContaining('Show all ('), findsOneWidget);
    for (final k in keys) {
      expect(find.text('T-$k'), findsOneWidget, reason: 'section $k reachable from the home');
    }
    await tester.tap(find.text('T-bills'));
    await tester.pumpAndSettle();
    expect(opened, isNotEmpty);
  });
}
