import 'package:onespace/theme/motion.dart';
import 'package:onespace/theme/space_icon.dart';

import '../../theme/editor_art.dart';

import 'package:material_ui/material_ui.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../core/account_content_scope.dart';
import '../../core/current_space_cache.dart';
import '../hubs/experience.dart';

import '../calendar/calendar_event_editor.dart';
import '../checkins/checkins_screen.dart';
import '../connect/couple_letters_screen.dart';
import '../coordinate/new_activity_screen.dart';
import '../memories/memories_screen.dart';
import '../notes/quill_note_editor_screen.dart';
import '../occasions/occasions_screen.dart';
import '../plans/plans_screen.dart';
import '../reminders/reminders_screen.dart';
import '../trips/trips_screen.dart';

import 'package:onespace/l10n/phrases.dart';

/// The Quick add choices (R71: + Daily feeling and Letter, so Quick add and
/// Share-in offer the same places).
enum QuickAddKind {
  reminder('Reminder', Icons.alarm_add_outlined),
  todo('To-do', Icons.add_task_outlined),
  event('Event', Icons.event_outlined),
  note('Note', Icons.note_add_outlined),
  research('Something to research', Icons.travel_explore_outlined),
  gift('Gift idea', Icons.card_giftcard_outlined),
  trip('Trip', Icons.flight_takeoff_outlined),
  memory('Story', Icons.add_photo_alternate_outlined),
  feeling('Daily feeling', Icons.mood_outlined),
  letter('Letter', Icons.mail_outline);

  const QuickAddKind(this.label, this.icon);
  final String label;
  final IconData icon;
}

/// The same ten draft routes everywhere. Reordering a view must never
/// change QuickAddKind.values (its order is also used by the share tray).
List<QuickAddKind> quickAddChoices(HomeDestination destination) {
  final first = switch (destination) {
    HomeDestination.today => const [
      QuickAddKind.reminder,
      QuickAddKind.todo,
      QuickAddKind.event,
      QuickAddKind.note,
    ],
    HomeDestination.plan => const [
      QuickAddKind.event,
      QuickAddKind.todo,
      QuickAddKind.reminder,
      QuickAddKind.research,
      QuickAddKind.trip,
      QuickAddKind.gift,
    ],
    HomeDestination.connect => const [
      QuickAddKind.feeling,
      QuickAddKind.letter,
    ],
    HomeDestination.library => const [QuickAddKind.note, QuickAddKind.memory],
  };
  return [
    ...first,
    ...QuickAddKind.values.where((kind) => !first.contains(kind)),
  ];
}

class QuickAddSheet extends StatelessWidget {
  const QuickAddSheet({super.key, required this.destination});
  final HomeDestination destination;

