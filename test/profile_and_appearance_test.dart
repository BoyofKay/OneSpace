import 'package:onespace/main.dart' show OneSpaceApp;
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:onespace/features/profile/profile_settings_screen.dart';
import 'package:onespace/features/settings/onespace_settings_screen.dart';
import 'package:onespace/l10n/phrases.dart';
import 'package:onespace/theme/appearance_settings_screen.dart';
import 'package:onespace/theme/onespace_appearance.dart';
import 'package:onespace/theme/space_look.dart';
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
    Map<String, Object> saved = const {},
  }) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = small
        ? const Size(320, 568)
        : const Size(390, 844);
    addTearDown(tester.view.reset);
    SharedPreferences.setMockInitialValues(saved);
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

  Future<void> choose(WidgetTester tester, String id) async {
    final finder = find.byKey(Key(id));
    expect(finder, findsOneWidget);
    await tester.ensureVisible(finder);
    await tester.pumpAndSettle();
    await tester.tap(finder);
    await tester.pumpAndSettle();
  }

  Future<void> applyAndReload(WidgetTester tester) async {
    await choose(tester, 'applyLook');
    expect(find.text('Open'), findsOneWidget);
    await OneSpaceAppearance.instance.load();
  }

  const legacy = {
    'appearance.palette.v1': 'sageGarden',
    'appearance.background.v1': 'pattern',
    'appearance.season.v1': 'spring',
    'appearance.mode.v1': 'dark',
  };

  testWidgets(
    'Preview is local until Apply and Cancel preserves the previous look',
    (tester) async {
      await open(tester);
      await choose(tester, 'theme-midnight');
      expect(OneSpaceAppearance.instance.palette, OneSpacePalette.porcelain);
      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();
      expect(find.text('Open'), findsOneWidget);
      expect((await SharedPreferences.getInstance()).getKeys(), isEmpty);
    },
  );
  testWidgets('Reset is a preview and Cancel preserves a saved look', (
    tester,
  ) async {
    await open(tester, saved: legacy);
    await choose(tester, 'resetLook');
    expect(SpaceLook.current.id, 'saved');
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    expect(find.text('Open'), findsOneWidget);
    final disk = await SharedPreferences.getInstance();
    expect({
      for (final key in disk.getKeys()) key: disk.getString(key),
    }, legacy);
  });
  testWidgets('Changing only brightness keeps all legacy choices', (
    tester,
  ) async {
    await open(tester, saved: legacy);
    await choose(tester, 'mode-light');
    await applyAndReload(tester);
    expect(SpaceLook.current.id, 'saved');
    final disk = await SharedPreferences.getInstance();
    expect(
      {for (final key in disk.getKeys()) key: disk.getString(key)},
      {...legacy, 'appearance.mode.v1': 'light'},
    );
  });
  testWidgets('Themes and collections preserve explicitly chosen brightness', (
    tester,
  ) async {
    await open(tester);
    await choose(tester, 'theme-midnight');
    await choose(tester, 'mode-light');
    await choose(tester, 'theme-olive');
    await choose(tester, 'mode-dark');
    await choose(tester, 'special');
    await choose(tester, 'theme-spring');
    expect(OneSpaceAppearance.instance.mode, ThemeMode.system);
    expect((await SharedPreferences.getInstance()).getKeys(), isEmpty);
    await applyAndReload(tester);
    final store = OneSpaceAppearance.instance;
    expect(store.palette, OneSpacePalette.sageGarden);
    expect(store.background, BackgroundStyle.petals);
    expect(store.mode, ThemeMode.dark);
    expect(store.season, SeasonChoice.spring);
    expect(SpaceLook.current.id, 'spring');
  });
  testWidgets(
    'By date restores the unsaved everyday selection after a seasonal preview',
    (tester) async {
      await open(tester);
      await choose(tester, 'theme-meadow');
      await choose(tester, 'special');
      await choose(tester, 'theme-winter');
      await choose(tester, 'theme-auto');
      expect(SpaceLook.current.id, 'porcelain');
      await applyAndReload(tester);
      final store = OneSpaceAppearance.instance;
      expect(store.palette, OneSpacePalette.desertSand);
      expect(store.background, BackgroundStyle.pattern);
      expect(store.season, SeasonChoice.automatic);
      expect(store.mode, ThemeMode.system);
      expect(
        SpaceLook.current.resolved(DateTime(2026, 12, 25)).id,
        'christmas',
      );
      expect(SpaceLook.current.resolved(DateTime(2026, 12, 28)).id, 'meadow');
    },
  );
  testWidgets(
    'The legacy warm look opens as Golden meadow without changing preferences',
    (tester) async {
      const saved = {
        'appearance.palette.v1': 'desertSand',
        'appearance.background.v1': 'pattern',
        'appearance.season.v1': 'off',
        'appearance.mode.v1': 'dark',
      };
      await open(tester, saved: saved, arabic: true);
      expect(SpaceLook.current.id, 'meadow');
      expect(find.byKey(const Key('theme-meadow')), findsOneWidget);
      expect(find.text('مرج ذهبي'), findsWidgets);
      expect(find.text('القاهرة القديمة'), findsNothing);
      expect(find.byKey(const Key('theme-cairo')), findsNothing);
      await applyAndReload(tester);
      final disk = await SharedPreferences.getInstance();
      expect({
        for (final key in disk.getKeys()) key: disk.getString(key),
      }, saved);
    },
  );
  testWidgets('Re-selecting phone brightness keeps the next everyday theme', (
    tester,
  ) async {
    await open(tester, saved: legacy);
    await choose(tester, 'mode-system');
    await choose(tester, 'everyday');
    await choose(tester, 'theme-midnight');
    await applyAndReload(tester);
    expect(OneSpaceAppearance.instance.mode, ThemeMode.system);
    expect(SpaceLook.current.id, 'midnight');
    expect(OneSpaceAppearance.instance.season, SeasonChoice.off);
  });
  testWidgets(
    'Small RTL appearance layout keeps the sections accessible at large text',
    (tester) async {
      await open(tester, small: true, arabic: true);
      await choose(tester, 'theme-linen');
      await choose(tester, 'special');
      await choose(tester, 'theme-auto');
      await applyAndReload(tester);
      expect(OneSpaceAppearance.instance.background, BackgroundStyle.plain);
      expect(OneSpaceAppearance.instance.season, SeasonChoice.automatic);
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
      expect(find.text('Appearance & themes'), findsNothing);
      await tester.enterText(query, ' sleep ');
      await tester.pumpAndSettle();
      expect(find.text('Working hours & sleep'), findsOneWidget);
      expect(find.text('Language and currency'), findsNothing);
      await tester.enterText(query, 'PASSWORD');
      await tester.pumpAndSettle();
      expect(find.text('Change password'), findsOneWidget);
      expect(find.text('Appearance & themes'), findsNothing);
      await tester.enterText(query, 'Golden meadow');
      await tester.pumpAndSettle();
      expect(find.text('Appearance & themes'), findsOneWidget);
      await tester.enterText(query, 'xyzxyz');
      await tester.pumpAndSettle();
      expect(find.text('No matching settings'), findsOneWidget);
      await tester.tap(find.byIcon(Icons.close_rounded));
      await tester.pumpAndSettle();
      expect(find.text('Language and currency'), findsOneWidget);
      expect(find.text('Appearance & themes'), findsNothing);
    },
  );
}
