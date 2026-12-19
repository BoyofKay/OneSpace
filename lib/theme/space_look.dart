import 'package:material_ui/material_ui.dart';

import 'onespace_appearance.dart';

/// One selection controls the illustration and its colors. Brightness belongs
/// to the device preference and never changes when a look is selected.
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

  static const List<SpaceLook> everyday = [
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
      'midnight',
      'After hours',
      'بعد الغروب',
      OneSpacePalette.midnightBlue,
      BackgroundStyle.stars,
    ),
    SpaceLook._(
      'olive',
      'Olive grove',
      'بستان الزيتون',
      OneSpacePalette.sageGarden,
      BackgroundStyle.petals,
    ),
    SpaceLook._(
      'cairo',
      'Old Cairo',
      'القاهرة القديمة',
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
      'aurora',
      'Northern lights',
      'الشفق القطبي',
      OneSpacePalette.lavenderDusk,
      BackgroundStyle.calm,
    ),
    SpaceLook._(
      'indigo',
      'Indigo',
      'النيلي',
      OneSpacePalette.oneSpaceIndigo,
      BackgroundStyle.calm,
    ),
    SpaceLook._(
      'coral',
      'Coral reef',
      'الشعاب المرجانية',
      OneSpacePalette.oneSpace,
      BackgroundStyle.waves,
    ),
    SpaceLook._(
      'graphite',
      'Graphite',
      'الجرافيت',
      OneSpacePalette.monochrome,
      BackgroundStyle.plain,
    ),
    SpaceLook._(
      'linen',
      'Linen',
      'الكتان',
      OneSpacePalette.cleanLight,
      BackgroundStyle.plain,
    ),
  ];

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
  ];

  static SpaceLook get current {
    final appearance = OneSpaceAppearance.instance;
    return from(appearance.palette, appearance.background, appearance.season);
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
