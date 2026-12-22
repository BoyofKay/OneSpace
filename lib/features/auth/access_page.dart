import 'package:onespace/theme/space_wordmark.dart';
import 'package:material_ui/material_ui.dart';
import 'package:onespace/l10n/onespace_strings.dart';
import 'package:onespace/l10n/phrases.dart';
import 'package:onespace/theme/space_design.dart';

import '../support/support_screens.dart';
import 'auth_language_switcher.dart';

/// One scrollable access flow. Center short forms in the space available to
/// them. On small screens or with the keyboard open every action scrolls with
/// its field, including the recovery links.
class AccessPage extends StatelessWidget {
  const AccessPage({
    super.key,
    required this.title,
    required this.children,
    this.action,
    this.secondary = const [],
    this.cancel,
    this.language = false,
    this.showTagline = false,
    this.loading = false,
    this.support = false,
  });
  final String title;
  final List<Widget> children;
  final Widget? action;
  final List<Widget> secondary;
  final VoidCallback? cancel;
  final bool language;
  final bool showTagline;
  final bool loading;
  final bool support;

  @override
  Widget build(BuildContext context) {
    final colors = SpaceDesign.of(context);
    return ColoredBox(
      color: colors.paper,
      child: Scaffold(
        backgroundColor: Colors.transparent,
        body: SafeArea(
          child: LayoutBuilder(
            builder: (context, box) {
              final compact = box.maxHeight < 660;
              final inset = box.maxWidth >= 380 ? 26.0 : 18.0;
              return SingleChildScrollView(
                keyboardDismissBehavior:
                    ScrollViewKeyboardDismissBehavior.onDrag,
                child: Center(
                  child: ConstrainedBox(
                    constraints: BoxConstraints(
                      minHeight: box.maxHeight,
                      maxWidth: 484,
                    ),
                    child: Padding(
                      padding: EdgeInsets.fromLTRB(inset, 12, inset, 16),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        mainAxisAlignment: MainAxisAlignment.center,
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          if (language || cancel != null)
                            Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                if (cancel != null)
                                  BackButton(
                                    onPressed: loading ? () {} : cancel,
                                  )
                                else
                                  const SizedBox.shrink(),
                                if (language)
                                  Flexible(
                                    child: AuthLanguageSwitcher(
                                      disabled: loading,
                                    ),
                                  ),
                              ],
                            ),
                          SizedBox(height: compact ? 14 : 34),
                          const Center(child: SpaceWordmark(size: 22)),
                          if (showTagline) ...[
                            const SizedBox(height: 4),
                            Text(
                              tr(context, 'tagline'),
                              textAlign: TextAlign.center,
                              style: TextStyle(
                                color: colors.sub,
                                fontSize: 14,
                                height: 1.5,
                              ),
                            ),
                          ],
                          const SizedBox(height: 8),
                          Semantics(
                            header: true,
                            child: Text(
                              title,
                              textAlign: TextAlign.center,
                              style: colors.title(box.maxWidth < 365 ? 29 : 33),
                            ),
                          ),
                          SizedBox(height: compact ? 22 : 30),
                          ...children,
                          if (action != null) ...[
                            const SizedBox(height: 12),
                            ConstrainedBox(
                              constraints: const BoxConstraints(minHeight: 52),
                              child: action!,
                            ),
                          ],
                          if (secondary.isNotEmpty) ...[
                            const SizedBox(height: 14),
                            ...secondary,
                          ],
                          if (support) ...[
                            SizedBox(height: compact ? 14 : 32),
                            const AccessHelp(),
                          ],
                        ],
                      ),
                    ),
                  ),
                ),
              );
            },
          ),
        ),
      ),
    );
  }
}

class AccessLink extends StatelessWidget {
  const AccessLink({
    super.key,
    required this.label,
    required this.onPressed,
    this.alignEnd = false,
  });
  final String label;
  final VoidCallback? onPressed;
  final bool alignEnd;

  @override
  Widget build(BuildContext context) {
    final d = SpaceDesign.of(context);
    return Align(
      alignment: alignEnd ? AlignmentDirectional.centerEnd : Alignment.center,
      child: TextButton(
        onPressed: onPressed,
        style: TextButton.styleFrom(
          padding: const EdgeInsets.symmetric(horizontal: 2, vertical: 6),
          minimumSize: const Size(44, 46),
          foregroundColor: d.link,
          textStyle: const TextStyle(
            fontFamily: 'Inter',
            fontFamilyFallback: ['OneSpaceArabic'],
            fontSize: 14,
            fontWeight: FontWeight.w600,
            height: 1.45,
          ),
        ),
        child: Text(label, textAlign: TextAlign.center),
      ),
    );
  }
}

/// The help destinations stay reachable without opening a second menu.
class AccessHelp extends StatelessWidget {
  const AccessHelp({super.key});
  @override
  Widget build(BuildContext context) {
    Widget link(String label, Widget destination) => TextButton(
      onPressed: () {
        FocusManager.instance.primaryFocus?.unfocus();
        Navigator.of(context)
            .push<void>(MaterialPageRoute<void>(builder: (_) => destination));
      },
      style: TextButton.styleFrom(
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 9),
        minimumSize: const Size(44, 44),
        foregroundColor: SpaceDesign.of(context).sub,
        textStyle: const TextStyle(
          fontFamily: 'Inter',
          fontFamilyFallback: ['OneSpaceArabic'],
          fontSize: 13,
          fontWeight: FontWeight.w500,
        ),
      ),
      child: Text(tt(label), textAlign: TextAlign.center),
    );
    return Wrap(
      alignment: WrapAlignment.center,
      spacing: 6,
      children: [
        link('Help', const FaqScreen()),
        link('Contact us', const SupportFormScreen(kind: 'contact')),
        link('Report a problem', const SupportFormScreen(kind: 'issue')),
      ],
    );
  }
}
