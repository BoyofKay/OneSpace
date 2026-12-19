import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

enum OneSpacePalette {
  porcelain,
  oneSpaceIndigo,
  midnightBlue,
  monochrome,
  cleanLight,
  softRose,
  oneSpace,
  oceanTeal,
  sageGarden,
  lavenderDusk,
  // Persisted v1 key. The visible design is now Golden meadow.
  desertSand,
}

/// R64: the background pattern behind every screen (seasons override it while active).
enum BackgroundStyle { calm, hearts, stars, waves, pattern, petals, plain }

/// 26 Nov 2026 (global app): Eid, Ramadan and Saudi National Day themes removed; a saved
/// choice of one of them falls back to Automatic when the app loads.
enum SeasonChoice {
  off,
  automatic,
  valentines,
  spring,
  halloween,
  winter,
  birthday,
  anniversary,
  thanksgiving,
  christmas,
  newYear,
}

class OneSpaceAppearance extends ChangeNotifier with WidgetsBindingObserver {
  OneSpaceAppearance._() {
    WidgetsBinding.instance.addObserver(this);
  }
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) notifyListeners();
  }

  static final instance = OneSpaceAppearance._();
  static const _paletteKey = 'appearance.palette.v1';
  static const _modeKey = 'appearance.mode.v1';
  static const _seasonKey = 'appearance.season.v1';
  static const _backgroundKey = 'appearance.background.v1';
  BackgroundStyle background = BackgroundStyle.petals;
  OneSpacePalette palette = OneSpacePalette.porcelain;
  ThemeMode mode = ThemeMode.system;
  SeasonChoice season = SeasonChoice.off;
  bool loaded = false;
  SeasonChoice? personalSeason;
  void setPersonalSeason(SeasonChoice? value) {
    if (personalSeason == value) return;
    personalSeason = value;
    notifyListeners();
  }

  Future<void> load() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final saved = prefs.getString(_paletteKey);
      // Keep old selections valid; never reset sessions or other preferences.
      final migrated = switch (saved) {
        'ocean' || 'indigo' => 'midnightBlue',
        'sage' => 'monochrome',
        'rose' => 'softRose',
        _ => saved,
      };
      palette = _enumOf(
        OneSpacePalette.values,
        migrated,
        OneSpacePalette.porcelain,
      );
      mode = _enumOf(
        ThemeMode.values,
        prefs.getString(_modeKey),
        ThemeMode.system,
      );
      final savedSeason = prefs.getString(_seasonKey);
      // A fresh install stays plain year-round. Existing automatic,
      // seasonal and migrated selections keep their original behavior.
      season = savedSeason == null
          ? SeasonChoice.off
          : _enumOf(SeasonChoice.values, savedSeason, SeasonChoice.automatic);
      background = _enumOf(
        BackgroundStyle.values,
        prefs.getString(_backgroundKey),
        BackgroundStyle.petals,
      );
    } catch (_) {
      /* Default theme must remain available offline. */
    }
    loaded = true;
    notifyListeners();
  }

  T _enumOf<T extends Enum>(List<T> all, String? name, T fallback) {
    for (final value in all) {
      if (value.name == name) return value;
    }
    return fallback;
  }

  static ThemeMode signatureMode(OneSpacePalette p) =>
      p == OneSpacePalette.midnightBlue || p == OneSpacePalette.monochrome
      ? ThemeMode.dark
      : ThemeMode.light;

  /// A preview never writes to disk. Apply emits one rebuild for the entire look.
  Future<bool> saveLook(
    OneSpacePalette p,
    ThemeMode m,
    BackgroundStyle b,
    SeasonChoice s,
  ) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final next = {
        _paletteKey: p.name,
        _modeKey: m.name,
        _backgroundKey: b.name,
        _seasonKey: s.name,
      };
      final old = {for (final key in next.keys) key: prefs.getString(key)};
      try {
        for (final e in next.entries) {
          if (!await prefs.setString(e.key, e.value)) {
            throw StateError('preferences');
          }
        }
      } catch (_) {
        for (final e in old.entries) {
          if (e.value == null) {
            await prefs.remove(e.key);
          } else {
            await prefs.setString(e.key, e.value!);
          }
        }
        return false;
      }
      palette = p;
      mode = m;
      background = b;
      season = s;
      notifyListeners();
      return true;
    } catch (_) {
      return false;
    }
  }

  Future<void> setPalette(OneSpacePalette value) async {
    palette = value;
    // A named concept should initially look like its preview; brightness can
    // still be overridden independently afterward, including Follow Phone.
    mode = signatureMode(value);
    notifyListeners();
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_paletteKey, value.name);
      await prefs.setString(_modeKey, mode.name);
    } catch (_) {}
  }

  Future<void> setMode(ThemeMode value) async {
    mode = value;
    notifyListeners();
    try {
      (await SharedPreferences.getInstance()).setString(_modeKey, value.name);
    } catch (_) {}
  }

  Future<void> setBackground(BackgroundStyle value) async {
    background = value;
    notifyListeners();
    try {
      (await SharedPreferences.getInstance()).setString(
        _backgroundKey,
        value.name,
      );
    } catch (_) {}
  }

  static String backgroundName(BackgroundStyle value) => switch (value) {
    BackgroundStyle.calm => 'Calm circles',
    BackgroundStyle.hearts => 'Little hearts',
    BackgroundStyle.stars => 'Starry night',
    BackgroundStyle.waves => 'Soft waves',
    BackgroundStyle.pattern => 'Wild grasses',
    BackgroundStyle.petals => 'Watercolor leaves',
    BackgroundStyle.plain => 'Plain',
  };
  Future<void> setSeason(SeasonChoice value) async {
    season = value;
    notifyListeners();
    try {
      (await SharedPreferences.getInstance()).setString(_seasonKey, value.name);
    } catch (_) {}
  }

  static String paletteName(OneSpacePalette value) => switch (value) {
    OneSpacePalette.porcelain => 'Porcelain',
    OneSpacePalette.oneSpaceIndigo => 'OneSpace Indigo',
    OneSpacePalette.midnightBlue => 'Midnight Blue',
    OneSpacePalette.monochrome => 'Monochrome',
    OneSpacePalette.cleanLight => 'Clean Light',
    OneSpacePalette.softRose => 'Soft Rose',
    OneSpacePalette.oneSpace => 'OneSpace Coral & Teal',
    OneSpacePalette.oceanTeal => 'Ocean Teal',
    OneSpacePalette.sageGarden => 'Sage Garden',
    OneSpacePalette.lavenderDusk => 'Lavender Dusk',
    OneSpacePalette.desertSand => 'Golden meadow',
  };
  static Color paletteSeed(OneSpacePalette value) => switch (value) {
    OneSpacePalette.porcelain => const Color(0xFF783853),
    OneSpacePalette.oneSpaceIndigo => const Color(0xFF5D50BE),
    OneSpacePalette.midnightBlue => const Color(0xFF4A80D8),
    OneSpacePalette.monochrome => const Color(0xFF62646B),
    OneSpacePalette.cleanLight => const Color(0xFF3768BA),
    OneSpacePalette.softRose => const Color(0xFFBA688B),
    OneSpacePalette.oneSpace => const Color(0xFFE8745A),
    OneSpacePalette.oceanTeal => const Color(0xFF1F6E78),
    OneSpacePalette.sageGarden => const Color(0xFF5E8C61),
    OneSpacePalette.lavenderDusk => const Color(0xFF8A6FC2),
    OneSpacePalette.desertSand => const Color(0xFFAB7023),
  };

  /// Background and card colours per palette (light, dark).
  static (Color, Color) paletteCanvas(OneSpacePalette p, bool dark) =>
      switch (p) {
        OneSpacePalette.porcelain =>
          dark
              ? (const Color(0xFF1D151B), const Color(0xFF30232A))
              : (const Color(0xFFFCF9F6), const Color(0xFFFFFDFC)),
        OneSpacePalette.oneSpaceIndigo =>
          dark
              ? (const Color(0xFF101329), const Color(0xFF1C2039))
              : (const Color(0xFFF7F6F2), Colors.white),
        OneSpacePalette.midnightBlue =>
          dark
              ? (const Color(0xFF080F20), const Color(0xFF16213B))
              : (const Color(0xFFEDF3FC), Colors.white),
        OneSpacePalette.monochrome =>
          dark
              ? (const Color(0xFF0D0E10), const Color(0xFF1F2024))
              : (const Color(0xFFF4F4F4), Colors.white),
        OneSpacePalette.cleanLight =>
          dark
              ? (const Color(0xFF111827), const Color(0xFF1C2638))
              : (const Color(0xFFF6F8FC), Colors.white),
        OneSpacePalette.softRose =>
          dark
              ? (const Color(0xFF211820), const Color(0xFF342431))
              : (const Color(0xFFFFF6FA), Colors.white),
        OneSpacePalette.oneSpace =>
          dark
              ? (const Color(0xFF1E1715), const Color(0xFF2E2320))
              : (const Color(0xFFFBF8F1), Colors.white),
        OneSpacePalette.oceanTeal =>
          dark
              ? (const Color(0xFF0B1D20), const Color(0xFF15302F))
              : (const Color(0xFFEEF7F7), Colors.white),
        OneSpacePalette.sageGarden =>
          dark
              ? (const Color(0xFF121A14), const Color(0xFF1F2B21))
              : (const Color(0xFFF3F7F1), Colors.white),
        OneSpacePalette.lavenderDusk =>
          dark
              ? (const Color(0xFF17131F), const Color(0xFF272035))
              : (const Color(0xFFF6F3FC), Colors.white),
        OneSpacePalette.desertSand =>
          dark
              ? (const Color(0xFF191A13), const Color(0xFF292A20))
              : (const Color(0xFFFCF8EC), const Color(0xFFFFFEF9)),
      };
  static String seasonName(SeasonChoice value) => switch (value) {
    SeasonChoice.off => 'Off',
    SeasonChoice.automatic => 'Automatic — by date',
    SeasonChoice.valentines => "Valentine's",
    SeasonChoice.spring => 'Spring',
    SeasonChoice.halloween => 'Halloween',
    SeasonChoice.winter => 'Winter celebrations',
    SeasonChoice.birthday => 'Birthday celebration',
    SeasonChoice.anniversary => 'Anniversary',
    SeasonChoice.thanksgiving => 'Thanksgiving',
    SeasonChoice.christmas => 'Christmas',
    SeasonChoice.newYear => 'New Year',
  };
  static SeasonChoice effectiveSeason(
    SeasonChoice setting,
    DateTime date, {
    SeasonChoice? personal,
  }) {
    if (setting != SeasonChoice.automatic) return setting;
    if (personal != null) return personal;
    // Seasonal styling is decorative, not a statement of a public holiday.
    if (date.month == 2 && date.day >= 10 && date.day <= 15) {
      return SeasonChoice.valentines;
    }
    if (date.month == 10 && date.day >= 25) return SeasonChoice.halloween;
    if (date.month == 12 && date.day >= 29 ||
        date.month == 1 && date.day <= 3) {
      return SeasonChoice.newYear;
    }
    if (date.month == 12 && date.day >= 23 && date.day <= 27) {
      return SeasonChoice.christmas;
    }
    if (date.month == 11) {
      final first = DateTime(date.year, 11, 1).weekday;
      final fourthThursday = 1 + (DateTime.thursday - first + 7) % 7 + 21;
      if (date.day >= fourthThursday - 1 && date.day <= fourthThursday + 1) {
        return SeasonChoice.thanksgiving;
      }
    }
    if (date.month >= 3 && date.month <= 5) return SeasonChoice.spring;
    return SeasonChoice.off;
  }

  static Color? seasonAccent(SeasonChoice choice) => switch (choice) {
    SeasonChoice.valentines => const Color(0xFFBE4A76),
    SeasonChoice.spring => const Color(0xFF4F9A74),
    SeasonChoice.halloween => const Color(0xFFBD7134),
    SeasonChoice.winter => const Color(0xFF567BA6),
    SeasonChoice.birthday => const Color(0xFF9A54BE),
    SeasonChoice.anniversary => const Color(0xFFB84677),
    SeasonChoice.thanksgiving => const Color(0xFFB4783F),
    SeasonChoice.christmas => const Color(0xFF2D8659),
    SeasonChoice.newYear => const Color(0xFFAD8E46),
    _ => null,
  };
}

