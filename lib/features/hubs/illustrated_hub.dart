import 'package:material_ui/material_ui.dart';
import 'package:onespace/l10n/phrases.dart';

import 'experience.dart';

class HomeDock extends StatelessWidget {
  const HomeDock({
    super.key,
    required this.current,
    required this.onSelect,
    required this.create,
  });
  final HomeDestination current;
  final ValueChanged<HomeDestination> onSelect;
  final Widget? create;
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final scale = MediaQuery.textScalerOf(context).scale(12);
    return SafeArea(
      top: false,
      minimum: const EdgeInsets.fromLTRB(12, 4, 12, 10),
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: theme.cardTheme.color ?? scheme.surface,
          borderRadius: BorderRadius.circular(28),
          border: Border.all(
            color: scheme.outlineVariant.withValues(alpha: .5),
          ),
          boxShadow: [
            BoxShadow(
              color: scheme.shadow.withValues(alpha: .07),
              blurRadius: 25,
              offset: const Offset(0, -3),
            ),
          ],
        ),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(28),
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 3),
            child: Row(
              children: [
                for (final tab in HomeDestination.values) ...[
                  if (tab == HomeDestination.connect && create != null)
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 3),
                      child: create,
                    ),
                  Expanded(
                    child: Semantics(
                      selected: tab == current,
                      button: true,
                      label: tt(tab.title),
                      excludeSemantics: true,
                      onTap: () => onSelect(tab),
                      child: Material(
                        color: Colors.transparent,
                        child: InkWell(
                          key: ValueKey(tab),
                          onTap: () => onSelect(tab),
                          borderRadius: BorderRadius.circular(20),
                          child: Padding(
                            padding: const EdgeInsets.symmetric(vertical: 5),
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                AnimatedContainer(
                                  duration: const Duration(milliseconds: 180),
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 10,
                                    vertical: 4,
                                  ),
                                  decoration: BoxDecoration(
                                    color: Colors.transparent,
                                    borderRadius: BorderRadius.circular(18),
                                  ),
                                  child: Icon(
                                    tab == current
                                        ? tab.selectedIcon
                                        : tab.icon,
                                    color: tab == current
                                        ? scheme.primary
                                        : scheme.onSurfaceVariant,
                                    size: 22,
                                  ),
                                ),
                                if (scale <= 17 || tab == current)
                                  Text(
                                    tt(tab.title),
                                    textAlign: TextAlign.center,
                                    style: TextStyle(
                                      fontSize: 11.5,
                                      height: 1.4,
                                      color: tab == current
                                          ? scheme.primary
                                          : scheme.onSurfaceVariant,
                                      fontWeight: tab == current
                                          ? FontWeight.w700
                                          : FontWeight.w500,
                                    ),
                                  ),
                                const SizedBox(height: 3),
                                AnimatedContainer(
                                  duration: const Duration(milliseconds: 180),
                                  width: tab == current ? 28 : 0,
                                  height: 2,
                                  decoration: BoxDecoration(
                                    color: scheme.primary,
                                    borderRadius: BorderRadius.circular(4),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}
