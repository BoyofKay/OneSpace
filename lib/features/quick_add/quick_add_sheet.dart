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
    return SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsetsDirectional.fromSTEB(16, 0, 16, 24),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Semantics(
              header: true,
              child: Text(
                tt('Quick add'),
                style: theme.textTheme.headlineMedium,
              ),
            ),
            const SizedBox(height: 6),
            Text(tt('Review who can see each item before saving.')),
            const SizedBox(height: 16),
            LayoutBuilder(
              builder: (context, box) {
                final two =
                    box.maxWidth >= 340 &&
                    MediaQuery.textScalerOf(context).scale(16) <= 21;
                final width = two ? (box.maxWidth - 10) / 2 : box.maxWidth;
                return Wrap(
                  spacing: 10,
                  runSpacing: 5,
                  children: [
                    for (final kind in choices)
                      SizedBox(
                        width: width,
                        child: Material(
                          color: choices.indexOf(kind) < 2
                              ? theme.colorScheme.primaryContainer
                              : theme.colorScheme.surface,
                          borderRadius: BorderRadius.circular(20),
                          clipBehavior: Clip.antiAlias,
                          child: Semantics(
                            button: true,
                            child: InkWell(
                              key: ValueKey(kind),
                              onTap: () => Navigator.pop(context, kind),
                              child: Padding(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 12,
                                  vertical: 16,
                                ),
                                child: Row(
                                  children: [
                                    Icon(
                                      kind.icon,
                                      color: theme.colorScheme.primary,
                                    ),
                                    const SizedBox(width: 10),
                                    Expanded(
                                      child: Text(
                                        tt(kind.label),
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
                  ],
                );
              },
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
    QuickAddKind.gift => const OccasionsScreen(),
    QuickAddKind.trip => TripEditor(spaceId: spaceId),
    QuickAddKind.memory => MemoryEditorScreen(spaceId: spaceId),
    QuickAddKind.feeling => CheckinEditor(spaceId: spaceId),
    QuickAddKind.letter => CoupleLetterEditor(spaceId: spaceId),
  };
  return Navigator.of(context)
      .push<void>(MaterialPageRoute<void>(builder: (_) => page));
}
