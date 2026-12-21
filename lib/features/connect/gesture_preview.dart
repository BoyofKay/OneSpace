import 'package:onespace/theme/space_design.dart';

import 'package:material_ui/material_ui.dart';
import 'package:onespace/l10n/phrases.dart';
import 'package:onespace/theme/space_icon.dart';

/// A single action opens the gesture picker. A tap on the artwork never
/// sends a message. Solo accounts see how gestures become available.
class GesturePreview extends StatefulWidget {
  const GesturePreview({super.key, required this.paired, required this.onTap});
  final bool paired;
  final VoidCallback onTap;

  @override
  State<GesturePreview> createState() => _GesturePreviewState();
}

class _GesturePreviewState extends State<GesturePreview> {
  bool _pressed = false;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final ar = OneSpacePhrases.arabic;
    final c = theme.colorScheme;
    final quiet =
        MediaQuery.disableAnimationsOf(context) ||
        MediaQuery.accessibleNavigationOf(context) ||
        MediaQuery.highContrastOf(context);
    return Semantics(
      button: true,
      child: Material(
        color: SpaceDesign.of(context).tint('rose'),
        borderRadius: BorderRadius.circular(20),
        child: InkWell(
          borderRadius: BorderRadius.circular(20),
          onTap: widget.onTap,
          onHighlightChanged: (down) {
            if (mounted && down != _pressed) setState(() => _pressed = down);
          },
          child: LayoutBuilder(
            builder: (context, constraints) {
              final compact =
                  constraints.maxWidth < 310 ||
                  MediaQuery.textScalerOf(context).scale(16) > 22;
              final art = ExcludeSemantics(
                child: RepaintBoundary(
                  child: AnimatedScale(
                    duration: quiet
                        ? Duration.zero
                        : Duration(milliseconds: _pressed ? 96 : 290),
                    curve: _pressed ? Curves.easeOut : Curves.easeOutBack,
                    scale: _pressed && !quiet ? .93 : 1,
                    child: TweenAnimationBuilder<double>(
                      key: ValueKey(quiet),
                      tween: Tween(begin: quiet ? 1.0 : 0.0, end: 1.0),
                      duration: quiet
                          ? Duration.zero
                          : const Duration(milliseconds: 300),
                      child: SpaceArt('love', width: compact ? 76 : 108),
                      builder: (context, progress, child) =>
                          Transform.translate(
                            offset: Offset(
                              0,
                              10 * (1 - Curves.easeOut.transform(progress)),
                            ),
                            child: child,
                          ),
                    ),
                  ),
                ),
              );
              final labels = Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    tt('A little love'),
                    style: theme.textTheme.headlineSmall?.copyWith(
                      fontFamily: ar ? null : 'Editorial',
                      fontSize: 23,
                      height: 1.16,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: 7),
                  Row(
                    children: [
                      Flexible(
                        child: Text(
                          widget.paired
                              ? (ar ? 'اختر لفتة حب' : 'Choose a gesture')
                              : tt('Connect your partner to send a gesture.'),
                          style: theme.textTheme.titleSmall?.copyWith(
                            color: c.primary,
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      SpaceIcon(
                        Icons.arrow_forward_rounded,
                        color: c.primary,
                        size: 20,
                      ),
                    ],
                  ),
                ],
              );
              return Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 15,
                  vertical: 10,
                ),
                child: Row(
                  children: [
                    Expanded(child: labels),
                    const SizedBox(width: 6),
                    art,
                  ],
                ),
              );
            },
          ),
        ),
      ),
    );
  }
}
