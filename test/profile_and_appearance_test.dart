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

  for (final small in [false, true]) {
    for (final ar in [false, true]) {
      testWidgets('Mode selection is local until Apply, small=$small ar=$ar', (
        tester,
      ) async {
        await open(tester, small: small, arabic: ar);
        final store = OneSpaceAppearance.instance;
        expect(store.mode, ThemeMode.system);
        for (final mode in ThemeMode.values) {
          expect(find.byKey(Key('mode-${mode.name}')), findsOneWidget);
        }
        expect(find.byKey(const Key('applyLook')), findsOneWidget);
        expect(
          tester
              .widget<FilledButton>(find.byKey(const Key('applyLook')))
              .onPressed,
          isNull,
        );
        for (final id in [
          'inspect-night',
          'theme-coast',
          'special',
          'expand-light',
        ]) {
          expect(find.byKey(Key(id)), findsNothing);
        }
        await choose(tester, 'mode-dark');
        expect(store.mode, ThemeMode.system);
        expect((await SharedPreferences.getInstance()).getKeys(), isEmpty);
        await applyAndReload(tester);
        expect(store.mode, ThemeMode.dark);
        expect(store.season, SeasonChoice.off);
        expect(tester.takeException(), isNull);
      });
    }
  }
  testWidgets(
    'Cancel a preview without changing old saved appearance or brightness',
    (tester) async {
      await open(tester, saved: legacy);
      final store = OneSpaceAppearance.instance;
      final old = store.mode;
      await choose(tester, 'mode-system');
      await choose(tester, 'cancelLook');
      expect(store.mode, old);
      final disk = await SharedPreferences.getInstance();
      expect({for (final k in disk.getKeys()) k: disk.get(k)}, legacy);
    },
  );
  testWidgets('Back discards unapplied changes on a small screen', (
    tester,
  ) async {
    await open(tester, small: true);
    await choose(tester, 'mode-light');
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.text('Open'), findsOneWidget);
    expect(OneSpaceAppearance.instance.mode, ThemeMode.system);
    expect((await SharedPreferences.getInstance()).getKeys(), isEmpty);
  });
  for (final setting in [ThemeMode.dark, ThemeMode.light]) {
    testWidgets('Persist ${setting.name} and return to system after upgrade', (
      tester,
    ) async {
      await open(tester, saved: legacy);
      final store = OneSpaceAppearance.instance;
      final light = store.lightLook.id;
      final dark = store.darkLook.id;
      if (store.mode != setting) {
        await choose(tester, 'mode-${setting.name}');
        await applyAndReload(tester);
        expect(store.mode, setting);
        await tester.tap(find.text('Open'));
        await tester.pumpAndSettle();
      }
      await choose(tester, 'mode-system');
      await applyAndReload(tester);
      expect(store.lightLook.id, light);
      expect(store.darkLook.id, dark);
      expect(store.season, SeasonChoice.off);
      expect(store.mode, ThemeMode.system);
      final disk = await SharedPreferences.getInstance();
      for (final k in legacy.keys) {
        expect(disk.get(k), legacy[k]);
      }
    });
  }

  testWidgets(
    'Settings search finds schedule, password and display modes and clears',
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
      expect(find.text('Appearance'), findsNothing);
      await tester.enterText(query, ' sleep ');
      await tester.pumpAndSettle();
      expect(find.text('Working hours & sleep'), findsOneWidget);
      expect(find.text('Language and currency'), findsNothing);
      await tester.enterText(query, 'PASSWORD');
      await tester.pumpAndSettle();
      expect(find.text('Change password'), findsOneWidget);
      expect(find.text('Appearance'), findsNothing);
      await tester.enterText(query, 'Automatic');
      await tester.pumpAndSettle();
      expect(find.text('Appearance'), findsOneWidget);
      await tester.enterText(query, 'living arrangement');
      await tester.pumpAndSettle();
      expect(find.text('My Space'), findsOneWidget);
      expect(find.text('Living arrangement & meeting dates'), findsNothing);
      await tester.enterText(query, 'My birthday');
      await tester.pumpAndSettle();
      expect(
        find.text('Birthdays, anniversary & special dates'),
        findsOneWidget,
      );
      await tester.enterText(query, 'love gestures');
      await tester.pumpAndSettle();
      expect(find.text('My love gestures'), findsNothing);
      expect(find.text('No matching settings'), findsOneWidget);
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
      expect(find.text('Appearance'), findsNothing);
    },
  );
}
