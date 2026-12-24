import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:onespace/core/editor_scaffold.dart';
import 'package:onespace/features/subscriptions/subscription_access.dart';
import 'package:onespace/features/subscriptions/subscription_screen.dart';
import 'package:onespace/features/subscriptions/store_billing.dart';
import 'package:onespace/l10n/phrases.dart';
import 'package:onespace/main.dart' show OneSpaceApp;
import 'package:onespace/theme/onespace_appearance.dart';

Map<String, dynamic> status(
  String state, {
  bool qa = true,
  String? plan,
  bool renew = false,
  int days = 30,
}) {
  final now = DateTime.utc(2027, 5, 1, 10);
  return {
    'state': state,
    'server_time': now.toIso8601String(),
    'starts_at': now.subtract(const Duration(days: 1)).toIso8601String(),
    'ends_at': now
        .add(Duration(days: state == 'expired' ? 0 : days))
        .toIso8601String(),
    'qa': qa,
    'trial_days': days,
    'can_create': state != 'expired',
    'monthly_cents': 399,
    'annual_cents': 2999,
    'plan': plan,
    'store': plan != null ? 'qa' : null,
    'auto_renew': renew,
  };
}

SubscriptionAccess accessFor(SubscriptionRequest call) {
  final access = SubscriptionAccess(account: () => 'qa-person', request: call);
  addTearDown(access.dispose);
  return access;
}

Future<void> mount(
  WidgetTester tester,
  SubscriptionAccess access,
  Widget home, {
  bool ar = false,
}) async {
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = const Size(320, 688);
  addTearDown(tester.view.reset);
  OneSpacePhrases.lang = ar ? 'ar' : 'en';
  addTearDown(() => OneSpacePhrases.lang = 'en');
  await tester.pumpWidget(
    MaterialApp(
      theme: OneSpaceTheme.app(ar ? Brightness.dark : Brightness.light),
      supportedLocales: const [Locale('en'), Locale('ar')],
      locale: Locale(OneSpacePhrases.lang),
      localizationsDelegates: OneSpaceApp.localizationDelegates,
      builder: (context, child) => SubscriptionScope(
        access: access,
        page: (_) => const SubscriptionScreen(),
        child: MediaQuery(
          data: MediaQuery.of(context)
              .copyWith(textScaler: const TextScaler.linear(1.3)),
          child: child!,
        ),
      ),
      home: home,
    ),
  );
  await tester.pumpAndSettle();
}