/// Visual tokens stay semantic so the entire component tree can adapt.
class OneSpaceVisualTokens extends ThemeExtension<OneSpaceVisualTokens> {
  const OneSpaceVisualTokens({
    required this.canvas,
    required this.panel,
    required this.raisedPanel,
    required this.edge,
    required this.highlight,
    required this.seasonal,
    required this.motifColor,
    required this.heroStart,
    required this.heroEnd,
  });
  final Color canvas,
      panel,
      raisedPanel,
      edge,
      highlight,
      seasonal,
      motifColor,
      heroStart,
      heroEnd;
  @override
  OneSpaceVisualTokens copyWith({
    Color? canvas,
    Color? panel,
    Color? raisedPanel,
    Color? edge,
    Color? highlight,
    Color? seasonal,
    Color? motifColor,
    Color? heroStart,
    Color? heroEnd,
  }) => OneSpaceVisualTokens(
    canvas: canvas ?? this.canvas,
    panel: panel ?? this.panel,
    raisedPanel: raisedPanel ?? this.raisedPanel,
    edge: edge ?? this.edge,
    highlight: highlight ?? this.highlight,
    seasonal: seasonal ?? this.seasonal,
    motifColor: motifColor ?? this.motifColor,
    heroStart: heroStart ?? this.heroStart,
    heroEnd: heroEnd ?? this.heroEnd,
  );
  @override
  OneSpaceVisualTokens lerp(
    covariant ThemeExtension<OneSpaceVisualTokens>? other,
    double t,
  ) {
    if (other is! OneSpaceVisualTokens) return this;
    Color mix(Color a, Color b) => Color.lerp(a, b, t) ?? a;
    return OneSpaceVisualTokens(
      canvas: mix(canvas, other.canvas),
      panel: mix(panel, other.panel),
      raisedPanel: mix(raisedPanel, other.raisedPanel),
      edge: mix(edge, other.edge),
      highlight: mix(highlight, other.highlight),
      seasonal: mix(seasonal, other.seasonal),
      motifColor: mix(motifColor, other.motifColor),
      heroStart: mix(heroStart, other.heroStart),
      heroEnd: mix(heroEnd, other.heroEnd),
    );
  }
}

