import 'package:material_ui/material_ui.dart';
import 'package:onespace/core/editor_scaffold.dart';
import 'package:onespace/l10n/phrases.dart';
import 'package:onespace/theme/space_design.dart';
import 'package:onespace/theme/space_icon.dart';

import '../support/support_screens.dart';
import 'auth_language_switcher.dart';

/// A compact, scrollable sign-in or recovery step. Only real routes get
/// a back affordance. A saved session can never be dismissed to its contents.
class AccessPage extends StatelessWidget {
  const AccessPage({
    super.key,
    required this.title,
    required this.icon,
    required this.children,
    this.action,
    this.cancel,
    this.language = false,
    this.loading = false,
  });
  final String title;
  final IconData icon;
  final List<Widget> children;
  final Widget? action;
  final VoidCallback? cancel;
  final bool language;
  final bool loading;

  @override
  Widget build(BuildContext context) {
    final colors = SpaceDesign.of(context);
    return SpacePaper(
      'today',
      child: Scaffold(
        backgroundColor: Colors.transparent,
        body: SafeArea(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Expanded(
                child: SingleChildScrollView(
                  keyboardDismissBehavior:
                      ScrollViewKeyboardDismissBehavior.onDrag,
                  child: Center(
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 510),
                      child: Padding(
                        padding: const EdgeInsets.fromLTRB(18, 12, 18, 22),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            if (language)
                              Row(
                                children: [
                                  Expanded(
                                    child: Text(
                                      'OneSpace',
                                      style: TextStyle(
                                        color: colors.ink,
                                        fontSize: 17,
                                        fontWeight: FontWeight.w700,
                                        letterSpacing: -.6,
                                      ),
                                    ),
                                  ),
                                  AuthLanguageSwitcher(disabled: loading),
                                ],
                              ),
                            Padding(
                              padding: const EdgeInsets.symmetric(vertical: 16),
                              child: Row(
                                children: [
                                  if (cancel != null)
                                    IconButton(
                                      tooltip: MaterialLocalizations.of(context)
                                          .backButtonTooltip,
                                      icon: const SpaceIcon(
                                        Icons.arrow_back_rounded,
                                        size: 20,
                                      ),
                                      onPressed: loading ? null : cancel,
                                    ),
                                  Expanded(
                                    child: EditorHeading(
                                      title: title,
                                      icon: icon,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            ...children,
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ),
              if (action != null)
                ConstrainedBox(
                  constraints: BoxConstraints(
                    maxHeight:
                        (MediaQuery.sizeOf(context).height -
                            MediaQuery.viewInsetsOf(context).bottom) *
                        .45,
                  ),
                  child: ColoredBox(
                    color: colors.nav,
                    child: SingleChildScrollView(
                      primary: false,
                      child: Center(
                        child: ConstrainedBox(
                          constraints: const BoxConstraints(maxWidth: 510),
                          child: Padding(
                            padding: const EdgeInsets.fromLTRB(18, 12, 18, 16),
                            child: Row(
                              children: [
                                if (cancel != null) ...[
                                  Expanded(
                                    child: TextButton(
                                      onPressed: loading ? null : cancel,
                                      style: TextButton.styleFrom(
                                        foregroundColor: colors.sub,
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 4,
                                        ),
                                      ),
                                      child: Text(
                                        tt('Cancel'),
                                        textAlign: TextAlign.center,
                                      ),
                                    ),
                                  ),
                                  const SizedBox(width: 12),
                                ],
                                Expanded(flex: 2, child: action!),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
            ],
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
    required this.icon,
    required this.onPressed,
    this.center = false,
  });
  final String label;
  final IconData icon;
  final VoidCallback? onPressed;
  final bool center;

  @override
  Widget build(BuildContext context) {
    final d = SpaceDesign.of(context);
    return TextButton(
      onPressed: onPressed,
      style: TextButton.styleFrom(
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 7),
        minimumSize: const Size(42, 46),
        foregroundColor: d.link,
        textStyle: const TextStyle(
          fontSize: 14,
          fontWeight: FontWeight.w700,
          height: 1.32,
        ),
      ),
      child: Row(
        children: [
          SpaceIcon(icon, size: 18),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              label,
              textAlign: center ? TextAlign.center : TextAlign.start,
            ),
          ),
          SpaceIcon(Icons.chevron_right_rounded, size: 18, color: d.sub),
        ],
      ),
    );
  }
}

class AccessHelp extends StatelessWidget {
  const AccessHelp({super.key});
  @override
  Widget build(BuildContext context) => AccessLink(
    label: tt('Help'),
    icon: Icons.chat_bubble_outline,
    onPressed: () async {
      FocusManager.instance.primaryFocus?.unfocus();
      final destination = await showModalBottomSheet<Widget>(
        context: context,
        useSafeArea: true,
        showDragHandle: true,
        builder: (sheet) => SafeArea(
          top: false,
          child: ListView(
            shrinkWrap: true,
            padding: const EdgeInsets.fromLTRB(18, 0, 18, 16),
            children: [
              AccessLink(
                icon: Icons.help_outline,
                label: tt('Help'),
                onPressed: () => Navigator.pop(sheet, const FaqScreen()),
              ),
              AccessLink(
                icon: Icons.mail_outline,
                label: tt('Contact us'),
                onPressed: () => Navigator.pop(
                  sheet,
                  const SupportFormScreen(kind: 'contact'),
                ),
              ),
              AccessLink(
                icon: Icons.bug_report_outlined,
                label: tt('Report a problem'),
                onPressed: () => Navigator.pop(
                  sheet,
                  const SupportFormScreen(kind: 'issue'),
                ),
              ),
            ],
          ),
        ),
      );
      if (destination != null && context.mounted) {
        await Navigator.of(context)
            .push<void>(MaterialPageRoute<void>(builder: (_) => destination));
      }
    },
  );
}
