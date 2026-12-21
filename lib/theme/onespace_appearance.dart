import 'dart:convert';

import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'space_look.dart';
import 'space_design.dart';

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
  skyBlue,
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
  summer,
  autumn,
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
  static const _pairKey = 'appearance.pair.v2';

  SpaceLook _light = SpaceLook.lightDefault;
  SpaceLook _dark = SpaceLook.darkDefault;
  ThemeMode _mode = ThemeMode.system;
  SeasonChoice _season = SeasonChoice.off;
  bool _illustrated = true;
  bool get illustrated => _illustrated;
  bool _saving = false;
  bool loaded = false;
  SeasonChoice? personalSeason;

  SpaceLook get lightLook => _light;
  SpaceLook get darkLook => _dark;
  ThemeMode get mode => _mode;
  SeasonChoice get season => _season;

  ThemeMode modeAt(DateTime date) => SpaceLook.modeAt(_mode, date);

  SpaceLook lookAt(DateTime date) => SpaceLook.resolvePair(
    light: _light,
    dark: _dark,
    mode: _mode,
    season: _season,
    date: date,
    personal: personalSeason,
  );

  void refreshClock() => notifyListeners();

  void setPersonalSeason(SeasonChoice? value) {
    if (personalSeason == value) return;
    personalSeason = value;
    notifyListeners();
  }

  static T? _enumOf<T extends Enum>(List<T> all, Object? name) {
    for (final value in all) {
      if (value.name == name) return value;
    }
    return null;
  }

  static ThemeMode signatureMode(OneSpacePalette palette) =>
      SpaceLook.darkChoices.any((look) => look.palette == palette)
      ? ThemeMode.dark
      : ThemeMode.light;

  static SpaceLook _base(OneSpacePalette palette, Object? background) {
    final named = SpaceLook.everyday.firstWhere(
      (look) => look.palette == palette,
    );
    final paper = _enumOf(BackgroundStyle.values, background);
    return paper == null || paper == named.background
        ? named
        : SpaceLook.from(palette, paper, SeasonChoice.off);
  }

  // Read old selections into the correct family in memory. Keep v1 untouched
  // so upgrades, opening the preview and cancelling never rewrite user data.
  void _readLegacy(SharedPreferences prefs) {
    final saved = prefs.get(_paletteKey);
    final migrated = switch (saved) {
      'ocean' || 'indigo' => 'midnightBlue',
      'sage' => 'monochrome',
      'rose' => 'softRose',
      _ => saved,
    };
    final palette = _enumOf(OneSpacePalette.values, migrated);
    final savedSeason = prefs.get(_seasonKey);
    _season = savedSeason == null
        ? SeasonChoice.off
        : _enumOf(SeasonChoice.values, savedSeason) ?? SeasonChoice.automatic;
    _mode = _enumOf(ThemeMode.values, prefs.get(_modeKey)) ?? ThemeMode.system;
    _light = SpaceLook.lightDefault;
    _dark = SpaceLook.darkDefault;
    if (palette == null) return;
    final base = _base(palette, prefs.get(_backgroundKey));
    final family = signatureMode(palette);
    if (family == ThemeMode.dark) {
      _dark = base;
    } else {
      _light = base;
    }
    // Prior versions allowed every combination. A fixed everyday selection
    // stays recognizable in its own family. Explicit holidays support both.
    if (_mode != ThemeMode.system &&
        (_season == SeasonChoice.off || _season == SeasonChoice.automatic)) {
      _mode = family;
    }
  }

  static SpaceLook _readSlot(
    Map<String, dynamic> pair,
    String slot,
    SpaceLook fallback,
  ) {
    final palette = _enumOf(OneSpacePalette.values, pair['${slot}Palette']);
    if (palette == null ||
        signatureMode(palette) != signatureMode(fallback.palette)) {
      return fallback;
    }
    return _base(palette, pair['${slot}Background']);
  }

  Future<void> load() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      _readLegacy(prefs);
      _illustrated = true;
      final raw = prefs.get(_pairKey);
      if (raw is String) {
        final pair = jsonDecode(raw);
        if (pair is Map<String, dynamic>) {
          _illustrated = pair['illustrated'] != false;
          _light = _readSlot(pair, 'light', _light);
          _dark = _readSlot(pair, 'dark', _dark);
          _mode = _enumOf(ThemeMode.values, pair['mode']) ?? _mode;
          _season = _enumOf(SeasonChoice.values, pair['season']) ?? _season;
        }
      }
    } catch (_) {
      // Remain usable offline or when the last preference is unreadable.
    }
    loaded = true;
    notifyListeners();
  }

  /// A single record prevents a partial save from mixing a new mode with old
  /// colors. Publish one update only after the platform accepts the write.
  Future<bool> savePair({
    required SpaceLook light,
    required SpaceLook dark,
    required ThemeMode mode,
    required SeasonChoice season,
    bool? illustrated,
  }) async {
    if (_saving ||
        light.season != SeasonChoice.off ||
        dark.season != SeasonChoice.off ||
        signatureMode(light.palette) != ThemeMode.light ||
        signatureMode(dark.palette) != ThemeMode.dark) {
      return false;
    }
    _saving = true;
    try {
      final prefs = await SharedPreferences.getInstance();
      final encoded = jsonEncode({
        'lightPalette': light.palette.name,
        'lightBackground': light.background.name,
        'darkPalette': dark.palette.name,
        'darkBackground': dark.background.name,
        'mode': mode.name,
        'season': season.name,
        'illustrated': illustrated ?? _illustrated,
      });
      try {
        if (!await prefs.setString(_pairKey, encoded)) {
          throw StateError('Appearance could not be saved');
        }
      } catch (_) {
        // SharedPreferences updates its cache before the platform responds.
        await prefs.reload();
        return false;
      }
      _light = light;
      _dark = dark;
      _mode = mode;
      _illustrated = illustrated ?? _illustrated;
      _season = season;
      notifyListeners();
      return true;
    } catch (_) {
      return false;
    } finally {
      _saving = false;
    }
  }

  /// The screenshot runner selects a single theme by palette. Route that
  /// selection through the same validation and storage as the paired editor.
  Future<void> setPalette(OneSpacePalette value) async {
    final selected = _base(value, null);
    final brightness = signatureMode(value);
    await savePair(
      light: brightness == ThemeMode.light ? selected : _light,
      dark: brightness == ThemeMode.dark ? selected : _dark,
      mode: brightness,
      season: SeasonChoice.off,
    );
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

  static String paletteName(OneSpacePalette value) => switch (value) {
    OneSpacePalette.skyBlue => 'Daybreak Blue',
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
    OneSpacePalette.skyBlue => const Color(0xFF0066CB),
    OneSpacePalette.porcelain => const Color(0xFF783853),
    OneSpacePalette.oneSpaceIndigo => const Color(0xFF5144CC),
    OneSpacePalette.midnightBlue => const Color(0xFF1261DB),
    OneSpacePalette.monochrome => const Color(0xFF62646B),
    OneSpacePalette.cleanLight => const Color(0xFF8F5A36),
    OneSpacePalette.softRose => const Color(0xFFDC2869),
    OneSpacePalette.oneSpace => const Color(0xFFDF4B2B),
    OneSpacePalette.oceanTeal => const Color(0xFF008185),
    OneSpacePalette.sageGarden => const Color(0xFF428341),
    OneSpacePalette.lavenderDusk => const Color(0xFF1AC5B0),
    OneSpacePalette.desertSand => const Color(0xFFBB7100),
  };

  /// Background and card colours per palette (light, dark).
  static (Color, Color) paletteCanvas(OneSpacePalette p, bool dark) =>
      switch (p) {
        OneSpacePalette.skyBlue =>
          dark
              ? (const Color(0xFF071831), const Color(0xFF102B50))
              : (const Color(0xFFEAF5FF), const Color(0xFFFAFDFF)),
        OneSpacePalette.porcelain =>
          dark
              ? (const Color(0xFF1D151B), const Color(0xFF30232A))
              : (const Color(0xFFFCF9F6), const Color(0xFFFFFDFC)),
        OneSpacePalette.oneSpaceIndigo =>
          dark
              ? (const Color(0xFF151038), const Color(0xFF251F4F))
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
              : (const Color(0xFFFBF3E8), Colors.white),
        OneSpacePalette.softRose =>
          dark
              ? (const Color(0xFF211820), const Color(0xFF342431))
              : (const Color(0xFFFFEDF6), Colors.white),
        OneSpacePalette.oneSpace =>
          dark
              ? (const Color(0xFF1E1715), const Color(0xFF2E2320))
              : (const Color(0xFFFFEFE8), Colors.white),
        OneSpacePalette.oceanTeal =>
          dark
              ? (const Color(0xFF0B1D20), const Color(0xFF15302F))
              : (const Color(0xFFDFF8F6), Colors.white),
        OneSpacePalette.sageGarden =>
          dark
              ? (const Color(0xFF121A14), const Color(0xFF1F2B21))
              : (const Color(0xFFEEF6E6), Colors.white),
        OneSpacePalette.lavenderDusk =>
          dark
              ? (const Color(0xFF061F27), const Color(0xFF10303B))
              : (const Color(0xFFF6F3FC), Colors.white),
        OneSpacePalette.desertSand =>
          dark
              ? (const Color(0xFF191A13), const Color(0xFF292A20))
              : (const Color(0xFFFFF4D6), const Color(0xFFFFFEF9)),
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
    SeasonChoice.summer => 'Summer',
    SeasonChoice.autumn => 'Autumn',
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
    SeasonChoice.valentines => const Color(0xFFD01650),
    SeasonChoice.spring => const Color(0xFF139452),
    SeasonChoice.halloween => const Color(0xFFCA4D00),
    SeasonChoice.winter => const Color(0xFF1978BC),
    SeasonChoice.birthday => const Color(0xFFA23EE9),
    SeasonChoice.anniversary => const Color(0xFFAC4265),
    SeasonChoice.thanksgiving => const Color(0xFFAA522A),
    SeasonChoice.christmas => const Color(0xFF03724F),
    SeasonChoice.newYear => const Color(0xFFB08110),
    SeasonChoice.summer => const Color(0xFF009BA9),
    SeasonChoice.autumn => const Color(0xFFBC3F20),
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

  /// Production and QA share the same presentation code. Device mode is
  /// resolved by MaterialApp so open editors also follow system changes.
  static ThemeData app(Brightness brightness) {
    final dark = brightness == Brightness.dark;
    final d = SpaceDesign(dark);
    final base = build(
      palette: OneSpacePalette.skyBlue,
      brightness: brightness,
    );
    final primaryWell = Color.alphaBlend(d.tint('blue'), d.paper);
    final muted = dark ? const Color(0xffa2afbf) : const Color(0xff617590);
    final scheme =
        ColorScheme.fromSeed(
          seedColor: SpaceDesign.blue,
          brightness: brightness,
        ).copyWith(
          primary: d.link,
          onPrimary: dark ? d.paper : Colors.white,
          secondary: d.green,
          onSecondary: dark ? d.paper : Colors.white,
          tertiary: d.pink,
          onTertiary: dark ? d.paper : Colors.white,
          primaryContainer: primaryWell,
          onPrimaryContainer: d.ink,
          secondaryContainer: Color.alphaBlend(d.tint('jade'), d.paper),
          onSecondaryContainer: d.ink,
          tertiaryContainer: Color.alphaBlend(d.tint('rose'), d.paper),
          onTertiaryContainer: d.ink,
          error: d.danger,
          onError: dark ? d.paper : Colors.white,
          surface: d.nav,
          onSurface: d.ink,
          onSurfaceVariant: d.sub,
          surfaceContainerLowest: d.paper,
          surfaceContainerLow: d.nav,
          surfaceContainer: Color.alphaBlend(d.soft, d.paper),
          surfaceContainerHigh: d.base,
          surfaceContainerHighest: d.well,
          surfaceTint: Colors.transparent,
          outline: muted,
          outlineVariant: d.line,
        );
    final text = base.textTheme
        .apply(bodyColor: d.ink, displayColor: d.ink)
        .copyWith(
          headlineLarge: d.title(34),
          headlineMedium: d.title(29),
          headlineSmall: d.title(24),
          titleLarge: d.title(22),
          titleMedium: TextStyle(
            fontFamily: 'Inter',
            fontFamilyFallback: const ['OneSpaceArabic'],
            color: d.ink,
            fontSize: 16,
            height: 1.34,
            fontWeight: FontWeight.w700,
            letterSpacing: -.32,
          ),
        );
    final shape = RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(18),
    );
    final emptyBorder = OutlineInputBorder(
      borderRadius: BorderRadius.circular(14),
      borderSide: BorderSide.none,
    );
    return base.copyWith(
      colorScheme: scheme,
      canvasColor: d.paper,
      cardColor: d.base,
      textTheme: text,
      extensions: [
        OneSpaceVisualTokens(
          canvas: d.paper,
          panel: d.soft,
          raisedPanel: d.base,
          edge: d.line,
          highlight: d.link,
          seasonal: d.link,
          motifColor: d.tint('blue'),
          heroStart: primaryWell,
          heroEnd: d.paper,
        ),
      ],
      appBarTheme: AppBarTheme(
        backgroundColor: Colors.transparent,
        foregroundColor: d.ink,
        elevation: 0,
        scrolledUnderElevation: 0,
        centerTitle: false,
        titleSpacing: 0,
        titleTextStyle: d.title(26),
        toolbarHeight: 66,
        surfaceTintColor: Colors.transparent,
      ),
      cardTheme: CardThemeData(
        color: d.soft,
        elevation: 0,
        surfaceTintColor: Colors.transparent,
        margin: const EdgeInsets.symmetric(vertical: 6),
        shape: shape,
      ),
      bottomSheetTheme: base.bottomSheetTheme.copyWith(
        backgroundColor: d.nav,
        modalBackgroundColor: d.nav,
        dragHandleColor: muted,
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
        ),
      ),
      dialogTheme: base.dialogTheme.copyWith(
        backgroundColor: d.nav,
        shape: shape,
        titleTextStyle: d.title(22),
        elevation: 0,
      ),
      popupMenuTheme: base.popupMenuTheme.copyWith(color: d.nav, elevation: 3),
      dividerTheme: DividerThemeData(color: d.line, thickness: 1, space: 1),
      listTileTheme: base.listTileTheme.copyWith(iconColor: d.link),
      inputDecorationTheme: base.inputDecorationTheme.copyWith(
        fillColor: d.soft,
        border: emptyBorder,
        enabledBorder: emptyBorder,
        hintStyle: TextStyle(color: d.sub),
        labelStyle: TextStyle(color: d.sub),
        floatingLabelStyle: TextStyle(
          color: d.link,
          fontWeight: FontWeight.w700,
        ),
        prefixIconColor: d.link,
        suffixIconColor: d.sub,
        focusedBorder: emptyBorder.copyWith(
          borderSide: BorderSide(color: d.link, width: 1.5),
        ),
        errorBorder: emptyBorder.copyWith(
          borderSide: BorderSide(color: d.danger),
        ),
        focusedErrorBorder: emptyBorder.copyWith(
          borderSide: BorderSide(color: d.danger, width: 1.5),
        ),
      ),
      chipTheme: base.chipTheme.copyWith(
        backgroundColor: d.soft,
        selectedColor: primaryWell,
        checkmarkColor: d.link,
        labelStyle: TextStyle(fontWeight: FontWeight.w600, color: d.ink),
      ),
      floatingActionButtonTheme: const FloatingActionButtonThemeData(
        backgroundColor: SpaceDesign.blue,
        foregroundColor: Colors.white,
        shape: CircleBorder(),
        elevation: 0,
        highlightElevation: 0,
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          backgroundColor: SpaceDesign.blue,
          foregroundColor: Colors.white,
          minimumSize: const Size(48, 48),
          padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(15),
          ),
          textStyle: const TextStyle(
            fontFamily: 'Inter',
            fontFamilyFallback: ['OneSpaceArabic'],
            fontSize: 15,
            fontWeight: FontWeight.w700,
          ),
        ),
      ),
    );
  }

  // Retain the legacy schema for reading saved choices and contrast audits.

  static ThemeData build({
    required OneSpacePalette palette,
    required Brightness brightness,
    SeasonChoice season = SeasonChoice.off,
  }) {
    final dark = brightness == Brightness.dark;
    final seed = OneSpaceAppearance.paletteSeed(palette);
    final holiday = OneSpaceAppearance.seasonAccent(season);
    // Day and night versions include distinct ink, paper and surfaces.
    // Use the occasion's hue across the app, including sheets and forms.
    final accent = holiday ?? seed;
    final generated = ColorScheme.fromSeed(
      seedColor: accent,
      brightness: brightness,
    );
    final (paper, panel) = OneSpaceAppearance.paletteCanvas(palette, dark);
    final bg = holiday == null
        ? paper
        : Color.alphaBlend(
            holiday.withValues(alpha: dark ? .145 : .092),
            dark ? const Color(0xff070c15) : const Color(0xfffffefd),
          );
    final surface = holiday == null
        ? panel
        : Color.alphaBlend(
            holiday.withValues(alpha: dark ? .12 : .025),
            dark ? const Color(0xff151926) : Colors.white,
          );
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
        : generated.copyWith(
            surface: surface,
            primary: dark || holiday != null
                ? generated.primary
                : switch (palette) {
                    OneSpacePalette.skyBlue => const Color(0xff085bbd),
                    OneSpacePalette.softRose => const Color(0xffb71d59),
                    OneSpacePalette.oceanTeal => const Color(0xff00686c),
                    OneSpacePalette.sageGarden => const Color(0xff35652c),
                    OneSpacePalette.oneSpace => const Color(0xffb0351c),
                    OneSpacePalette.desertSand => const Color(0xff895100),
                    OneSpacePalette.cleanLight => const Color(0xff784a2d),
                    _ => generated.primary,
                  },
          );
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
      fontFamily: 'Inter',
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
            fontFamily: 'Inter',
            fontFamilyFallback: ["OneSpaceArabic"],
          ),
        ),
      ),
      textTheme: ThemeData(brightness: brightness, fontFamily: 'Inter')
          .textTheme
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
