import 'package:onespace/theme/space_icon.dart';
import 'package:material_ui/material_ui.dart';

import 'onespace_appearance.dart';
import 'space_look.dart';
import 'look_landscape.dart';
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

  @override
  State<AppearanceSettingsScreen> createState() => _AppearanceState();
}

class _AppearanceState extends State<AppearanceSettingsScreen> {
  final store = OneSpaceAppearance.instance;
  final original = SpaceLook.current;
  late SpaceLook selected = original;
  late SpaceLook everyday = SpaceLook.from(
    original.palette,
    original.background,
    SeasonChoice.off,
  );
  late ThemeMode mode = store.mode;
  late bool special = original.season != SeasonChoice.off;
  bool saving = false;
  final scroll = ScrollController();
  bool get ar => OneSpacePhrases.arabic;
  bool get dirty => selected != original || mode != store.mode;
  String t(String english, String arabic) => ar ? arabic : english;
  void first() {
    if (scroll.hasClients) scroll.jumpTo(0);
  }

  void reset() {
    setState(() {
      selected = everyday = SpaceLook.everyday.first;
      special = false;
      mode = ThemeMode.system;
    });
    first();
  }

  void choose(SpaceLook look) {
    setState(() {
      selected = look;
      if (look.season == SeasonChoice.off) everyday = look;
    });
  }

