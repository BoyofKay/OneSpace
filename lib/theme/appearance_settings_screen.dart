import 'package:onespace/theme/space_icon.dart';
import 'package:material_ui/material_ui.dart';

import 'onespace_appearance.dart';
import 'theme_concept_card.dart';
import 'onespace_canvas.dart';
import '../core/onespace_brand.dart';
import '../l10n/onespace_strings.dart';

import 'package:onespace/l10n/phrases.dart';

class AppearanceSettingsScreen extends StatefulWidget {
  const AppearanceSettingsScreen({super.key});
  static String paletteLabel(BuildContext context, OneSpacePalette p) {
    final key = switch (p) {
      OneSpacePalette.midnightBlue => 'themeMidnightBlue',
      OneSpacePalette.monochrome => 'themeMonochrome',
      OneSpacePalette.cleanLight => 'themeCleanLight',
      OneSpacePalette.softRose => 'themeSoftRose',
      _ => null,
    };
    return key == null
        ? tt(OneSpaceAppearance.paletteName(p))
        : tr(context, key);
  }

  static String seasonLabel(BuildContext context, SeasonChoice s) {
    final key = switch (s) {
      SeasonChoice.off => 'themeOff',
      SeasonChoice.automatic => 'themeAutomatic',
      SeasonChoice.valentines => 'themeValentine',
      SeasonChoice.spring => 'themeSpring',
      SeasonChoice.halloween => 'themeHalloween',
      SeasonChoice.winter => 'themeWinter',
      SeasonChoice.birthday => 'themeBirthday',
      SeasonChoice.anniversary => 'themeAnniversary',
      SeasonChoice.thanksgiving => 'themeThanksgiving',
      SeasonChoice.christmas => 'themeChristmas',
      SeasonChoice.newYear => 'themeNewYear',
    };
    return tr(context, key);
  }

  static IconData seasonIcon(SeasonChoice s) => switch (s) {
    SeasonChoice.off => Icons.block,
    SeasonChoice.automatic => Icons.event_repeat,
    SeasonChoice.valentines => Icons.favorite_outline,
    SeasonChoice.spring => Icons.local_florist_outlined,
    SeasonChoice.halloween => Icons.nights_stay_outlined,
    SeasonChoice.winter => Icons.ac_unit,
    SeasonChoice.birthday => Icons.cake_outlined,
    SeasonChoice.anniversary => Icons.favorite,
    SeasonChoice.thanksgiving => Icons.eco_outlined,
    SeasonChoice.christmas => Icons.park_outlined,
    SeasonChoice.newYear => Icons.celebration_outlined,
  };
  static IconData backgroundIcon(BackgroundStyle b) => switch (b) {
    BackgroundStyle.calm => Icons.blur_circular,
    BackgroundStyle.hearts => Icons.favorite_border,
    BackgroundStyle.stars => Icons.auto_awesome_outlined,
    BackgroundStyle.waves => Icons.waves,
    BackgroundStyle.pattern => Icons.star_border_purple500_outlined,
    BackgroundStyle.petals => Icons.spa_outlined,
    BackgroundStyle.plain => Icons.crop_square,
  };
  @override
  State<AppearanceSettingsScreen> createState() => _StudioState();
}

