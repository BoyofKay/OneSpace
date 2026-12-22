import 'package:onespace/features/subscriptions/subscription_access.dart';

import 'form_kit.dart';

import 'package:onespace/theme/space_design.dart';
import 'package:onespace/theme/editor_art.dart';
import 'package:onespace/theme/space_icon.dart';
import 'package:material_ui/material_ui.dart';
import 'package:onespace/l10n/phrases.dart';
import 'package:onespace/theme/petal_canvas.dart';

/// End the text session *before* a touch opens another route. Otherwise the
/// navigator can restore the previous field's focus as its menu closes.
/// Flutter excludes touches inside the field and its TextFieldTapRegion.
class EditorFocusPolicy extends StatelessWidget {
  const EditorFocusPolicy({super.key, required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) => Actions(
    actions: {
      EditableTextTapOutsideIntent:
          CallbackAction<EditableTextTapOutsideIntent>(
            onInvoke: (intent) {
              intent.focusNode.unfocus();
              return null;
            },
          ),
    },
    child: child,
  );
}

/// Painted in the app bar's existing bounds. No title padding, extra header
/// row, focus target or hit area, even in landscape or with large type.
class EditorIllustration extends StatelessWidget {
  const EditorIllustration(this.symbol, {super.key});
  final IconData symbol;
  @override
  Widget build(BuildContext context) {
    if (MediaQuery.highContrastOf(context)) return const SizedBox.shrink();
    final bar = context.findAncestorWidgetOfExactType<AppBar>();
    final heading = context.findAncestorWidgetOfExactType<EditorHeading>();
    final theme = Theme.of(context);
    final label = bar?.title;
    final title = heading?.title ?? (label is Text ? label.data : null);
    final style = heading != null
        ? theme.textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w700)
        : label is Text && label.style != null
        ? label.style
        : theme.appBarTheme.titleTextStyle ?? theme.textTheme.titleLarge;
    final trailing = (bar?.actions?.length ?? 0) * kToolbarHeight;
    final scaler = MediaQuery.textScalerOf(context);
    final dir = Directionality.of(context);
    // Keep space for the route's back affordance even as it animates in.
    // Drawing is secondary to text. In a crowded bar it becomes a watermark.
    final start = bar == null ? 0.0 : kToolbarHeight + 16;
    double occupied = 0;
    if (title != null) {
      final text = TextPainter(
        text: TextSpan(text: title, style: style),
        textDirection: dir,
        textScaler: scaler,
        maxLines: 1,
        locale: Localizations.maybeLocaleOf(context),
      )..layout();
      occupied = text.width;
      text.dispose();
    }
    return IgnorePointer(
      child: ExcludeSemantics(
        child: LayoutBuilder(
          builder: (context, constraints) {
            final room = constraints.maxWidth - occupied - start - trailing;
            final density = ((room - 44) / 48).clamp(0.0, 1.0);
            return Padding(
              padding: EdgeInsetsDirectional.only(end: trailing),
              child: Align(
                alignment: AlignmentDirectional.bottomEnd,
                child: Opacity(
                  opacity: .085 + density * .915,
                  child: EditorArt(symbol: symbol),
                ),
              ),
            );
          },
        ),
      ),
    );
  }
}

/// Editor sheets use the same treatment as pages. The illustration never
/// takes focus or displaces the first field in high contrast mode.
class EditorHeading extends StatelessWidget {
  const EditorHeading({
    super.key,
    required this.title,
    required this.icon,
    this.detail,
    this.scope,
  });
  final String title;
  final IconData icon;
  final String? detail;
  final Widget? scope;

