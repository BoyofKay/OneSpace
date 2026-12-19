import 'package:onespace/theme/destination_mark.dart';
import 'package:onespace/theme/space_icon.dart';
import 'package:material_ui/material_ui.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../memories/scrapbook_studio_screen.dart';
import '../memories/selfie_calendar_screen.dart';
import '../checkins/checkins_screen.dart';
import '../connect/couple_letters_screen.dart';
import '../connect/partner_gestures_screen.dart';
import '../connect/shared_experiences_screen.dart';
import '../quick_add/quick_add_sheet.dart';
import 'experience.dart';
import '../connect/connect_surfaces.dart';
import '../../core/account_content_scope.dart';

import '../connect/paper_sky.dart';

import '../../core/current_space_cache.dart';

import 'package:onespace/l10n/phrases.dart';
import 'package:onespace/core/space_members_cache.dart';

/// Start a conversation or respond to an existing request. The check-in
/// screen rechecks the recipient and expiry before it opens a response.
class SectionHub extends StatelessWidget {
  const SectionHub({super.key, required this.summary, required this.onOpen});
  final ConnectionSummary? summary;
  final ValueChanged<Widget> onOpen;

  // Resolve the active membership at the time of the tap. A solo account
  // must never pass its private account identifier as a shared space ID.
  Future<void> _openScoped(
    BuildContext context,
    Widget Function(String spaceId) destination,
  ) async {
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
      onOpen(destination(target));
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
    Widget row(DestinationArt art, String label, VoidCallback action) =>
        ConnectTile(
          title: label,
          navigate: true,
          symbol: DestinationMark(art),
          accent: art == DestinationArt.checkIns || art == DestinationArt.selfie
              ? scheme.tertiary
              : scheme.primary,
          onTap: action,
        );
    return ValueListenableBuilder<bool?>(
      valueListenable: CurrentSpaceCache.paired,
      builder: (context, paired, _) {
        final request = paired == true ? summary?.requestId : null;
        final unread = paired == true ? summary?.unread ?? 0 : 0;
        return ListView(
          padding: const EdgeInsetsDirectional.fromSTEB(17, 10, 17, 40),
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
                        fontSize: 42,
                        fontFamily: ar ? null : 'Editorial',
                        fontWeight: FontWeight.w600,
                        height: 1.08,
                        letterSpacing: ar ? 0 : -1.4,
                      ),
                    ),
                  ),
                  _EnvelopePreview(
                    unread: unread,
                    paired: paired == true,
                    onTap: () => onOpen(const CoupleLettersScreen()),
                  ),
                  const SizedBox(height: 15),
                  if (request != null)
                    WritingSheet(
                      tint: rose,
                      children: [
                        Text(
                          tt('Your partner asked how you are feeling'),
                          style: theme.textTheme.titleMedium,
                        ),
                        const SizedBox(height: 8),
                        FilledButton.icon(
                          onPressed: () =>
                              onOpen(CheckinsScreen(initialRequestId: request)),
                          icon: const SpaceIcon(Icons.forum_outlined),
                          label: Text(tt('Respond')),
                        ),
                      ],
                    ),
                  Text(
                    ar ? 'كيف تشعر؟' : 'How are you feeling?',
                    style: headline,
                  ),
                  const SizedBox(height: 14),
                  MoodFaces(
                    onChanged: (value) => _openScoped(
                      context,
                      (id) => CheckinEditor(spaceId: id, initialMood: value),
                    ),
                  ),
                  const SizedBox(height: 14),
                  ListTile(
                    leading: SpaceIcon(
                      Icons.favorite_border_rounded,
                      color: scheme.primary,
                    ),
                    title: Text(
                      paired == true
                          ? (ar ? 'أرسل بعض الحب' : 'Send a little love')
                          : tt('A little love'),
                    ),
                    contentPadding: const EdgeInsets.symmetric(horizontal: 4),
                    trailing: const SpaceIcon(Icons.arrow_forward_rounded),
                    onTap: () => onOpen(const PartnerGesturesScreen()),
                  ),
                ],
              ),
              support: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    paired == true
                        ? (ar ? 'لكما معًا' : 'For the two of you')
                        : (ar ? 'يومياتك وتجاربك' : 'Journal and experiences'),
                    style: headline,
                  ),
                  const SizedBox(height: 14),
                  ConnectShelf(
                    children: [
                      row(
                        DestinationArt.experiences,
                        tt('Shared experiences'),
                        () => onOpen(const SharedExperiencesScreen()),
                      ),
                      row(
                        DestinationArt.checkIns,
                        tt('Daily check-ins'),
                        () => onOpen(const CheckinsScreen()),
                      ),
                      row(
                        DestinationArt.scrapbook,
                        ar ? 'ألبومات الذكريات' : 'Scrapbooks',
                        () => _openScoped(
                          context,
                          (id) => ScrapbookStudioScreen(spaceId: id),
                        ),
                      ),
                      row(
                        DestinationArt.selfie,
                        ar ? 'تقويم الصور الشخصية' : 'Selfie calendar',
                        () => _openScoped(
                          context,
                          (id) => SelfieCalendarScreen(spaceId: id),
                        ),
                      ),
                    ],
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
  const _EnvelopePreview({
    required this.unread,
    required this.onTap,
    required this.paired,
  });
  final int unread;
  final bool paired;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final ar = OneSpacePhrases.arabic;
    final detail = unread > 0
        ? tt('{} unread').replaceFirst(
            '{}',
            MaterialLocalizations.of(context).formatDecimal(unread),
          )
        : paired
        ? (ar ? 'الرسائل والمسودات' : 'Inbox and drafts')
        : (ar ? 'مسوداتك الخاصة' : 'Private drafts');
    return Semantics(
      button: true,
      child: LayoutBuilder(
        builder: (context, box) {
          final small =
              box.maxWidth < 280 ||
              MediaQuery.textScalerOf(context).scale(16) > 22;
          return Stack(
            alignment: AlignmentDirectional.centerStart,
            children: [
              if (!small)
                PositionedDirectional(
                  end: 0,
                  width: box.maxWidth.clamp(0.0, 380.0).toDouble(),
                  height: 166,
                  child: IgnorePointer(
                    child: ShaderMask(
                      blendMode: BlendMode.dstIn,
                      shaderCallback: (area) => RadialGradient(
                        center: Alignment(ar ? -.48 : .48, 0),
                        radius: .50,
                        colors: const [
                          Colors.white,
                          Colors.white,
                          Colors.transparent,
                        ],
                        stops: const [0, .60, 1],
                      ).createShader(area),
                      child: PaperSky(
                        radius: 0,
                        post: true,
                        tint: theme.colorScheme.primary,
                        child: const SizedBox.expand(),
                      ),
                    ),
                  ),
                ),
              Material(
                color: Colors.transparent,
                child: InkWell(
                  borderRadius: BorderRadius.circular(20),
                  onTap: onTap,
                  child: Container(
                    width: double.infinity,
                    constraints: BoxConstraints(minHeight: small ? 100 : 166),
                    padding: EdgeInsetsDirectional.fromSTEB(
                      0,
                      16,
                      small ? 0 : (box.maxWidth * .46).clamp(0.0, 174.0),
                      16,
                    ),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Flexible(
                              child: Text(
                                tt('Letters'),
                                style: theme.textTheme.headlineSmall?.copyWith(
                                  fontFamily: ar ? null : 'Editorial',
                                  fontSize: 26,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ),
                            const SizedBox(width: 8),
                            SpaceIcon(
                              Icons.arrow_forward_rounded,
                              size: 20,
                              color: theme.colorScheme.primary,
                            ),
                          ],
                        ),
                        const SizedBox(height: 5),
                        Text(
                          detail,
                          style: theme.textTheme.bodyLarge?.copyWith(
                            fontWeight: unread > 0 ? FontWeight.w700 : null,
                            color: unread > 0
                                ? theme.colorScheme.primary
                                : theme.colorScheme.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ],
          );
        },
      ),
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
      return ConnectCover(
        title: tt('Our relationship'),
        icon: Icons.people_outline,
        caption: tt(
          'Living arrangement and meeting dates can be set once your partner joins.',
        ),
      );
    }
    final together = mode == 'living_together';
    final since = daysSince(last), until = daysSince(next);
    return WritingSheet(
      children: [
        ConnectCover(
          title: tt('Our relationship'),
          icon: together ? Icons.home_rounded : Icons.flight_takeoff_rounded,
          caption: tt('One shared setting, visible to both of you.'),
        ),
        SegmentedButton<bool>(
          segments: [
            ButtonSegment(
              value: false,
              icon: SpaceIcon(Icons.flight_takeoff_outlined),
              label: Text(tt('Living apart')),
            ),
            ButtonSegment(
              value: true,
              icon: SpaceIcon(Icons.home_outlined),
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
        Material(
          type: MaterialType.transparency,
          child: Column(
            children: [
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: const SpaceIcon(Icons.history_outlined),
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
                        icon: const SpaceIcon(Icons.clear),
                      ),
                    const SpaceIcon(Icons.edit_calendar_outlined),
                  ],
                ),
              ),
              const Divider(height: 1),
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: const SpaceIcon(Icons.event_available_outlined),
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
                        icon: const SpaceIcon(Icons.clear),
                      ),
                    const SpaceIcon(Icons.edit_calendar_outlined),
                  ],
                ),
              ),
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
          icon: const SpaceIcon(Icons.check),
          label: Text(tt(saving ? tt('Saving…') : tt('Save for both of us'))),
        ),
      ],
    );
  }
}
