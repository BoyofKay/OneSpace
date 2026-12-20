import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:onespace/theme/onespace_appearance.dart';
import 'package:onespace/theme/space_look.dart';
import 'package:shared_preferences/shared_preferences.dart';
// ignore: depend_on_referenced_packages
import 'package:shared_preferences_platform_interface/shared_preferences_platform_interface.dart';

class _ReadOnlyStore extends InMemorySharedPreferencesStore {
  _ReadOnlyStore() : super.empty();

  @override
  Future<bool> setValue(String valueType, String key, Object value) async =>
      false;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final store = OneSpaceAppearance.instance;
  final light = SpaceLook.lightChoices.singleWhere((l) => l.id == 'olive');
  final dark = SpaceLook.darkChoices.singleWhere((l) => l.id == 'indigo');
  final day = DateTime(2026, 7, 16, 10);
  final night = DateTime(2026, 7, 16, 20);

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    store.setPersonalSeason(null);
    await store.load();
  });

  test('The two galleries are disjoint and cover every everyday design', () {
    expect(
      SpaceLook.darkChoices.map((l) => l.id),
      unorderedEquals(['midnight', 'graphite', 'indigo', 'aurora']),
    );
    expect(SpaceLook.lightChoices, contains(SpaceLook.lightDefault));
    expect(SpaceLook.darkChoices, contains(SpaceLook.darkDefault));
    expect(SpaceLook.lightDefault.en, 'Daybreak Blue');
    expect(SpaceLook.darkDefault.en, 'Midnight Blue');
    expect(
      [
        ...SpaceLook.lightChoices,
        ...SpaceLook.darkChoices,
      ].map((l) => l.palette),
      unorderedEquals(OneSpacePalette.values),
    );
    expect(
      SpaceLook.everyday.every((l) => l.season == SeasonChoice.off),
      isTrue,
    );
  });

  test(
    'Automatic uses the local wall clock at midnight, dawn and dusk',
    () async {
      expect(store.mode, ThemeMode.system);
      expect(store.season, SeasonChoice.off);
      for (final (h, m, s, isDay) in [
        (0, 0, 0, false),
        (5, 59, 59, false),
        (6, 0, 0, true),
        (17, 59, 59, true),
        (18, 0, 0, false),
        (23, 59, 59, false),
        (7, 0, 0, true),
      ]) {
        final local = DateTime(2026, 8, 1, h, m, s);
        expect(store.modeAt(local), isDay ? ThemeMode.light : ThemeMode.dark);
        expect(store.lookAt(local).id, isDay ? 'daybreak' : 'midnight');
        expect(store.modeAt(local.toUtc()), store.modeAt(local));
        expect(store.lookAt(local.toUtc()), store.lookAt(local));
      }
      var updates = 0;
      void listener() => updates++;
      store.addListener(listener);
      addTearDown(() => store.removeListener(listener));
      store.refreshClock();
      expect(updates, 1);
      expect((await SharedPreferences.getInstance()).getKeys(), isEmpty);
    },
  );

  test(
    'Saving two presets updates once and survives reload and manual overrides',
    () async {
      var updates = 0;
      void listener() => updates++;
      store.addListener(listener);
      addTearDown(() => store.removeListener(listener));
      for (final mode in ThemeMode.values) {
        final previous = updates;
        expect(
          await store.savePair(
            light: light,
            dark: dark,
            mode: mode,
            season: SeasonChoice.off,
          ),
          isTrue,
        );
        expect(updates, previous + 1);
        await store.load();
        expect(store.lightLook, light);
        expect(store.darkLook, dark);
        expect(store.mode, mode);
        expect(store.lookAt(day), mode == ThemeMode.dark ? dark : light);
        expect(store.lookAt(night), mode == ThemeMode.light ? light : dark);
      }
      expect((await SharedPreferences.getInstance()).getKeys(), {
        'appearance.pair.v2',
      });
    },
  );

  test(
    'Special designs work in both modes without losing the everyday pair',
    () async {
      for (final overlay in SpaceLook.special) {
        expect(
          await store.savePair(
            light: light,
            dark: dark,
            mode: ThemeMode.system,
            season: overlay.season,
          ),
          isTrue,
        );
        await store.load();
        expect(store.lookAt(day), overlay);
        expect(store.lookAt(night), overlay);
        expect(store.modeAt(day), ThemeMode.light);
        expect(store.modeAt(night), ThemeMode.dark);
        expect(store.lightLook, light);
        expect(store.darkLook, dark);
      }
    },
  );

  test('Summer and autumn keep readable colors on light and dark surfaces', () {
    double contrast(Color a, Color b) {
      final x = a.computeLuminance() + .05;
      final y = b.computeLuminance() + .05;
      return x > y ? x / y : y / x;
    }

    final canvases = <Color>{};
    for (final season in [SeasonChoice.summer, SeasonChoice.autumn]) {
      final look = SpaceLook.special.singleWhere((l) => l.season == season);
      for (final brightness in Brightness.values) {
        final theme = OneSpaceTheme.build(
          palette: look.palette,
          brightness: brightness,
          season: season,
        );
        final colors = theme.colorScheme;
        final tokens = theme.extension<OneSpaceVisualTokens>()!;
        canvases.add(tokens.canvas);
        expect(tokens.seasonal, OneSpaceAppearance.seasonAccent(season));
        expect(
          contrast(colors.onSurface, tokens.canvas),
          greaterThanOrEqualTo(4.5),
        );
        expect(
          contrast(colors.onSurfaceVariant, tokens.panel),
          greaterThanOrEqualTo(4.5),
        );
        expect(
          contrast(colors.onPrimary, colors.primary),
          greaterThanOrEqualTo(4.5),
        );
      }
    }
    expect(canvases, hasLength(4));
  });

  test(
    'Automatic dates and private occasions resolve over the active pair',
    () async {
      await store.savePair(
        light: light,
        dark: dark,
        mode: ThemeMode.system,
        season: SeasonChoice.automatic,
      );
      final holiday = DateTime(2026, 12, 25, 21);
      expect(store.lookAt(holiday).id, 'christmas');
      expect(store.modeAt(holiday), ThemeMode.dark);
      store.setPersonalSeason(SeasonChoice.birthday);
      expect(store.lookAt(holiday).id, 'birthday');
      store.setPersonalSeason(null);
      expect(store.lookAt(holiday).id, 'christmas');
      expect(store.lookAt(day), light);
      expect(store.lookAt(night), dark);
      await store.savePair(
        light: light,
        dark: dark,
        mode: ThemeMode.system,
        season: SeasonChoice.off,
      );
      store.setPersonalSeason(SeasonChoice.anniversary);
      expect(store.lookAt(holiday), dark);
    },
  );

  test(
    'Migration retains legacy choices, even non-catalog combinations',
    () async {
      for (final (saved, expectedMode, expectedId) in [
        ('oneSpaceIndigo', ThemeMode.dark, 'indigo'),
        ('lavenderDusk', ThemeMode.dark, 'aurora'),
        ('sage', ThemeMode.dark, 'graphite'),
        ('ocean', ThemeMode.dark, 'midnight'),
        ('rose', ThemeMode.light, 'love'),
        ('porcelain', ThemeMode.light, 'porcelain'),
      ]) {
        SharedPreferences.setMockInitialValues({
          'appearance.palette.v1': saved,
          'appearance.mode.v1': expectedMode == ThemeMode.light
              ? 'dark'
              : 'light',
        });
        await store.load();
        expect(store.mode, expectedMode);
        expect(store.lookAt(day).id, expectedId);
        expect(store.lookAt(night).id, expectedId);
      }
      const legacy = {
        'appearance.palette.v1': 'sageGarden',
        'appearance.background.v1': 'pattern',
        'appearance.mode.v1': 'dark',
        'appearance.season.v1': 'spring',
        'unrelated.pref': 'untouched',
      };
      SharedPreferences.setMockInitialValues(legacy);
      await store.load();
      final custom = store.lightLook;
      expect(custom.id, 'saved');
      expect(custom.palette, OneSpacePalette.sageGarden);
      expect(custom.background, BackgroundStyle.pattern);
      expect(store.modeAt(day), ThemeMode.dark);
      expect(store.lookAt(day).id, 'spring');
      expect(
        await store.savePair(
          light: custom,
          dark: dark,
          mode: ThemeMode.system,
          season: SeasonChoice.off,
        ),
        isTrue,
      );
      await store.load();
      expect(store.lookAt(day), custom);
      expect(store.lookAt(night), dark);
      final prefs = await SharedPreferences.getInstance();
      for (final entry in legacy.entries) {
        expect(prefs.get(entry.key), entry.value);
      }
    },
  );

  test(
    'Swapped slots and seasonal overlays cannot become permanent presets',
    () async {
      for (final (a, b) in [
        (dark, light),
        (light, light),
        (SpaceLook.special.first, dark),
      ]) {
        expect(
          await store.savePair(
            light: a,
            dark: b,
            mode: ThemeMode.light,
            season: SeasonChoice.off,
          ),
          isFalse,
        );
      }
      expect(store.mode, ThemeMode.system);
      expect((await SharedPreferences.getInstance()).getKeys(), isEmpty);
    },
  );

  test(
    'Unreadable pair falls back without destroying the previous selection',
    () async {
      SharedPreferences.setMockInitialValues({
        'appearance.palette.v1': 'oceanTeal',
        'appearance.pair.v2': 'not valid JSON',
      });
      await store.load();
      expect(store.lightLook.id, 'coast');
      expect(store.darkLook, SpaceLook.darkDefault);
      expect(
        (await SharedPreferences.getInstance()).getString('appearance.pair.v2'),
        'not valid JSON',
      );
    },
  );

  test('The screenshot runner selects each palette without replacing the other slot', () async {
    for (final palette in OneSpacePalette.values) {
      final oldDay = store.lightLook, oldNight = store.darkLook;
      await store.setPalette(palette);
      await store.load();
      expect(store.lookAt(day).palette, palette);
      expect(store.lookAt(night).palette, palette);
      if (store.mode == ThemeMode.light) {
        expect(store.darkLook, oldNight);
      } else {
        expect(store.lightLook, oldDay);
      }
    }
  });

  test(
    'A failed write cannot alter settings or leave dirty cache entries',
    () async {
      final original = SharedPreferencesStorePlatform.instance;
      addTearDown(() => SharedPreferencesStorePlatform.instance = original);
      SharedPreferencesStorePlatform.instance = _ReadOnlyStore();
      final result = await store.savePair(
        light: light,
        dark: dark,
        mode: ThemeMode.dark,
        season: SeasonChoice.christmas,
      );
      expect(result, isFalse);
      await store.load();
      expect(store.lightLook, SpaceLook.lightDefault);
      expect(store.darkLook, SpaceLook.darkDefault);
      expect(store.mode, ThemeMode.system);
      expect(store.season, SeasonChoice.off);
      expect((await SharedPreferences.getInstance()).getKeys(), isEmpty);
    },
  );
}