Future<void> tapVisible(WidgetTester tester, Finder finder) async {
  await tester.ensureVisible(finder);
  await tester.pumpAndSettle();
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

void main() {
  test(
    'Only server state authorizes access, QA prices never override the store',
    () {
      final trial = SubscriptionStatus.parse(status('trial'));
      expect(trial.canCreate, isTrue);
      expect(trial.previewPrice('annual'), r'US$29.99');
      expect(trial.previewPrice('monthly'), r'US$3.99');
      expect(
        SubscriptionStatus.parse(status('trial', qa: false))
            .previewPrice('annual'),
        isNull,
      );
      expect(
        SubscriptionStatus.parse(status('founder', days: 0)).canCreate,
        isFalse,
      );
      expect(
        SubscriptionStatus.parse(status('partner')..['can_create'] = false)
            .canCreate,
        isFalse,
      );
      expect(
        () => SubscriptionStatus.parse(status('unknown')),
        throwsArgumentError,
      );
      expect(
        () => SubscriptionStatus.parse(status('active')..remove('ends_at')),
        throwsFormatException,
      );
      expect(() => StoreBilling(onVerified: () {}), throwsStateError);
    },
  );

  test(
    'A delayed RPC cannot transfer Founder access to the next user',
    () async {
      String? account = 'a';
      final old = Completer<Map<String, dynamic>>();
      final access = SubscriptionAccess(
        account: () => account,
        request: (_) async => account == 'a' ? old.future : status('expired'),
      );
      addTearDown(access.dispose);
      final first = access.refresh();
      expect(identical(first, access.refresh()), isTrue);
      account = 'b';
      access.sessionChanged();
      expect(access.status, isNull);
      await access.refresh();
      old.complete(status('founder'));
      await first;
      expect(access.blocked, isTrue);
      account = null;
      access.sessionChanged();
      expect(access.status, isNull);
      expect(access.testing, isFalse);
    },
  );

  test('Simulation requires both QA and an approved action, refresh failure keeps the lock', () async {
    var count = 0;
    final access = accessFor((_) async {
      if (++count > 1) throw TimeoutException('offline');
      return status('expired', qa: false);
    });
    await access.refresh();
    await access.simulate('monthly');
    expect(count, 1);
    await access.refresh();
    expect(access.failed, isTrue);
    expect(access.blocked, isTrue);
    access.sessionChanged();
    final qa = accessFor((_) async => status('expired'));
    await qa.refresh();
    await qa.simulate('grant_everlasting');
    expect(qa.blocked, isTrue);
    expect(qa.store, isNull);
  });

  testWidgets(
    'When a grant ends offline the new-item controls lock using server time',
    (tester) async {
      var count = 0;
      final access = accessFor((_) async {
        if (++count > 1) throw TimeoutException('offline');
        return status('trial', days: 4);
      });
      await access.refresh();
      await mount(tester, access, const Scaffold(body: SubscriptionNotice()));
      expect(find.byType(InkWell), findsNothing);
      await tester.pump(const Duration(days: 1));
      expect(access.blocked, isFalse);
      await tester.pump(const Duration(days: 3));
      await tester.pump();
      expect(access.blocked, isTrue);
      expect(find.text('Subscribe to create new items'), findsOneWidget);
    },
  );

  for (final ar in [false, true]) {
    testWidgets(
      'Small phone subscription, trial through renewal, reset and restore (Arabic $ar)',
      (tester) async {
        var record = status('trial');
        final actions = <String>[];
        final access = accessFor((action) async {
          if (action != null) {
            actions.add(action);
            record = switch (action) {
              'expire' => status('expired'),
              'annual' || 'restore' => status(
                'active',
                plan: 'annual',
                renew: true,
                days: 365,
              ),
              'cancel' => status('active', plan: 'annual', days: 365),
              'founder' => status('founder', days: 365),
              _ => status('trial'),
            };
          }
          return record;
        });
        await access.refresh();
        await mount(
          tester,
          access,
          const Scaffold(body: SubscriptionTile()),
          ar: ar,
        );
        expect(find.text(ar ? 'الاشتراك' : 'Subscription'), findsOneWidget);
        await tapVisible(tester, find.byKey(const Key('openSubscription')));
        expect(
          find.text(
            ar
                ? 'اختبار فقط · لا توجد مدفوعات حقيقية'
                : 'QA only · No real payments',
          ),
          findsOneWidget,
        );
        await tester.scrollUntilVisible(find.text(r'US$3.99'), 185);
        expect(find.text(r'US$3.99'), findsOneWidget);
        expect(find.byKey(const Key('subscribeAnnual')), findsNothing);
        await access.simulate('expire');
        await tester.pumpAndSettle();
        await tester.scrollUntilVisible(
          find.byKey(const Key('subscribeAnnual')),
          185,
        );
        await tapVisible(tester, find.byKey(const Key('subscribeAnnual')));
        expect(access.status!.autoRenew, isTrue);
        final cancel = find.text(
          ar ? 'إيقاف التجديد التجريبي' : 'Turn off test renewal',
        );
        await tester.scrollUntilVisible(cancel, -185);
        await tapVisible(tester, cancel);
        expect(access.status!.autoRenew, isFalse);
        expect(access.blocked, isFalse);
        await access.simulate('expire');
        await tester.pumpAndSettle();
        final restore = find.text(
          ar ? 'استعادة المشتريات' : 'Restore purchases',
        );
        await tester.scrollUntilVisible(restore, 185);
        await tapVisible(tester, restore);
        expect(access.status!.plan, 'annual');
        final founder = find.byKey(const ValueKey('qa-founder'));
        await tester.scrollUntilVisible(founder, 185);
        await tapVisible(tester, founder);
        expect(access.status!.kind, AccessKind.founder);
        final reset = find.text(ar ? 'إعادة ضبط المحاكاة' : 'Reset simulation');
        await tester.scrollUntilVisible(reset, 185);
        await tapVisible(tester, reset);
        expect(access.status!.kind, AccessKind.trial);
        expect(actions, [
          'expire',
          'annual',
          'cancel',
          'expire',
          'restore',
          'founder',
          'reset',
        ]);
        expect(tester.takeException(), isNull);
        await tester.pumpWidget(const SizedBox.shrink());
      },
    );
  }

  testWidgets(
    'Expired users can edit and contact support. New saves lead to plans.',
    (tester) async {
      var saves = 0;
      final access = accessFor((_) async => status('expired'));
      await access.refresh();
      Widget form({required bool isNew, bool support = false}) =>
          EditorScaffold(
            title: 'Note',
            body: const Text('My content'),
            isNew: isNew,
            requiresSubscription: !support,
            isChanged: () => true,
            isComplete: () => true,
            onSave: () => saves++,
          );
      await mount(tester, access, form(isNew: false));
      await tester.tap(find.text('Save'));
      await mount(tester, access, form(isNew: true, support: true));
      await tester.tap(find.text('Save'));
      await mount(tester, access, form(isNew: true));
      expect(find.text('My content'), findsOneWidget);
      expect(find.text('Save'), findsNothing);
      await tapVisible(tester, find.text('Subscription'));
      expect(find.byType(SubscriptionScreen), findsOneWidget);
      expect(saves, 2);
    },
  );

  testWidgets('Disabled rollout never displays a paywall or calls a store', (
    tester,
  ) async {
    final access = accessFor((_) async => status('disabled', qa: false));
    await access.refresh();
    await mount(
      tester,
      access,
      const Scaffold(
        body: Column(children: [SubscriptionTile(), SubscriptionNotice()]),
      ),
    );
    expect(find.byKey(const Key('openSubscription')), findsNothing);
    expect(access.store, isNull);
    expect(access.blocked, isFalse);
    expect(access.testing, isFalse);
  });

  testWidgets('The app honors new trial length and pricing without an update', (
    tester,
  ) async {
    final access = accessFor(
      (_) async => status('trial', days: 14)..['monthly_cents'] = 499,
    );
    await access.refresh();
    await mount(tester, access, const SubscriptionScreen());
    expect(find.text('14-day free trial'), findsOneWidget);
    await tester.scrollUntilVisible(find.text(r'US$4.99'), 185);
    expect(find.text(r'US$4.99'), findsOneWidget);
    expect(find.text(r'US$3.99'), findsNothing);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets(
    'Expired add button opens plans, active add runs the original action',
    (tester) async {
      var calls = 0;
      var state = 'expired';
      final access = accessFor((_) async => status(state));
      await access.refresh();
      await mount(
        tester,
        access,
        Scaffold(
          floatingActionButton: AddFab(
            label: 'New note',
            onPressed: () => calls++,
          ),
          body: const SubscriptionNotice(),
        ),
      );
      await tapVisible(tester, find.byType(AddFab));
      expect(calls, 0);
      expect(find.byType(SubscriptionScreen), findsOneWidget);
      state = 'founder';
      await access.refresh();
      await tester.pumpAndSettle();
      expect(find.text('Founder year'), findsOneWidget);
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      await tapVisible(tester, find.byType(AddFab));
      expect(calls, 1);
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );

  testWidgets('A covered partner sees no duplicate purchase prompt', (
    tester,
  ) async {
    final access = accessFor((_) async => status('partner'));
    await access.refresh();
    await mount(tester, access, const SubscriptionScreen());
    expect(find.text('Covered by your partner'), findsOneWidget);
    expect(find.text('Subscription plans'), findsNothing);
    expect(find.byKey(const Key('subscribeMonthly')), findsNothing);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('A Founder year without store plans shows no price or error', (
    tester,
  ) async {
    final access = accessFor((_) async => status('founder', qa: false));
    await access.refresh();
    await mount(tester, access, const SubscriptionScreen());
    expect(find.text('Founder year'), findsOneWidget);
    expect(find.textContaining('Ends'), findsOneWidget);
    expect(find.text('Price unavailable'), findsNothing);
    expect(find.text('Restore purchases'), findsNothing);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('Expired access still says when prices are unavailable', (
    tester,
  ) async {
    final access = accessFor((_) async => status('expired', qa: false));
    await access.refresh();
    await mount(tester, access, const SubscriptionScreen());
    await tester.scrollUntilVisible(find.text('Monthly'), 185);
    expect(find.text('Price unavailable'), findsWidgets);
    await tester.pumpWidget(const SizedBox.shrink());
  });
}
