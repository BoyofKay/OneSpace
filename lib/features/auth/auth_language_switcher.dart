import 'package:material_ui/material_ui.dart';

import '../../l10n/onespace_locale_controller.dart';

import 'package:onespace/l10n/phrases.dart';

/// Small corner switch without adding a full row to sign-in.
class AuthLanguageSwitcher extends StatelessWidget {
  const AuthLanguageSwitcher({super.key, this.disabled = false});
  final bool disabled;

  @override
  Widget build(BuildContext context) => Align(
    alignment: AlignmentDirectional.topEnd,
    child: DecoratedBox(
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.surface,
        borderRadius: BorderRadius.circular(30),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          TextButton(
            onPressed: disabled
                ? null
                : () => OneSpaceLocaleController.instance
                    ..chosenOnSignIn = 'en'
                    ..selectLanguage('en'),
            style: _style(context, !OneSpacePhrases.arabic),
            child: Text(tt('EN')),
          ),
          TextButton(
            onPressed: disabled
                ? null
                : () => OneSpaceLocaleController.instance
                    ..chosenOnSignIn = 'ar'
                    ..selectLanguage('ar'),
            style: _style(context, OneSpacePhrases.arabic),
            child: Text(tt('AR')),
          ),
        ],
      ),
    ),
  );
  ButtonStyle _style(BuildContext context, bool active) {
    final c = Theme.of(context).colorScheme;
    return TextButton.styleFrom(
      minimumSize: const Size(56, 46),
      shape: const StadiumBorder(),
      backgroundColor: active ? c.primaryContainer : null,
      foregroundColor: active ? c.onPrimaryContainer : c.onSurfaceVariant,
    );
  }
}