  @override
  Widget build(BuildContext context) {
    final choices = quickAddChoices(destination);
    final theme = Theme.of(context);
    final c = theme.colorScheme;
    final still = SpaceMotion.still(context);
    final contrast = MediaQuery.highContrastOf(context);
    final ar = OneSpacePhrases.arabic;
    final heading = switch (destination) {
      HomeDestination.today =>
        ar ? 'ماذا يدور في بالك؟' : 'What’s on your mind?',
      HomeDestination.library =>
        ar ? 'ما الذي تود الاحتفاظ به؟' : 'What would you like to keep?',
      HomeDestination.plan => ar ? 'ما خطتك؟' : 'What are you planning?',
      HomeDestination.connect =>
        ar ? 'ماذا تود أن تقول؟' : 'What would you like to say?',
    };
    // Match the object printed in the destination editor. Quick add uses
    // the ordinary action glyph as well, so a choice is still identifiable
    // in high contrast when decorative artwork is hidden.
    IconData illustration(QuickAddKind item) => switch (item) {
      QuickAddKind.reminder => Icons.alarm_rounded,
      QuickAddKind.todo => Icons.checklist_rounded,
      QuickAddKind.event => Icons.edit_calendar_outlined,
      QuickAddKind.note => Icons.edit_note_outlined,
      QuickAddKind.research => Icons.explore_outlined,
      QuickAddKind.gift => Icons.card_giftcard_outlined,
      QuickAddKind.trip => Icons.flight_takeoff_rounded,
      QuickAddKind.memory => Icons.photo_album_outlined,
      QuickAddKind.feeling => Icons.mood_outlined,
      QuickAddKind.letter => Icons.mail_outline_rounded,
    };
    Widget option(QuickAddKind item, bool featured) {
      final ink = switch (item) {
        QuickAddKind.note ||
        QuickAddKind.memory ||
        QuickAddKind.todo => c.tertiary,
        QuickAddKind.feeling ||
        QuickAddKind.letter ||
        QuickAddKind.gift => c.primary,
        _ => c.secondary,
      };
      final label = tt(item.label);
      final showArt = featured && !contrast;
      return Semantics(
        button: true,
        child: Material(
          type: MaterialType.transparency,
          child: Ink(
            decoration: !featured
                ? null
                : BoxDecoration(
                    borderRadius: BorderRadius.circular(20),
                    border: contrast ? Border.all(color: c.onSurface) : null,
                    gradient: contrast
                        ? null
                        : LinearGradient(
                            begin: AlignmentDirectional.topEnd,
                            end: AlignmentDirectional.bottomStart,
                            colors: [
                              ink.withValues(alpha: .15),
                              ink.withValues(alpha: .055),
                            ],
                          ),
                  ),
            child: InkWell(
              key: ValueKey(item),
              borderRadius: BorderRadius.circular(featured ? 20 : 14),
              onTap: () => Navigator.pop(context, item),
              child: ConstrainedBox(
                constraints: const BoxConstraints(minHeight: 48),
                child: showArt
                    ? Stack(
                        children: [
                          PositionedDirectional(
                            start: 44,
                            end: 2,
                            top: 6,
                            height: 56,
                            child: ExcludeSemantics(
                              child: EditorArt(symbol: illustration(item)),
                            ),
                          ),
                          // The caption has its own baseline outside the art slot.
                          Padding(
                            padding: const EdgeInsetsDirectional.fromSTEB(
                              14,
                              17,
                              10,
                              14,
                            ),
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                SpaceIcon(item.icon, color: ink, size: 26),
                                const SizedBox(height: 20),
                                Text(label, style: theme.textTheme.titleMedium),
                              ],
                            ),
                          ),
                        ],
                      )
                    : Padding(
                        padding: EdgeInsets.symmetric(
                          horizontal: contrast && featured ? 10 : 5,
                          vertical: 9,
                        ),
                        child: Row(
                          children: [
                            SpaceIcon(
                              item.icon,
                              size: 23,
                              color: contrast ? c.onSurface : ink,
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Text(
                                label,
                                style: theme.textTheme.titleSmall,
                              ),
                            ),
                          ],
                        ),
                      ),
              ),
            ),
          ),
        ),
      );
    }

    return SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsetsDirectional.fromSTEB(20, 0, 20, 22),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Expanded(
                  child: Semantics(
                    header: true,
                    child: Text(heading, style: theme.textTheme.headlineSmall),
                  ),
                ),
                IconButton(
                  tooltip: MaterialLocalizations.of(context).closeButtonTooltip,
                  icon: const SpaceIcon(Icons.close_rounded),
                  onPressed: () => Navigator.maybePop(context),
                ),
              ],
            ),
            const SizedBox(height: 14),
            LayoutBuilder(
              builder: (context, box) {
                final columns =
                    box.maxWidth >= 320 &&
                        MediaQuery.textScalerOf(context).scale(16) < 21
                    ? 2
                    : 1;
                // Paired actions share a height and arrive together. Keep
                // the option widgets outside the animation's build loop.
                final rows = [
                  for (int i = 0; i < choices.length; i += columns)
                    Padding(
                      padding: EdgeInsets.only(
                        top: i == 0
                            ? 0
                            : i == 2
                            ? 12
                            : 5,
                      ),
                      child: columns == 1
                          ? option(choices[i], i < 2)
                          : IntrinsicHeight(
                              child: Row(
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: [
                                  Expanded(child: option(choices[i], i < 2)),
                                  const SizedBox(width: 12),
                                  if (i + 1 < choices.length)
                                    Expanded(
                                      child: option(choices[i + 1], i + 1 < 2),
                                    )
                                  else
                                    const Spacer(),
                                ],
                              ),
                            ),
                    ),
                ];
                if (still) {
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: rows,
                  );
                }
                return TweenAnimationBuilder<double>(
                  tween: Tween(begin: 0.0, end: 1.0),
                  duration: SpaceMotion.change,
                  builder: (context, t, _) {
                    double offset(int row) {
                      final delay = .34 * row / rows.length;
                      final phase = ((t - delay) / .66).clamp(0.0, 1.0);
                      return 10 * (1 - Curves.easeOutCubic.transform(phase));
                    }

                    return Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        for (int i = 0; i < rows.length; i++)
                          Transform.translate(
                            offset: Offset(0, offset(i)),
                            child: rows[i],
                          ),
                      ],
                    );
                  },
                );
              },
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                SpaceIcon(
                  Icons.visibility_outlined,
                  size: 18,
                  color: c.onSurfaceVariant,
                ),
                const SizedBox(width: 9),
                Expanded(
                  child: Text(
                    tt('Review who can see each item before saving.'),
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: c.onSurfaceVariant,
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

/// Resolve membership at the time of the action, not from a saved Today
/// snapshot. Existing editors still resolve the precise write scope.
Future<void> showQuickAdd(
  BuildContext context, {
  required HomeDestination destination,
  QuickAddKind? direct,
}) async {
  final user = Supabase.instance.client.auth.currentUser?.id;
  if (user == null || CurrentSpaceCache.hasSpace.value != true) return;
  final kind =
      direct ??
      await showModalBottomSheet<QuickAddKind>(
        context: context,
        showDragHandle: true,
        sheetAnimationStyle: SpaceMotion.still(context)
            ? AnimationStyle.noAnimation
            : const AnimationStyle(
                duration: SpaceMotion.arrive,
                reverseDuration: SpaceMotion.tap,
              ),
        useSafeArea: true,
        isScrollControlled: true,
        constraints: BoxConstraints(
          maxWidth: 600,
          maxHeight: MediaQuery.sizeOf(context).height * .85,
        ),
        builder: (_) => QuickAddSheet(destination: destination),
      );
  if (kind == null || !context.mounted) return;
  try {
    final spaceId = await CurrentSpaceCache.instance.get();
    if (!context.mounted ||
        user != Supabase.instance.client.auth.currentUser?.id) {
      return;
    }
    if (spaceId == null || CurrentSpaceCache.hasSpace.value != true) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(tt('Join or create a space first'))),
      );
      return;
    }
    // Membership alone includes solo spaces. Match the feature editors:
    // an empty shared ID means account-only, never a solo membership ID.
    final scope = await AccountContentScope.load(
      Supabase.instance.client,
      legacySpaceId: spaceId,
    );
    if (!context.mounted ||
        user != Supabase.instance.client.auth.currentUser?.id) {
      return;
    }
    if (CurrentSpaceCache.hasSpace.value != true) return;
    await openQuickAdd(
      context,
      kind,
      spaceId: quickAddEditorSpace(scope, membershipId: spaceId),
      resolvedScope: scope,
    );
  } catch (_) {
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(tt('Could not open the editor. Please try again.')),
        ),
      );
    }
  }
}

