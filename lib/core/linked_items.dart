import 'package:onespace/theme/space_icon.dart';
import 'package:onespace/theme/scene.dart';
import 'package:material_ui/material_ui.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'app_env.dart';

import '../features/calendar/calendar_event_editor.dart';
import '../features/calendar/calendar_screen.dart';
import '../features/calendar/calendar_rules.dart';
import '../features/connect/shared_experiences_screen.dart';
import '../features/coordinate/activity_detail_screen.dart';
import '../features/memories/memories_screen.dart';
import '../features/notes/notes_screen.dart';
import '../features/occasions/occasions_screen.dart';
import '../features/plans/plans_screen.dart';
import '../features/reminders/reminders_screen.dart';
import '../features/trips/trips_screen.dart';

import 'package:onespace/l10n/phrases.dart';

/// R53 (spec 6, backlog B-17, decision D10): item kinds that can be linked.
enum LinkKind {
  activity('Activity', Icons.hub_outlined),
  trip('Trip', Icons.flight_takeoff_outlined),
  occasion('Occasion', Icons.card_giftcard_outlined),
  experience('Experience', Icons.movie_outlined),
  event('Event', Icons.event_outlined),
  reminder('Reminder', Icons.alarm_outlined),
  task('To-do', Icons.checklist_outlined),
  note('Note', Icons.sticky_note_2_outlined),
  memory('Memory', Icons.photo_album_outlined);

  const LinkKind(this.label, this.icon);
  final String label;
  final IconData icon;

  static LinkKind? parse(Object? raw) {
    for (final k in values) {
      if (k.name == raw?.toString()) return k;
    }
    return null;
  }
}

class LinkedItem {
  const LinkedItem({
    required this.kind,
    required this.id,
    required this.title,
    this.linkId,
  });
  final LinkKind kind;
  final String id, title;

  /// Null for built-in links (a reminder's own source) that cannot be unlinked here.
  final String? linkId;

  static List<LinkedItem> parseAll(Object? raw) {
    final found = <LinkedItem>[];
    for (final row in raw is List ? raw : const []) {
      if (row is! Map) continue;
      final kind = LinkKind.parse(row['kind']);
      final id = row['id']?.toString();
      if (kind == null || id == null) continue;
      found.add(
        LinkedItem(
          kind: kind,
          id: id,
          title: (row['title']?.toString().trim().isNotEmpty ?? false)
              ? row['title'].toString()
              : kind.label,
          linkId: row['link_id']?.toString(),
        ),
      );
    }
    found.sort(
      (a, b) => a.kind.index != b.kind.index
          ? a.kind.index.compareTo(b.kind.index)
          : a.title.compareTo(b.title),
    );
    return found;
  }
}

/// Opens any linked item on its own screen.
Future<void> openLinkedItem(BuildContext context, LinkKind kind, String id) {
  final Widget page = switch (kind) {
    LinkKind.activity => ActivityScreen(id: id),
    LinkKind.trip => TripsScreen(initialTripId: id),
    LinkKind.occasion => OccasionsScreen(initialPlanId: id),
    LinkKind.experience => SharedExperiencesScreen(initialExperienceId: id),
    LinkKind.event => CalendarScreen(initialEventId: id),
    LinkKind.reminder => RemindersScreen(initialReminderId: id),
    LinkKind.task => PlansScreen(focusTaskId: id),
    LinkKind.note => NotesScreen(initialNoteId: id),
    LinkKind.memory => MemoriesScreen(initialMemoryId: id),
  };
  return Navigator.of(context)
      .push<void>(MaterialPageRoute<void>(builder: (_) => page));
}

/// One horizontal strip of linked items (spec 6.3). Tap opens; long-press
/// offers Unlink. Shows nothing when there are no links; items the viewer
/// cannot see are never returned by the server.
class LinkedItemsStrip extends StatefulWidget {
  const LinkedItemsStrip({super.key, required this.kind, required this.id});
  final LinkKind kind;
  final String id;
  @override
  State<LinkedItemsStrip> createState() => LinkedItemsStripState();
}