  @override
  Widget build(BuildContext context) {
    final colors = SpaceDesign.of(context);
    final size = MediaQuery.sizeOf(context);
    final tallType = MediaQuery.textScalerOf(context).scale(16) > 20;
    return LayoutBuilder(
      builder: (context, box) {
        final width = box.maxWidth.isFinite ? box.maxWidth : size.width;
        final sizeArt = (size.width * .24)
            .clamp(60.0, 101.0)
            .clamp(0.0, width * (tallType ? .21 : .30));
        final textSize = (size.width * (title.length > 17 ? .062 : .069)).clamp(
          21.0,
          29.0,
        );
        return SizedBox(
          width: width,
          child: Row(
            children: [
              Expanded(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Flexible(
                      child: Semantics(
                        header: true,
                        child: Text(
                          title,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: colors.title(textSize).copyWith(height: 1.18),
                        ),
                      ),
                    ),
                    if (detail != null)
                      Text(
                        detail!,
                        style: Theme.of(context).textTheme.bodyMedium,
                      ),
                    ?scope,
                  ],
                ),
              ),
              SizedBox(
                width: sizeArt,
                height: sizeArt * .8125,
                child: MediaQuery.highContrastOf(context)
                    ? null
                    : IgnorePointer(
                        child: ExcludeSemantics(child: EditorArt(symbol: icon)),
                      ),
              ),
            ],
          ),
        );
      },
    );
  }
}

/// Insert this into the scrolling form at the appropriate reading position.
/// It uses the same metadata as the scope under the heading, including the
/// linked visibility and assignee rules of the specific editor.
class EditorDetails extends StatelessWidget {
  const EditorDetails({super.key});
  @override
  Widget build(BuildContext context) =>
      context
          .dependOnInheritedWidgetOfExactType<_InlineDetails>()
          ?.source
          ?.details() ??
      const SizedBox.shrink();
}

class _InlineDetails extends InheritedWidget {
  const _InlineDetails({required this.source, required super.child});
  final MetaStrip? source;
  @override
  bool updateShouldNotify(_InlineDetails oldWidget) =>
      source != oldWidget.source;
}

AppBar _headingBar(
  BuildContext context,
  String title,
  IconData icon, {
  Widget? scope,
  List<Widget> actions = const [],
}) {
  final screen = MediaQuery.sizeOf(context);
  final compact = screen.height - MediaQuery.viewInsetsOf(context).bottom < 360;
  final large = MediaQuery.textScalerOf(context).scale(16) > 20;
  return AppBar(
    toolbarHeight: compact ? 78 : (large ? 118 : 98),
    backgroundColor: Colors.transparent,
    scrolledUnderElevation: 0,
    elevation: 0,
    centerTitle: false,
    leadingWidth: 46,
    titleSpacing: Navigator.canPop(context) ? 0 : 18,
    title: Padding(
      padding: const EdgeInsetsDirectional.only(end: 8),
      child: EditorHeading(title: title, icon: icon, scope: scope),
    ),
    actions: actions,
  );
}

/// R55 (Ahmed, 15 Nov): every "Add new …" / "Edit …" page looks and behaves
/// the same way.
///
/// * Cancel and Save are pinned at the bottom of the page.
/// * Save is enabled only when something changed AND every required field
///   (marked with *) is filled.
/// * Leaving with unsaved changes asks "Discard changes?" first.
class EditorScaffold extends StatelessWidget {
  const EditorScaffold({
    super.key,
    required this.title,
    required this.body,
    this.illustration = Icons.draw_outlined,
    required this.isChanged,
    required this.isComplete,
    required this.onSave,
    this.listenTo = const [],
    this.saving = false,
    this.saveLabel = 'Save',
    this.isNew = false,
    this.requiresSubscription = true,
    this.actions = const [],
    this.missingHint = 'Fill in the fields marked *',
    this.meta,
    this.detailsInBody = false,
  });

  final String title;
  final Widget body;
  final IconData illustration;

  /// Something differs from what the page opened with.
  final bool Function() isChanged;

  /// Every required (*) field is filled.
  final bool Function() isComplete;

  /// Text fields to watch so Save turns on/off while typing.
  final List<Listenable> listenTo;
  final bool saving;