class OneSpaceTheme {
  const OneSpaceTheme._();
  static ThemeData build({
    required OneSpacePalette palette,
    required Brightness brightness,
    SeasonChoice season = SeasonChoice.off,
  }) {
    final dark = brightness == Brightness.dark;
    final seed = OneSpaceAppearance.paletteSeed(palette);
    final holiday = OneSpaceAppearance.seasonAccent(season);
    // Seasonal color is an entire scheme-level overlay, not just a Today card.
    final accent = holiday == null ? seed : Color.lerp(seed, holiday, .65)!;
    final generated = ColorScheme.fromSeed(
      seedColor: accent,
      brightness: brightness,
    );
    final (bg, surface) = OneSpaceAppearance.paletteCanvas(palette, dark);
    // Keep all named palettes and seasonal overlays independent. These
    // semantic pairs are the brand defaults, including their dark variants.
    final porcelain = palette == OneSpacePalette.porcelain;
    final scheme = porcelain && holiday == null
        ? generated.copyWith(
            primary: dark ? const Color(0xffffbad3) : seed,
            onPrimary: dark ? const Color(0xff42132a) : Colors.white,
            primaryContainer: dark
                ? const Color(0xff592740)
                : const Color(0xfff6e2e9),
            onPrimaryContainer: dark
                ? const Color(0xffffebf3)
                : const Color(0xff57132f),
            surface: surface,
            onSurface: dark ? const Color(0xfffff4ed) : const Color(0xff2b101d),
            onSurfaceVariant: dark
                ? const Color(0xffddc7cd)
                : const Color(0xff654f58),
            outlineVariant: dark
                ? const Color(0xff5d4650)
                : const Color(0xffe6d8d5),
            secondary: dark ? const Color(0xffbad8cd) : const Color(0xff385f52),
            onSecondary: dark ? const Color(0xff132e26) : Colors.white,
          )
        : palette == OneSpacePalette.oneSpaceIndigo && holiday == null
        ? generated.copyWith(
            primary: dark ? const Color(0xFFC3BFFF) : seed,
            onPrimary: dark ? const Color(0xFF201A67) : Colors.white,
            primaryContainer: dark
                ? const Color(0xFF353469)
                : const Color(0xFFEAE8FF),
            onPrimaryContainer: dark
                ? const Color(0xFFF0EEFF)
                : const Color(0xFF332B90),
            secondary: dark ? const Color(0xFF9DD6BD) : const Color(0xFF286650),
            onSecondary: dark ? const Color(0xFF073728) : Colors.white,
            tertiary: dark ? const Color(0xFFFFB2C6) : const Color(0xFF9F375F),
            onTertiary: dark ? const Color(0xFF53132C) : Colors.white,
            surface: surface,
            onSurface: dark ? const Color(0xFFF3F1FF) : const Color(0xFF25254B),
            onSurfaceVariant: dark
                ? const Color(0xFFC4C4DE)
                : const Color(0xFF545972),
            outlineVariant: dark
                ? const Color(0xFF414661)
                : const Color(0xFFDFDEEA),
          )
        : generated;
    final border = dark
        ? Colors.white.withValues(alpha: .13)
        : scheme.outlineVariant.withValues(alpha: .75);
    final card = holiday == null
        ? surface
        : Color.alphaBlend(
            holiday.withValues(alpha: dark ? .15 : .065),
            surface,
          );
    final accentText = scheme.onSurface;
    final tokens = OneSpaceVisualTokens(
      canvas: bg,
      panel: card,
      raisedPanel: surface,
      edge: border,
      highlight: accent,
      seasonal: holiday ?? seed,
      motifColor: (holiday ?? seed).withValues(alpha: dark ? .18 : .11),
      heroStart: Color.alphaBlend(
        accent.withValues(alpha: dark ? .30 : .15),
        surface,
      ),
      heroEnd: Color.alphaBlend(seed.withValues(alpha: dark ? .10 : .045), bg),
    );
    final radius = BorderRadius.circular(23);
    final field = Color.alphaBlend(
      scheme.primary.withValues(alpha: dark ? .103 : .065),
      card,
    );
    final fieldShape = OutlineInputBorder(
      borderRadius: BorderRadius.circular(19),
      borderSide: BorderSide.none,
    );
    return ThemeData(
      useMaterial3: true,
      fontFamilyFallback: const ["OneSpaceArabic"],
      brightness: brightness,
      colorScheme: scheme,
      extensions: [tokens],
      // Plain has no painter. Explicit patterns remain visible through routes.
      scaffoldBackgroundColor: Colors.transparent,
      splashFactory: InkRipple.splashFactory,
      appBarTheme: AppBarTheme(
        backgroundColor: Color.alphaBlend(
          accent.withValues(alpha: holiday == null ? 0 : .09),
          bg,
        ),
        foregroundColor: accentText,
        elevation: 0,
        scrolledUnderElevation: 0,
        centerTitle: false,
        titleTextStyle: TextStyle(
          fontFamily: "Editorial",
          fontFamilyFallback: const ["OneSpaceArabic"],
          fontSize: 22,
          fontWeight: FontWeight.w800,
          letterSpacing: -.3,
          color: accentText,
        ),
      ),
      cardTheme: CardThemeData(
        color: Color.alphaBlend(
          scheme.primary.withValues(alpha: dark ? .11 : .048),
          card,
        ).withValues(alpha: .72),
        surfaceTintColor: Colors.transparent,
        shadowColor: const Color(0x2425254B),
        elevation: 0,
        margin: const EdgeInsets.symmetric(vertical: 6),
        shape: RoundedRectangleBorder(borderRadius: radius),
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: card,
        titleTextStyle: TextStyle(
          fontFamily: "Editorial",
          fontFamilyFallback: const ["OneSpaceArabic"],
          fontWeight: FontWeight.bold,
          fontSize: 23,
          color: scheme.onSurface,
        ),
        surfaceTintColor: Colors.transparent,
        elevation: 6,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(31),
          side: BorderSide(color: border),
        ),
      ),
      bottomSheetTheme: BottomSheetThemeData(
        backgroundColor: card,
        modalBackgroundColor: card,
        dragHandleColor: scheme.primary.withValues(alpha: .28),
        dragHandleSize: const Size(44, 5),
        surfaceTintColor: Colors.transparent,
        clipBehavior: Clip.antiAlias,
        showDragHandle: true,
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(32)),
        ),
      ),
      snackBarTheme: SnackBarThemeData(
        backgroundColor: scheme.inverseSurface,
        contentTextStyle: TextStyle(
          color: scheme.onInverseSurface,
          fontWeight: FontWeight.w600,
        ),
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      ),
      popupMenuTheme: PopupMenuThemeData(
        color: card,
        elevation: 7,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(18),
          side: BorderSide(color: border),
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: field,
        hintStyle: TextStyle(
          color: scheme.onSurfaceVariant.withValues(alpha: .86),
        ),
        labelStyle: TextStyle(
          color: scheme.onSurfaceVariant,
          fontWeight: FontWeight.w500,
        ),
        focusColor: scheme.primaryContainer,
        suffixIconColor: scheme.onSurfaceVariant,
        floatingLabelStyle: TextStyle(
          color: scheme.primary,
          fontWeight: FontWeight.w600,
        ),
        prefixIconColor: scheme.primary,
        errorMaxLines: 4,
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 17,
          vertical: 15,
        ),
        border: fieldShape,
        enabledBorder: fieldShape,
        focusedBorder: fieldShape.copyWith(
          borderSide: BorderSide(color: scheme.primary, width: 1.7),
        ),
        errorBorder: fieldShape.copyWith(
          borderSide: BorderSide(color: scheme.error),
        ),
        focusedErrorBorder: fieldShape.copyWith(
          borderSide: BorderSide(color: scheme.error, width: 1.7),
        ),
      ),
      datePickerTheme: DatePickerThemeData(
        backgroundColor: card,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(30)),
        headerBackgroundColor: scheme.primaryContainer,
        headerForegroundColor: scheme.onPrimaryContainer,
      ),
      timePickerTheme: TimePickerThemeData(
        backgroundColor: card,
        hourMinuteShape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(20),
        ),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(30)),
      ),
      progressIndicatorTheme: ProgressIndicatorThemeData(
        color: scheme.primary,
        linearTrackColor: scheme.primaryContainer,
        linearMinHeight: 4,
      ),
      navigationBarTheme: NavigationBarThemeData(
        height: 76,
        backgroundColor: card,
        elevation: 0,
        indicatorColor: scheme.primaryContainer,
        labelBehavior: NavigationDestinationLabelBehavior.alwaysShow,
      ),
      navigationRailTheme: NavigationRailThemeData(
        backgroundColor: card,
        indicatorColor: scheme.primaryContainer,
        selectedIconTheme: IconThemeData(color: scheme.onPrimaryContainer),
      ),
      floatingActionButtonTheme: FloatingActionButtonThemeData(
        backgroundColor: scheme.primary,
        foregroundColor: scheme.onPrimary,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(19)),
        elevation: 0,
      ),
      chipTheme: ChipThemeData(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(15)),
        backgroundColor: scheme.primaryContainer.withValues(alpha: .45),
        side: BorderSide.none,
        selectedColor: scheme.primaryContainer,
        checkmarkColor: scheme.onPrimaryContainer,
        secondarySelectedColor: scheme.secondaryContainer,
        labelStyle: TextStyle(
          color: scheme.onSurface,
          fontWeight: FontWeight.w600,
        ),
      ),
      listTileTheme: ListTileThemeData(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        iconColor: scheme.primary,
        contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 3),
      ),
      dividerTheme: DividerThemeData(color: border, thickness: 1, space: 1),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 15),
          shape: const StadiumBorder(),
          textStyle: const TextStyle(
            fontSize: 15,
            fontWeight: FontWeight.w600,
            fontFamilyFallback: ["OneSpaceArabic"],
          ),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          side: BorderSide.none,
          backgroundColor: scheme.primaryContainer.withValues(alpha: .48),
          foregroundColor: scheme.onPrimaryContainer,
          padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
          shape: const StadiumBorder(),
          textStyle: const TextStyle(
            fontSize: 15,
            fontWeight: FontWeight.w600,
            fontFamilyFallback: ["OneSpaceArabic"],
          ),
        ),
      ),
      textTheme: ThemeData(brightness: brightness).textTheme
          .apply(
            bodyColor: accentText,
            displayColor: accentText,
            fontFamilyFallback: const ["OneSpaceArabic"],
          )
          .copyWith(
            headlineLarge: TextStyle(
              fontFamily: "Editorial",
              fontFamilyFallback: const ["OneSpaceArabic"],
              fontWeight: FontWeight.w700,
              fontSize: 40,
              height: 1.16,
              letterSpacing: -1,
              color: accentText,
            ),
            titleLarge: TextStyle(
              fontFamily: "Editorial",
              fontFamilyFallback: const ["OneSpaceArabic"],
              fontWeight: FontWeight.w700,
              fontSize: 22,
              height: 1.25,
              color: accentText,
            ),
            headlineMedium: TextStyle(
              fontFamily: "Editorial",
              fontFamilyFallback: const ["OneSpaceArabic"],
              color: accentText,
              fontSize: 32,
              letterSpacing: -.75,
              height: 1.25,
              fontWeight: FontWeight.w800,
            ),
            headlineSmall: TextStyle(
              fontFamily: "Editorial",
              fontFamilyFallback: const ["OneSpaceArabic"],
              color: accentText,
              fontSize: 23,
              height: 1.3,
              fontWeight: FontWeight.w700,
            ),
            titleMedium: TextStyle(
              color: accentText,
              fontSize: 17,
              height: 1.35,
              fontWeight: FontWeight.w700,
            ),
            titleSmall: TextStyle(
              color: accentText,
              fontSize: 15,
              height: 1.4,
              fontWeight: FontWeight.w600,
            ),
          ),
      visualDensity: VisualDensity.standard,
    );
  }
}