  Future<void> apply() async {
    if (saving) return;
    if (!dirty) {
      Navigator.maybePop(context);
      return;
    }
    setState(() => saving = true);
    final ok = await store.saveLook(
      selected.palette,
      mode,
      selected.background,
      selected.season,
    );
    if (!mounted) return;
    setState(() => saving = false);
    if (ok) {
      Navigator.pop(context);
    } else {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(tt('Could not save your look. Try again.'))),
      );
    }
  }

  @override
  void dispose() {
    scroll.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final dark =
        mode == ThemeMode.dark ||
        (mode == ThemeMode.system &&
            MediaQuery.platformBrightnessOf(context) == Brightness.dark);
    final brightness = dark ? Brightness.dark : Brightness.light;
    final now = DateTime.now();
    SpaceLook resolve(SpaceLook look) =>
        look.resolved(now, personal: store.personalSeason);
    final live = resolve(selected);
    final theme = OneSpaceTheme.build(
      palette: live.palette,
      brightness: brightness,
      season: live.season,
    );
    final colors = theme.colorScheme;
    final paper = theme.extension<OneSpaceVisualTokens>()!.canvas;
    final duration =
        MediaQuery.disableAnimationsOf(context) ||
            MediaQuery.accessibleNavigationOf(context)
        ? Duration.zero
        : const Duration(milliseconds: 210);
    final enlarged = MediaQuery.textScalerOf(context).scale(16) > 21;
    final automatic = SpaceLook.automatic(everyday);
    final catalog = [
      if (original.id == 'saved' &&
          special == (original.season != SeasonChoice.off))
        original,
      if (special) ...SpaceLook.special else ...SpaceLook.everyday,
    ];
    final currentName = selected.label(ar);
    final use = dirty
        ? (selected.id == 'auto'
              ? t('Use automatic themes', 'تفعيل التبديل التلقائي')
              : t('Use $currentName', 'استخدام $currentName'))
        : t('Done', 'تم');
    final cover = ClipRRect(
      borderRadius: BorderRadius.circular(24),
      child: Stack(
        alignment: AlignmentDirectional.centerStart,
        children: [
          Positioned.fill(
            child: AnimatedSwitcher(
              duration: duration,
              layoutBuilder: (current, previous) => Stack(
                fit: StackFit.expand,
                children: [...previous, ?current],
              ),
              child: _Cover(
                key: ValueKey((live, dark)),
                look: live,
                dark: dark,
              ),
            ),
          ),
          Positioned.fill(
            child: DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: AlignmentDirectional.centerStart,
                  end: AlignmentDirectional.centerEnd,
                  stops: const [0, .32, .81],
                  colors: [
                    paper.withValues(alpha: .99),
                    paper.withValues(alpha: .83),
                    paper.withValues(alpha: 0),
                  ],
                ),
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsetsDirectional.fromSTEB(18, 18, 12, 17),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                SpaceIcon(
                  Icons.favorite_rounded,
                  size: 20,
                  color: colors.primary,
                ),
                const SizedBox(height: 9),
                Text(
                  live.label(ar),
                  style: theme.textTheme.headlineMedium?.copyWith(
                    color: colors.onSurface,
                    fontSize: 29,
                    height: 1.16,
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  OneSpaceBrand.tagline,
                  textDirection: TextDirection.ltr,
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: colors.onSurface,
                  ),
                ),
                const SizedBox(height: 13),
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    for (final shade in [
                      colors.primary,
                      colors.secondary,
                      colors.tertiary,
                      colors.primaryContainer,
                    ])
                      Container(
                        width: 13,
                        height: 13,
                        margin: const EdgeInsetsDirectional.only(end: 5),
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: shade,
                        ),
                      ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
    Widget selectButton(
      Key key,
      String title,
      bool on,
      VoidCallback tap, {
      bool tab = false,
      IconData? icon,
    }) {
      return Expanded(
        child: Semantics(
          selected: on,
          button: true,
          child: Material(
            color: tab
                ? Colors.transparent
                : on
                ? colors.primary
                : Colors.transparent,
            borderRadius: BorderRadius.circular(22),
            child: InkWell(
              key: key,
              onTap: tap,
              borderRadius: BorderRadius.circular(22),
              child: Container(
                constraints: const BoxConstraints(minHeight: 46),
                padding: const EdgeInsets.symmetric(horizontal: 3, vertical: 7),
                decoration: tab
                    ? BoxDecoration(
                        border: Border(
                          bottom: BorderSide(
                            width: 2,
                            color: on
                                ? colors.primary
                                : colors.onSurface.withValues(alpha: .075),
                          ),
                        ),
                      )
                    : null,
                alignment: Alignment.center,
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    if (icon != null &&
                        !enlarged &&
                        MediaQuery.sizeOf(context).width >= 355) ...[
                      SpaceIcon(
                        icon,
                        size: 16,
                        color: on ? colors.onPrimary : colors.onSurfaceVariant,
                      ),
                      const SizedBox(width: 5),
                    ],
                    Flexible(
                      child: Text(
                        title,
                        textAlign: TextAlign.center,
                        style: theme.textTheme.labelLarge?.copyWith(
                          fontSize: tab ? 15 : 13,
                          fontWeight: on ? FontWeight.w700 : FontWeight.w500,
                          color: on
                              ? (tab ? colors.primary : colors.onPrimary)
                              : colors.onSurfaceVariant,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      );
    }

    Widget collection(bool value) => selectButton(
      ValueKey(value ? 'special' : 'everyday'),
      value ? t('Special days', 'المناسبات') : t('Everyday', 'كل يوم'),
      value == special,
      () {
        if (value == special) return;
        setState(() => special = value);
        first();
      },
      tab: true,
    );
    final controls = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        cover,
        const SizedBox(height: 14),
        DecoratedBox(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(26),
            color: colors.onSurface.withValues(alpha: .055),
          ),
          child: Padding(
            padding: const EdgeInsets.all(3),
            child: Row(
              children: [
                for (final m in ThemeMode.values)
                  selectButton(
                    ValueKey('mode-${m.name}'),
                    switch (m) {
                      ThemeMode.system => tr(context, 'themePhone'),
                      ThemeMode.dark => tr(context, 'themeDark'),
                      ThemeMode.light => tr(context, 'themeLight'),
                    },
                    mode == m,
                    () => setState(() => mode = m),
                    icon: switch (m) {
                      ThemeMode.system => Icons.phone_iphone_rounded,
                      ThemeMode.dark => Icons.nights_stay_outlined,
                      ThemeMode.light => Icons.wb_sunny_outlined,
                    },
                  ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 10),
        Row(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [collection(false), collection(true)],
        ),
      ],
    );
    Widget check(bool on) => AnimatedContainer(
      duration: duration,
      width: 24,
      height: 24,
      decoration: BoxDecoration(
        color: on ? colors.primary : paper,
        shape: BoxShape.circle,
        border: Border.all(
          color: on ? paper : colors.outlineVariant,
          width: 1.5,
        ),
      ),
      child: on
          ? SpaceIcon(Icons.check_rounded, size: 15, color: colors.onPrimary)
          : null,
    );
    Widget tile(SpaceLook look) {
      final on = look == selected;
      return Semantics(
        button: true,
        selected: on,
        child: InkWell(
          key: ValueKey('theme-${look.id}'),
          borderRadius: BorderRadius.circular(18),
          onTap: () => choose(look),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              AnimatedContainer(
                duration: duration,
                padding: const EdgeInsets.all(2),
                decoration: BoxDecoration(
                  border: Border.all(
                    color: on ? colors.primary : Colors.transparent,
                    width: 2,
                  ),
                  borderRadius: BorderRadius.circular(20),
                ),
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(16),
                  child: AspectRatio(
                    aspectRatio: 2.05,
                    child: Stack(
                      fit: StackFit.expand,
                      children: [
                        _Cover(look: look, dark: dark),
                        if (on)
                          PositionedDirectional(
                            end: 7,
                            top: 7,
                            child: check(true),
                          ),
                      ],
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 4),
              Text(
                look.label(ar),
                textAlign: TextAlign.center,
                style: theme.textTheme.titleSmall?.copyWith(
                  color: on ? colors.primary : colors.onSurface,
                  fontWeight: on ? FontWeight.w700 : FontWeight.w500,
                ),
              ),
            ],
          ),
        ),
      );
    }

    final grid = LayoutBuilder(
      builder: (context, box) {
        final columns = (box.maxWidth / (enlarged ? 190 : 148)).floor().clamp(
          1,
          4,
        );
        return Padding(
          padding: const EdgeInsets.only(top: 12, bottom: 18),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (special) ...[
                Semantics(
                  button: true,
                  selected: selected == automatic,
                  child: InkWell(
                    key: const ValueKey('theme-auto'),
                    onTap: () => choose(automatic),
                    borderRadius: BorderRadius.circular(16),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        vertical: 10,
                        horizontal: 5,
                      ),
                      child: Row(
                        children: [
                          SpaceIcon(
                            Icons.event_repeat,
                            size: 25,
                            color: colors.primary,
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  automatic.label(ar),
                                  style: theme.textTheme.titleMedium,
                                ),
                                const SizedBox(height: 3),
                                Text(
                                  t(
                                    'Switch for seasons and celebrations, then return to ${everyday.label(ar)}.',
                                    'يتغير المظهر مع المواسم والمناسبات ثم يعود إلى ${everyday.label(ar)}.',
                                  ),
                                  style: theme.textTheme.bodySmall?.copyWith(
                                    color: colors.onSurfaceVariant,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(width: 8),
                          check(selected == automatic),
                        ],
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 8),
              ],
              Wrap(
                spacing: 10,
                runSpacing: 15,
                children: [
                  for (final look in catalog)
                    SizedBox(
                      width: (box.maxWidth - (columns - 1) * 10) / columns,
                      child: tile(look),
                    ),
                ],
              ),
            ],
          ),
        );
      },
    );
    return PopScope(
      canPop: !saving,
      child: AnimatedTheme(
        data: theme,
        duration: duration,
        child: Scaffold(
          backgroundColor: paper,
          body: SafeArea(
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 720),
                child: AbsorbPointer(
                  absorbing: saving,
                  child: Column(
                    children: [
                      Padding(
                        padding: const EdgeInsets.fromLTRB(10, 6, 10, 10),
                        child: Row(
                          children: [
                            if (enlarged)
                              IconButton(
                                tooltip: tt('Cancel'),
                                onPressed: () => Navigator.maybePop(context),
                                icon: const SpaceIcon(Icons.close),
                              )
                            else
                              TextButton(
                                onPressed: () => Navigator.maybePop(context),
                                child: Text(tt('Cancel')),
                              ),
                            Expanded(
                              child: Text(
                                t('Appearance', 'المظهر'),
                                textAlign: TextAlign.center,
                                style: theme.textTheme.titleLarge?.copyWith(
                                  fontWeight: FontWeight.w700,
                                  fontSize: enlarged ? 16 : 20,
                                ),
                              ),
                            ),
                            if (enlarged)
                              IconButton(
                                key: const Key('resetLook'),
                                tooltip: t('Reset', 'إعادة ضبط'),
                                onPressed: reset,
                                icon: const SpaceIcon(
                                  Icons.restart_alt_rounded,
                                ),
                              )
                            else
                              TextButton(
                                key: const Key('resetLook'),
                                onPressed: reset,
                                child: Text(t('Reset', 'إعادة ضبط')),
                              ),
                          ],
                        ),
                      ),
                      Expanded(
                        child: Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 16),
                          child: LayoutBuilder(
                            builder: (context, box) {
                              final pin =
                                  !enlarged &&
                                  box.maxHeight >= 553 &&
                                  box.maxWidth >= 310;
                              return Column(
                                children: [
                                  if (pin) controls,
                                  Expanded(
                                    child: SingleChildScrollView(
                                      controller: scroll,
                                      child: Column(
                                        children: [if (!pin) controls, grid],
                                      ),
                                    ),
                                  ),
                                ],
                              );
                            },
                          ),
                        ),
                      ),
                      Padding(
                        padding: const EdgeInsets.fromLTRB(18, 9, 18, 12),
                        child: SizedBox(
                          width: double.infinity,
                          child: FilledButton(
                            key: const Key('applyLook'),
                            onPressed: saving ? null : apply,
                            style: FilledButton.styleFrom(
                              backgroundColor: colors.primary,
                              foregroundColor: colors.onPrimary,
                              minimumSize: const Size(0, 52),
                              shape: const StadiumBorder(),
                            ),
                            child: saving
                                ? SizedBox.square(
                                    dimension: 20,
                                    child: CircularProgressIndicator(
                                      color: colors.onPrimary,
                                      strokeWidth: 2,
                                    ),
                                  )
                                : Text(use, textAlign: TextAlign.center),
                          ),
                        ),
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

class _Cover extends StatelessWidget {
  const _Cover({super.key, required this.look, required this.dark});
  final SpaceLook look;
  final bool dark;
  @override
  Widget build(BuildContext context) {
    if (look.season == SeasonChoice.off && look.id != 'saved') {
      return LookLandscape(id: look.id, dark: dark);
    }
    // Static thumbnails must not run a separate animation for each item.
    final theme = OneSpaceTheme.build(
      palette: look.palette,
      brightness: dark ? Brightness.dark : Brightness.light,
      season: look.season,
    );
    return Theme(
      data: theme,
      child: MediaQuery(
        data: MediaQuery.of(context).copyWith(disableAnimations: true),
        child: OneSpaceCanvas(
          style: look.background,
          season: look.season,
          child: const SizedBox.expand(),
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
