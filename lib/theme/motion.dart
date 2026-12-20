import 'package:material_ui/material_ui.dart';

/// Motion is short and finite. A live change in the accessibility setting
/// must also settle any illustration that was already on screen.
abstract final class SpaceMotion {
  static bool still(BuildContext context) =>
      MediaQuery.disableAnimationsOf(context) ||
      MediaQuery.accessibleNavigationOf(context) ||
      MediaQuery.highContrastOf(context);

  static const settle = Cubic(.19, .86, .28, 1);
  static const tap = Duration(milliseconds: 180);
  static const arrive = Duration(milliseconds: 240);
  static const change = Duration(milliseconds: 300);
  static const illustrate = Duration(milliseconds: 720);
}
