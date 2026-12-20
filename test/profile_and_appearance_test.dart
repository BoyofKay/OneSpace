import 'package:onespace/main.dart' show OneSpaceApp;
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:onespace/features/profile/profile_settings_screen.dart';
import 'package:onespace/features/settings/onespace_settings_screen.dart';
import 'package:onespace/l10n/phrases.dart';
import 'package:onespace/theme/appearance_settings_screen.dart';
import 'package:onespace/theme/onespace_appearance.dart';
import 'package:onespace/theme/header_art.dart';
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
      await choose(tester, 'theme-porcelain');
      expect(OneSpaceAppearance.instance.lightLook.id, 'daybreak');
      expect(OneSpaceAppearance.instance.darkLook.id, 'midnight');
      expect(
        tester
            .widget<ThemePhotograph>(find.byKey(const Key('preview-light')))
            .look
            .id,
        'porcelain',
      );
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
    expect(OneSpaceAppearance.instance.lightLook.id, 'saved');
    expect(SpaceLook.current.id, 'spring');
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    expect(find.text('Open'), findsOneWidget);
    final disk = await SharedPreferences.getInstance();
    expect({
      for (final key in disk.getKeys()) key: disk.getString(key),
    }, legacy);
  });
  testWidgets(
    'Applying reset restores both blues, local time and no seasonal override',
    (tester) async {
      await open(tester, saved: legacy);
      await choose(tester, 'resetLook');
      await applyAndReload(tester);
      expect(OneSpaceAppearance.instance.lightLook.id, 'daybreak');
      expect(OneSpaceAppearance.instance.darkLook.id, 'midnight');
      expect(OneSpaceAppearance.instance.mode, ThemeMode.system);
      expect(OneSpaceAppearance.instance.season, SeasonChoice.off);
    },
  );
  testWidgets('Changing only brightness keeps all legacy choices', (
    tester,
  ) async {
    await open(tester, saved: legacy);
    await choose(tester, 'mode-light');
    await applyAndReload(tester);
    expect(OneSpaceAppearance.instance.lightLook.id, 'saved');
    expect(SpaceLook.current.id, 'spring');
    final disk = await SharedPreferences.getInstance();
    expect(OneSpaceAppearance.instance.mode, ThemeMode.light);
    expect(
      OneSpaceAppearance.instance.lightLook.palette,
      OneSpacePalette.sageGarden,
    );
    expect(
      OneSpaceAppearance.instance.lightLook.background,
      BackgroundStyle.pattern,
    );
    expect({for (final key in legacy.keys) key: disk.getString(key)}, legacy);
    expect(disk.containsKey('appearance.pair.v2'), isTrue);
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
    expect(store.lightLook.palette, OneSpacePalette.sageGarden);
    expect(store.lightLook.background, BackgroundStyle.petals);
    expect(store.darkLook.id, 'midnight');
    expect(store.mode, ThemeMode.dark);
    expect(store.season, SeasonChoice.spring);
    expect(SpaceLook.current.id, 'spring');
  });
  testWidgets(
    'By date restores the unsaved everyday selection after a seasonal preview',
    (tester) async {
      await open(tester);
      await choose(tester, 'theme-meadow');
      await choose(tester, 'theme-aurora');
      await choose(tester, 'special');
      await choose(tester, 'theme-winter');
      await choose(tester, 'theme-auto');
      expect(OneSpaceAppearance.instance.lightLook, SpaceLook.lightDefault);
      expect(OneSpaceAppearance.instance.darkLook, SpaceLook.darkDefault);
      await applyAndReload(tester);
      final store = OneSpaceAppearance.instance;
      expect(store.lightLook.palette, OneSpacePalette.desertSand);
      expect(store.lightLook.background, BackgroundStyle.pattern);
      expect(store.darkLook.id, 'aurora');
      expect(store.season, SeasonChoice.automatic);
      expect(store.mode, ThemeMode.system);
      expect(store.lookAt(DateTime(2026, 12, 25, 12)).id, 'christmas');
      expect(store.lookAt(DateTime(2026, 12, 25, 23)).id, 'christmas');
      expect(store.lookAt(DateTime(2026, 12, 28, 12)).id, 'meadow');
      expect(store.lookAt(DateTime(2026, 12, 28, 23)).id, 'aurora');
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
  testWidgets(
    'Turning off the seasonal look restores the selected light and dark pair',
    (tester) async {
      await open(tester, saved: legacy);
      await choose(tester, 'mode-system');
      await choose(tester, 'theme-off');
      await choose(tester, 'theme-coast');
      await choose(tester, 'theme-midnight');
      await applyAndReload(tester);
      expect(OneSpaceAppearance.instance.mode, ThemeMode.system);
      expect(OneSpaceAppearance.instance.darkLook.id, 'midnight');
      expect(OneSpaceAppearance.instance.lightLook.id, 'coast');
      expect(OneSpaceAppearance.instance.season, SeasonChoice.off);
    },
  );
  testWidgets(
    'Small RTL appearance layout keeps the sections accessible at large text',
    (tester) async {
      await open(tester, small: true, arabic: true);
      await choose(tester, 'theme-linen');
      await choose(tester, 'special');
      await choose(tester, 'theme-auto');
      await applyAndReload(tester);
      expect(
        OneSpaceAppearance.instance.lightLook.background,
        BackgroundStyle.plain,
      );
      expect(OneSpaceAppearance.instance.season, SeasonChoice.automatic);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'Both manual modes remember the other pick and preview both seasonal variants',
    (tester) async {
      await open(tester);
      final store = OneSpaceAppearance.instance;
      await choose(tester, 'mode-light');
      await choose(tester, 'theme-coast');
      await choose(tester, 'theme-graphite');
      await choose(tester, 'special');
      expect(
        tester
            .widget<FilledButton>(find.byKey(const Key('applyLook')))
            .onPressed,
        isNull,
      );
      await choose(tester, 'theme-valentines');
      for (final dark in [false, true]) {
        final preview = tester.widget<ThemePhotograph>(
          find.byKey(Key(dark ? 'preview-dark' : 'preview-light')),
        );
        expect(preview.look.season, SeasonChoice.valentines);
        expect(preview.dark, dark);
      }
      await applyAndReload(tester);
      expect(store.mode, ThemeMode.light);
      expect(store.season, SeasonChoice.valentines);
      expect(store.darkLook.id, 'graphite');
      expect(store.lightLook.id, 'coast');
      await tester.tap(find.text('Open'));
      await tester.pumpAndSettle();
      await choose(tester, 'theme-off');
      await choose(tester, 'mode-dark');
      await applyAndReload(tester);
      expect(store.lightLook.id, 'coast');
      expect(store.lookAt(DateTime(2026, 7, 4, 12)).id, 'graphite');
    },
  );

  testWidgets(
    'A pair can be chosen and switched automatically at both local boundaries',
    (tester) async {
      await open(tester);
      for (final look in SpaceLook.everyday) {
        expect(find.byKey(Key('theme-${look.id}')), findsOneWidget);
      }
      expect(find.text('Light at 6 AM · Dark at 6 PM'), findsOneWidget);
      await choose(tester, 'theme-love');
      await choose(tester, 'theme-indigo');
      await applyAndReload(tester);
      final store = OneSpaceAppearance.instance;
      expect(store.lookAt(DateTime(2026, 7, 4, 5, 59)).id, 'indigo');
      expect(store.lookAt(DateTime(2026, 7, 4, 6)).id, 'love');
      expect(store.lookAt(DateTime(2026, 7, 4, 17, 59)).id, 'love');
      expect(store.lookAt(DateTime(2026, 7, 4, 18)).id, 'indigo');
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
      await tester.enterText(query, 'living arrangement');
      await tester.pumpAndSettle();
      expect(find.text('My Space'), findsOneWidget);
      expect(find.text('Living arrangement & meeting dates'), findsNothing);
      await tester.enterText(query, 'usage statistics');
      await tester.pumpAndSettle();
      expect(find.text('Your data and account'), findsOneWidget);
      expect(find.byType(SwitchListTile), findsNothing);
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