  /// New items can be saved as soon as required fields are filled (even when
  /// pre-filled); existing ones only once something changed.
  final bool isNew;

  /// Some forms use isNew only to enable Save on a prefilled edit.
  /// Account operations and support must stay available at all times.
  final bool requiresSubscription;
  final VoidCallback onSave;
  final String saveLabel;
  final List<Widget> actions;
  final String? missingHint;

  /// A [MetaStrip] presents scope below the title and the remaining fields
  /// in [EditorDetails] or above the save action.
  final Widget? meta;
  final bool detailsInBody;

  static Future<bool> confirmDiscard(BuildContext context) async =>
      await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          scrollable: true,
          title: Text(tt('Discard changes?')),
          content: Text(tt('What you changed on this page will not be saved.')),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: Text(tt('Keep editing')),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: Text(tt('Discard')),
            ),
          ],
        ),
      ) ??
      false;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: Listenable.merge(listenTo),
    builder: (context, _) {
      final theme = Theme.of(context);
      final strip = meta is MetaStrip ? meta as MetaStrip : null;
      final dirty = isChanged();
      final complete = isComplete();
      final canSave = (isNew || dirty) && complete && !saving;
      final blocked =
          isNew &&
          requiresSubscription &&
          SubscriptionScope.watch(context)?.blocked == true;
      return PopScope(
        canPop: !dirty || saving,
        onPopInvokedWithResult: (didPop, _) async {
          if (didPop) return;
          if (await confirmDiscard(context) && context.mounted) {
            Navigator.of(context).pop();
          }
        },
        child: SpacePaper(
          EditorArt.section(illustration),
          child: Scaffold(
            backgroundColor: Colors.transparent,
            appBar: _headingBar(
              context,
              tt(title),
              illustration,
              scope: strip,
              actions: actions,
            ),
            body: _EditorLayout(
              content: _InlineDetails(source: strip, child: body),
              meta: strip == null
                  ? meta
                  : !detailsInBody && strip.hasDetails
                  ? strip.details()
                  : null,
              hint: blocked
                  ? (OneSpacePhrases.arabic
                        ? 'اشترك لإضافة عناصر جديدة'
                        : 'Subscribe to create new items')
                  : complete
                  ? null
                  : missingHint,
              actions: Row(
                children: [
                  Expanded(
                    child: TextButton(
                      onPressed: saving
                          ? null
                          : () => Navigator.of(context).maybePop(),
                      style: TextButton.styleFrom(
                        padding: const EdgeInsets.symmetric(horizontal: 4),
                        minimumSize: const Size(48, 48),
                      ),
                      child: Text(tt('Cancel'), textAlign: TextAlign.center),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    flex: 2,
                    child: FilledButton(
                      style: FilledButton.styleFrom(
                        minimumSize: const Size(48, 48),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 11,
                        ),
                        foregroundColor: Colors.white,
                        backgroundColor: SpaceDesign.blue,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(16),
                        ),
                        disabledForegroundColor:
                            theme.colorScheme.onSurfaceVariant,
                        disabledBackgroundColor:
                            theme.colorScheme.surfaceContainerHighest,
                      ),
                      onPressed: blocked
                          ? () => SubscriptionScope.open(context)
                          : canSave
                          ? onSave
                          : null,
                      child: saving
                          ? const SizedBox.square(
                              dimension: 18,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Flexible(
                                  child: Text(
                                    blocked
                                        ? (OneSpacePhrases.arabic
                                              ? 'الاشتراك'
                                              : 'Subscription')
                                        : tt(saveLabel),
                                    textAlign: TextAlign.center,
                                  ),
                                ),
                                if (!blocked &&
                                    canSave &&
                                    saveLabel == 'Save') ...[
                                  const SizedBox(width: 7),
                                  const SpaceIcon(
                                    Icons.check_rounded,
                                    size: 18,
                                  ),
                                ],
                                if (!blocked &&
                                    canSave &&
                                    saveLabel == 'Next') ...[
                                  const SizedBox(width: 7),
                                  const SpaceIcon(
                                    Icons.arrow_forward_rounded,
                                    size: 18,
                                  ),
                                ],
                              ],
                            ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      );
    },
  );
}

/// Keep controls in the resized body so a software keyboard cannot cover
/// the save action. On shallow screens, place metadata alongside the buttons.
class _EditorLayout extends StatelessWidget {
  const _EditorLayout({
    required this.content,
    required this.actions,
    this.meta,
    this.hint,
  });
  final Widget content;
  final Widget? meta, actions;
  final String? hint;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return SafeArea(
      top: false,
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 760),
          child: LayoutBuilder(
            builder: (context, box) {
              final compact = box.maxHeight < 365;
              final sideBySide = compact && box.maxWidth >= 580 && meta != null;
              final showHint = hint != null && !compact;
              final fields = meta == null
                  ? null
                  : Align(
                      alignment: AlignmentDirectional.centerStart,
                      child: compact
                          ? SingleChildScrollView(
                              primary: false,
                              scrollDirection: Axis.horizontal,
                              child: meta,
                            )
                          : meta,
                    );
              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Expanded(
                    child: PageArrival(
                      child: GestureDetector(
                        behavior: HitTestBehavior.translucent,
                        onTap: () =>
                            FocusManager.instance.primaryFocus?.unfocus(),
                        child: content,
                      ),
                    ),
                  ),
                  if (actions != null)
                    ConstrainedBox(
                      constraints: BoxConstraints(
                        maxHeight: box.maxHeight * (compact ? .5 : .43),
                      ),
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          color: SpaceDesign.of(context).nav,
                        ),
                        child: SingleChildScrollView(
                          reverse: true,
                          primary: false,
                          padding: EdgeInsets.symmetric(
                            horizontal: 16,
                            vertical: compact ? 3 : 9,
                          ),
                          child: sideBySide
                              ? Row(
                                  children: [
                                    Expanded(child: fields!),
                                    const SizedBox(width: 12),
                                    SizedBox(width: 245, child: actions!),
                                  ],
                                )
                              : Column(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    ?fields,
                                    if (showHint)
                                      Padding(
                                        padding: const EdgeInsets.only(
                                          bottom: 5,
                                        ),
                                        child: Text(
                                          tt(hint!),
                                          textAlign: TextAlign.center,
                                          style: theme.textTheme.bodySmall
                                              ?.copyWith(
                                                color: scheme.onSurfaceVariant,
                                              ),
                                        ),
                                      ),
                                    actions!,
                                  ],
                                ),
                        ),
                      ),
                    ),
                ],
              );
            },
          ),
        ),
      ),
    );
  }
}

