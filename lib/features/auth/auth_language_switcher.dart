import 'package:onespace/theme/space_design.dart';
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
    child: Container(
      padding: const EdgeInsets.all(3),
      decoration: BoxDecoration(
        color: SpaceDesign.of(context).well,
        borderRadius: BorderRadius.circular(14),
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
    final c = SpaceDesign.of(context);
    return TextButton.styleFrom(
      minimumSize: const Size(46, 39),
      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
      padding: const EdgeInsets.symmetric(horizontal: 9),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(11)),
      backgroundColor: active ? c.base : null,
      foregroundColor: active ? c.link : c.sub,
    );
  }
}