class _StudioState extends State<AppearanceSettingsScreen> {
  final store = OneSpaceAppearance.instance;
  late OneSpacePalette palette = store.palette;
  late BackgroundStyle paper = store.background;
  late SeasonChoice season = store.season;
  late ThemeMode mode = store.mode;
  static const curated = [
    (
      OneSpacePalette.oceanTeal,
      BackgroundStyle.waves,
      ThemeMode.light,
      'Coastline',
      'شاطئ البحر',
      Icons.waves_rounded,
    ),
    (
      OneSpacePalette.midnightBlue,
      BackgroundStyle.stars,
      ThemeMode.dark,
      'After hours',
      'بعد الغروب',
      Icons.nights_stay_outlined,
    ),
    (
      OneSpacePalette.sageGarden,
      BackgroundStyle.petals,
      ThemeMode.light,
      'Olive grove',
      'بستان الزيتون',
      Icons.spa_outlined,
    ),
    (
      OneSpacePalette.desertSand,
      BackgroundStyle.pattern,
      ThemeMode.light,
      'Old Cairo',
      'القاهرة القديمة',
      Icons.star_border_purple500_outlined,
    ),
    (
      OneSpacePalette.lavenderDusk,
      BackgroundStyle.calm,
      ThemeMode.dark,
      'Northern lights',
      'الشفق القطبي',
      Icons.auto_awesome_outlined,
    ),
    (
      OneSpacePalette.softRose,
      BackgroundStyle.hearts,
      ThemeMode.light,
      'Love notes',
      'رسائل حب',
      Icons.favorite_outline,
    ),
  ];
  int tab = 0;
  bool saving = false;
  bool manualMode = false;
  void chooseMode(ThemeMode value) => setState(() {
    manualMode = true;
    mode = value;
  });
  bool get dirty =>
      palette != store.palette ||
      paper != store.background ||
      mode != store.mode ||
      season != store.season;
  bool darkFor(ThemeMode choice) =>
      choice == ThemeMode.dark ||
      (choice == ThemeMode.system &&
          MediaQuery.platformBrightnessOf(context) == Brightness.dark);
  void reset() => setState(() {
    palette = OneSpacePalette.porcelain;
    paper = BackgroundStyle.petals;
    season = SeasonChoice.off;
    mode = ThemeMode.system;
    manualMode = false;
  });
  Future<void> apply() async {
    if (saving || !dirty) return;
    setState(() => saving = true);
    final ok = await store.saveLook(palette, mode, paper, season);
    if (!mounted) return;
    if (ok) {
      setState(() => saving = false);
      Navigator.of(context).maybePop();
    } else {
      setState(() => saving = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(tt('Could not save your look. Try again.'))),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final dark = darkFor(mode);
    final active = OneSpaceAppearance.effectiveSeason(
      season,
      DateTime.now(),
      personal: store.personalSeason,
    );
    final theme = OneSpaceTheme.build(
      palette: palette,
      brightness: dark ? Brightness.dark : Brightness.light,
      season: active,
    );
    final scheme = theme.colorScheme;
    final reduced = MediaQuery.disableAnimationsOf(context);
    final labels = [tt('Colors'), tt('Background'), tt('Seasons')];
    final modeLabels = [
      tr(context, 'themePhone'),
      tr(context, 'themeLight'),
      tr(context, 'themeDark'),
    ];
    final duration = reduced
        ? Duration.zero
        : const Duration(milliseconds: 240);
    final name = AppearanceSettingsScreen.paletteLabel(context, palette);
    Widget grid(List<Widget> items, double minWidth) => LayoutBuilder(
      builder: (context, box) {
        final n = (box.maxWidth / minWidth).floor().clamp(1, 5);
        return Wrap(
          spacing: 8,
          runSpacing: 14,
          children: [
            for (final item in items)
              SizedBox(width: (box.maxWidth - (n - 1) * 8) / n, child: item),
          ],
        );
      },
    );
    return AnimatedTheme(
      data: theme,
      duration: duration,
      child: OneSpaceCanvas(
        style: paper,
        season: active,
        child: Scaffold(
          appBar: AppBar(
            title: Text(tr(context, 'themeSettings')),
            backgroundColor: Colors.transparent,
            actions: [
              IconButton(
                tooltip: tt('Restore default look'),
                onPressed: saving ? null : reset,
                icon: const SpaceIcon(Icons.restart_alt_rounded),
              ),
            ],
          ),
          bottomNavigationBar: SafeArea(
            top: false,
            child: Center(
              heightFactor: 1,
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 660),
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(16, 6, 16, 12),
                  child: Row(
                    children: [
                      Flexible(
                        child: TextButton(
                          onPressed: saving
                              ? null
                              : () => Navigator.maybePop(context),
                          child: Text(tt('Cancel')),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        flex: 2,
                        child: FilledButton(
                          key: const Key('applyLook'),
                          onPressed: dirty && !saving ? apply : null,
                          style: FilledButton.styleFrom(
                            shape: const StadiumBorder(),
                          ),
                          child: Text(tt('Apply')),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
          body: SafeArea(
            child: AbsorbPointer(
              absorbing: saving,
              child: Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 720),
                  child: ListView(
                    padding: const EdgeInsets.fromLTRB(16, 8, 16, 28),
                    children: [
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          // The colors, background, typography and foreground ink
                          // preview the real rendered composition, before applying.
                          ClipRRect(
                            borderRadius: BorderRadius.circular(27),
                            child: AnimatedSwitcher(
                              duration: duration,
                              child: OneSpaceCanvas(
                                key: ValueKey((palette, dark, paper, active)),
                                season: active,
                                style: paper,
                                child: ConstrainedBox(
                                  constraints: const BoxConstraints(
                                    minHeight: 182,
                                  ),
                                  child: Padding(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 22,
                                      vertical: 21,
                                    ),
                                    child: Column(
                                      mainAxisAlignment:
                                          MainAxisAlignment.center,
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        SpaceIcon(
                                          dark
                                              ? Icons.nightlight_round
                                              : Icons.wb_sunny_rounded,
                                          color: scheme.primary,
                                          size: 23,
                                        ),
                                        const SizedBox(height: 12),
                                        Text(
                                          name,
                                          style: theme.textTheme.headlineMedium,
                                        ),
                                        const SizedBox(height: 4),
                                        Text(
                                          active == SeasonChoice.off
                                              ? tt(
                                                  OneSpaceAppearance.backgroundName(
                                                    paper,
                                                  ),
                                                )
                                              : AppearanceSettingsScreen.seasonLabel(
                                                  context,
                                                  active,
                                                ),
                                          style: theme.textTheme.titleSmall,
                                        ),
                                        const SizedBox(height: 11),
                                        Row(
                                          children: [
                                            for (final pigment in [
                                              scheme.primary,
                                              scheme.secondary,
                                              scheme.tertiary,
                                              scheme.primaryContainer,
                                            ])
                                              Padding(
                                                padding:
                                                    const EdgeInsetsDirectional.only(
                                                      end: 5,
                                                    ),
                                                child: CircleAvatar(
                                                  backgroundColor: pigment,
                                                  radius: 8,
                                                ),
                                              ),
                                          ],
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          ),
                          const SizedBox(height: 16),
                          Wrap(
                            spacing: 6,
                            runSpacing: 6,
                            children: [
                              for (final item in ThemeMode.values)
                                Semantics(
                                  selected: mode == item,
                                  child: TextButton.icon(
                                    style: TextButton.styleFrom(
                                      foregroundColor: mode == item
                                          ? scheme.onPrimary
                                          : scheme.onSurfaceVariant,
                                      backgroundColor: mode == item
                                          ? scheme.primary
                                          : scheme.primaryContainer.withValues(
                                              alpha: .36,
                                            ),
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 13,
                                        vertical: 11,
                                      ),
                                    ),
                                    icon: SpaceIcon(
                                      [
                                        Icons.brightness_auto_outlined,
                                        Icons.light_mode_outlined,
                                        Icons.dark_mode_outlined,
                                      ][item.index],
                                      size: 17,
                                    ),
                                    label: Text(modeLabels[item.index]),
                                    onPressed: () => chooseMode(item),
                                  ),
                                ),
                            ],
                          ),
                          const SizedBox(height: 16),
                          Text(
                            OneSpacePhrases.arabic
                                ? 'إطلالات جاهزة'
                                : 'Complete looks',
                            style: theme.textTheme.titleLarge,
                          ),
                          const SizedBox(height: 9),
                          SingleChildScrollView(
                            scrollDirection: Axis.horizontal,
                            child: Row(
                              children: [
                                for (final look in curated)
                                  Padding(
                                    padding: const EdgeInsetsDirectional.only(
                                      end: 10,
                                    ),
                                    child: SizedBox(
                                      width: 144,
                                      child: Theme(
                                        data: OneSpaceTheme.build(
                                          palette: look.$1,
                                          brightness: look.$3 == ThemeMode.dark
                                              ? Brightness.dark
                                              : Brightness.light,
                                        ),
                                        child: _StudioPrint(
                                          key: ValueKey(look.$4),
                                          title: OneSpacePhrases.arabic
                                              ? look.$5
                                              : look.$4,
                                          active:
                                              look.$1 == palette &&
                                              look.$2 == paper &&
                                              mode == look.$3 &&
                                              season == SeasonChoice.off,
                                          onTap: () => setState(() {
                                            palette = look.$1;
                                            paper = look.$2;
                                            mode = look.$3;
                                            manualMode = true;
                                            season = SeasonChoice.off;
                                          }),
                                          child: OneSpaceCanvas(
                                            season: SeasonChoice.off,
                                            style: look.$2,
                                            child: Builder(
                                              builder: (ctx) => Center(
                                                child: SpaceIcon(
                                                  look.$6,
                                                  color: Theme.of(ctx)
                                                      .colorScheme
                                                      .primary,
                                                  size: 34,
                                                ),
                                              ),
                                            ),
                                          ),
                                        ),
                                      ),
                                    ),
                                  ),
                              ],
                            ),
                          ),
                          const SizedBox(height: 18),
                          Wrap(
                            spacing: 6,
                            runSpacing: 4,
                            children: [
                              for (int i = 0; i < labels.length; i++)
                                Semantics(
                                  selected: i == tab,
                                  child: TextButton(
                                    key: ValueKey('lookTab$i'),
                                    onPressed: () => setState(() => tab = i),
                                    style: TextButton.styleFrom(
                                      foregroundColor: i == tab
                                          ? scheme.primary
                                          : scheme.onSurfaceVariant,
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 10,
                                      ),
                                    ),
                                    child: Column(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        Text(
                                          labels[i],
                                          style: TextStyle(
                                            fontWeight: i == tab
                                                ? FontWeight.w700
                                                : FontWeight.w500,
                                          ),
                                        ),
                                        const SizedBox(height: 6),
                                        AnimatedContainer(
                                          duration: duration,
                                          width: i == tab ? 32 : 0,
                                          height: 3,
                                          color: scheme.primary,
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                            ],
                          ),
                          const SizedBox(height: 12),
                          if (tab == 0)
                            grid(
                              [
                                for (final p in OneSpacePalette.values)
                                  ThemeConceptCard(
                                    key: ValueKey(p),
                                    palette: p,
                                    label:
                                        AppearanceSettingsScreen.paletteLabel(
                                          context,
                                          p,
                                        ),
                                    selected: p == palette,
                                    dark: p == palette || manualMode
                                        ? dark
                                        : darkFor(
                                            OneSpaceAppearance.signatureMode(p),
                                          ),
                                    onTap: () {
                                      if (p == palette) return;
                                      setState(() {
                                        palette = p;
                                        if (!manualMode) {
                                          mode =
                                              OneSpaceAppearance.signatureMode(
                                                p,
                                              );
                                        }
                                      });
                                    },
                                  ),
                              ],
                              MediaQuery.textScalerOf(context).scale(14) > 18
                                  ? 162
                                  : 111,
                            ),
                          if (tab == 1) ...[
                            if (active != SeasonChoice.off)
                              Text(
                                tt(
                                  'Seasonal decorations are on. Turn them off to see your background.',
                                ),
                              ),
                            const SizedBox(height: 6),
                            grid([
                              for (final b in BackgroundStyle.values)
                                _StudioPrint(
                                  key: ValueKey(b),
                                  title: tt(
                                    OneSpaceAppearance.backgroundName(b),
                                  ),
                                  active: b == paper,
                                  onTap: () => setState(() => paper = b),
                                  child: OneSpaceCanvas(
                                    style: b,
                                    season: SeasonChoice.off,
                                    child: const SizedBox.expand(),
                                  ),
                                ),
                            ], 145),
                          ],
                          if (tab == 2) ...[
                            Text(tr(context, 'themeSeasonHint')),
                            const SizedBox(height: 13),
                            grid([
                              for (final s in SeasonChoice.values)
                                _StudioPrint(
                                  key: ValueKey(s),
                                  title: AppearanceSettingsScreen.seasonLabel(
                                    context,
                                    s,
                                  ),
                                  active: s == season,
                                  onTap: () => setState(() => season = s),
                                  child: OneSpaceCanvas(
                                    style: paper,
                                    season: s,
                                    child:
                                        s == SeasonChoice.off ||
                                            s == SeasonChoice.automatic
                                        ? Center(
                                            child: SpaceIcon(
                                              AppearanceSettingsScreen.seasonIcon(
                                                s,
                                              ),
                                              size: 31,
                                              color: scheme.primary,
                                            ),
                                          )
                                        : const SizedBox.expand(),
                                  ),
                                ),
                            ], 145),
                          ],
                          const SizedBox(height: 18),
                          Text(
                            tr(context, 'themeDeviceHint'),
                            style: theme.textTheme.bodySmall,
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class SeasonalThemePreview extends StatelessWidget {
  const SeasonalThemePreview({super.key, this.compact = false});
  final bool compact;
  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: OneSpaceAppearance.instance,
      builder: (ctx, _) {
        final state = OneSpaceAppearance.instance;
        final effective = OneSpaceAppearance.effectiveSeason(
          state.season,
          DateTime.now(),
          personal: state.personalSeason,
        );
        if (effective == SeasonChoice.off && compact) {
          return const SizedBox.shrink();
        }
        final scheme = Theme.of(ctx).colorScheme;
        final accent =
            OneSpaceAppearance.seasonAccent(effective) ?? scheme.primary;
        final (icon, title, subtitle) = switch (effective) {
          SeasonChoice.valentines => (
            Icons.favorite_rounded,
            'A little extra love',
            "A season for thoughtful gestures",
          ),
          SeasonChoice.spring => (
            Icons.local_florist_outlined,
            'A fresh chapter',
            'Small moments, new memories',
          ),
          SeasonChoice.halloween => (
            Icons.nights_stay_outlined,
            'Spooky season',
            'Make room for playful memories',
          ),
          SeasonChoice.winter => (
            Icons.ac_unit_rounded,
            'Warm wishes',
            'Celebrate your moments together',
          ),
          SeasonChoice.birthday => (
            Icons.cake_outlined,
            'Happy birthday!',
            'Make the day feel extraordinary',
          ),
          SeasonChoice.anniversary => (
            Icons.favorite_rounded,
            'Another chapter together',
            'Celebrate your story',
          ),
          SeasonChoice.thanksgiving => (
            Icons.local_florist_outlined,
            'A grateful season',
            'Celebrate what matters',
          ),
          SeasonChoice.christmas => (
            Icons.auto_awesome_outlined,
            'Christmas glow',
            'Warm moments across the miles',
          ),
          SeasonChoice.newYear => (
            Icons.celebration_outlined,
            'A new chapter',
            'Dream together, begin together',
          ),
          _ => (Icons.palette_outlined, 'Your OneSpace', OneSpaceBrand.tagline),
        };
        final reduced = MediaQuery.disableAnimationsOf(ctx);
        final card = Container(
          padding: EdgeInsets.symmetric(
            horizontal: 16,
            vertical: compact ? 12 : 18,
          ),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(20),
            gradient: LinearGradient(
              colors: [
                Color.alphaBlend(accent.withValues(alpha: .14), scheme.surface),
                Color.alphaBlend(
                  accent.withValues(alpha: .035),
                  scheme.surface,
                ),
              ],
            ),
          ),
          child: Row(
            children: [
              CircleAvatar(
                radius: compact ? 21 : 25,
                backgroundColor: accent.withValues(alpha: .17),
                child: SpaceIcon(icon, color: accent, size: compact ? 23 : 27),
              ),
              const SizedBox(width: 13),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(tt(title), style: Theme.of(ctx).textTheme.titleMedium),
                    Text(
                      tt(subtitle),
                      style: Theme.of(ctx).textTheme.bodySmall,
                    ),
                  ],
                ),
              ),
            ],
          ),
        );
        return AnimatedSwitcher(
          duration: reduced ? Duration.zero : const Duration(milliseconds: 280),
          child: KeyedSubtree(key: ValueKey(effective), child: card),
        );
      },
    );
  }
}

class _StudioPrint extends StatelessWidget {
  const _StudioPrint({
    super.key,
    required this.title,
    required this.active,
    required this.onTap,
    required this.child,
  });
  final String title;
  final bool active;
  final VoidCallback onTap;
  final Widget child;
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final c = theme.colorScheme;
    return Semantics(
      button: true,
      selected: active,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            ClipRRect(
              borderRadius: BorderRadius.circular(20),
              child: SizedBox(
                height: 112,
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    child,
                    if (active)
                      PositionedDirectional(
                        top: 7,
                        end: 8,
                        child: CircleAvatar(
                          radius: 13,
                          backgroundColor: c.primary,
                          child: SpaceIcon(
                            Icons.check_rounded,
                            color: c.onPrimary,
                            size: 17,
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 5),
            DecoratedBox(
              decoration: BoxDecoration(
                color: c.surface.withValues(alpha: .97),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Padding(
                padding: const EdgeInsets.all(4),
                child: Text(
                  title,
                  textAlign: TextAlign.center,
                  style: theme.textTheme.labelLarge?.copyWith(
                    color: c.onSurface,
                    fontWeight: active ? FontWeight.bold : FontWeight.w500,
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