/// "Title *" for a required field label.
String requiredLabel(String label) => '$label *';

/// Tracks whether a form differs from its starting point. Each editor gives a
/// [signature] of its current values; [mark] records the starting point.
mixin FormChangeTracker<T extends StatefulWidget> on State<T> {
  String? _start;

  /// The current form values in one string.
  String get signature;

  /// Records the current values as the starting point (also after a save).
  void markClean() => _start = signature;

  /// The first call records the starting point, so editors need no setup.
  bool get changed {
    _start ??= signature;
    return signature != _start;
  }
}

/// The add buttons: one pinned button at the lower right of every screen.
class AddFab extends StatelessWidget {
  const AddFab({
    super.key,
    required this.label,
    required this.onPressed,
    this.heroTag,
  });
  final String label;
  final VoidCallback? onPressed;
  final Object? heroTag;
  @override
  Widget build(BuildContext context) => FloatingActionButton(
    heroTag: heroTag ?? label,
    tooltip: tt(label),
    onPressed: onPressed == null
        ? null
        : () {
            FocusManager.instance.primaryFocus?.unfocus();
            if (SubscriptionScope.allowNew(context)) onPressed!();
          },
    elevation: 0,
    highlightElevation: 0,
    shape: const CircleBorder(),
    backgroundColor: SpaceDesign.blue,
    foregroundColor: Colors.white,
    child: const SpaceIcon(Icons.add, size: 29),
  );
}

