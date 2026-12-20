import 'package:material_ui/material_ui.dart';

import 'onespace_appearance.dart';

/// Each everyday illustration has one brightness. Special occasions can
/// cover either preset without replacing the saved daytime or evening look.
@immutable
class SpaceLook {
  const SpaceLook._(
    this.id,
    this.en,
    this.ar,
    this.palette,
    this.background, [
    this.season = SeasonChoice.off,
  ]);

  final String id;
  final String en;
  final String ar;
  final OneSpacePalette palette;
  final BackgroundStyle background;
  final SeasonChoice season;

  String label(bool arabic) => arabic ? ar : en;

  static const lightDefault = SpaceLook._(
    'daybreak',
    'Daybreak Blue',
    'أزرق الفجر',
    OneSpacePalette.skyBlue,
    BackgroundStyle.waves,
  );

  static const darkDefault = SpaceLook._(
    'midnight',
    'Midnight Blue',
    'الأزرق الليلي',
    OneSpacePalette.midnightBlue,
    BackgroundStyle.stars,
  );

  static const List<SpaceLook> lightChoices = [
    lightDefault,
    SpaceLook._(
      'porcelain',
      'Porcelain',
      'خزف',
      OneSpacePalette.porcelain,
      BackgroundStyle.petals,
    ),
    SpaceLook._(
      'coast',
      'Coastline',
      'شاطئ البحر',
      OneSpacePalette.oceanTeal,
      BackgroundStyle.waves,
    ),
    SpaceLook._(
      'olive',
      'Olive grove',
      'بستان الزيتون',
      OneSpacePalette.sageGarden,
      BackgroundStyle.petals,
    ),
    SpaceLook._(
      'meadow',
      'Golden meadow',
      'مرج ذهبي',
      OneSpacePalette.desertSand,
      BackgroundStyle.pattern,
    ),
    SpaceLook._(
      'love',
      'Love notes',
      'رسائل حب',
      OneSpacePalette.softRose,
      BackgroundStyle.hearts,
    ),
    SpaceLook._(
      'coral',
      'Coral reef',
      'الشعاب المرجانية',
      OneSpacePalette.oneSpace,
      BackgroundStyle.waves,
    ),
    SpaceLook._(
      'linen',
      'Linen',
      'الكتان',
      OneSpacePalette.cleanLight,
      BackgroundStyle.plain,
    ),
  ];

  static const List<SpaceLook> darkChoices = [
    darkDefault,
    SpaceLook._(
      'graphite',
      'Graphite',
      'الجرافيت',
      OneSpacePalette.monochrome,
      BackgroundStyle.plain,
    ),
    SpaceLook._(
      'indigo',
      'Indigo',
      'النيلي',
      OneSpacePalette.oneSpaceIndigo,
      BackgroundStyle.calm,
    ),
    SpaceLook._(
      'aurora',
      'Northern lights',
      'الشفق القطبي',
      OneSpacePalette.lavenderDusk,
      BackgroundStyle.calm,
    ),
  ];

  static const List<SpaceLook> everyday = [...lightChoices, ...darkChoices];

