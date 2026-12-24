import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:onespace/core/onespace_brand.dart';
import 'package:onespace/core/usage_events.dart';
import 'package:onespace/features/auth/auth_gate.dart';
import 'package:onespace/features/auth/password_recovery_screen.dart';
import 'package:onespace/features/auth/terms.dart';
import 'package:onespace/features/settings/account_data_screen.dart';
import 'package:onespace/features/spaces/my_space_screen.dart';
import 'package:onespace/features/support/support_screens.dart';
import 'package:onespace/l10n/phrases.dart';
import 'package:onespace/main.dart' show OneSpaceApp;
import 'package:onespace/theme/onespace_appearance.dart';
import 'package:onespace/theme/space_look.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  tearDown(() => OneSpacePhrases.lang = 'en');

  Future<void> phone(
    WidgetTester tester,
    Widget child, {
    bool arabic = false,
    double width = 320,
    double scale = 1.3,
  }) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = Size(width, 692);
    addTearDown(tester.view.reset);
    OneSpacePhrases.lang = arabic ? 'ar' : 'en';
    await tester.pumpWidget(
      MaterialApp(
        supportedLocales: const [Locale('en'), Locale('ar')],
        locale: Locale(OneSpacePhrases.lang),
        localizationsDelegates: OneSpaceApp.localizationDelegates,
        theme: OneSpaceTheme.build(
          palette: OneSpacePalette.midnightBlue,
          brightness: Brightness.light,
        ),
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context).copyWith(
            textScaler: TextScaler.linear(scale),
            disableAnimations: true,
          ),
          child: child!,
        ),
        home: child,
      ),
    );
    await tester.pumpAndSettle();
  }

  Future<void> tap(WidgetTester tester, Finder target) async {
    await tester.ensureVisible(target);
    await tester.pumpAndSettle();
    await tester.tap(target);
    await tester.pumpAndSettle();
  }

  testWidgets('Blue applies to new installs and preserves chosen Porcelain', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    final preferences = OneSpaceAppearance.instance;
    await preferences.load();
    expect(preferences.lightLook, SpaceLook.lightDefault);
    expect(preferences.darkLook, SpaceLook.darkDefault);
    expect((await SharedPreferences.getInstance()).getKeys(), isEmpty);
    SharedPreferences.setMockInitialValues({
      'appearance.palette.v1': 'porcelain',
    });
    await preferences.load();
    expect(preferences.lightLook.id, 'porcelain');
    expect(preferences.lookAt(DateTime(2027, 8, 1, 12)).id, 'porcelain');
    expect(preferences.mode, ThemeMode.system);
  });

  for (final locked in [false, true]) {
    testWidgets(
      'System back returns to the same login and email (locked: $locked)',
      (tester) async {
        const email = 'sample@example.invalid';
        await phone(
          tester,
          SignInScreen(
            activeSessionEmail: locked ? email : null,
            onSessionUnlocked: locked ? () {} : null,
          ),
        );
        final field = find.descendant(
          of: find.byKey(const Key('loginEmail')),
          matching: find.byType(TextField),
        );
        if (locked) {
          await tap(tester, find.byKey(const Key('lockedUsePassword')));
        } else {
          await tester.enterText(field, email);
        }
        await tap(tester, find.text('Forgot password?'));
        expect(find.byType(ForgotPasswordScreen), findsOneWidget);
        expect(find.text(email), findsOneWidget);
        expect(await tester.binding.handlePopRoute(), isTrue);
        await tester.pumpAndSettle();
        expect(find.byType(ForgotPasswordScreen), findsNothing);
        final restored = tester.widget<TextField>(field);
        expect(restored.controller!.text, email);
        expect(restored.readOnly, locked);
        expect(tester.testTextInput.isVisible, isFalse);
        await tap(tester, find.text('Forgot password?'));
        await tap(tester, find.text('Back to sign in'));
        expect(find.byType(SignInScreen), findsOneWidget);
        expect(tester.takeException(), isNull);
      },
    );
  }

  for (final ar in [false, true]) {
    testWidgets(
      'Small sign-in and sign-up stay readable with a lock and one consent sentence (ar: $ar)',
      (tester) async {
        await phone(tester, const SignInScreen(), arabic: ar);
        final tagline = find.text(
          ar ? OneSpaceBrand.taglineAr : OneSpaceBrand.tagline,
        );
        expect(tagline, findsOneWidget);
        expect(
          Directionality.of(tester.element(tagline)),
          ar ? TextDirection.rtl : TextDirection.ltr,
        );
        final lock = find.descendant(
          of: find.byKey(const Key('loginPassword')),
          matching: find.byIcon(Icons.lock_outline),
        );
        expect(lock, findsOneWidget);
        expect(find.byKey(const Key('loginFingerprint')), findsOneWidget);
        final prompt = tester.widget<Text>(
          find.descendant(
            of: find.byKey(const Key('authSwitch')),
            matching: find.byType(Text),
          ),
        );
        expect(prompt.textAlign, TextAlign.center);
        expect(prompt.data!.split('\n'), hasLength(2));
        await tap(tester, find.byKey(const Key('authSwitch')));
        expect(tagline, findsOneWidget);
        expect(lock, findsOneWidget);
        final remember = find.text(ar ? 'تذكّرني' : 'Remember me');
        expect(remember, findsOneWidget);
        await tap(tester, remember);
        expect(
          tester.widget<Checkbox>(find.byType(Checkbox).first).value,
          isFalse,
        );
        final consent = find.descendant(
          of: find.byType(TermsAgreement),
          matching: find.byType(Text),
        );
        final sentence = tester.widget<Text>(consent).textSpan! as TextSpan;
        expect(sentence.toPlainText(), contains('18'));
        expect(sentence.toPlainText().split('.'), hasLength(2));
        final links = sentence.children!
            .whereType<TextSpan>()
            .where((s) => s.recognizer != null)
            .toList();
        expect(links, hasLength(2));
        for (final (index, link) in links.indexed) {
          await tester.ensureVisible(consent);
          await tester.pumpAndSettle();
          await tester.tapOnText(find.textRange.ofSubstring(link.text!));
          await tester.pumpAndSettle();
          expect(
            find.byType(index == 0 ? TermsScreen : AboutPrivacyScreen),
            findsOneWidget,
          );
          await tester.binding.handlePopRoute();
          await tester.pumpAndSettle();
        }
        final box = find.descendant(
          of: find.byType(TermsAgreement),
          matching: find.byType(Checkbox),
        );
        expect(tester.widget<Checkbox>(box).value, isFalse);
        await tap(tester, box);
        expect(tester.widget<Checkbox>(box).value, isTrue);
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets(
      'Account controls retain opt-out and gate joint preferences for solo users (ar: $ar)',
      (tester) async {
        SharedPreferences.setMockInitialValues({});
        final usage = UsageEvents.instance;
        usage.enabled.value = true;
        addTearDown(() => usage.enabled.value = true);
        await phone(
          tester,
          const Scaffold(
            body: SingleChildScrollView(
              child: Column(
                children: [
                  LivingArrangementTile(paired: false),
                  UsageSharingPanel(),
                ],
              ),
            ),
          ),
          arabic: ar,
        );
        final solo = tester.widget<ListTile>(
          find.descendant(
            of: find.byType(LivingArrangementTile),
            matching: find.byType(ListTile),
          ),
        );
        expect(solo.onTap, isNull);
        expect(
          find.text(
            tt(
              'Living arrangement and meeting dates can be set once your partner joins.',
            ),
          ),
          findsOneWidget,
        );
        await tap(tester, find.text(tt('Share usage statistics')));
        expect(usage.enabled.value, isFalse);
        expect(
          (await SharedPreferences.getInstance()).getBool(
            'onespace.usage_events.enabled',
          ),
          isFalse,
        );
        expect(tester.takeException(), isNull);
      },
    );
  }
}
