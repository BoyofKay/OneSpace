import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';
import 'package:onespace/features/occasions/occasion_budget_item_editor.dart';
import 'package:onespace/features/occasions/occasion_budget_rules.dart';
import 'package:onespace/features/occasions/occasion_budget_workspace.dart';
import 'package:onespace/l10n/phrases.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

void main() {
  const plan = <String, dynamic>{
    'id': 'plan-a',
    'budget': 100,
    'currency': 'USD',
    'occasion_on': '2090-12-25',
    'visibility': 'private',
    'status': 'planning',
  };
  Map<String, dynamic> gift(String id, String status, double price) => {
    'plan_id': 'plan-a',
    'id': id,
    'status': status,
    'title': id,
    'currency': 'USD',
    'unit_price': price,
  };
  test(
    'A list includes existing orders and reserves only tentative gifts once',
    () {
      final rows = [
        gift('Kit', 'wish', 10)..['quantity'] = 2,
        gift('Mug', 'shortlisted', 25),
        gift('Pouch', 'planned', 15),
        gift('Flowers', 'purchased', 25)..['actual_unit_price'] = 20,
        gift('Cake', 'purchased', 30),
      ];
      final x = OccasionGiftSelection(
        plan: plan,
        items: rows,
        ids: {'Kit', 'Mug', 'Pouch', 'Flowers'},
      );
      expect(x.available, isTrue);
      expect(x.toReserve, ['Kit', 'Mug']);
      expect(x.total, 80);
      expect(x.after.available, -10);
      expect(x.after.overBudget, isTrue);
      expect(OccasionBudgetRules.summarize(plan, rows).available, 35);
    },
  );
  test(
    'Excluded, removed, missing or unrelated options cannot activate a list',
    () {
      final rows = [
        gift('Mug', 'wish', 5),
        gift('Old', 'cancelled', 4),
        gift('Gone', 'wish', 8)..['archived_at'] = 'today',
        gift('Other', 'wish', 7)..['plan_id'] = 'other-plan',
      ];
      for (final id in ['Old', 'Gone', 'Missing', 'Other']) {
        final x = OccasionGiftSelection(
          plan: plan,
          items: rows,
          ids: {'Mug', id},
        );
        expect(x.available, isFalse);
      }
      expect(
        OccasionGiftSelection(plan: plan, items: rows, ids: {}).available,
        isFalse,
      );
    },
  );
  test('No currency conversion or invented prices for unpriced selections', () {
    final x = OccasionGiftSelection(
      plan: plan,
      items: [
        gift('Mug', 'wish', 10),
        gift('Cake', 'wish', 22)..['currency'] = 'EUR',
        gift('Box', 'wish', 5)..['unit_price'] = null,
      ],
      ids: {'Mug', 'Cake', 'Box'},
    );
    expect(x.total, 10);
    expect(x.foreign, 1);
    expect(x.unpriced, 1);
    expect(x.after.available, 90);
  });

  TestWidgetsFlutterBinding.ensureInitialized();
  var used = false;
  var saved = false;
  var largePlan = false;
  var fetchedOlderPurchase = false;
  final writes = <http.Request>[];
  setUpAll(() async {
    SharedPreferences.setMockInitialValues({});
    await Supabase.initialize(
      url: 'https://occasion.invalid',
      publishableKey: 'widget-tests',
      authOptions: const FlutterAuthClientOptions(
        autoRefreshToken: false,
        persistSession: false,
        detectSessionInUri: false,
      ),
      httpClient: MockClient((request) async {
        http.Response response(Object data) => http.Response(
          jsonEncode(data),
          200,
          headers: {'Content-Type': 'application/json'},
          request: request,
        );
        final path = request.url.path;
        if (request.method != 'GET') writes.add(request);
        if (path.endsWith('/save_occasion_proposal')) {
          saved = true;
          return response('list-a');
        }
        if (path.endsWith('/use_occasion_proposal')) {
          used = true;
          return response(1);
        }
        if (path.endsWith('/occasion_proposals')) {
          return response([
            if (saved)
              {
                'id': 'list-a',
                'status': used ? 'approved' : 'proposed',
                'title': 'Morning gift',
                'occasion_proposal_items': [
                  {'item_id': 'Mug'},
                ],
              },
          ]);
        }
        if (path.endsWith('/occasion_budget_items')) {
          if (request.method == 'PATCH') return response([]);
          if (largePlan) {
            final last = request.url.queryParameters['offset'] == '250';
            if (last) fetchedOlderPurchase = true;
            return http.Response(
              jsonEncode(
                last
                    ? [gift('First purchase', 'purchased', 40)]
                    // Keep the 250 real IDs below the SDK's separate JSON
                    // isolate threshold inside a fake-async widget test.
                    : List.generate(250, (i) => {'id': '$i', 'status': 'wish'}),
              ),
              200,
              request: request,
              headers: {
                'Content-Type': 'application/json',
                'content-range': last ? '250-250/251' : '0-249/251',
              },
            );
          }
          return response([
            gift('Mug', used ? 'planned' : 'wish', 20),
            gift('Cake', 'shortlisted', 50),
          ]);
        }
        return response([]);
      }),
    );
  });
  tearDownAll(() => Supabase.instance.dispose());
  tearDown(() => OneSpacePhrases.lang = 'en');
  Future<void> open(WidgetTester tester, {bool arabic = false}) async {
    OneSpacePhrases.lang = arabic ? 'ar' : 'en';
    final width = arabic ? 320.0 : 390.0;
    await tester.binding.setSurfaceSize(Size(width, 830));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(
      MaterialApp(
        locale: Locale(OneSpacePhrases.lang),
        supportedLocales: const [Locale('ar'), Locale('en')],
        localizationsDelegates: GlobalMaterialLocalizations.delegates,
        theme: arabic ? ThemeData.dark() : ThemeData.light(),
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context)
              .copyWith(textScaler: TextScaler.linear(arabic ? 1.5 : 1)),
          child: child!,
        ),
        home: Scaffold(
          body: SingleChildScrollView(
            padding: const EdgeInsets.all(16),
            child: OccasionBudgetWorkspace(plan: plan, onEditPlan: () {}),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  Future<void> tap(WidgetTester tester, String title) async {
    await tester.ensureVisible(find.text(title));
    await tester.pumpAndSettle();
    await tester.tap(find.text(title));
    await tester.pumpAndSettle();
  }

  test(
    'Stale editors check revision, status and removal before saving',
    () async {
      writes.clear();
      const version = '2026-12-21T15:01:04.123456Z';
      final row = gift('Mug', 'planned', 10)..['updated_at'] = version;
      final ok = await updateGiftIfCurrent(
        original: row,
        planId: 'plan-a',
        changes: {'status': 'purchased'},
      );
      expect(ok, isFalse);
      final filters = writes.single.url.queryParameters;
      expect(filters['updated_at'], 'eq.$version');
      expect(filters['status'], 'eq.planned');
      expect(filters['archived_at'], 'is.null');
      expect(filters['plan_id'], 'eq.plan-a');
    },
  );

  testWidgets(
    'A purchase outside the first 250 gifts still reduces the budget',
    (tester) async {
      largePlan = true;
      addTearDown(() => largePlan = false);
      saved = false;
      await open(tester);
      expect(fetchedOlderPurchase, isTrue);
      expect(find.text('USD 60 left of USD 100'), findsOneWidget);
      expect(find.text('First purchase'), findsOneWidget);
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump(const Duration(minutes: 1));
    },
  );

  testWidgets('Saving compares options, choosing reserves and opens Gifts', (
    tester,
  ) async {
    saved = false;
    used = false;
    writes.clear();
    await open(tester);
    expect(find.text('Planning intelligence'), findsNothing);
    expect(find.text('Add a gift option'), findsOneWidget);
    await tap(tester, 'Compare and save gift lists');
    await tester.tap(find.text('Mug').last);
    await tester.pumpAndSettle();
    expect(find.textContaining('USD 20.00'), findsWidgets);
    await tester.drag(find.byType(ListView).last, const Offset(0, -660));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).first, 'Morning gift');
    await tester.pumpAndSettle();
    await tap(tester, 'Save proposed list');
    expect(writes.length, 1);
    expect(jsonDecode(writes.first.body)['p_item_ids'], ['Mug']);
    expect(find.text('Morning gift'), findsOneWidget);
    expect(find.text('Mark as purchased'), findsNothing);
    await tap(tester, 'Use this list');
    expect(writes.length, 2);
    expect(writes.last.url.path, endsWith('/rpc/use_occasion_proposal'));
    expect(jsonDecode(writes.last.body), {
      'p_plan_id': 'plan-a',
      'p_proposal_id': 'list-a',
    });
    expect(find.text('To buy'), findsOneWidget);
    expect(find.text('Mug'), findsOneWidget);
    expect(find.text('Cake'), findsNothing);
    expect(find.text('Mark as purchased'), findsOneWidget);
    await tap(tester, 'Gift options');
    expect(find.text('Cake'), findsOneWidget);
    expect(find.text('Mug'), findsNothing);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(const Duration(minutes: 1));
  });
  testWidgets(
    'Arabic gift lists and compact budget support narrow dark screens',
    (tester) async {
      saved = true;
      used = false;
      writes.clear();
      await open(tester, arabic: true);
      expect(find.text(tt('Use this list')), findsOneWidget);
      await tap(tester, tt('Occasion budget'));
      expect(find.text(tt('Reserved')), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump(const Duration(minutes: 1));
    },
  );
}