class LinkedItemsStripState extends State<LinkedItemsStrip> {
  // Looked up lazily so screens that embed the strip still work where the
  // backend is not initialised (widget tests, previews).
  SupabaseClient get db => Supabase.instance.client;
  List<LinkedItem> items = const [];

  @override
  void initState() {
    super.initState();
    reload();
  }

  @override
  void didUpdateWidget(covariant LinkedItemsStrip old) {
    super.didUpdateWidget(old);
    if (old.id != widget.id) reload();
  }

  Future<void> reload() async {
    try {
      final raw = await db.rpc(
        'item_linked',
        params: {'p_kind': widget.kind.name, 'p_id': widget.id},
      );
      if (mounted) setState(() => items = LinkedItem.parseAll(raw));
    } catch (_) {
      /* Links are optional context; the item itself still works. */
    }
  }

  Future<void> _unlink(LinkedItem item) async {
    if (item.linkId == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            tt(
              'This link is part of the reminder itself. Edit the reminder to change it.',
            ),
          ),
        ),
      );
      return;
    }
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        scrollable: true,
        icon: SpaceIcon(
          Icons.link_off_rounded,
          color: Theme.of(ctx).colorScheme.primary,
        ),
        title: Text(tt('Unlink?')),
        content: Text(
          '"${item.title}" ${tt('stays as it is; only the link is removed.')}',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: Text(tt('Cancel')),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(tt('Unlink')),
          ),
        ],
      ),
    );
    if (ok != true) return;
    try {
      await db
          .from('item_links')
          .update({'unlinked_at': DateTime.now().toUtc().toIso8601String()})
          .eq('id', item.linkId!);
      await reload();
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(tt('Could not unlink.'))));
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    if (items.isEmpty) return const SizedBox.shrink();
    final theme = Theme.of(context);
    final c = theme.colorScheme;
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Row(
        children: [
          SpaceIcon(Icons.link_rounded, size: 18, color: c.onSurfaceVariant),
          const SizedBox(width: 5),
          Padding(
            padding: const EdgeInsetsDirectional.only(end: 10),
            child: Text(
              tt('Linked'),
              style: theme.textTheme.labelMedium?.copyWith(
                color: c.onSurfaceVariant,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
          for (final item in items)
            Padding(
              padding: const EdgeInsetsDirectional.only(end: 7),
              child: GestureDetector(
                onLongPress: () => _unlink(item),
                child: ActionChip(
                  shape: const StadiumBorder(),
                  backgroundColor: c.primary.withValues(alpha: .075),
                  side: BorderSide(color: c.primary.withValues(alpha: .13)),
                  avatar: SpaceIcon(item.kind.icon, size: 18, color: c.primary),
                  label: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 200),
                    child: Text(
                      tt(item.title),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.labelLarge?.copyWith(
                        color: c.onSurface,
                      ),
                    ),
                  ),
                  onPressed: () async {
                    await openLinkedItem(context, item.kind, item.id);
                    await reload();
                  },
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// What "Create from this" offers for a source item (spec 6.2).
enum CreateFromAction {
  reminder('Create reminder', Icons.alarm_add_outlined),
  calendar('Add to calendar', Icons.event_available_outlined),
  todo('Make a to-do', Icons.add_task_outlined),
  note('Add a note', Icons.note_add_outlined),
  turnIntoTrip('Turn into trip', Icons.flight_takeoff_outlined),
  leaveForAirport('Leave-for-airport reminder', Icons.local_taxi_outlined),
  checkIn('Online check-in reminder', Icons.airplane_ticket_outlined),
  preparation('Preparation reminder', Icons.checklist_rtl_outlined),
  planDate('Plan a date', Icons.favorite_outline);

  const CreateFromAction(this.label, this.icon);
  final String label;
  final IconData icon;

  /// Common actions first, then the ones that only make sense for [kind].
  /// Never offers to create the same kind of thing (an event is already on
  /// the calendar; occasions show on the calendar by themselves).
  static List<CreateFromAction> forKind(LinkKind kind) => [
    if (kind != LinkKind.reminder) reminder,
    if (kind != LinkKind.event && kind != LinkKind.occasion) calendar,
    if (kind != LinkKind.task) todo,
    if (kind != LinkKind.note) note,
    ...switch (kind) {
      LinkKind.activity => const [turnIntoTrip],
      LinkKind.trip => const [leaveForAirport, checkIn],
      LinkKind.occasion => const [preparation],
      LinkKind.experience => const [planDate],
      _ => const <CreateFromAction>[],
    },
  ];

  /// Pre-filled title for the new item.
  String titleFor(String source) => switch (this) {
    leaveForAirport => 'Leave for the airport · $source',
    checkIn => 'Online check-in · $source',
    preparation => 'Prepare for $source',
    planDate => 'Date: $source',
    turnIntoTrip => source,
    _ => source,
  };

  /// Pre-filled due time: trip day 6:00 AM, check-in the day before 9:00 AM,
  /// preparation a week before at 9:00 AM; otherwise none.
  DateTime? dueFor(DateTime? sourceDate) {
    if (sourceDate == null) return null;
    final day = DateTime(sourceDate.year, sourceDate.month, sourceDate.day);
    return switch (this) {
      leaveForAirport => day.add(const Duration(hours: 6)),
      checkIn =>
        day.subtract(const Duration(days: 1)).add(const Duration(hours: 9)),
      preparation =>
        day.subtract(const Duration(days: 7)).add(const Duration(hours: 9)),
      reminder => day.add(const Duration(hours: 9)),
      _ => null,
    };
  }
}

/// The "Create from this" button for an item's page or menu. The new item is
/// pre-filled (title, date, visibility) and linked automatically, both ways.
class CreateFromThisButton extends StatelessWidget {
  const CreateFromThisButton({
    super.key,
    required this.kind,
    required this.id,
    required this.spaceId,
    required this.title,
    this.date,
    this.stripKey,
    this.shared = true,
  });
  final LinkKind kind;
  final String id, spaceId, title;
  final DateTime? date;
  final bool shared;
  final GlobalKey<LinkedItemsStripState>? stripKey;

  @override
  Widget build(BuildContext context) => IconButton(
    tooltip: tt('Create from this'),
    icon: const SpaceIcon(Icons.add_link_rounded),
    onPressed: () => createFromThis(
      context,
      kind: kind,
      id: id,
      spaceId: spaceId,
      title: title,
      date: date,
      shared: shared,
      onLinked: () => stripKey?.currentState?.reload(),
    ),
  );
}

Future<void> createFromThis(
  BuildContext context, {
  required LinkKind kind,
  required String id,
  required String spaceId,
  required String title,
  DateTime? date,
  bool shared = true,
  VoidCallback? onLinked,
}) async {
  final action = await showModalBottomSheet<CreateFromAction>(
    context: context,
    showDragHandle: true,
    builder: (ctx) => SafeArea(
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Padding(
              padding: const EdgeInsetsDirectional.fromSTEB(16, 0, 16, 10),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(20),
                child: Stack(
                  alignment: AlignmentDirectional.centerStart,
                  children: [
                    const Positioned.fill(
                      child: SceneArt(mode: SceneMode.plan),
                    ),
                    Padding(
                      padding: const EdgeInsets.all(16),
                      child: Row(
                        children: [
                          SpaceIcon(
                            kind.icon,
                            color: Theme.of(ctx).colorScheme.primary,
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Text(
                              '${tt('Create from')} "$title"',
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: Theme.of(ctx).textTheme.titleMedium
                                  ?.copyWith(fontWeight: FontWeight.w700),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
            for (final a in CreateFromAction.forKind(kind))
              ListTile(
                contentPadding: const EdgeInsetsDirectional.fromSTEB(
                  20,
                  1,
                  16,
                  1,
                ),
                leading: Container(
                  width: 38,
                  height: 38,
                  decoration: BoxDecoration(
                    color: Theme.of(ctx).colorScheme.primary
                        .withValues(alpha: .09),
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: SpaceIcon(
                    a.icon,
                    size: 21,
                    color: Theme.of(ctx).colorScheme.primary,
                  ),
                ),
                title: Text(
                  tt(a.label),
                  style: Theme.of(ctx).textTheme.titleMedium,
                ),
                trailing: SpaceIcon(
                  Icons.chevron_right_rounded,
                  color: Theme.of(ctx).colorScheme.outline,
                ),
                onTap: () => Navigator.pop(ctx, a),
              ),
            const SizedBox(height: 8),
          ],
        ),
      ),
    ),
  );
  if (action == null || !context.mounted) return;
  final db = Supabase.instance.client;
  Future<void> link(LinkKind to, String toId) async {
    try {
      await db.from('item_links').insert({
        'space_id': spaceId,
        'from_kind': kind.name,
        'from_id': id,
        'to_kind': to.name,
        'to_id': toId,
      });
      onLinked?.call();
    } catch (_) {
      /* The new item exists either way; only the link failed. */
    }
  }

  final newTitle = action.titleFor(title);
  switch (action) {
    case CreateFromAction.reminder:
    case CreateFromAction.leaveForAirport:
    case CreateFromAction.checkIn:
    case CreateFromAction.preparation:
      await Navigator.of(context).push<bool>(
        MaterialPageRoute<bool>(
          builder: (_) => ReminderEditorScreen(
            spaceId: spaceId,
            initialTitle: newTitle,
            initialDue: action.dueFor(date),
            initialShared: shared,
            onCreated: (newId) => link(LinkKind.reminder, newId),
          ),
        ),
      );
    case CreateFromAction.calendar:
    case CreateFromAction.planDate:
      await Navigator.of(context).push<bool>(
        MaterialPageRoute<bool>(
          builder: (_) => CalendarEventEditor(
            spaceId: spaceId,
            initialTitle: newTitle,
            initialDate: date ?? DateTime.now(),
            onCreated: (newId) => link(LinkKind.event, newId),
          ),
        ),
      );
    case CreateFromAction.turnIntoTrip:
      await Navigator.of(context).push<bool>(
        MaterialPageRoute<bool>(
          builder: (_) => TripEditor(
            spaceId: spaceId,
            prefill: {'title': newTitle},
            onCreated: (newId) => link(LinkKind.trip, newId),
          ),
        ),
      );
    case CreateFromAction.todo:
      try {
        final personal = !OneSpaceEnv.usesLegacyBackend && !shared;
        final created = await db
            .from('tasks')
            .insert({
              if (personal)
                'private_space_id': db.auth.currentUser!.id
              else
                'space_id': spaceId,
              'created_by': db.auth.currentUser!.id,
              'title': newTitle,
              'status': 'open',
              'visibility': shared ? 'shared' : 'private',
              if (date != null) 'target_date': CalendarRules.sqlDate(date),
            })
            .select('id')
            .single();
        // A private task is never attached to a couple-owned link.
        if (!personal) await link(LinkKind.task, created['id'].toString());
        if (context.mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(
                personal
                    ? 'Private checklist created.'
                    : '${tt('To-do')} "$newTitle" ${tt('added and linked.')}',
              ),
              action: SnackBarAction(
                label: tt('Open'),
                onPressed: () => openLinkedItem(
                  context,
                  LinkKind.task,
                  created['id'].toString(),
                ),
              ),
            ),
          );
        }
      } catch (_) {
        if (context.mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text(tt('Could not add the to-do.'))),
          );
        }
      }
    case CreateFromAction.note:
      try {
        final personal = !OneSpaceEnv.usesLegacyBackend && !shared;
        final created = await db
            .from('notes')
            .insert({
              if (personal)
                'private_space_id': db.auth.currentUser!.id
              else
                'space_id': spaceId,
              'created_by': db.auth.currentUser!.id,
              'title': 'Notes · $newTitle',
              'body': '',
              'visibility': shared ? 'shared' : 'private',
            })
            .select('id')
            .single();
        // Never write private-note identifiers into a shared activity link.
        if (!personal) await link(LinkKind.note, created['id'].toString());
        if (context.mounted) {
          await openLinkedItem(
            context,
            LinkKind.note,
            created['id'].toString(),
          );
        }
      } catch (_) {
        if (context.mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text(tt('Could not add the note.'))),
          );
        }
      }
  }
}
