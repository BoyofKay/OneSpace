import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:onespace/l10n/phrases.dart';
import 'package:onespace/main.dart' show OneSpaceApp;
import 'package:onespace/theme/appearance_settings_screen.dart';
import 'package:onespace/theme/onespace_appearance.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  for (final arabic in [false, true]) {
    testWidgets(
      'Preview follows device brightness unless manually overridden, ar=$arabic',
      (tester) async {
        tester.view.devicePixelRatio = 1;
        tester.view.physicalSize = arabic
            ? const Size(320, 568)
            : const Size(390, 844);
        addTearDown(tester.view.reset);
        SharedPreferences.setMockInitialValues({});
        final appearance = OneSpaceAppearance.instance;
        await appearance.load();
        final original = appearance.lightLook.id;
        OneSpacePhrases.lang = arabic ? 'ar' : 'en';
        addTearDown(() => OneSpacePhrases.lang = 'en');
        await tester.pumpWidget(
          MaterialApp(
            supportedLocales: const [Locale('en'), Locale('ar')],
            locale: Locale(OneSpacePhrases.lang),
            localizationsDelegates: OneSpaceApp.localizationDelegates,
            builder: (context, child) => MediaQuery(
              data: MediaQuery.of(context).copyWith(disableAnimations: arabic),
              child: child!,
            ),
            home: const AppearanceSettingsScreen(),
          ),
        );
        await tester.pumpAndSettle();
        Future<void> tap(String key) async {
          final target = find.byKey(Key(key));
          await tester.ensureVisible(target);
          await tester.pumpAndSettle();
          await tester.tap(target);
          await tester.pumpAndSettle();
        }

        final preview = find.byKey(const Key('appearance-preview'));
        Brightness current() => Theme.of(tester.element(preview)).brightness;
        final dispatcher = tester.binding.platformDispatcher;
        addTearDown(dispatcher.clearPlatformBrightnessTestValue);
        dispatcher.platformBrightnessTestValue = Brightness.dark;
        await tester.pumpAndSettle();
        expect(current(), Brightness.dark);
        await tap('mode-light');
        expect(current(), Brightness.light);
        await tap('mode-dark');
        dispatcher.platformBrightnessTestValue = Brightness.light;
        await tester.pumpAndSettle();
        expect(current(), Brightness.dark);
        await tap('mode-system');
        expect(current(), Brightness.light);
        expect(appearance.lightLook.id, original);
        expect(appearance.mode, ThemeMode.system);
        expect((await SharedPreferences.getInstance()).getKeys(), isEmpty);
        expect(tester.takeException(), isNull);
      },
    );
  }
}