  static const List<SpaceLook> special = [
    SpaceLook._(
      'winter',
      'Winter',
      'الشتاء',
      OneSpacePalette.midnightBlue,
      BackgroundStyle.stars,
      SeasonChoice.winter,
    ),
    SpaceLook._(
      'spring',
      'Spring',
      'الربيع',
      OneSpacePalette.sageGarden,
      BackgroundStyle.petals,
      SeasonChoice.spring,
    ),
    SpaceLook._(
      'valentines',
      'Valentine’s Day',
      'عيد الحب',
      OneSpacePalette.softRose,
      BackgroundStyle.hearts,
      SeasonChoice.valentines,
    ),
    SpaceLook._(
      'birthday',
      'Birthday',
      'عيد الميلاد',
      OneSpacePalette.oneSpace,
      BackgroundStyle.waves,
      SeasonChoice.birthday,
    ),
    SpaceLook._(
      'anniversary',
      'Anniversary',
      'ذكرى سنوية',
      OneSpacePalette.desertSand,
      BackgroundStyle.pattern,
      SeasonChoice.anniversary,
    ),
    SpaceLook._(
      'halloween',
      'Halloween',
      'الهالوين',
      OneSpacePalette.lavenderDusk,
      BackgroundStyle.calm,
      SeasonChoice.halloween,
    ),
    SpaceLook._(
      'thanksgiving',
      'Thanksgiving',
      'عيد الشكر',
      OneSpacePalette.desertSand,
      BackgroundStyle.pattern,
      SeasonChoice.thanksgiving,
    ),
    SpaceLook._(
      'christmas',
      'Christmas',
      'الكريسماس',
      OneSpacePalette.sageGarden,
      BackgroundStyle.petals,
      SeasonChoice.christmas,
    ),
    SpaceLook._(
      'newYear',
      'New Year',
      'رأس السنة',
      OneSpacePalette.oneSpaceIndigo,
      BackgroundStyle.stars,
      SeasonChoice.newYear,
    ),
    SpaceLook._(
      'summer',
      'Summer',
      'الصيف',
      OneSpacePalette.oceanTeal,
      BackgroundStyle.waves,
      SeasonChoice.summer,
    ),
    SpaceLook._(
      'autumn',
      'Autumn',
      'الخريف',
      OneSpacePalette.oneSpace,
      BackgroundStyle.petals,
      SeasonChoice.autumn,
    ),
  ];

  static SpaceLook get current =>
      OneSpaceAppearance.instance.lookAt(DateTime.now());

  /// The automatic switch uses local wall time, regardless of the device's
  /// brightness setting. Fixed choices never change with the clock.
  static ThemeMode modeAt(ThemeMode mode, DateTime local) {
    if (mode != ThemeMode.system) return mode;
    final hour = local.toLocal().hour;
    return hour >= 6 && hour < 18 ? ThemeMode.light : ThemeMode.dark;
  }

  /// Used by the live app and by the uncommitted preview. Seasons follow the
  /// active brightness and never replace either everyday preference.
  static SpaceLook resolvePair({
    required SpaceLook light,
    required SpaceLook dark,
    required ThemeMode mode,
    required SeasonChoice season,
    required DateTime date,
    SeasonChoice? personal,
  }) {
    final local = date.toLocal();
    final effective = OneSpaceAppearance.effectiveSeason(
      season,
      local,
      personal: personal,
    );
    for (final look in special) {
      if (look.season == effective) return look;
    }
    return modeAt(mode, local) == ThemeMode.dark ? dark : light;
  }

  /// Preserve the exact preference tuple, including combinations chosen in
  /// earlier versions that no longer appear in the gallery.
  static SpaceLook from(
    OneSpacePalette palette,
    BackgroundStyle background,
    SeasonChoice season,
  ) {
    if (season == SeasonChoice.automatic) {
      return SpaceLook._(
        'auto',
        'By date',
        'حسب التاريخ',
        palette,
        background,
        season,
      );
    }
    for (final look in season == SeasonChoice.off ? everyday : special) {
      if (look.palette == palette &&
          look.background == background &&
          look.season == season) {
        return look;
      }
    }
    return SpaceLook._(
      'saved',
      'Saved look',
      'المظهر المحفوظ',
      palette,
      background,
      season,
    );
  }

  factory SpaceLook.automatic(SpaceLook base) =>
      from(base.palette, base.background, SeasonChoice.automatic);

  /// Resolve only for drawing. Saving the selection keeps the everyday
  /// palette and background to return to when the celebration ends.
  SpaceLook resolved(DateTime date, {SeasonChoice? personal}) {
    if (season != SeasonChoice.automatic) return this;
    final effective = OneSpaceAppearance.effectiveSeason(
      season,
      date,
      personal: personal,
    );
    for (final look in special) {
      if (look.season == effective) return look;
    }
    return from(palette, background, SeasonChoice.off);
  }

  @override
  bool operator ==(Object other) =>
      other is SpaceLook &&
      palette == other.palette &&
      background == other.background &&
      season == other.season;

  @override
  int get hashCode => Object.hash(palette, background, season);
}
