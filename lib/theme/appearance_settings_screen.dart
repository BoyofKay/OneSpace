import 'package:material_ui/material_ui.dart';

import '../core/onespace_brand.dart';
import '../l10n/phrases.dart';
import 'onespace_appearance.dart';
import 'space_design.dart';
import 'space_icon.dart';
import 'space_wordmark.dart';

String _copy(String en, String ar) => OneSpacePhrases.arabic ? ar : en;

class AppearanceSettingsScreen extends StatefulWidget {
  const AppearanceSettingsScreen({super.key});

  static String label(ThemeMode mode) => switch (mode) {
    ThemeMode.light => _copy('Light', 'فاتح'),
    ThemeMode.dark => _copy('Dark', 'داكن'),
    ThemeMode.system => _copy('Automatic', 'تلقائي'),
  };
  static String get currentLabel => label(OneSpaceAppearance.instance.mode);

  @override
  State<AppearanceSettingsScreen> createState() => _AppearanceState();
}

class _AppearanceState extends State<AppearanceSettingsScreen> {
  final store = OneSpaceAppearance.instance;
  late ThemeMode mode = store.mode;
  late bool illustrated = store.illustrated;
  bool saving = false;

  Future<void> apply() async {
    if (saving) return;
    setState(() => saving = true);
    final ok = await store.savePair(
      light: store.lightLook,
      dark: store.darkLook,
      mode: mode,
      illustrated: illustrated,
      season: SeasonChoice.off,
    );
    if (!mounted) return;
    setState(() => saving = false);
    if (ok) {
      Navigator.maybePop(context);
    } else {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            _copy(
              'Couldn’t save appearance. Try again.',
              'تعذر حفظ المظهر. حاول مرة أخرى.',
            ),
          ),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final d = SpaceDesign.of(context);
    final night =
        mode == ThemeMode.dark ||
        (mode == ThemeMode.system &&
            MediaQuery.platformBrightnessOf(context) == Brightness.dark);
    final selected = SpaceDesign(night, rtl: d.rtl);
    return Scaffold(
      backgroundColor: d.paper,
      appBar: AppBar(title: Text(_copy('Appearance', 'المظهر'))),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 12, 20, 32),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              ClipRRect(
                borderRadius: BorderRadius.circular(22),
                child: Theme(
                  data: OneSpaceTheme.app(
                    night ? Brightness.dark : Brightness.light,
                  ),
                  child: SpacePaper(
                    'today',
                    key: const Key('appearance-preview'),
                    illustrated: illustrated,
                    preview: true,
                    child: Padding(
                      padding: const EdgeInsets.all(20),
                      child: Row(
                        children: [
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                const SpaceWordmark(size: 22),
                                const SizedBox(height: 6),
                                Text(
                                  OneSpaceBrand.tagline,
                                  textDirection: TextDirection.ltr,
                                  style: TextStyle(
                                    color: selected.sub,
                                    fontSize: 14,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          if (MediaQuery.sizeOf(context).width >= 355)
                            const SpaceArt('event', width: 74),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 20),
              Text(_copy('Background', 'الخلفية'), style: d.title(22)),
              const SizedBox(height: 10),
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  for (final art in [true, false]) ...[
                    if (!art) const SizedBox(width: 10),
                    Expanded(
                      child: Semantics(
                        selected: illustrated == art,
                        inMutuallyExclusiveGroup: true,
                        child: OutlinedButton(
                          key: Key(art ? 'art-illustrated' : 'art-patterned'),
                          onPressed: saving
                              ? null
                              : () => setState(() => illustrated = art),
                          style: OutlinedButton.styleFrom(
                            minimumSize: const Size(0, 48),
                            padding: const EdgeInsets.symmetric(
                              horizontal: 5,
                              vertical: 12,
                            ),
                            side: BorderSide(
                              color: illustrated == art ? d.link : d.line,
                              width: 1.5,
                            ),
                            foregroundColor: illustrated == art
                                ? d.link
                                : d.ink,
                            backgroundColor: illustrated == art
                                ? d.tint('blue')
                                : d.soft,
                          ),
                          child: Text(
                            art
                                ? _copy('Illustrated', 'رسومات')
                                : _copy('Patterned', 'نقوش'),
                            textAlign: TextAlign.center,
                          ),
                        ),
                      ),
                    ),
                  ],
                ],
              ),
              const SizedBox(height: 22),
              Text(_copy('Display mode', 'وضع العرض'), style: d.title(22)),
              const SizedBox(height: 12),
              for (final option in [
                ThemeMode.light,
                ThemeMode.dark,
                ThemeMode.system,
              ])
                Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: Material(
                    color: option == mode ? d.tint('blue') : d.soft,
                    borderRadius: BorderRadius.circular(18),
                    child: Semantics(
                      selected: mode == option,
                      inMutuallyExclusiveGroup: true,
                      child: ListTile(
                        key: Key('mode-${option.name}'),
                        title: Text(
                          AppearanceSettingsScreen.label(option),
                          style: TextStyle(
                            fontWeight: FontWeight.w700,
                            color: option == mode ? d.link : d.ink,
                          ),
                        ),
                        subtitle: option == ThemeMode.system
                            ? Text(
                                _copy(
                                  'Follow your phone’s display setting',
                                  'استخدام إعدادات العرض في هاتفك',
                                ),
                                style: TextStyle(color: d.sub),
                              )
                            : null,
                        leading: SpaceIcon(switch (option) {
                          ThemeMode.light => Icons.light_mode_outlined,
                          ThemeMode.dark => Icons.dark_mode_outlined,
                          ThemeMode.system => Icons.phone_android_rounded,
                        }, color: mode == option ? d.link : d.sub),
                        trailing: SpaceIcon(
                          mode == option
                              ? Icons.check_circle_rounded
                              : Icons.radio_button_unchecked_rounded,
                          color: mode == option ? d.link : d.sub,
                        ),
                        onTap: saving
                            ? null
                            : () => setState(() => mode = option),
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
      bottomNavigationBar: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
          child: Row(
            children: [
              Flexible(
                flex: 2,
                child: SizedBox(
                  width: double.infinity,
                  child: TextButton(
                    key: const Key('cancelLook'),
                    onPressed: saving
                        ? null
                        : () => Navigator.maybePop(context),
                    child: Text(_copy('Cancel', 'إلغاء')),
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                flex: 3,
                child: FilledButton(
                  key: const Key('applyLook'),
                  onPressed:
                      saving ||
                          (store.mode == mode &&
                              store.illustrated == illustrated)
                      ? null
                      : apply,
                  child: Text(_copy('Apply', 'تطبيق')),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
