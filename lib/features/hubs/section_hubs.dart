import 'package:onespace/theme/space_design.dart';

import 'feature_tiles.dart';
import '../../core/form_kit.dart' show ChoiceRow, DateField;
import '../../core/editor_scaffold.dart' show EditorScaffold;
import '../settings/special_dates.dart';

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
import '../connect/gesture_preview.dart';
import '../spaces/invite_partner_screen.dart';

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
    final design = SpaceDesign.of(context);
    return ValueListenableBuilder<bool?>(
      valueListenable: CurrentSpaceCache.paired,
      builder: (context, paired, _) {
        final request = paired == true ? summary?.requestId : null;
        final unread = paired == true ? summary?.unread ?? 0 : 0;
        final entries = <HubEntry>[
          (
            title: tt('Shared experiences'),
            art: 'experiences',
            tone: 'amber',
            open: () => onOpen(const SharedExperiencesScreen()),
          ),
          if (paired == true)
            (
              title: tt('Daily check-ins'),
              art: 'checkin',
              tone: 'blue',
              open: () => onOpen(const CheckinsScreen()),
            ),
          (
            title: ar ? 'ألبومات الذكريات' : 'Scrapbooks',
            art: 'scrapbook',
            tone: 'rose',
            open: () => _openScoped(
              context,
              (id) => ScrapbookStudioScreen(spaceId: id),
            ),
          ),
          (
            title: ar ? 'تقويم الصور الشخصية' : 'Selfie calendar',
            art: 'selfie',
            tone: 'jade',
            open: () =>
                _openScoped(context, (id) => SelfieCalendarScreen(spaceId: id)),
          ),
        ];
        return SpacePaper(
          'connect',
          child: ListView(
            padding: const EdgeInsetsDirectional.fromSTEB(18, 8, 18, 22),
            children: [
              HubHeader(tt('Connect'), onOpen: onOpen),
              const SizedBox(height: 6),
              HomePanes(
                lead: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    if (paired == false) ...[
                      WritingSheet(
                        tint: rose,
                        children: [
                          Text(
                            tt('Better with your partner'),
                            style: Theme.of(context).textTheme.titleMedium,
                          ),
                          const SizedBox(height: 6),
                          Text(
                            tt(
                              'Invite your partner to share letters, gestures and plans. What you saved for yourself stays private.',
                            ),
                          ),
                          const SizedBox(height: 10),
                          FilledButton.icon(
                            key: const Key('connectInvitePartner'),
                            onPressed: () =>
                                onOpen(const InvitePartnerScreen()),
                            icon: const SpaceIcon(Icons.person_add_alt_1),
                            label: Text(tt('Invite my partner')),
                          ),
                        ],
                      ),
                      const SizedBox(height: 14),
                    ],
                    _EnvelopePreview(
                      unread: unread,
                      paired: paired == true,
                      onTap: () => onOpen(const CoupleLettersScreen()),
                    ),
                    const SizedBox(height: 8),
                    if (request != null)
                      WritingSheet(
                        tint: rose,
                        children: [
                          Text(
                            tt('Your partner asked how you are feeling'),
                            style: Theme.of(context).textTheme.titleMedium,
                          ),
                          const SizedBox(height: 8),
                          FilledButton.icon(
                            onPressed: () => onOpen(
                              CheckinsScreen(initialRequestId: request),
                            ),
                            icon: const SpaceIcon(Icons.forum_outlined),
                            label: Text(tt('Respond')),
                          ),
                        ],
                      ),
                    Wrap(
                      alignment: WrapAlignment.spaceBetween,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        HubHeading(ar ? 'كيف تشعر؟' : 'How are you feeling?'),
                        TextButton(
                          style: TextButton.styleFrom(
                            padding: const EdgeInsets.symmetric(horizontal: 5),
                            foregroundColor: design.link,
                          ),
                          onPressed: () =>
                              onOpen(const CheckinsScreen(journal: true)),
                          child: Text(ar ? 'اليوميات' : 'Journal'),
                        ),
                      ],
                    ),
                    const SizedBox(height: 6),
                    MoodFaces(
                      onChanged: (value) => _openScoped(
                        context,
                        (id) => CheckinEditor(spaceId: id, initialMood: value),
                      ),
                    ),
                    if (paired == true) ...[
                      const SizedBox(height: 10),
                      GesturePreview(
                        paired: true,
                        onTap: () => onOpen(const PartnerGesturesScreen()),
                      ),
                    ],
                  ],
                ),
                support: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    HubHeading(
                      paired == true
                          ? (ar ? 'لكما معًا' : 'For the two of you')
                          : (ar ? 'لك' : 'For you'),
                    ),
                    const SizedBox(height: 12),
                    HubTiles(items: entries, layout: HubLayout.connect),
                  ],
                ),
              ),
            ],
          ),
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
    final design = SpaceDesign.of(context);
    final ar = OneSpacePhrases.arabic;
    final detail = paired
        ? (ar ? 'الرسائل والمسودات' : 'Inbox and drafts')
        : (ar ? 'مسوداتك الخاصة' : 'Private drafts');
    final compact = MediaQuery.textScalerOf(context).scale(16) > 22;
    final alert = design.dark
        ? const Color(0xffff94b4)
        : const Color(0xffbf1047);
    return Semantics(
      button: true,
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: BorderRadius.circular(20),
          onTap: onTap,
          child: Container(
            constraints: const BoxConstraints(minHeight: 112),
            padding: const EdgeInsetsDirectional.only(
              start: 4,
              top: 3,
              bottom: 3,
            ),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Row(
                        children: [
                          Flexible(
                            child: Text(tt('Letters'), style: design.title(27)),
                          ),
                          const SizedBox(width: 10),
                          SpaceIcon(
                            Icons.arrow_forward_rounded,
                            size: 22,
                            color: design.link,
                          ),
                        ],
                      ),
                      const SizedBox(height: 4),
                      Text(
                        detail,
                        style: TextStyle(color: design.sub, fontSize: 15.5),
                      ),
                      if (unread > 0) ...[
                        const SizedBox(height: 5),
                        Row(
                          children: [
                            DecoratedBox(
                              decoration: BoxDecoration(
                                shape: BoxShape.circle,
                                color: alert,
                              ),
                              child: const SizedBox.square(dimension: 8),
                            ),
                            const SizedBox(width: 7),
                            Expanded(
                              child: Text(
                                tt('{} unread').replaceFirst(
                                  '{}',
                                  MaterialLocalizations.of(context)
                                      .formatDecimal(unread),
                                ),
                                style: TextStyle(
                                  fontSize: 13.5,
                                  fontWeight: FontWeight.w700,
                                  color: alert,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ],
                    ],
                  ),
                ),
                const SizedBox(width: 6),
                SpaceArt('plane', width: compact ? 83 : 121),
              ],
            ),
          ),
        ),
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
  DateTime? last, next, originalLast, originalNext;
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
          originalLast = last;
          originalNext = next;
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
        originalLast = last;
        originalNext = next;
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

  @override
  Widget build(BuildContext context) {
    final ar = OneSpacePhrases.arabic;
    final together = mode == 'living_together';
    final invalid =
        !together && last != null && next != null && next!.isBefore(last!);
    final ready = !loading && spaceId != null && paired;
    final since = daysSince(last), until = daysSince(next);
    final description = TextStyle(
      color: SpaceDesign.of(context).sub,
      fontSize: 14,
    );
    void open(SpecialDateAction action) => Navigator.of(context).push<void>(
      MaterialPageRoute<void>(
        builder: (_) => SpecialDatesScreen(action: action),
      ),
    );
    return EditorScaffold(
      title: tt('How we live'),
      illustration: Icons.people_outline,
      saving: saving,
      isComplete: () => ready && mode != 'not_set' && !invalid,
      isChanged: () =>
          ready &&
          (mode != savedMode || last != originalLast || next != originalNext),
      saveLabel: ar ? 'حفظ التغييرات' : 'Save changes',
      missingHint: invalid
          ? (ar
                ? 'يجب أن يكون اللقاء التالي بعد اللقاء السابق.'
                : 'The next visit needs to follow the last one.')
          : null,
      onSave: save,
      body: ListView(
        padding: const EdgeInsets.all(18),
        children: [
          if (loading)
            const LinearProgressIndicator()
          else if (spaceId == null)
            Text(tt('Connect your shared space first.'))
          else if (!paired)
            Text(
              tt(
                'Living arrangement and meeting dates can be set once your partner joins.',
              ),
            )
          else ...[
            Text(
              tt('One shared setting, visible to both of you.'),
              style: description,
            ),
            const SizedBox(height: 14),
            IgnorePointer(
              ignoring: saving,
              child: ChoiceRow<bool>(
                label: ar ? 'ترتيب المعيشة' : 'Living arrangement',
                options: {true: tt('Together'), false: tt('Living apart')},
                selected: mode == 'not_set' ? null : together,
                required: true,
                onSelected: (v) {
                  if (v != null) {
                    setState(
                      () => mode = v
                          ? 'living_together'
                          : savedMode.startsWith('apart_')
                          ? savedMode
                          : 'apart_different_tz',
                    );
                  }
                },
              ),
            ),
            if (together)
              Text(
                ar
                    ? 'تختفي عدّادات الزيارات أثناء إقامتكما معًا، وتبقى التواريخ محفوظة.'
                    : 'Your visit counters stay hidden while you live together. Meeting dates stay saved.',
                style: description,
              )
            else ...[
              DateField(
                label: tt('Last time we met'),
                value: last,
                enabled: !saving,
                first: DateTime(2000),
                last: DateTime(2100, 12, 31),
                onChanged: (v) => setState(() => last = v),
              ),
              if (since != null && since >= 0)
                Text(
                  ar
                      ? 'منذ $since يوم'
                      : '$since ${since == 1 ? 'day' : 'days'} ago',
                  style: description,
                ),
              const SizedBox(height: 8),
              DateField(
                label: ar ? 'لقاؤنا التالي' : 'Next time we meet',
                value: next,
                enabled: !saving,
                first: DateTime(2000),
                last: DateTime(2100, 12, 31),
                onChanged: (v) => setState(() => next = v),
              ),
              Text(
                until == null
                    ? (ar
                          ? 'اتركه فارغًا حتى تحددا موعدًا.'
                          : 'Leave this blank until you have a date.')
                    : until < 0
                    ? tt('Meeting date passed')
                    : ar
                    ? 'متبقي $until يوم'
                    : '$until ${until == 1 ? 'day' : 'days'} to go',
                style: description,
              ),
            ],
            const SizedBox(height: 20),
            ListTile(
              enabled: !saving,
              leading: const SpaceArt('love', width: 42),
              title: Text(tt('Our anniversary')),
              trailing: const SpaceIcon(Icons.chevron_right),
              onTap: () => open(SpecialDateAction.anniversary),
            ),
            ListTile(
              enabled: !saving,
              leading: const SpaceArt('occasions', width: 42),
              title: Text(ar ? 'تاريخ مميز آخر' : 'Another special date'),
              trailing: const SpaceIcon(Icons.chevron_right),
              onTap: () => open(SpecialDateAction.custom),
            ),
          ],
          if (error != null)
            Text(
              tt(error!),
              style: TextStyle(color: SpaceDesign.of(context).danger),
            ),
        ],
      ),
    );
  }
}
