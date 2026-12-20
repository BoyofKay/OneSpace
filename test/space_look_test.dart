import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:onespace/theme/onespace_appearance.dart';
import 'package:onespace/theme/space_look.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final ordinary = DateTime(2026, 12, 19);
  final christmas = DateTime(2026, 12, 25);

  test('Every palette and occasion has a unique bilingual look', () {
    final all = [...SpaceLook.everyday, ...SpaceLook.special];
    expect(all.map((look) => look.id).toSet(), hasLength(all.length));
    expect(
      SpaceLook.everyday.map((look) => look.palette),
      unorderedEquals(OneSpacePalette.values),
    );
    expect(
      SpaceLook.special.map((look) => look.season),
      unorderedEquals(
        SeasonChoice.values.where(
          (s) => s != SeasonChoice.automatic && s != SeasonChoice.off,
        ),
      ),
    );
    for (final look in all) {
      expect(look.label(false), isNotEmpty);
      expect(look.label(true), matches(RegExp('[ء-ي]')));
      expect(
        SpaceLook.from(look.palette, look.background, look.season),
        same(look),
      );
      expect(
        look.resolved(christmas, personal: SeasonChoice.birthday),
        same(look),
      );
    }
    for (final look in SpaceLook.special) {
      expect(look.id, look.season.name);
    }
  });

  test('All four seasons can be pinned independently of the calendar', () {
    for (final (season, en, ar) in [
      (SeasonChoice.winter, 'Winter', 'الشتاء'),
      (SeasonChoice.spring, 'Spring', 'الربيع'),
      (SeasonChoice.summer, 'Summer', 'الصيف'),
      (SeasonChoice.autumn, 'Autumn', 'الخريف'),
    ]) {
      final look = SpaceLook.special.singleWhere((l) => l.season == season);
      expect(look.en, en);
      expect(look.ar, ar);
      expect(look.resolved(christmas), same(look));
    }
    final auto = SpaceLook.automatic(SpaceLook.lightDefault);
    expect(auto.resolved(DateTime(2026, 7, 12)), SpaceLook.lightDefault);
    expect(auto.resolved(DateTime(2026, 10, 12)), SpaceLook.lightDefault);
    expect(auto.resolved(DateTime(2026, 10, 31)).id, 'halloween');
  });

  test(
    'Only neutral artwork and labels are offered for the old warm palette',
    () {
      final labels = [
        for (final look in [...SpaceLook.everyday, ...SpaceLook.special]) ...[
          look.id,
          look.label(false),
          look.label(true),
        ],
        ...OneSpacePalette.values.map(OneSpaceAppearance.paletteName),
        ...BackgroundStyle.values.map(OneSpaceAppearance.backgroundName),
      ];
      expect(
        labels,
        containsAll(['meadow', 'Golden meadow', 'مرج ذهبي', 'Wild grasses']),
      );
      expect(
        labels.join(' '),
        isNot(
          matches(
            RegExp(
              r'cairo|riyadh|arabesque|desert sand|egypt|saudi|القاهرة|الرياض|مصر|السعودية|رمال الصحراء|زخرفة عربية',
              caseSensitive: false,
            ),
          ),
        ),
      );
    },
  );
  test('Loading any legacy combination preserves its exact values', () {
    for (final palette in OneSpacePalette.values) {
      for (final background in BackgroundStyle.values) {
        for (final season in SeasonChoice.values) {
          final look = SpaceLook.from(palette, background, season);
          expect(
            (look.palette, look.background, look.season),
            (palette, background, season),
          );
        }
      }
    }
    final custom = SpaceLook.from(
      OneSpacePalette.sageGarden,
      BackgroundStyle.pattern,
      SeasonChoice.spring,
    );
    expect(custom.id, 'saved');
    expect(custom.resolved(christmas), same(custom));
  });

  test('By date borrows the whole special look then restores the base', () {
    final meadow = SpaceLook.everyday.singleWhere(
      (look) => look.id == 'meadow',
    );
    final auto = SpaceLook.automatic(meadow);
    expect(auto.id, 'auto');
    expect(auto.resolved(ordinary), same(meadow));
    expect(auto.resolved(christmas).id, 'christmas');
    expect(auto.resolved(christmas).palette, OneSpacePalette.sageGarden);
    expect(auto.resolved(christmas).background, BackgroundStyle.petals);
    expect(
      auto.resolved(christmas, personal: SeasonChoice.birthday).id,
      'birthday',
    );
    expect(auto.resolved(DateTime(2026, 12, 28)), same(meadow));
    expect(auto.palette, OneSpacePalette.desertSand);
    expect(auto.background, BackgroundStyle.pattern);
    expect(auto.season, SeasonChoice.automatic);
  });

  test(
    'Automatic retains a custom base and compares by its full selection',
    () {
      final saved = SpaceLook.from(
        OneSpacePalette.oceanTeal,
        BackgroundStyle.hearts,
        SeasonChoice.off,
      );
      final auto = SpaceLook.automatic(saved);
      expect(auto, SpaceLook.automatic(saved));
      expect(auto, isNot(SpaceLook.automatic(SpaceLook.everyday.first)));
      expect(auto.resolved(christmas).id, 'christmas');
      expect(auto.resolved(ordinary), saved);
      expect(auto.resolved(ordinary).id, 'saved');
    },
  );

  test(
    'The saved everyday palette keeps its identity and original preferences',
    () async {
      const prefs = {
        'appearance.palette.v1': 'desertSand',
        'appearance.background.v1': 'pattern',
        'appearance.season.v1': 'automatic',
        'appearance.mode.v1': 'dark',
      };
      SharedPreferences.setMockInitialValues(prefs);
      final store = OneSpaceAppearance.instance;
      await store.load();
      expect(store.season, SeasonChoice.automatic);
      expect(store.lookAt(christmas).id, 'christmas');
      expect(store.lookAt(ordinary).id, 'meadow');
      expect(store.mode, ThemeMode.light);
      expect(store.darkLook.id, 'midnight');
      expect(SpaceLook.current, store.lookAt(DateTime.now()));
      final disk = await SharedPreferences.getInstance();
      expect({
        for (final key in disk.getKeys()) key: disk.getString(key),
      }, prefs);
    },
  );
}
