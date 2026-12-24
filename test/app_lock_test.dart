import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:onespace/features/auth/app_lock.dart';
import 'package:onespace/features/auth/app_lock_tile.dart';
import 'package:onespace/features/auth/device_unlock.dart';
import 'package:onespace/features/auth/locked_page.dart';
import 'package:onespace/features/share_in/incoming_shares.dart';
import 'package:onespace/features/share_in/share_intake_rules.dart';

AppLock lockOn() => AppLock()..enabled = true;

void main() {
  tearDown(() => DeviceUnlock.fake = null);

  testWidgets('Without App lock nothing ever locks or covers the app', (
    tester,
  ) async {
    final lock = AppLock()..sessionRestored(lockOn: false);
    expect((lock.locked, lock.opened, lock.unlockRequest), (false, true, 0));
    final left = DateTime.now();
    lock.leftApp(left);
    expect(lock.covered, isFalse);
    lock.returned(left.add(const Duration(days: 60)));
    await tester.pump(const Duration(hours: 5));
    expect((lock.locked, lock.covered), (false, false));
    lock.dispose();
  });

  testWidgets('The switch asks the phone before it changes anything', (
    tester,
  ) async {
    final lock = AppLock()..open();
    final saved = <bool>[];
    var yes = false, available = false;
    Future<void> flip() async {
      DeviceUnlock.fake = (available: available, authenticate: () async => yes);
      await tester.tap(find.byKey(const Key('appLockSwitch')));
      await tester.pumpAndSettle();
    }

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: AppLockTile(lock: lock, save: (on) async => saved.add(on)),
        ),
      ),
    );
    await flip();
    expect(find.textContaining('Set a screen lock'), findsOneWidget);
    available = true;
    await flip();
    expect((lock.enabled, saved.length), (false, 0));
    yes = true;
    await flip();
    expect((lock.enabled, saved.last), (true, true));
    yes = false;
    await flip();
    expect((lock.enabled, saved.length), (true, 1));
    yes = true;
    await flip();
    expect((lock.enabled, saved.last), (false, false));
    lock.dispose();
  });

  group('When the app locks', () {
    test('a restart asks, and nothing private loads before the unlock', () {
      final lock = AppLock()..sessionRestored(lockOn: true);
      expect((lock.locked, lock.opened, lock.unlockRequest), (true, false, 1));
      lock.open();
      expect((lock.locked, lock.opened), (false, true));
      lock.dispose();
    });

    test('only five minutes away asks again', () {
      final lock = lockOn()..open();
      final left = DateTime.now();
      lock.leftApp(left);
      expect(lock.covered, isTrue);
      lock.returned(left.add(const Duration(minutes: 4)));
      expect((lock.covered, lock.locked), (false, false));
      lock.leftApp(left);
      lock.returned(left.add(const Duration(minutes: 5)));
      expect((lock.covered, lock.locked, lock.unlockRequest), (false, true, 1));
      lock.dispose();
    });

    testWidgets('a phone left on the table locks without a prompt', (
      tester,
    ) async {
      final lock = lockOn()..open();
      await tester.pump(const Duration(minutes: 29));
      lock.touched();
      await tester.pump(const Duration(minutes: 29));
      expect(lock.locked, isFalse);
      await tester.pump(const Duration(minutes: 1));
      expect((lock.locked, lock.unlockRequest), (true, 0));
      lock.dispose();
    });

    test('the phone prompt itself never causes another prompt', () {
      final lock = lockOn()..open();
      final left = DateTime.now().subtract(const Duration(hours: 1));
      lock.leftApp(left);
      lock.returned(DateTime.now());
      expect((lock.locked, lock.unlockRequest), (true, 1));
      lock.leftApp(DateTime.now()); // The prompt opens and is cancelled.
      lock.returned(DateTime.now());
      expect((lock.locked, lock.unlockRequest), (true, 1));
      lock.leftApp(DateTime.now()); // It opens again and succeeds.
      lock.open();
      lock.returned(DateTime.now());
      expect((lock.locked, lock.covered), (false, false));
      lock.dispose();
    });

    testWidgets('an unattended phone stays quiet after a restart too', (
      tester,
    ) async {
      final lock = AppLock()
        ..sessionRestored(lockOn: true)
        ..open();
      await tester.pump(const Duration(minutes: 30));
      expect((lock.locked, lock.unlockRequest), (true, 0));
      lock.dispose();
    });

    test('a password reset is not covered by the lock', () {
      final lock = AppLock()
        ..sessionRestored(lockOn: true)
        ..openForPasswordReset();
      final left = DateTime.now();
      lock.leftApp(left);
      lock.returned(left.add(const Duration(minutes: 20)));
      expect(lock.locked, isFalse);
      lock.signedOut();
      lock.sessionRestored(lockOn: true);
      expect(lock.locked, isTrue);
      lock.dispose();
    });

    test('signed out is never locked or covered', () {
      final lock = AppLock()..sessionRestored(lockOn: true);
      lock.signedOut();
      lock.leftApp(DateTime.now());
      expect((lock.locked, lock.covered), (false, false));
      lock.dispose();
    });
  });

  testWidgets('The lock covers opened pages and keeps unsaved text', (
    tester,
  ) async {
    final lock = lockOn()..open();
    final app = GlobalKey<NavigatorState>();
    final back = AppLockBack();
    // The real app registers this before MaterialApp exists.
    tester.binding.addObserver(back);
    addTearDown(() => tester.binding.removeObserver(back));
    await tester.pumpWidget(
      MaterialApp(
        navigatorKey: app,
        builder: (_, child) => AppLockLayer(
          lock: lock,
          lockPage: (_) => const Scaffold(body: Text('LOCKED')),
          child: child!,
        ),
        home: const Scaffold(body: Text('home')),
      ),
    );
    app.currentState!.push<void>(
      MaterialPageRoute(
        builder: (_) => const Scaffold(body: TextField(key: Key('note'))),
      ),
    );
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('note')), 'private words');

    final left = DateTime.now();
    lock.leftApp(left);
    lock.returned(left.add(const Duration(minutes: 6)));
    await tester.pumpAndSettle();
    expect(find.text('LOCKED'), findsOneWidget);
    expect(find.text('private words'), findsNothing);

    // A page opened by a tapped notification stays behind the lock too.
    app.currentState!.push<void>(
      MaterialPageRoute(builder: (_) => const Scaffold(body: Text('alert'))),
    );
    await tester.pumpAndSettle();
    expect(find.text('LOCKED').hitTestable(), findsOneWidget);
    expect(find.text('alert'), findsNothing);
    app.currentState!.pop();

    // Back leaves the app; it never closes the page behind the lock.
    final platform = <String>[];
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      SystemChannels.platform,
      (call) async {
        platform.add(call.method);
        return null;
      },
    );
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(platform, contains('SystemNavigator.pop'));

    // The same for Android's back swipe, which every page is offered.
    Future<void> swipe(String method, [Object? event]) =>
        tester.binding.defaultBinaryMessenger.handlePlatformMessage(
          SystemChannels.backGesture.name,
          SystemChannels.backGesture.codec.encodeMethodCall(
            MethodCall(method, event),
          ),
          (_) {},
        );
    await swipe('startBackGesture', {
      'touchOffset': [5.0, 300.0],
      'progress': 0.0,
      'swipeEdge': 0,
    });
    await swipe('commitBackGesture');
    await tester.pumpAndSettle();

    lock.open();
    await tester.pumpAndSettle();
    expect(find.text('LOCKED'), findsNothing);
    expect(find.text('private words'), findsOneWidget);
    lock.signedOut();
    await tester.pumpWidget(const SizedBox());
    lock.dispose();
  });

  group('Locked page', () {
    late List<IncomingShare> saved;
    late int prompts, unlocked;
    late bool phoneSaysYes, saveFails;
    Map<String, Object>? pending;

    setUp(() {
      saved = [];
      prompts = unlocked = 0;
      phoneSaysYes = true;
      saveFails = false;
      pending = null;
      DeviceUnlock.fake = (
        available: true,
        authenticate: () async {
          prompts++;
          return phoneSaysYes;
        },
      );
    });

    Future<IncomingShares> open(WidgetTester tester, {int request = 1}) async {
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        IncomingShares.channel,
        (call) async {
          final next = pending;
          pending = null;
          return next;
        },
      );
      final shares = IncomingShares();
      await tester.pumpWidget(
        MaterialApp(
          home: LockedPage(
            email: 'a@example.invalid',
            unlockRequest: request,
            shares: shares,
            onUnlocked: () => unlocked++,
            save: (share) async {
              if (saveFails) throw StateError('offline');
              saved.add(share);
            },
          ),
        ),
      );
      await tester.pumpAndSettle();
      return shares;
    }

    Future<void> tap(WidgetTester tester, String key) async {
      await tester.ensureVisible(find.byKey(Key(key)));
      await tester.tap(find.byKey(Key(key)));
      await tester.pumpAndSettle();
    }

    testWidgets('opens the phone prompt by itself, once', (tester) async {
      phoneSaysYes = false;
      await open(tester);
      expect((prompts, unlocked), (1, 0));
      phoneSaysYes = true;
      await tap(tester, 'loginFingerprint');
      expect((prompts, unlocked), (2, 1));
    });

    testWidgets('does not prompt an unattended phone', (tester) async {
      await open(tester, request: 0);
      expect(prompts, 0);
    });

    testWidgets('falls back to the password without a screen lock', (
      tester,
    ) async {
      DeviceUnlock.fake = (available: false, authenticate: () async => false);
      await open(tester);
      expect(find.byKey(const Key('loginPassword')), findsOneWidget);
      expect(find.textContaining('no screen lock'), findsOneWidget);
      expect(unlocked, 0);
    });

    testWidgets('saves a shared link without unlocking', (tester) async {
      pending = {'text': 'Look https://shop.example/lamp', 'subject': 'Lamp'};
      final shares = await open(tester);
      expect(prompts, 0);
      expect(find.text('Lamp'), findsOneWidget);
      await tap(tester, 'lockedShareSave');
      expect(saved.single.link, 'https://shop.example/lamp');
      expect((prompts, unlocked), (0, 0));
      expect(find.byKey(const Key('lockedShareDone')), findsOneWidget);
      expect(await shares.take(), isNull);
    });

    testWidgets('two lookups at once do not lose the link', (tester) async {
      final shares = await open(tester, request: 0);
      pending = {'text': 'https://shop.example/lamp', 'subject': ''};
      final both = await Future.wait([
        shares.waitingText(),
        shares.waitingText(),
      ]);
      expect(both.map((s) => s?.link).toSet(), {'https://shop.example/lamp'});
    });

    testWidgets('keeps the link when saving fails or the person unlocks', (
      tester,
    ) async {
      pending = {'text': 'https://shop.example/lamp', 'subject': ''};
      saveFails = true;
      final shares = await open(tester);
      await tap(tester, 'lockedShareSave');
      expect(find.textContaining('Could not save'), findsOneWidget);
      await tap(tester, 'loginFingerprint');
      expect(unlocked, 1);
      expect((await shares.take())?['text'], 'https://shop.example/lamp');
    });
  });
}