class AddFabOption {
  const AddFabOption(this.label, this.icon, this.onPressed, {this.art});
  final String label;
  final IconData icon;
  final VoidCallback onPressed;
  final String? art;
}

/// Keep the list unobstructed. The sheet is dismissible with system Back
/// and its complete rows are targets even with large Arabic text.
class AddFabMenu extends StatelessWidget {
  const AddFabMenu({super.key, required this.label, required this.options});
  final String label;
  final List<AddFabOption> options;

  Future<void> _choose(BuildContext context) async {
    final action = await showModalBottomSheet<AddFabOption>(
      context: context,
      useSafeArea: true,
      showDragHandle: true,
      builder: (sheet) => SafeArea(
        top: false,
        child: ListView(
          shrinkWrap: true,
          padding: const EdgeInsets.fromLTRB(12, 0, 12, 16),
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(10, 0, 10, 10),
              child: Text(tt(label), style: SpaceDesign.of(sheet).title(24)),
            ),
            for (final option in options)
              ListTile(
                leading: option.art == null
                    ? SpaceIcon(option.icon)
                    : SpaceArt(option.art!, width: 48),
                title: Text(tt(option.label)),
                trailing: const SpaceIcon(Icons.chevron_right),
                onTap: () => Navigator.of(sheet).pop(option),
              ),
          ],
        ),
      ),
    );
    if (context.mounted) action?.onPressed();
  }

  @override
  Widget build(BuildContext context) => AddFab(
    heroTag: 'fab-$label',
    label: label,
    onPressed: () => _choose(context),
  );
}

/// One text field on a [FormPage].
class FormFieldSpec {
  const FormFieldSpec(
    this.label, {
    this.initial = '',
    this.required = false,
    this.maxLength = 500,
    this.lines = 1,
    this.hint,
    this.keyboard,
  });
  final String label, initial;
  final bool required;
  final int maxLength, lines;
  final String? hint;
  final TextInputType? keyboard;
}

/// R56: a small full-page form for edits that used to be pop-ups.
/// Returns the trimmed values in field order, or null on Cancel/back.
Future<List<String>?> showFormPage(
  BuildContext context, {
  required String title,
  IconData illustration = Icons.draw_outlined,
  required List<FormFieldSpec> fields,
  String saveLabel = 'Save',
  String? intro,
  bool isNew = false,
}) => Navigator.of(context).push<List<String>>(
  MaterialPageRoute<List<String>>(
    builder: (_) => _FormPage(
      title: title,
      illustration: illustration,
      fields: fields,
      saveLabel: saveLabel,
      intro: intro,
      isNew: isNew,
    ),
  ),
);

class _FormPage extends StatefulWidget {
  const _FormPage({
    required this.title,
    required this.illustration,
    required this.fields,
    required this.saveLabel,
    this.intro,
    this.isNew = false,
  });
  final String title, saveLabel;
  final IconData illustration;
  final String? intro;
  final bool isNew;
  final List<FormFieldSpec> fields;
  @override
  State<_FormPage> createState() => _FormPageState();
}

class _FormPageState extends State<_FormPage> {
  late final controllers = [
    for (final f in widget.fields) TextEditingController(text: f.initial),
  ];

  @override
  void dispose() {
    for (final c in controllers) {
      c.dispose();
    }
    super.dispose();
  }

  bool get _changed {
    for (var i = 0; i < controllers.length; i++) {
      if (controllers[i].text != widget.fields[i].initial) return true;
    }
    return false;
  }

