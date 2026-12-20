import 'package:material_ui/material_ui.dart';

import '../core/onespace_brand.dart';
import '../l10n/phrases.dart';
import 'header_art.dart';
import 'motion.dart';
import 'onespace_appearance.dart';
import 'space_icon.dart';
import 'space_look.dart';

String _copy(String en, String ar) => OneSpacePhrases.arabic ? ar : en;

class AppearanceSettingsScreen extends StatefulWidget {
  const AppearanceSettingsScreen({super.key});

  // Search, previews and the picker use the same translated names.
  static String paletteLabel(BuildContext context, OneSpacePalette palette) =>
      SpaceLook.everyday
          .firstWhere((look) => look.palette == palette)
          .label(OneSpacePhrases.arabic);

  @override
  State<AppearanceSettingsScreen> createState() => _AppearanceState();
}

class _AppearanceState extends State<AppearanceSettingsScreen> {
  final store = OneSpaceAppearance.instance;
  final scroll = ScrollController();
  late SpaceLook light = store.lightLook;
  late SpaceLook dark = store.darkLook;
  late ThemeMode mode = store.mode;
  // Null only while browsing the gallery before choosing a first pinned look.
  late SeasonChoice? season = store.season;
  late SeasonChoice? lastPin = SpaceLook.special
      .where((look) => look.season == store.season)
      .firstOrNull
      ?.season;
  // Inspecting a side of the pair never changes the clock setting.
  bool? inspectNight;
  final expanded = <bool>{};
  void showPreview() {
    if (!scroll.hasClients || scroll.offset <= 2) return;
    if (SpaceMotion.still(context)) {
      scroll.jumpTo(0);
    } else {
      scroll.animateTo(
        0,
        duration: SpaceMotion.change,
        curve: SpaceMotion.settle,
      );
    }
  }

  bool saving = false;
  bool get pinning =>
      season != SeasonChoice.off && season != SeasonChoice.automatic;
  bool get dirty =>
      light != store.lightLook ||
      dark != store.darkLook ||
      season != store.season ||
      mode != store.mode;

  void reset() {
    setState(() {
      light = SpaceLook.lightDefault;
      dark = SpaceLook.darkDefault;
      mode = ThemeMode.system;
      season = SeasonChoice.off;
      lastPin = null;
      expanded.clear();
      inspectNight = null;
    });
    if (scroll.hasClients) scroll.jumpTo(0);
  }

