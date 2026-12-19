import 'package:material_ui/material_ui.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../memories/memories_screen.dart';
import '../checkins/checkins_screen.dart';
import '../connect/couple_letters_screen.dart';
import '../connect/partner_gestures_screen.dart';
import '../connect/shared_experiences_screen.dart';
import '../quick_add/quick_add_sheet.dart';
import 'experience.dart';
import '../connect/connect_surfaces.dart';
import '../../core/account_content_scope.dart';

import 'dart:ui' show ImageFilter;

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

  Future<void> _record(BuildContext context, int value) async {
    try {
      final db = Supabase.instance.client;
      final owner = db.auth.currentUser?.id;
      final id = await CurrentSpaceCache.instance.get();
      if (owner == null || id == null || !context.mounted) return;
      final scope = await AccountContentScope.load(db, legacySpaceId: id);
      if (!context.mounted ||
          db.auth.currentUser?.id != owner ||
          CurrentSpaceCache.hasSpace.value != true) {
        return;
      }
      final target = quickAddEditorSpace(scope, membershipId: id);
      onOpen(CheckinEditor(spaceId: target, initialMood: value));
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

  @override
  Widget build(BuildContext context) {
    final ar = OneSpacePhrases.arabic;
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final headline = theme.textTheme.headlineSmall?.copyWith(
      fontFamily: ar ? null : 'Editorial',
      fontSize: 26,
      fontWeight: FontWeight.w600,
      height: 1.13,
    );
    Widget row(IconData icon, String label, VoidCallback action) => Column(
      children: [
        ListTile(
          contentPadding: const EdgeInsets.symmetric(horizontal: 3),
          minLeadingWidth: 24,
          horizontalTitleGap: 14,
          visualDensity: VisualDensity.compact,
          title: Text(label, style: theme.textTheme.bodyLarge),
          leading: Icon(icon, size: 23, color: scheme.onSurface),
          trailing: Icon(
            Icons.arrow_forward_ios_rounded,
            size: 14,
            color: scheme.onSurface,
          ),
          onTap: action,
        ),
        Divider(
          indent: 40,
          thickness: .6,
          height: 1,
          color: scheme.onSurface.withValues(alpha: .18),
        ),
      ],
    );
    return ValueListenableBuilder<bool?>(
      valueListenable: CurrentSpaceCache.paired,
      builder: (context, paired, _) {
        final request = paired == true ? summary?.requestId : null;
        final unread = paired == true ? summary?.unread ?? 0 : 0;
        return ListView(
          padding: const EdgeInsetsDirectional.fromSTEB(17, 10, 17, 108),
          children: [
            HomePanes(
              lead: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Semantics(
                    header: true,
                    child: Text(
                      tt('Connect'),
                      style: theme.textTheme.headlineLarge?.copyWith(
                        fontSize: 48,
                        fontFamily: ar ? null : 'Editorial',
                        height: 1.1,
                        fontWeight: FontWeight.w600,
                        letterSpacing: ar ? 0 : -1.3,
                      ),
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    paired == true
                        ? (ar
                              ? 'ابقيا قريبين، وشاركا المزيد'
                              : 'STAY CLOSE, SHARE MORE')
                        : (ar ? 'لحظة لنفسك' : 'A MOMENT FOR YOU'),
                    style: theme.textTheme.labelMedium?.copyWith(
                      color: scheme.primary,
                      letterSpacing: ar ? 0 : 2.2,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: 14),
                  _EnvelopePreview(
                    unread: unread,
                    onTap: unread > 0
                        ? () => onOpen(const CoupleLettersScreen())
                        : () => onAdd(QuickAddKind.letter),
                  ),
                  const SizedBox(height: 15),
                  if (request != null)
                    ListTile(
                      contentPadding: EdgeInsets.zero,
                      title: Text(tt('Your partner asked how you are feeling')),
                      trailing: FilledButton(
                        onPressed: () =>
                            onOpen(CheckinsScreen(initialRequestId: request)),
                        child: Text(tt('Respond')),
                      ),
                    ),
                  Text(
                    ar ? 'كيف تشعر؟' : 'How are you feeling?',
                    style: headline,
                  ),
                  const SizedBox(height: 12),
                  MoodFaces(onChanged: (value) => _record(context, value)),
                  if (paired != true)
                    Align(
                      alignment: AlignmentDirectional.centerStart,
                      child: TextButton(
                        onPressed: () => onAdd(QuickAddKind.feeling),
                        child: Text(tt('Log a feeling')),
                      ),
                    ),
                ],
              ),
              support: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Divider(
                    height: 1,
                    thickness: .6,
                    color: scheme.onSurface.withValues(alpha: .2),
                  ),
                  const SizedBox(height: 12),
                  Text(
                    paired == true
                        ? (ar ? 'لكما معًا' : 'For the two of you')
                        : tt('Letters and experiences'),
                    style: headline,
                  ),
                  const SizedBox(height: 4),
                  if (paired == true)
                    row(
                      Icons.favorite_border_rounded,
                      ar ? 'أرسل بعض الحب' : 'Send a little love',
                      () => onOpen(const PartnerGesturesScreen()),
                    ),
                  row(
                    Icons.theaters_outlined,
                    tt('Shared experiences'),
                    () => onOpen(const SharedExperiencesScreen()),
                  ),
                  row(
                    Icons.history_rounded,
                    tt('Daily check-ins'),
                    () => onOpen(const CheckinsScreen()),
                  ),
                  row(
                    Icons.mail_outline_rounded,
                    tt('Letters'),
                    () => onOpen(const CoupleLettersScreen()),
                  ),
                  if (unread > 0)
                    row(
                      Icons.edit_outlined,
                      tt('Write a letter'),
                      () => onAdd(QuickAddKind.letter),
                    ),
                  if (paired == true)
                    row(
                      Icons.mood_outlined,
                      tt('Log a feeling'),
                      () => onAdd(QuickAddKind.feeling),
                    ),
                  row(
                    Icons.photo_library_outlined,
                    tt('Revisit memories'),
                    () => onOpen(const MemoriesScreen()),
                  ),
                  if (paired != true)
                    row(
                      Icons.favorite_border_rounded,
                      tt('A little love'),
                      () => onOpen(const PartnerGesturesScreen()),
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

class _EnvelopePreview extends StatelessWidget {
  const _EnvelopePreview({required this.unread, required this.onTap});
  final int unread;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) {
    final ar = OneSpacePhrases.arabic;
    final theme = Theme.of(context);
    final dark = theme.brightness == Brightness.dark;
    final radius = BorderRadius.circular(19);
    final title = unread > 0
        ? tt('{} unread').replaceFirst(
            '{}',
            MaterialLocalizations.of(context).formatDecimal(unread),
          )
        : tt('Write a letter');
    return Semantics(
      button: true,
      child: Material(
        clipBehavior: Clip.antiAlias,
        borderRadius: radius,
        color: theme.colorScheme.surfaceContainerHigh,
        child: InkWell(
          onTap: onTap,
          child: LayoutBuilder(
            builder: (context, box) => Container(
              constraints: BoxConstraints(
                minHeight: (box.maxWidth * .69).clamp(158.0, 300.0),
              ),
              alignment: AlignmentDirectional.bottomStart,
              padding: const EdgeInsets.all(10),
              decoration: const BoxDecoration(
                image: DecorationImage(
                  image: AssetImage('assets/editorial/letter.jpg'),
                  fit: BoxFit.cover,
                  onError: _ignoreMissingImage,
                ),
              ),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(15),
                child: BackdropFilter(
                  filter: ImageFilter.blur(sigmaX: 12, sigmaY: 12),
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 13,
                      vertical: 14,
                    ),
                    decoration: BoxDecoration(
                      color:
                          (dark
                                  ? const Color(0xff251a20)
                                  : const Color(0xfffff8f3))
                              .withValues(alpha: .86),
                      border: Border.all(color: Colors.white54, width: .7),
                      borderRadius: BorderRadius.circular(15),
                    ),
                    child: Row(
                      children: [
                        if (unread > 0) ...[
                          CircleAvatar(
                            radius: 5,
                            backgroundColor: theme.colorScheme.primary,
                          ),
                          const SizedBox(width: 9),
                        ],
                        Expanded(
                          child: Text(
                            title,
                            style: theme.textTheme.titleLarge?.copyWith(
                              fontFamily: ar ? null : 'Editorial',
                              fontStyle: ar ? null : FontStyle.italic,
                              fontSize: 20,
                            ),
                          ),
                        ),
                        if (unread > 0 &&
                            box.maxWidth >= 300 &&
                            MediaQuery.textScalerOf(context).scale(14) <
                                19) ...[
                          const SizedBox(width: 8),
                          Text(
                            tt('Letters'),
                            style: theme.textTheme.labelLarge,
                          ),
                        ],
                        const SizedBox(width: 8),
                        const Icon(Icons.arrow_forward_rounded, size: 18),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

void _ignoreMissingImage(Object error, StackTrace? stack) {}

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