  bool get _complete {
    for (var i = 0; i < controllers.length; i++) {
      if (widget.fields[i].required && controllers[i].text.trim().isEmpty) {
        return false;
      }
    }
    return true;
  }

  @override
  Widget build(BuildContext context) => EditorScaffold(
    title: widget.title,
    illustration: widget.illustration,
    // These prompts edit existing activities, even if the reason is blank.
    isNew: widget.isNew,
    requiresSubscription: false,
    isChanged: () => _changed,
    isComplete: () => _complete,
    listenTo: controllers,
    saveLabel: widget.saveLabel,
    missingHint: widget.fields.any((f) => f.required)
        ? 'Fill in the fields marked *'
        : null,
    onSave: () =>
        Navigator.pop(context, [for (final c in controllers) c.text.trim()]),
    body: ListView(
      keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
      padding: const EdgeInsets.all(18),
      children: [
        if (widget.intro != null)
          Padding(
            padding: const EdgeInsets.only(bottom: 14),
            child: Text(
              tt(widget.intro!),
              style: Theme.of(context).textTheme.bodyMedium,
            ),
          ),
        for (var i = 0; i < widget.fields.length; i++)
          Padding(
            padding: const EdgeInsets.only(bottom: 6),
            child: TextField(
              controller: controllers[i],
              style: i == 0 && widget.fields[i].lines == 1
                  ? TextStyle(
                      fontSize: 20,
                      fontWeight: FontWeight.w700,
                      color: SpaceDesign.of(context).ink,
                    )
                  : null,
              autofocus: false,
              maxLength: widget.fields[i].maxLength,
              minLines: widget.fields[i].lines,
              maxLines: widget.fields[i].lines == 1
                  ? 1
                  : widget.fields[i].lines + 6,
              keyboardType: widget.fields[i].keyboard,
              textCapitalization: TextCapitalization.sentences,
              decoration: InputDecoration(
                filled: true,
                fillColor: i == 0
                    ? SpaceDesign.of(context).tint('blue')
                    : SpaceDesign.of(context).soft,
                floatingLabelBehavior: FloatingLabelBehavior.always,
                labelText: widget.fields[i].required
                    ? requiredLabel(tt(widget.fields[i].label))
                    : tt(widget.fields[i].label),
                hintText: widget.fields[i].hint == null
                    ? null
                    : tt(widget.fields[i].hint!),
                alignLabelWithHint: widget.fields[i].lines > 1,
              ),
            ),
          ),
      ],
    ),
  );
}

/// R56: a page drop-in for an old AlertDialog editor (same title/content/
/// actions), so the form logic is unchanged but it opens as a subpage with
/// its buttons pinned at the bottom.
class EditorPage extends StatelessWidget {
  const EditorPage({
    super.key,
    required this.title,
    this.illustration = Icons.draw_outlined,
    required this.content,
    this.actions = const [],
  });
  final Widget title;
  final IconData illustration;
  final Widget content;
  final List<Widget> actions;
  @override
  Widget build(BuildContext context) {
    final text = title is Text ? (title as Text).data : null;
    return SpacePaper(
      EditorArt.section(illustration),
      child: Scaffold(
        backgroundColor: Colors.transparent,
        appBar: text == null
            ? AppBar(
                title: title,
                flexibleSpace: EditorIllustration(illustration),
              )
            : _headingBar(context, text, illustration),
        body: _EditorLayout(
          content: SingleChildScrollView(
            keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
            padding: const EdgeInsetsDirectional.fromSTEB(18, 12, 18, 24),
            child: content,
          ),
          actions: actions.isEmpty
              ? null
              : Row(
                  children: [
                    for (var i = 0; i < actions.length; i++) ...[
                      if (i > 0) const SizedBox(width: 12),
                      Expanded(
                        flex: actions.length == 2 && i == 1 ? 2 : 1,
                        child: actions[i],
                      ),
                    ],
                  ],
                ),
        ),
      ),
    );
  }
}