  Future<void> apply() async {
    final choice = season;
    if (saving || choice == null) return;
    if (!dirty) {
      Navigator.maybePop(context);
      return;
    }
    setState(() => saving = true);
    final ok = await store.savePair(
      light: light,
      dark: dark,
      mode: mode,
      season: choice,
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
    final now = DateTime.now();
    SpaceLook resolve(ThemeMode brightness) => SpaceLook.resolvePair(
      light: light,
      dark: dark,
      mode: brightness,
      season: season ?? SeasonChoice.off,
      date: now,
      personal: store.personalSeason,
    );
    final day = resolve(ThemeMode.light);
    final night = resolve(ThemeMode.dark);
    final isNight =
        inspectNight ?? (SpaceLook.modeAt(mode, now) == ThemeMode.dark);
    // A user can edit their regular pair even on a special date. Keep the
    // scheduled celebration intact, and preview it again on mode selection.
    final editingBase = !pinning && inspectNight != null;
    final showDay = editingBase ? light : day;
    final showNight = editingBase ? dark : night;
    final live = isNight ? showNight : showDay;
    final theme = OneSpaceTheme.build(
      palette: live.palette,
      brightness: isNight ? Brightness.dark : Brightness.light,
      season: live.season,
    );
    final paper = theme.extension<OneSpaceVisualTokens>()!.canvas;
    final strips =
        MediaQuery.textScalerOf(context).scale(16) <= 21 &&
        !MediaQuery.accessibleNavigationOf(context);
    final compact =
        MediaQuery.textScalerOf(context).scale(16) > 20 ||
        MediaQuery.sizeOf(context).width < 350;
    final still = SpaceMotion.still(context);
    final cancel = tt('Cancel');
    final resetLabel = _copy('Reset', 'إعادة ضبط');
    final name = day.label(OneSpacePhrases.arabic);
    final schedule = switch (mode) {
      ThemeMode.system => _copy(
        'Light at 6 AM · Dark at 6 PM',
        'فاتح من ٦ صباحًا · داكن من ٦ مساءً',
      ),
      ThemeMode.light => _copy('Light all day', 'فاتح طوال اليوم'),
      ThemeMode.dark => _copy('Dark all day', 'داكن طوال اليوم'),
    };
    final previewOther =
        inspectNight != null &&
        isNight != (SpaceLook.modeAt(mode, now) == ThemeMode.dark);
    final previewLabel = previewOther
        ? (isNight
              ? _copy('Dark preview', 'معاينة داكنة')
              : _copy('Light preview', 'معاينة فاتحة'))
        : null;
    final seasonHint = switch (season) {
      SeasonChoice.off => null,
      SeasonChoice.automatic =>
        day.season == SeasonChoice.off
            ? _copy(
                'Special dates temporarily replace your everyday themes.',
                'تظهر مظاهر المناسبات مؤقتًا في تواريخها.',
              )
            : _copy(
                '$name today. Your everyday themes return afterward.',
                'مظهر اليوم هو $name. تعود مظاهرك اليومية بعد المناسبة.',
              ),
      null => _copy(
        'Choose a theme below to keep it all year.',
        'اختر مظهرًا أدناه لتثبيته طوال العام.',
      ),
      _ => _copy(
        '$name stays on until you turn it off.',
        'يبقى مظهر $name حتى توقفه.',
      ),
    };
    final hintStyle = theme.textTheme.bodySmall?.copyWith(
      color: theme.colorScheme.onSurfaceVariant,
      fontSize: 13,
      height: 1.4,
    );
    return PopScope(
      canPop: !saving,
      child: AnimatedTheme(
        data: theme,
        duration: still ? Duration.zero : SpaceMotion.change,
        curve: SpaceMotion.settle,
        child: Scaffold(
          backgroundColor: Colors.transparent,
          body: AnimatedContainer(
            duration: still ? Duration.zero : SpaceMotion.change,
            curve: SpaceMotion.settle,
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [
                  paper,
                  Color.lerp(paper, theme.colorScheme.surface, .84)!,
                  paper,
                ],
                stops: const [0, .53, 1],
              ),
            ),
            child: SafeArea(
              child: Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 740),
                  child: AbsorbPointer(
                    absorbing: saving,
                    child: Column(
                      children: [
                        Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 4,
                          ),
                          child: Row(
                            children: [
                              SizedBox(
                                width: compact ? 48 : 82,
                                child: compact
                                    ? IconButton(
                                        tooltip: cancel,
                                        onPressed: () =>
                                            Navigator.maybePop(context),
                                        icon: const SpaceIcon(Icons.close),
                                      )
                                    : TextButton(
                                        style: TextButton.styleFrom(
                                          padding: EdgeInsets.zero,
                                        ),
                                        onPressed: () =>
                                            Navigator.maybePop(context),
                                        child: Text(cancel),
                                      ),
                              ),
                              Expanded(
                                child: Semantics(
                                  header: true,
                                  child: Text(
                                    _copy('Appearance', 'المظهر'),
                                    textAlign: TextAlign.center,
                                    style: theme.textTheme.titleLarge?.copyWith(
                                      fontSize: compact ? 17 : 22,
                                    ),
                                  ),
                                ),
                              ),
                              SizedBox(
                                width: compact ? 48 : 82,
                                child: compact
                                    ? IconButton(
                                        key: const Key('resetLook'),
                                        tooltip: resetLabel,
                                        onPressed: reset,
                                        icon: const SpaceIcon(
                                          Icons.restart_alt_rounded,
                                        ),
                                      )
                                    : TextButton(
                                        key: const Key('resetLook'),
                                        style: TextButton.styleFrom(
                                          padding: EdgeInsets.zero,
                                        ),
                                        onPressed: reset,
                                        child: Text(resetLabel),
                                      ),
                              ),
                            ],
                          ),
                        ),
                        Expanded(
                          child: SingleChildScrollView(
                            controller: scroll,
                            padding: const EdgeInsetsDirectional.fromSTEB(
                              16,
                              4,
                              16,
                              16,
                            ),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                Semantics(
                                  container: true,
                                  explicitChildNodes: true,
                                  label: 'OneSpace',
                                  hint: OneSpaceBrand.tagline,
                                  child: _Preview(
                                    light: showDay,
                                    dark: showNight,
                                    date: now,
                                    selectedNight: isNight,
                                    onPick: (night) =>
                                        setState(() => inspectNight = night),
                                  ),
                                ),
                                const SizedBox(height: 14),
                                _SelectionBar(
                                  selected: 'mode-${mode.name}',
                                  choices: {
                                    'mode-system': _copy('Automatic', 'تلقائي'),
                                    'mode-light': _copy('Light', 'فاتح'),
                                    'mode-dark': _copy('Dark', 'داكن'),
                                  },
                                  onPick: (key) => setState(() {
                                    mode = ThemeMode.values.byName(
                                      key.substring(5),
                                    );
                                    inspectNight = null;
                                  }),
                                ),
                                const SizedBox(height: 7),
                                if (previewLabel != null)
                                  Text(
                                    previewLabel,
                                    textAlign: TextAlign.center,
                                    style: hintStyle?.copyWith(
                                      color: theme.colorScheme.primary,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                Text(
                                  schedule,
                                  textAlign: TextAlign.center,
                                  style: hintStyle,
                                ),
                                if (!pinning) ...[
                                  for (final isDark in [false, true]) ...[
                                    _Heading(
                                      isDark
                                          ? _copy(
                                              'Dark themes',
                                              'المظاهر الداكنة',
                                            )
                                          : _copy(
                                              'Light themes',
                                              'المظاهر الفاتحة',
                                            ),
                                      trailing: strips
                                          ? TextButton(
                                              key: Key(
                                                isDark
                                                    ? 'expand-dark'
                                                    : 'expand-light',
                                              ),
                                              onPressed: () => setState(() {
                                                if (!expanded.add(isDark)) {
                                                  expanded.remove(isDark);
                                                }
                                              }),
                                              style: TextButton.styleFrom(
                                                minimumSize: const Size(48, 40),
                                                padding:
                                                    const EdgeInsets.symmetric(
                                                      horizontal: 6,
                                                    ),
                                                textStyle: theme
                                                    .textTheme
                                                    .labelLarge
                                                    ?.copyWith(
                                                      fontSize: 13,
                                                      fontWeight:
                                                          FontWeight.w600,
                                                    ),
                                              ),
                                              child: Text(
                                                expanded.contains(isDark)
                                                    ? _copy(
                                                        'Show less',
                                                        'عرض أقل',
                                                      )
                                                    : _copy(
                                                        'See all',
                                                        'عرض الكل',
                                                      ),
                                              ),
                                            )
                                          : null,
                                      icon: isDark
                                          ? Icons.nights_stay_outlined
                                          : Icons.wb_sunny_outlined,
                                    ),
                                    _Gallery(
                                      dark: isDark,
                                      strip:
                                          strips && !expanded.contains(isDark),
                                      options: isDark
                                          ? SpaceLook.darkChoices
                                          : SpaceLook.lightChoices,
                                      selected: isDark ? dark : light,
                                      onPick: (look) {
                                        setState(() {
                                          inspectNight = isDark;
                                          if (isDark) {
                                            dark = look;
                                          } else {
                                            light = look;
                                          }
                                        });
                                        showPreview();
                                      },
                                    ),
                                  ],
                                ],
                                _Heading(
                                  _copy(
                                    'Seasons & holidays',
                                    'المواسم والمناسبات',
                                  ),
                                ),
                                _SelectionBar(
                                  selected: pinning
                                      ? 'special'
                                      : season == SeasonChoice.off
                                      ? 'theme-off'
                                      : 'theme-auto',
                                  choices: {
                                    'theme-off': _copy('Off', 'إيقاف'),
                                    'theme-auto': _copy(
                                      'By date',
                                      'حسب التاريخ',
                                    ),
                                    'special': _copy('Pin one', 'تثبيت مظهر'),
                                  },
                                  onPick: (key) {
                                    setState(() {
                                      inspectNight = null;
                                      season = switch (key) {
                                        'theme-off' => SeasonChoice.off,
                                        'theme-auto' => SeasonChoice.automatic,
                                        _ => lastPin,
                                      };
                                    });
                                    showPreview();
                                  },
                                ),
                                if (seasonHint != null) ...[
                                  const SizedBox(height: 8),
                                  Text(seasonHint, style: hintStyle),
                                ],
                                if (pinning) ...[
                                  const SizedBox(height: 16),
                                  _Gallery(
                                    options: SpaceLook.special,
                                    selected: SpaceLook.special
                                        .where((look) => look.season == season)
                                        .firstOrNull,
                                    onPick: (look) {
                                      setState(() {
                                        season = lastPin = look.season;
                                      });
                                      showPreview();
                                    },
                                  ),
                                ],
                              ],
                            ),
                          ),
                        ),
                        Padding(
                          padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
                          child: SizedBox(
                            width: double.infinity,
                            child: FilledButton(
                              key: const Key('applyLook'),
                              onPressed: saving || season == null
                                  ? null
                                  : apply,
                              style: FilledButton.styleFrom(
                                textStyle: theme.textTheme.labelLarge?.copyWith(
                                  fontSize: 16,
                                  fontWeight: FontWeight.w700,
                                ),
                                minimumSize: const Size(0, 50),
                                shape: const StadiumBorder(),
                              ),
                              child: saving
                                  ? const SizedBox.square(
                                      dimension: 20,
                                      child: CircularProgressIndicator(
                                        strokeWidth: 2,
                                      ),
                                    )
                                  : Text(
                                      dirty
                                          ? _copy('Apply', 'تطبيق')
                                          : tt('Done'),
                                    ),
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
      ),
    );
  }
}

class _Heading extends StatelessWidget {
  const _Heading(this.title, {this.icon, this.trailing});
  final Widget? trailing;
  final String title;
  final IconData? icon;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: trailing == null
          ? const EdgeInsets.only(top: 14, bottom: 7)
          : EdgeInsets.zero,
      child: Semantics(
        header: true,
        child: Row(
          children: [
            if (icon != null) ...[
              SpaceIcon(icon, color: theme.colorScheme.primary, size: 21),
              const SizedBox(width: 8),
            ],
            Expanded(
              child: Text(
                title,
                style: theme.textTheme.titleMedium?.copyWith(
                  fontSize: 16,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
            ?trailing,
          ],
        ),
      ),
    );
  }
}

/// Both variants remain visible even if the user keeps one fixed all day.
/// The photo sits under the entire caption, so increasing the text size
/// increases the preview's height rather than truncating the theme name.
class _Preview extends StatelessWidget {
  const _Preview({
    required this.light,
    required this.dark,
    required this.date,
    required this.selectedNight,
    required this.onPick,
  });
  final SpaceLook light, dark;
  final DateTime date;
  final bool selectedNight;
  final ValueChanged<bool> onPick;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final contrast = MediaQuery.highContrastOf(context);
    final ar = OneSpacePhrases.arabic;
    Widget half(SpaceLook look, bool night) {
      final label = night ? _copy('Dark', 'داكن') : _copy('Light', 'فاتح');
      final name = look.label(ar);
      final selected = selectedNight == night;
      final duration = SpaceMotion.still(context)
          ? Duration.zero
          : SpaceMotion.change;
      return Semantics(
        label: '$label · $name',
        hint: _copy('Preview these colors', 'معاينة هذه الألوان'),
        button: true,
        selected: selected,
        onTap: () => onPick(night),
        excludeSemantics: true,
        child: GestureDetector(
          key: Key(night ? 'inspect-night' : 'inspect-day'),
          behavior: HitTestBehavior.opaque,
          onTap: () => onPick(night),
          child: Stack(
            fit: StackFit.passthrough,
            children: [
              Positioned.fill(
                child: ThemePhotograph(
                  key: Key(night ? 'preview-dark' : 'preview-light'),
                  look: look,
                  previewDate: date,
                  dark: night,
                ),
              ),
              Container(
                constraints: const BoxConstraints(minHeight: 144),
                alignment: AlignmentDirectional.bottomStart,
                padding: const EdgeInsetsDirectional.fromSTEB(13, 48, 10, 17),
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [
                      Colors.transparent,
                      contrast ? Colors.black : const Color(0xA7090F1F),
                      contrast ? Colors.black : const Color(0xDF090F1F),
                    ],
                    stops: const [0.15, 0.56, 1],
                  ),
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        SpaceIcon(
                          night
                              ? Icons.nights_stay_outlined
                              : Icons.wb_sunny_outlined,
                          size: 16,
                          color: Colors.white,
                        ),
                        const SizedBox(width: 5),
                        Flexible(
                          child: Text(
                            label,
                            style: theme.textTheme.labelLarge?.copyWith(
                              color: Colors.white,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 3),
                    Text(
                      name,
                      style: theme.textTheme.titleLarge?.copyWith(
                        color: Colors.white,
                        fontSize: 19,
                        height: 1.25,
                      ),
                    ),
                  ],
                ),
              ),
              PositionedDirectional(
                start: 13,
                bottom: 8,
                child: AnimatedContainer(
                  duration: duration,
                  curve: SpaceMotion.settle,
                  width: selected ? 32 : 0,
                  height: 3,
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(4),
                  ),
                ),
              ),
            ],
          ),
        ),
      );
    }

    return ClipRRect(
      borderRadius: BorderRadius.circular(20),
      child: LayoutBuilder(
        builder: (context, box) {
          final stack =
              box.maxWidth < MediaQuery.textScalerOf(context).scale(130) * 2;
          if (stack) {
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                half(light, false),
                const SizedBox(height: 2),
                half(dark, true),
              ],
            );
          }
          return TweenAnimationBuilder<double>(
            duration: SpaceMotion.still(context)
                ? Duration.zero
                : SpaceMotion.change,
            curve: SpaceMotion.settle,
            tween: Tween(end: selectedNight ? .445 : .555),
            child: half(light, false),
            builder: (context, fraction, first) {
              final available = box.maxWidth - 2;
              // Do not squeeze long translations or large text as the seam moves.
              final span =
                  available > MediaQuery.textScalerOf(context).scale(360)
                  ? available * fraction
                  : available / 2;
              return IntrinsicHeight(
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    SizedBox(width: span, child: first),
                    const SizedBox(width: 2),
                    Expanded(child: half(dark, true)),
                  ],
                ),
              );
            },
          );
        },
      ),
    );
  }
}

