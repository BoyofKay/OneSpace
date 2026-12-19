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
                icon: const Icon(Icons.restart_alt_rounded),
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
                      ClipRRect(
                        borderRadius: BorderRadius.circular(25),
                        child: AnimatedSwitcher(
                          duration: duration,
                          child: Horizon(
                            key: ValueKey((palette, dark)),
                            palette: palette,
                            dark: dark,
                            child: Container(
                              alignment: AlignmentDirectional.bottomStart,
                              constraints: const BoxConstraints(minHeight: 165),
                              padding: const EdgeInsets.all(20),
                              decoration: const BoxDecoration(
                                gradient: LinearGradient(
                                  begin: Alignment.topCenter,
                                  end: Alignment.bottomCenter,
                                  colors: [
                                    Colors.transparent,
                                    Color(0x12000000),
                                    Color(0xd7120812),
                                  ],
                                  stops: [0, .35, 1],
                                ),
                              ),
                              child: Column(
                                mainAxisSize: MainAxisSize.min,
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    name,
                                    style: theme.textTheme.headlineMedium
                                        ?.copyWith(
                                          fontFamily: OneSpacePhrases.arabic
                                              ? null
                                              : 'Editorial',
                                          fontWeight: FontWeight.w700,
                                          color: Colors.white,
                                        ),
                                  ),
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
                                    style: theme.textTheme.bodyMedium?.copyWith(
                                      color: Colors.white,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(height: 16),
                      LayoutBuilder(
                        builder: (ctx, box) =>
                            box.maxWidth >= 320 &&
                                MediaQuery.textScalerOf(ctx).scale(14) < 18
                            ? SegmentedButton<ThemeMode>(
                                showSelectedIcon: false,
                                segments: [
                                  for (final item in ThemeMode.values)
                                    ButtonSegment(
                                      value: item,
                                      label: Text(modeLabels[item.index]),
                                      icon: Icon(
                                        [
                                          Icons.brightness_auto_outlined,
                                          Icons.light_mode_outlined,
                                          Icons.dark_mode_outlined,
                                        ][item.index],
                                        size: 17,
                                      ),
                                    ),
                                ],
                                selected: {mode},
                                onSelectionChanged: (v) => chooseMode(v.first),
                              )
                            : Wrap(
                                spacing: 7,
                                children: [
                                  for (final item in ThemeMode.values)
                                    ChoiceChip(
                                      label: Text(modeLabels[item.index]),
                                      selected: mode == item,
                                      onSelected: (_) => chooseMode(item),
                                    ),
                                ],
                              ),
                      ),
                      const SizedBox(height: 16),
                      Wrap(
                        spacing: 6,
                        children: [
                          for (int i = 0; i < 3; i++)
                            Semantics(
                              selected: i == tab,
                              child: TextButton(
                                key: ValueKey('lookTab$i'),
                                style: TextButton.styleFrom(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 9,
                                  ),
                                  foregroundColor: i == tab
                                      ? scheme.primary
                                      : scheme.onSurfaceVariant,
                                ),
                                onPressed: () => setState(() => tab = i),
                                child: Column(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Text(
                                      labels[i],
                                      style: TextStyle(
                                        fontWeight: tab == i
                                            ? FontWeight.bold
                                            : FontWeight.normal,
                                      ),
                                    ),
                                    const SizedBox(height: 6),
                                    AnimatedContainer(
                                      duration: duration,
                                      width: i == tab ? 30 : 0,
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
                                label: AppearanceSettingsScreen.paletteLabel(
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
                                      mode = OneSpaceAppearance.signatureMode(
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
                            Semantics(
                              selected: b == paper,
                              button: true,
                              child: InkWell(
                                key: ValueKey(b),
                                onTap: () => setState(() => paper = b),
                                borderRadius: BorderRadius.circular(18),
                                child: Column(
                                  children: [
                                    Container(
                                      height: 92,
                                      clipBehavior: Clip.antiAlias,
                                      decoration: BoxDecoration(
                                        borderRadius: BorderRadius.circular(18),
                                        border: Border.all(
                                          color: b == paper
                                              ? scheme.primary
                                              : scheme.outlineVariant,
                                          width: 2,
                                        ),
                                      ),
                                      child: Padding(
                                        padding: const EdgeInsets.all(3),
                                        child: ClipRRect(
                                          borderRadius: BorderRadius.circular(
                                            13,
                                          ),
                                          child: OneSpaceCanvas(
                                            style: b,
                                            season: SeasonChoice.off,
                                            child: Center(
                                              child: Icon(
                                                b == paper
                                                    ? Icons.check_circle
                                                    : AppearanceSettingsScreen.backgroundIcon(
                                                        b,
                                                      ),
                                                color: scheme.primary,
                                              ),
                                            ),
                                          ),
                                        ),
                                      ),
                                    ),
                                    const SizedBox(height: 6),
                                    Text(
                                      tt(OneSpaceAppearance.backgroundName(b)),
                                      textAlign: TextAlign.center,
                                    ),
                                  ],
                                ),
                              ),
                            ),
                        ], 146),
                      ],
                      if (tab == 2) ...[
                        Text(tr(context, 'themeSeasonHint')),
                        const SizedBox(height: 8),
                        for (final s in SeasonChoice.values)
                          ListTile(
                            key: ValueKey(s),
                            selected: season == s,
                            selectedTileColor: scheme.primaryContainer,
                            selectedColor: scheme.onPrimaryContainer,
                            leading: Icon(
                              AppearanceSettingsScreen.seasonIcon(s),
                            ),
                            title: Text(
                              AppearanceSettingsScreen.seasonLabel(context, s),
                            ),
                            trailing: season == s
                                ? const Icon(Icons.check)
                                : null,
                            onTap: () => setState(() => season = s),
                          ),
                      ],
                      const SizedBox(height: 18),
                      Text(
                        tr(context, 'themeDeviceHint'),
                        style: theme.textTheme.bodySmall,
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
            border: Border.all(color: accent.withValues(alpha: .32)),
          ),
          child: Row(
            children: [
              CircleAvatar(
                radius: compact ? 21 : 25,
                backgroundColor: accent.withValues(alpha: .17),
                child: Icon(icon, color: accent, size: compact ? 23 : 27),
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
