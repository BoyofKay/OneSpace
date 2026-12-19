import 'package:material_ui/material_ui.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../memories/memories_screen.dart';
import '../checkins/checkins_screen.dart';
import '../connect/couple_letters_screen.dart';
import '../connect/partner_gestures_screen.dart';
import '../connect/shared_experiences_screen.dart';
import '../quick_add/quick_add_sheet.dart';
import 'experience.dart';
import 'illustrated_hub.dart';
import '../../core/current_space_cache.dart';

import 'package:onespace/l10n/phrases.dart';
import 'package:onespace/core/space_members_cache.dart';

/// Start a conversation or respond to an existing request. The check-in
/// screen rechecks the recipient and expiry before it opens a response.
class SectionHub extends StatelessWidget {
  const SectionHub({
    super.key,
    required this.summary,
    required this.onOpen,
    required this.onAdd,
  });
  final ConnectionSummary? summary;
  final ValueChanged<Widget> onOpen;
  final ValueChanged<QuickAddKind> onAdd;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return ValueListenableBuilder<bool?>(
      valueListenable: CurrentSpaceCache.paired,
      builder: (context, paired, _) {
        final request = paired == true ? summary?.requestId : null;
        final unread = paired == true ? summary?.unread ?? 0 : 0;
        return ListView(
          padding: const EdgeInsetsDirectional.fromSTEB(16, 20, 16, 104),
          children: [
            HomeHeading(tt('Connect')),
            HomePanes(
              lead: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  HubCover(
                    kind: CoverKind.feeling,
                    eyebrow: tt('Daily check-in'),
                    title: request == null
                        ? tt('How are you feeling today?')
                        : tt('Your partner asked how you are feeling'),
                    action: tt(request == null ? 'Log a feeling' : 'Respond'),
                    onTap: () {
                      if (request != null) {
                        onOpen(CheckinsScreen(initialRequestId: request));
                      } else {
                        onAdd(QuickAddKind.feeling);
                      }
                    },
                  ),
                  const SizedBox(height: 14),
                  HomeAction(
                    title: tt('Daily check-ins'),
                    icon: Icons.history_rounded,
                    detail: tt('Journal and conversations'),
                    onTap: () => onOpen(const CheckinsScreen()),
                  ),
                  HomeAction(
                    title: tt('Write a letter'),
                    icon: Icons.edit_outlined,
                    detail: tt('Save a private draft'),
                    onTap: () => onAdd(QuickAddKind.letter),
                  ),
                  HomeAction(
                    icon: Icons.volunteer_activism_outlined,
                    title: tt('A little love'),
                    detail: paired == true
                        ? tt('Choose a gesture')
                        : tt('Send gestures once your partner joins.'),
                    color: colors.tertiary,
                    onTap: () => onOpen(const PartnerGesturesScreen()),
                  ),
                ],
              ),
              support: DestinationGrid(
                heading: tt('Letters and experiences'),
                children: [
                  HomeAction(
                    icon: Icons.mark_email_unread_outlined,
                    title: tt('Letters'),
                    count: unread > 0 ? unread : null,
                    detail: unread > 0
                        ? tt('{} unread').replaceFirst(
                            '{}',
                            MaterialLocalizations.of(context)
                                .formatDecimal(unread),
                          )
                        : tt(
                            'Private drafts, sent letters, replies and read status',
                          ),
                    onTap: () => onOpen(const CoupleLettersScreen()),
                  ),
                  HomeAction(
                    icon: Icons.movie_filter_outlined,
                    title: tt('Shared experiences'),
                    detail: tt(
                      'Movies, shows, music, books and games to enjoy together',
                    ),
                    color: colors.secondary,
                    onTap: () => onOpen(const SharedExperiencesScreen()),
                  ),
                  HomeAction(
                    icon: Icons.photo_library_outlined,
                    title: tt('Revisit memories'),
                    detail: tt('Open Memories in Library'),
                    color: colors.tertiary,
                    onTap: () => onOpen(const MemoriesScreen()),
                  ),
                ],
              ),
            ),
          ],
        );
      },
    );
  }
}

class RelationshipSettings extends StatefulWidget {
  const RelationshipSettings({super.key, this.compact = false});
  final bool compact;
  @override
  State<RelationshipSettings> createState() => _RelationshipSettingsState();
}

class _RelationshipSettingsState extends State<RelationshipSettings> {
  final db = Supabase.instance.client;
  String? spaceId;
  String mode = 'not_set';
  String savedMode = 'not_set';
  DateTime? last, next;
  bool loading = true, saving = false, paired = true;
  String? error;
  @override
  void initState() {
    super.initState();
    load();
  }