/// A membership can exist without a shared write scope. Use the same
/// account-only sentinel as the feature's editor, or reject a stale scope.
String quickAddEditorSpace(
  AccountContentScope scope, {
  required String membershipId,
}) {
  if (!scope.canCreatePrivate ||
      membershipId.isEmpty ||
      (scope.memberSpaceId != null && scope.memberSpaceId != membershipId) ||
      (scope.sharedSpaceId != null && scope.sharedSpaceId != membershipId)) {
    throw StateError('Space changed');
  }
  return scope.sharedSpaceId ?? '';
}

/// Opens the draft page for [kind]. [title] and [details] pre-fill where the
/// page supports it (used by "Items to sort").
Future<void> openQuickAdd(
  BuildContext context,
  QuickAddKind kind, {
  required String spaceId,
  AccountContentScope? resolvedScope,
  String title = '',
  String details = '',
}) async {
  final scope = kind == QuickAddKind.research
      ? resolvedScope ??
            await AccountContentScope.load(
              Supabase.instance.client,
              legacySpaceId: spaceId,
            )
      : null;
  if (!context.mounted) return;
  final giftOwner = kind == QuickAddKind.gift
      ? Supabase.instance.client.auth.currentUser?.id
      : null;
  if (kind == QuickAddKind.gift && giftOwner == null) return;
  final Widget page = switch (kind) {
    QuickAddKind.reminder => ReminderEditorScreen(spaceId: spaceId),
    QuickAddKind.todo => const PlansScreen(startNewTask: true),
    QuickAddKind.event => CalendarEventEditor(
      spaceId: spaceId,
      initialDate: DateTime.now(),
    ),
    QuickAddKind.note => QuillNoteEditorScreen(spaceId: spaceId),
    QuickAddKind.research => NewActivityScreen(
      scope: scope!,
      initialTitle: title,
      initialDetails: details,
    ),
    QuickAddKind.gift => OccasionsScreen(
      gift: (owner: giftOwner!, title: title, notes: details),
    ),
    QuickAddKind.trip => TripEditor(spaceId: spaceId),
    QuickAddKind.memory => MemoryEditorScreen(spaceId: spaceId),
    QuickAddKind.feeling => CheckinEditor(spaceId: spaceId),
    QuickAddKind.letter => CoupleLetterEditor(spaceId: spaceId),
  };
  return Navigator.of(context)
      .push<void>(MaterialPageRoute<void>(builder: (_) => page));
}
