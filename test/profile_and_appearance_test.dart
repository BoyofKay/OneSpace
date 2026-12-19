import 'package:onespace/main.dart' show OneSpaceApp;
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:onespace/features/profile/profile_settings_screen.dart';
import 'package:onespace/features/settings/onespace_settings_screen.dart';
import 'package:onespace/l10n/phrases.dart';
import 'package:onespace/theme/appearance_settings_screen.dart';
import 'package:onespace/theme/onespace_appearance.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  test('Only the edited profile section may contribute to the write', () {
    const input = {
      'display_name': 'M',
      'preferred_currency': 'EGP',
      'locale': 'ar',
      'partner_label': null,
      'partner_labels': ['R'],
      'work_start_local': '08:00',
      'work_end_local': '16:00',
      'sleep_start_local': '22:00',
      'sleep_end_local': '06:00',
      'work_days': [7],
      'is_founder': true,
    };
    Map<String, dynamic> result(String section) => ProfileSettingsScreen(
      settingsOnly: true,
      section: section,
    ).profileFields(input);
    expect(const ProfileSettingsScreen().profileFields(input), {
      'display_name': 'M',
    });
    expect(result('language'), {'preferred_currency': 'EGP', 'locale': 'ar'});
    expect(
      result('schedule').keys,
      unorderedEquals([
        'work_start_local',
        'work_end_local',
        'sleep_start_local',
        'sleep_end_local',
        'work_days',
      ]),
    );
    expect(result('labels'), {
      'partner_label': null,
      'partner_labels': ['R'],
    });
    expect(result('weather'), isEmpty);
    expect(result('unexpected'), isEmpty);
  });
  Future<void> open(
    WidgetTester tester, {
    bool small = false,
    bool arabic = false,
  }) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = small
        ? const Size(320, 568)
        : const Size(390, 844);
    addTearDown(tester.view.reset);
    SharedPreferences.setMockInitialValues({});
    await OneSpaceAppearance.instance.load();
    OneSpacePhrases.lang = arabic ? 'ar' : 'en';
    addTearDown(() {
      OneSpacePhrases.lang = 'en';
    });
    await tester.pumpWidget(
      MaterialApp(
        supportedLocales: const [Locale('en'), Locale('ar')],
        locale: Locale(OneSpacePhrases.lang),
        localizationsDelegates: OneSpaceApp.localizationDelegates,
        theme: OneSpaceTheme.build(
          palette: OneSpacePalette.porcelain,
          brightness: Brightness.light,
        ),
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context).copyWith(
            textScaler: TextScaler.linear(small ? 1.6 : 1),
            disableAnimations: small,
          ),
          child: Directionality(
            textDirection: arabic ? TextDirection.rtl : TextDirection.ltr,
            child: child!,
          ),
        ),
        home: Builder(
          builder: (context) => Scaffold(
            body: TextButton(
              onPressed: () => Navigator.push(
                context,
                MaterialPageRoute<void>(
                  builder: (_) => const AppearanceSettingsScreen(),
                ),
              ),
              child: const Text('Open'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Open'));
    await tester.pumpAndSettle();
  }

  Future<void> choose<T extends Object>(WidgetTester tester, T id) async {
    final finder = find.byKey(ValueKey(id));
    await tester.ensureVisible(finder);
    await tester.pumpAndSettle();
    await tester.tap(finder);
    await tester.pumpAndSettle();
  }

  testWidgets(
    'Preview is local until Apply and Cancel preserves the previous look',
    (tester) async {
      await open(tester);
      await choose(tester, OneSpacePalette.midnightBlue);
      expect(OneSpaceAppearance.instance.palette, OneSpacePalette.porcelain);
      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();
      expect(find.text('Open'), findsOneWidget);
      expect((await SharedPreferences.getInstance()).getKeys(), isEmpty);
    },
  );
  testWidgets('A whole look survives reload and honors a selected brightness', (
    tester,
  ) async {
    await open(tester);
    await tester.tap(find.text('Dark'));
    await tester.pumpAndSettle();
    await choose(tester, OneSpacePalette.sageGarden);
    await choose(tester, 'lookTab1');
    await choose(tester, BackgroundStyle.pattern);
    await choose(tester, 'lookTab2');
    await choose(tester, SeasonChoice.spring);
    await tester.tap(find.byKey(const Key('applyLook')));
    await tester.pumpAndSettle();
    final store = OneSpaceAppearance.instance;
    await store.load();
    expect(store.palette, OneSpacePalette.sageGarden);
    expect(store.background, BackgroundStyle.pattern);
    expect(store.mode, ThemeMode.dark);
    expect(store.season, SeasonChoice.spring);
    expect(find.text('Open'), findsOneWidget);
  });
  testWidgets(
    'Small RTL appearance layout keeps the sections accessible at large text',
    (tester) async {
      await open(tester, small: true, arabic: true);
      await choose(tester, 'lookTab1');
      await choose(tester, BackgroundStyle.plain);
      await choose(tester, 'lookTab2');
      await choose(tester, SeasonChoice.automatic);
      expect(tester.takeException(), isNull);
    },
  );
  testWidgets(
    'Settings search finds schedule, password and palette names and clears',
    (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: OneSpaceTheme.build(
            palette: OneSpacePalette.porcelain,
            brightness: Brightness.light,
          ),
          home: const OneSpaceSettingsScreen(),
        ),
      );
      await tester.pumpAndSettle();
      final query = find.byKey(const Key('settingsSearch'));
      await tester.enterText(query, ' sleep ');
      await tester.pumpAndSettle();
      expect(find.text('Working hours & sleep'), findsOneWidget);
      expect(find.text('Language and currency'), findsNothing);
      await tester.enterText(query, 'PASSWORD');
      await tester.pumpAndSettle();
      expect(find.text('Change password'), findsOneWidget);
      await tester.enterText(query, 'Desert Sand');
      await tester.pumpAndSettle();
      expect(find.text('Appearance & themes'), findsOneWidget);
      await tester.enterText(query, 'xyzxyz');
      await tester.pumpAndSettle();
      expect(find.text('No matching settings'), findsOneWidget);
      await tester.tap(find.byIcon(Icons.close_rounded));
      await tester.pumpAndSettle();
      expect(find.text('Language and currency'), findsOneWidget);
    },
  );
}