  Future<void> load() async {
    try {
      final id = await CurrentSpaceCache.instance.get();
      if (id == null) {
        if (mounted) setState(() => loading = false);
        return;
      }
      final row = await db
          .from('spaces')
          .select('relationship_mode,last_met_on,next_meet_on')
          .eq('id', id)
          .single();
      final members = await SpaceMembersCache.of(db, id);
      if (mounted) {
        setState(() {
          spaceId = id;
          paired = members.length == 2;
          mode = row['relationship_mode'] as String? ?? 'not_set';
          savedMode = mode;
          last = DateTime.tryParse(row['last_met_on'] as String? ?? '');
          next = DateTime.tryParse(row['next_meet_on'] as String? ?? '');
          loading = false;
        });
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          loading = false;
          error = 'Could not load relationship settings';
        });
      }
    }
  }

  String format(DateTime? d) =>
      d == null ? 'Not set' : '${d.day}/${d.month}/${d.year}';
  int? daysSince(DateTime? date) {
    if (date == null) return null;
    final now = DateTime.now();
    return DateTime(
      now.year,
      now.month,
      now.day,
    ).difference(DateTime(date.year, date.month, date.day)).inDays;
  }

  Future<void> save() async {
    if (spaceId == null) return;
    setState(() => saving = true);
    try {
      String? sqlDate(DateTime? d) => d == null
          ? null
          : '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';
      // 27 Nov 2026: a change of how we live goes through the same server
      // function as the Today icon, so the partner is notified and "apart" is
      // split into same or different time zones from both phones.
      final together = mode == 'living_together';
      final wasTogether = savedMode == 'living_together';
      if (mode != 'not_set' &&
          (savedMode == 'not_set' || together != wasTogether)) {
        mode = (await db.rpc(
          'set_how_we_live',
          params: {'p_together': together},
        )).toString();
        savedMode = mode;
      }
      await db
          .from('spaces')
          .update({'last_met_on': sqlDate(last), 'next_meet_on': sqlDate(next)})
          .eq('id', spaceId!);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(tt('Shared relationship settings saved'))),
        );
      }
    } catch (e) {
      if (mounted) setState(() => error = 'Unable to save: $e');
    } finally {
      if (mounted) setState(() => saving = false);
    }
  }

  Future<void> pick(bool previous) async {
    final now = DateTime.now();
    final selected = await showDatePicker(
      context: context,
      firstDate: DateTime(2000),
      lastDate: DateTime(2100),
      initialDate: (previous ? last : next) ?? now,
    );
    if (mounted && selected != null) {
      setState(() {
        if (previous) {
          last = selected;
        } else {
          next = selected;
        }
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    if (loading) {
      return const Padding(
        padding: EdgeInsets.all(18),
        child: LinearProgressIndicator(),
      );
    }
    if (spaceId == null) {
      return Card(
        child: Padding(
          padding: EdgeInsets.all(16),
          child: Text(tt('Connect your shared space first.')),
        ),
      );
    }
    // A space with one person has no relationship to describe yet.
    if (!paired) {
      return Card(
        elevation: 0,
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                tt('Our relationship'),
                style: Theme.of(context).textTheme.titleLarge,
              ),
              const SizedBox(height: 8),
              Text(
                tt(
                  'Living arrangement and meeting dates can be set once your partner joins.',
                ),
              ),
            ],
          ),
        ),
      );
    }
    final together = mode == 'living_together';
    final since = daysSince(last), until = daysSince(next);
    return Card(
      elevation: 0,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              tt('Our relationship'),
              style: Theme.of(context).textTheme.titleLarge,
            ),
            const SizedBox(height: 7),
            Text(
              tt('One shared setting, visible to both of you.'),
              style: Theme.of(context).textTheme.bodySmall,
            ),
            const SizedBox(height: 16),
            SegmentedButton<bool>(
              segments: [
                ButtonSegment(
                  value: false,
                  icon: Icon(Icons.flight_takeoff_outlined),
                  label: Text(tt('Living apart')),
                ),
                ButtonSegment(
                  value: true,
                  icon: Icon(Icons.home_outlined),
                  label: Text(tt('Together')),
                ),
              ],
              selected: {together},
              onSelectionChanged: saving
                  ? null
                  : (values) => setState(
                      () => mode = values.first
                          ? 'living_together'
                          : 'apart_different_tz',
                    ),
            ),
            const SizedBox(height: 10),
            Text(
              tt(
                together
                    ? 'Clocks and weather are hidden on Today. Your meaningful dates '
                          'and counters remain visible until you clear them.'
                    : 'Each partner sees their clock and selected city weather. '
                          'The phones automatically handle time zones and daylight saving.',
              ),
              style: Theme.of(context).textTheme.bodySmall,
            ),
            const Divider(height: 27),
            Text(
              tt('Our important dates'),
              style: Theme.of(context).textTheme.titleMedium,
            ),
            const SizedBox(height: 7),
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: const Icon(Icons.history_outlined),
              title: Text(tt('Last time we met')),
              subtitle: Text(
                tt(
                  last == null
                      ? 'Not set'
                      : format(last) +
                            (since != null && since >= 0
                                ? ' · ' + since.toString() + ' days ago'
                                : ''),
                ),
              ),
              onTap: saving ? null : () => pick(true),
              trailing: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (last != null)
                    IconButton(
                      tooltip: tt('Clear last met date'),
                      onPressed: saving
                          ? null
                          : () => setState(() => last = null),
                      icon: const Icon(Icons.clear),
                    ),
                  const Icon(Icons.edit_calendar_outlined),
                ],
              ),
            ),
            const Divider(height: 1),
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: const Icon(Icons.event_available_outlined),
              title: Text(tt('Our next meeting')),
              subtitle: Text(
                tt(
                  next == null
                      ? 'Not set'
                      : format(next) +
                            (until != null && until >= 0
                                ? ' · ' + until.toString() + ' days to go'
                                : until != null
                                ? ' · Meeting date passed'
                                : ''),
                ),
              ),
              onTap: saving ? null : () => pick(false),
              trailing: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (next != null)
                    IconButton(
                      tooltip: tt('Clear next meeting date'),
                      onPressed: saving
                          ? null
                          : () => setState(() => next = null),
                      icon: const Icon(Icons.clear),
                    ),
                  const Icon(Icons.edit_calendar_outlined),
                ],
              ),
            ),
            const SizedBox(height: 16),
            if (error != null)
              Text(
                tt(error!),
                style: TextStyle(color: Theme.of(context).colorScheme.error),
              ),
            FilledButton.icon(
              onPressed: saving ? null : save,
              icon: const Icon(Icons.check),
              label: Text(
                tt(saving ? tt('Saving…') : tt('Save for both of us')),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