class _SelectionBar extends StatelessWidget {
  const _SelectionBar({
    required this.choices,
    required this.selected,
    required this.onPick,
  });
  final Map<String, String> choices;
  final String selected;
  final ValueChanged<String> onPick;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    return LayoutBuilder(
      builder: (context, box) {
        final stack =
            box.maxWidth / choices.length <
            MediaQuery.textScalerOf(context).scale(85);
        final entries = choices.entries.toList();
        final index = entries.indexWhere((item) => item.key == selected);
        final motion = SpaceMotion.still(context)
            ? Duration.zero
            : SpaceMotion.tap;
        Widget option(String key, String title) {
          final on = key == selected;
          return Semantics(
            button: true,
            selected: on,
            inMutuallyExclusiveGroup: true,
            child: Material(
              color: stack && on ? colors.primary : Colors.transparent,
              animationDuration: Duration.zero,
              borderRadius: BorderRadius.circular(22),
              child: InkWell(
                key: Key(key),
                onTap: () => onPick(key),
                borderRadius: BorderRadius.circular(22),
                child: Container(
                  alignment: Alignment.center,
                  constraints: const BoxConstraints(minHeight: 48),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 5,
                    vertical: 7,
                  ),
                  child: Text(
                    title,
                    textAlign: TextAlign.center,
                    style: theme.textTheme.labelLarge?.copyWith(
                      fontSize: 14,
                      fontWeight: on ? FontWeight.w700 : FontWeight.w500,
                      color: on
                          ? (stack
                                ? colors.onPrimary
                                : colors.onPrimaryContainer)
                          : colors.onSurfaceVariant,
                    ),
                  ),
                ),
              ),
            ),
          );
        }

        final buttons = [
          for (final entry in choices.entries) option(entry.key, entry.value),
        ];
        return DecoratedBox(
          decoration: BoxDecoration(
            color: colors.onSurface.withValues(alpha: .062),
            borderRadius: BorderRadius.circular(25),
          ),
          child: Padding(
            padding: const EdgeInsets.all(3),
            child: stack
                ? Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: buttons,
                  )
                : Stack(
                    children: [
                      Positioned.fill(
                        child: AnimatedAlign(
                          alignment: AlignmentDirectional(
                            -1 + 2 * index / (entries.length - 1),
                            0,
                          ),
                          curve: SpaceMotion.settle,
                          duration: motion,
                          child: FractionallySizedBox(
                            widthFactor: 1 / entries.length,
                            heightFactor: 1,
                            child: DecoratedBox(
                              decoration: BoxDecoration(
                                color: colors.primaryContainer,
                                borderRadius: BorderRadius.circular(24),
                                border: Border.all(
                                  color: colors.primary.withValues(
                                    alpha: MediaQuery.highContrastOf(context)
                                        ? 1
                                        : .34,
                                  ),
                                  width: 1,
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                      IntrinsicHeight(
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            for (final button in buttons)
                              Expanded(child: button),
                          ],
                        ),
                      ),
                    ],
                  ),
          ),
        );
      },
    );
  }
}

class _Gallery extends StatelessWidget {
  const _Gallery({
    required this.options,
    required this.selected,
    required this.onPick,
    this.dark,
    this.strip = false,
  });
  final bool strip;
  final List<SpaceLook> options;
  final SpaceLook? selected;
  final ValueChanged<SpaceLook> onPick;
  // A seasonal tile previews its two variants in one image.
  final bool? dark;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final ar = OneSpacePhrases.arabic;
    final current = selected;
    final looks = [
      if (current != null && !options.contains(current)) current,
      ...options,
    ];
    Widget tile(SpaceLook look) {
      final active = selected == look;
      return Semantics(
        button: true,
        selected: active,
        inMutuallyExclusiveGroup: true,
        child: InkWell(
          key: Key(
            look.id == 'saved' ? 'theme-saved-$dark' : 'theme-${look.id}',
          ),
          onTap: () => onPick(look),
          borderRadius: BorderRadius.circular(18),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              AnimatedContainer(
                duration: SpaceMotion.still(context)
                    ? Duration.zero
                    : SpaceMotion.tap,
                curve: SpaceMotion.settle,
                decoration: BoxDecoration(
                  border: Border.all(
                    color: active ? colors.primary : Colors.transparent,
                    width: 2,
                  ),
                  borderRadius: BorderRadius.circular(19),
                ),
                child: Padding(
                  padding: const EdgeInsets.all(4),
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(13),
                    child: AspectRatio(
                      aspectRatio: dark == null ? 1.62 : 1.58,
                      child: Stack(
                        fit: StackFit.expand,
                        children: [
                          ExcludeSemantics(
                            child: dark == null
                                ? Row(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.stretch,
                                    children: [
                                      Expanded(
                                        child: ThemePhotograph(
                                          look: look,
                                          dark: false,
                                        ),
                                      ),
                                      Expanded(
                                        child: ThemePhotograph(
                                          look: look,
                                          dark: true,
                                        ),
                                      ),
                                    ],
                                  )
                                : ThemePhotograph(
                                    look: look,
                                    dark: dark!,
                                    previewDate: DateTime.now(),
                                  ),
                          ),
                          if (active)
                            PositionedDirectional(
                              top: 6,
                              end: 6,
                              child: DecoratedBox(
                                decoration: BoxDecoration(
                                  color: colors.primary,
                                  shape: BoxShape.circle,
                                  border: Border.all(
                                    color: colors.onPrimary,
                                    width: 1.5,
                                  ),
                                ),
                                child: Padding(
                                  padding: const EdgeInsets.all(4),
                                  child: SpaceIcon(
                                    Icons.check_rounded,
                                    size: 15,
                                    color: colors.onPrimary,
                                  ),
                                ),
                              ),
                            ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 2),
              Text(
                look.label(ar),
                textAlign: TextAlign.center,
                style: theme.textTheme.labelLarge?.copyWith(
                  color: active ? colors.primary : colors.onSurface,
                  fontSize: 13,
                  fontWeight: active ? FontWeight.w700 : FontWeight.w500,
                ),
              ),
            ],
          ),
        ),
      );
    }

    return LayoutBuilder(
      builder: (context, box) {
        // A visible portion of the next image signals horizontal scrolling.
        // Keep the full grid for enlarged text or assistive navigation.
        if (strip) {
          final width = (box.maxWidth / 3.5).clamp(98.0, 132.0);
          return SingleChildScrollView(
            key: PageStorageKey(dark! ? 'night-options' : 'day-options'),
            scrollDirection: Axis.horizontal,
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                for (final look in looks)
                  Padding(
                    padding: const EdgeInsetsDirectional.only(end: 6),
                    child: SizedBox(width: width, child: tile(look)),
                  ),
              ],
            ),
          );
        }
        final minimum = MediaQuery.textScalerOf(context)
            .scale(dark == null ? 140 : 106);
        final columns = (box.maxWidth / minimum).floor().clamp(1, 4);
        return Wrap(
          runSpacing: 13,
          spacing: 9,
          children: [
            for (final look in looks)
              SizedBox(
                width: (box.maxWidth - (columns - 1) * 9) / columns,
                child: tile(look),
              ),
          ],
        );
      },
    );
  }
}
