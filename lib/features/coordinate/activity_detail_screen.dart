import 'package:onespace/theme/space_icon.dart';
import 'package:onespace/features/coordinate/plan_palette.dart';
import 'package:onespace/theme/scene.dart';

import '../../core/editor_scaffold.dart';
import '../../core/item_menu.dart';
import '../../core/form_kit.dart';
import '../reminders/reminders_screen.dart';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../core/linked_items.dart';

import 'package:url_launcher/url_launcher.dart';

import '../../core/current_space_cache.dart';
import '../calendar/calendar_rules.dart';
import 'activity_component_editor.dart';
import 'activity_countdown_rules.dart';
import 'activity_decision_rules.dart';
import 'activity_comparison_matrix.dart';
import 'activity_comparison_sheet.dart';
import '../occasions/occasion_option_linker.dart';
import 'activity_conversation_references.dart';
import 'activity_image_service.dart';
import 'activity_image_preview.dart';
import 'activity_contact.dart';
import 'activity_contact_view.dart';
import 'activity_voice_player.dart';
import 'activity_inline_voice_composer.dart';
import 'activity_voice_recorder_sheet.dart';
import 'activity_voice_service.dart';
import 'activity_message_identity.dart';

import 'package:onespace/l10n/phrases.dart';

/// Purpose-first Activity detail. Primary content gets the screen; metadata,
/// actions and reactions are deliberately tucked into compact controls.
/// UAT 26 Nov 2026: Activity priority and status values as words in the app language.
class ActivityScreenWords {
  const ActivityScreenWords._();
  // Own Arabic here: the shared phrase "Low" is the check-in mood («متضايق»),
  // which is wrong for a priority (UAT round 2, 27 Nov 2026).
  static const _words = <String, (String, String)>{
    'low': ('Low', 'منخفضة'),
    'normal': ('Normal', 'عادية'),
    'high': ('High', 'عالية'),
    'urgent': ('Urgent', 'عاجلة'),
    'open': ('Open', 'مفتوح'),
    'exploring': ('Exploring', 'استكشاف'),
    'comparing': ('Comparing', 'مقارنة'),
    'decided': ('Decided', 'تم القرار'),
    'purchased': ('Purchased', 'تم الشراء'),
    'registered': ('Booked or signed up', 'تم الحجز أو التسجيل'),
    'completed': ('Completed', 'مكتمل'),
    'on_hold': ('On hold', 'معلّق'),
    'cancelled': ('Cancelled', 'ملغى'),
  };
  static String word(String v) {
    final w = _words[v];
    if (w == null) return tt(v.replaceAll('_', ' '));
    return OneSpacePhrases.arabic ? w.$2 : w.$1;
  }
}

class ActivityScreen extends StatefulWidget {
  const ActivityScreen({
    super.key,
    required this.id,
    this.focusConversation = false,
  });
  final String id;

  /// R48: opened from a chat push - scroll to the conversation once loaded.
  final bool focusConversation;

  @override
  State<ActivityScreen> createState() => _ActivityScreenState();
}

class _ActivityScreenState extends State<ActivityScreen> {
  final db = Supabase.instance.client;
  final composer = TextEditingController();
  final composerFocus = FocusNode();
  late Stream<List<Map<String, dynamic>>> activity;
  late final Stream<List<Map<String, dynamic>>> components;
  late final Stream<List<Map<String, dynamic>>> comments;

  /// Set from the loaded activity: personal activities have no conversation.
  bool _personalActivity = false;
  final GlobalKey _conversationKey = GlobalKey();
  final _links = GlobalKey<LinkedItemsStripState>();
  bool _conversationFocused = false;
  late final Stream<List<Map<String, dynamic>>> revisions;
  late final Stream<List<Map<String, dynamic>>> reactions;
  late final Stream<List<Map<String, dynamic>>> decisions;
  String? replyingTo;
  String? replyPreview;
  String? onComponent;
  String? onComponentTitle;
  String? issue;
  bool sending = false;
  bool voiceMode = false;
  bool showRemovedComponents = false;
  String? mentionSuggestion;
  int mentionOffset = -1;
  String? conversationSpaceId;

  /// R66: for the Belongs to menu.
  SpacePeople? people;

  String get me => db.auth.currentUser?.id ?? '';

  @override
  void initState() {
    super.initState();
    SpacePeople.load().then((p) {
      if (mounted) setState(() => people = p);
    });
    final id = widget.id;
    activity = db.from('activities').stream(primaryKey: ['id']).eq('id', id);
    components = db
        .from('activity_components')
        .stream(primaryKey: ['id'])
        .eq('activity_id', id)
        .order('created_at');
    comments = db
        .from('activity_comments')
        .stream(primaryKey: ['id'])
        .eq('activity_id', id)
        .order('created_at');
    reactions = db
        .from('activity_component_reactions')
        .stream(primaryKey: ['component_id', 'user_id'])
        .eq('activity_id', id);
    decisions = db
        .from('activity_decisions')
        .stream(primaryKey: ['id'])
        .eq('activity_id', id)
        .order('created_at', ascending: false);
    revisions = db
        .from('activity_revisions')
        .stream(primaryKey: ['id'])
        .eq('activity_id', id)
        .order('changed_at', ascending: false);
  }

  @override
  void dispose() {
    composer.dispose();
    composerFocus.dispose();
    super.dispose();
  }

  String when(Object? value) {
    final date = DateTime.tryParse(value?.toString() ?? '')?.toLocal();
    if (date == null) return '';
    final h = date.hour.toString().padLeft(2, '0');
    final m = date.minute.toString().padLeft(2, '0');
    return '${date.day}/${date.month}/${date.year} $h:$m';
  }

  String author(String? id, String? spaceId) {
    if (id == me) return 'You';
    final names = CurrentSpaceCache.instance.memberNamesFor(spaceId ?? '');
    return names?[id] ?? 'Partner';
  }

  Future<void> run(Future<void> Function() action) async {
    try {
      await action();
      if (mounted) setState(() => issue = null);
    } catch (e) {
      if (mounted) {
        setState(() => issue = 'Could not save your change. $e');
      }
    }
  }

  /// R56: free-text prompts open as a page (Cancel/Save pinned), not a pop-up.
  Future<String?> prompt(
    String label, {
    String initial = '',
    int max = 12000,
  }) async {
    final values = await showFormPage(
      context,
      title: label,
      isNew: initial.isEmpty,
      fields: [
        FormFieldSpec(tt('Text'), initial: initial, maxLength: max, lines: 3),
      ],
    );
    return values?.first;
  }

  Future<void> editActivity(Map<String, dynamic> item) async {
    final values = await showFormPage(
      context,
      title: tt('Edit activity'),
      fields: [
        FormFieldSpec(
          tt('Title'),
          initial: item['title']?.toString() ?? '',
          required: true,
          maxLength: 120,
        ),
        FormFieldSpec(
          tt('Details'),
          initial: item['body']?.toString() ?? '',
          maxLength: 12000,
          lines: 5,
        ),
      ],
    );
    if (values == null || !mounted) return;
    await run(() async {
      final rows = await db
          .from('activities')
          .update({'title': values[0], 'body': values[1]})
          .eq('id', widget.id)
          .eq('updated_at', item['updated_at'] as String)
          .select('id');
      if (rows.isEmpty) {
        throw StateError(
          'Your partner edited this Activity. Review their changes first.',
        );
      }
    });
  }

  Future<void> editBody(Map<String, dynamic> item) async {
    final body = await prompt(
      'Edit Activity details',
      initial: item['body']?.toString() ?? '',
    );
    if (body == null || !mounted) return;
    await changeField(item, 'body', body);
  }

  /// Selecting an option and recording an outcome update stage together on the
  /// server, preserving the author's reason and prior outcomes.
  Future<void> recordDecision(String action, {String? componentId}) async {
    if (action == 'chosen' && componentId == null) {
      await chooseDecisionOption();
      return;
    }
    final reason = await prompt(
      action == 'chosen'
          ? 'Why choose this option?'
          : action == 'purchased'
          ? 'Purchase details (optional)'
          : action == 'registered'
          ? 'Booking details (optional)'
          : action == 'delivered'
          ? 'Details (optional)'
          : 'Reason or update (optional)',
      max: 2000,
    );
    if (reason == null || !mounted) return;
    await run(() async {
      await db.rpc(
        'record_activity_decision',
        params: {
          'p_activity_id': widget.id,
          'p_action': action,
          'p_component_id': componentId,
          'p_reason': reason,
        },
      );
    });
  }

  Future<void> chooseDecisionOption() async {
    try {
      final results = await db
          .from('activity_components')
          .select('id,label')
          .eq('activity_id', widget.id)
          .eq('kind', 'option')
          .isFilter('archived_at', null)
          .order('created_at');
      if (!mounted) return;
      if (results.isEmpty) {
        setState(() => issue = 'Add an Option first, then choose it.');
        return;
      }
      final chosen = await showModalBottomSheet<String>(
        context: context,
        showDragHandle: true,
        builder: (ctx) => SafeArea(
          child: ListView(
            shrinkWrap: true,
            children: [
              Padding(
                padding: const EdgeInsets.all(16),
                child: Text(
                  tt('Which option did we choose?'),
                  style: Theme.of(ctx).textTheme.titleLarge,
                ),
              ),
              for (final item in results)
                ListTile(
                  leading: CircleAvatar(
                    backgroundColor: Theme.of(ctx).colorScheme.primaryContainer,
                    child: SpaceIcon(
                      Icons.check_rounded,
                      color: Theme.of(ctx).colorScheme.onPrimaryContainer,
                    ),
                  ),
                  title: Text(tt(item['label']?.toString() ?? '')),
                  onTap: () => Navigator.pop(ctx, item['id'] as String),
                ),
            ],
          ),
        ),
      );
      if (chosen == null || !mounted) return;
      await recordDecision('chosen', componentId: chosen);
    } catch (e) {
      if (mounted) setState(() => issue = 'Unable to load options. $e');
    }
  }

  Widget decisionSection(
    String? spaceId,
  ) => StreamBuilder<List<Map<String, dynamic>>>(
    stream: decisions,
    builder: (context, snapshot) {
      if (snapshot.hasError) {
        return Text(tt('Outcome history could not be loaded.'));
      }
      if (!snapshot.hasData) return const LinearProgressIndicator();
      final history = snapshot.data!;
      final latest = ActivityDecisionRules.latest(history);
      return Padding(
        padding: const EdgeInsets.only(top: 14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    tt('Decision & outcome'),
                    style: Theme.of(context).textTheme.titleLarge,
                  ),
                ),
                IconButton(
                  tooltip: tt('Choose an option'),
                  icon: const SpaceIcon(Icons.fact_check_outlined),
                  onPressed: chooseDecisionOption,
                ),
                AnchoredMenuButton<String>(
                  tooltip: tt('Record an outcome'),
                  icon: const SpaceIcon(Icons.more_horiz),
                  onSelected: (action) => recordDecision(action),
                  itemBuilder: (_) => [
                    for (final action in ActivityDecisionRules.actions.where(
                      (v) => v != 'chosen',
                    ))
                      PopupMenuItem(
                        value: action,
                        child: Text(tt(ActivityDecisionRules.titleFor(action))),
                      ),
                  ],
                ),
              ],
            ),
            if (latest == null)
              Padding(
                padding: EdgeInsets.symmetric(vertical: 8),
                child: Text(
                  tt('No decision yet. Choose an option or record an outcome.'),
                ),
              )
            else
              Card(
                elevation: 0,
                color: Theme.of(context).colorScheme.secondaryContainer,
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      SpaceIcon(
                        Icons.fact_check_outlined,
                        color: Theme.of(context)
                            .colorScheme
                            .onSecondaryContainer,
                      ),
                      const SizedBox(height: 9),
                      Text(
                        tt(
                          ActivityDecisionRules.titleFor(
                            latest['action']?.toString() ?? '',
                          ),
                        ),
                        style: const TextStyle(fontWeight: FontWeight.w600),
                      ),
                      if (latest['component_id'] != null)
                        StreamBuilder<List<Map<String, dynamic>>>(
                          stream: components,
                          builder: (context, optionsSnapshot) {
                            final selected = optionsSnapshot.data
                                ?.where(
                                  (item) =>
                                      item['id'] == latest['component_id'],
                                )
                                .firstOrNull;
                            return Text(
                              tt(
                                selected?['label']?.toString() ??
                                    'Selected option',
                              ),
                              style: Theme.of(context).textTheme.bodyLarge,
                            );
                          },
                        ),
                      if ((latest['reason']?.toString() ?? '').isNotEmpty) ...[
                        const SizedBox(height: 4),
                        Text(tt(latest['reason'].toString())),
                      ],
                      const SizedBox(height: 4),
                      Text(
                        '${author(latest['created_by']?.toString(), spaceId)}'
                        ' · ${when(latest['created_at'])}',
                        style: Theme.of(context).textTheme.labelSmall,
                      ),
                    ],
                  ),
                ),
              ),
            if (history.length > 1)
              ExpansionTile(
                tilePadding: EdgeInsets.zero,
                title: Text(
                  '${tt('Previous outcomes')} (${history.length - 1})',
                  style: Theme.of(context).textTheme.labelLarge,
                ),
                children: [
                  for (final entry in history.where(
                    (event) => event['id'] != latest?['id'],
                  ))
                    ListTile(
                      dense: true,
                      title: Text(
                        tt(
                          ActivityDecisionRules.titleFor(
                            entry['action']?.toString() ?? '',
                          ),
                        ),
                      ),
                      subtitle: Text(
                        tt(
                          [
                            if ((entry['reason']?.toString() ?? '').isNotEmpty)
                              entry['reason'].toString(),
                            '${author(entry['created_by']?.toString(), spaceId)}'
                                ' · ${when(entry['created_at'])}',
                          ].join('\n'),
                        ),
                      ),
                    ),
                ],
              ),
          ],
        ),
      );
    },
  );

  Future<void> changeField(
    Map<String, dynamic> item,
    String field,
    Object? value,
  ) async {
    await run(() async {
      final rows = await db
          .from('activities')
          .update({field: value})
          .eq('id', widget.id)
          .eq('updated_at', item['updated_at'] as String)
          .select('id');
      if (rows.isEmpty) {
        throw StateError('Activity changed on another device. Please review.');
      }
    });
  }

  Future<void> pickDueDate(Map<String, dynamic> item) async {
    final now = DateTime.now();
    final initial = DateTime.tryParse(item['due_on']?.toString() ?? '') ?? now;
    final selected = await showDatePicker(
      context: context,
      firstDate: DateTime(2000),
      lastDate: DateTime(2100),
      initialDate: initial,
    );
    if (selected != null) {
      await changeField(item, 'due_on', CalendarRules.sqlDate(selected));
    }
  }

  Future<void> chooseAdd({String? under, String? underTitle}) async {
    final choices = <(String, IconData, String)>[
      ('option', Icons.compare_arrows, 'Compare an option'),
      ('link', Icons.link, 'Link'),
      ('image', Icons.image_outlined, 'Photo / screenshot'),
      ('voice', Icons.mic_none_outlined, 'Voice note'),
      ('note', Icons.subject, 'Note'),
      ('step', Icons.check_circle_outline, 'Step'),
      ('price', Icons.payments_outlined, 'Price'),
      ('spec', Icons.tune, 'Specification'),
      ('date', Icons.event, 'Date or countdown'),
      ('reminder', Icons.notifications_outlined, 'Remind us'),
      ('location', Icons.place_outlined, 'Map location'),
      ('contact', Icons.contact_phone_outlined, 'Contact information'),
      ('tag', Icons.sell_outlined, 'Tag'),
    ];
    final chosen = await showModalBottomSheet<String>(
      context: context,
      showDragHandle: true,
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsetsDirectional.fromSTEB(16, 0, 16, 14),
          child: SingleChildScrollView(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  tt(
                    underTitle == null
                        ? 'Add to this Activity'
                        : 'Add detail to $underTitle',
                  ),
                  style: Theme.of(ctx).textTheme.titleMedium,
                ),
                const SizedBox(height: 12),
                PlanPalette(
                  children: [
                    for (final (i, choice) in choices.indexed)
                      PaletteTile(
                        icon: choice.$2,
                        tone: i,
                        compact: true,
                        label: tt(choice.$3),
                        onTap: () => Navigator.pop(ctx, choice.$1),
                      ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
    if (chosen == null || !mounted) return;
    if (chosen == 'image') {
      await run(() async {
        await ActivityImageService(db)
            .addPhoto(activityId: widget.id, parentComponentId: under);
      });
    } else if (chosen == 'voice') {
      await recordVoice(
        destination: VoiceDestination.component,
        parentComponentId: under,
        contextLabel: underTitle == null ? null : 'Attached to $underTitle',
      );
    } else {
      await openEditor(chosen, parent: under);
    }
  }

  Future<void> recordVoice({
    required VoiceDestination destination,
    String? parentComponentId,
    String? contextLabel,
  }) async {
    final sent = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      isDismissible: false,
      enableDrag: false,
      showDragHandle: false,
      builder: (_) => ActivityVoiceRecorderSheet(
        activityId: widget.id,
        destination: destination,
        parentComponentId: parentComponentId,
        replyToCommentId: destination == VoiceDestination.comment
            ? replyingTo
            : null,
        relatedComponentId: destination == VoiceDestination.comment
            ? onComponent
            : null,
        contextLabel:
            contextLabel ??
            (destination == VoiceDestination.comment
                ? replyingTo != null
                      ? 'Replying to: ${replyPreview ?? 'message'}'
                      : onComponentTitle != null
                      ? 'About: $onComponentTitle'
                      : null
                : null),
      ),
    );
    if (sent == true && mounted && destination == VoiceDestination.comment) {
      setState(() {
        replyingTo = null;
        replyPreview = null;
        onComponent = null;
        onComponentTitle = null;
      });
    }
  }

  Future<void> openEditor(
    String kind, {
    String? parent,
    Map<String, dynamic>? existing,
  }) async {
    // R66: "Remind us" creates a real reminder (with alerts) linked to this
    // Activity; it stops on its own when the Activity is completed.
    if (kind == 'reminder' && existing == null) {
      try {
        final a = await db
            .from('activities')
            .select('title,visibility,space_id')
            .eq('id', widget.id)
            .single();
        if (!mounted) return;
        // A personal Activity has no couple space: the reminder is personal too.
        await Navigator.of(context).push<bool>(
          MaterialPageRoute(
            builder: (_) => ReminderEditorScreen(
              spaceId: a['space_id']?.toString() ?? '',
              initialTitle: a['title']?.toString() ?? '',
              initialShared: a['visibility'] != 'private',
              initialSourceKind: 'activity',
              initialSourceId: widget.id,
            ),
          ),
        );
      } catch (_) {}
      return;
    }
    final draft = await showModalBottomSheet<Map<String, dynamic>>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (_) => ComponentEditorSheet(
        kind: kind,
        existing: existing,
        spaceId: conversationSpaceId,
      ),
    );
    if (draft == null || !mounted) return;
    await run(() async {
      if (existing == null) {
        await db.from('activity_components').insert({
          'activity_id': widget.id,
          'parent_component_id': parent,
          'kind': kind,
          ...draft,
        });
      } else {
        final rows = await db
            .from('activity_components')
            .update(draft)
            .eq('id', existing['id'] as String)
            .eq('updated_at', existing['updated_at'] as String)
            .select('id');
        if (rows.isEmpty) {
          throw StateError(
            'This component was edited by your partner. Please reopen it.',
          );
        }
      }
    });
  }

  Future<void> toggleStep(Map<String, dynamic> item) async {
    final payload = Map<String, dynamic>.from(
      item['payload'] as Map? ?? const {},
    );
    payload['status'] = payload['status'] == 'done' ? 'open' : 'done';
    await run(() async {
      final result = await db
          .from('activity_components')
          .update({'payload': payload})
          .eq('id', item['id'] as String)
          .eq('updated_at', item['updated_at'] as String)
          .select('id');
      if (result.isEmpty) {
        throw StateError('Step was edited on another device.');
      }
    });
  }

  Future<void> toggleReminder(Map<String, dynamic> item) async {
    final payload = Map<String, dynamic>.from(
      item['payload'] as Map? ?? const {},
    );
    payload['status'] = payload['status'] == 'done' ? 'open' : 'done';
    await run(() async {
      final rows = await db
          .from('activity_components')
          .update({'payload': payload})
          .eq('id', item['id'] as String)
          .eq('updated_at', item['updated_at'] as String)
          .select('id');
      if (rows.isEmpty) {
        throw StateError('This reminder changed on another device.');
      }
    });
  }

  Future<void> opinion(Map<String, dynamic> item, int vote) async {
    await run(() async {
      final componentId = item['id'].toString();
      final existing = await db
          .from('activity_component_reactions')
          .select('component_id')
          .eq('component_id', componentId)
          .eq('user_id', me)
          .limit(1);
      if (existing.isEmpty) {
        try {
          await db.from('activity_component_reactions').insert({
            'activity_id': widget.id,
            'component_id': componentId,
            'user_id': me,
            'opinion': vote,
          });
        } on PostgrestException catch (e) {
          if (e.code != '23505') rethrow;
          await db
              .from('activity_component_reactions')
              .update({'opinion': vote})
              .eq('component_id', componentId)
              .eq('user_id', me);
        }
      } else {
        await db
            .from('activity_component_reactions')
            .update({'opinion': vote})
            .eq('component_id', componentId)
            .eq('user_id', me);
      }
    });
  }

  Future<void> openExternal(String url) async {
    final uri = Uri.tryParse(url.trim());
    if (uri == null ||
        !uri.hasAuthority ||
        (uri.scheme != 'https' && uri.scheme != 'http')) {
      if (mounted) setState(() => issue = 'That website address is invalid.');
      return;
    }
    try {
      final launched = await launchUrl(
        uri,
        mode: LaunchMode.externalApplication,
      );
      if (!launched && mounted) {
        await Clipboard.setData(ClipboardData(text: url));
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(tt('Cannot open website; link copied.'))),
        );
      }
    } catch (_) {
      if (mounted) setState(() => issue = 'Could not open the link.');
    }
  }

  Future<void> openMap(String place) async {
    if (place.trim().isEmpty) return;
    final url = Uri.https('www.google.com', '/maps/search/', {
      'api': '1',
      'query': place.trim(),
    });
    await openExternal(url.toString());
  }

  /// Launches the OS dialer or mail composer. Never places calls or sends
  /// email itself. On unsupported devices, copy the verified contact value.
  Future<void> openContactAction(Uri uri) async {
    if (uri.scheme != 'tel' && uri.scheme != 'mailto') return;
    try {
      final didOpen = await launchUrl(
        uri,
        mode: LaunchMode.externalApplication,
      );
      if (!didOpen) {
        await Clipboard.setData(ClipboardData(text: uri.path));
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              tt('No compatible app found. Contact detail copied.'),
            ),
          ),
        );
      }
    } catch (_) {
      if (!mounted) return;
      setState(() => issue = 'Could not open this contact detail.');
    }
  }

  /// Suggest only when @ starts a message token, never in email addresses.
  void _onComposerChanged(String text) {
    final caret = composer.selection.isValid
        ? composer.selection.baseOffset
        : text.length;
    final before = text.substring(0, caret.clamp(0, text.length));
    final hit = RegExp(r'(^|\s)@([^\s@]*)$').firstMatch(before);
    final names = CurrentSpaceCache.instance.memberNamesFor(
      conversationSpaceId ?? '',
    );
    final partner = names?.entries
        .where((entry) => entry.key != me)
        .map((entry) => entry.value)
        .firstOrNull;
    final partial = hit?.group(2) ?? '';
    final show =
        hit != null &&
        partner != null &&
        partner.toLowerCase().startsWith(partial.toLowerCase());
    final position = show ? caret - partial.length - 1 : -1;
    if (mentionSuggestion != (show ? partner : null) ||
        mentionOffset != position) {
      setState(() {
        mentionSuggestion = show ? partner : null;
        mentionOffset = position;
      });
    }
  }

  void _acceptMention() {
    final name = mentionSuggestion;
    if (name == null || mentionOffset < 0) return;
    final caret = composer.selection.isValid
        ? composer.selection.baseOffset
        : composer.text.length;
    final end = caret.clamp(mentionOffset, composer.text.length);
    final insertion = '@' + name + ' ';
    composer.value = TextEditingValue(
      text: composer.text.replaceRange(mentionOffset, end, insertion),
      selection: TextSelection.collapsed(
        offset: mentionOffset + insertion.length,
      ),
    );
    setState(() {
      mentionSuggestion = null;
      mentionOffset = -1;
    });
    composerFocus.requestFocus();
  }

  void focusOnComponent(Map<String, dynamic> item) {
    setState(() {
      onComponent = item['id'] as String;
      onComponentTitle = item['label']?.toString();
      replyingTo = null;
      replyPreview = null;
    });
    composerFocus.requestFocus();
  }

  void startReply(Map<String, dynamic> message) {
    setState(() {
      replyingTo = message['id']?.toString();
      replyPreview = ActivityConversationReferences.excerpt(message['body']);
      onComponent = null;
      onComponentTitle = null;
    });
    composerFocus.requestFocus();
  }

  Future<void> _setComponentRemoved(
    Map<String, dynamic> item,
    bool remove,
  ) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        scrollable: true,
        title: Text(
          tt(
            remove
                ? tt('Remove this component?')
                : tt('Restore this component?'),
          ),
        ),
        content: Text(
          tt(
            remove
                ? 'It will disappear from the active Activity. Its contents and '
                      'change history are preserved.'
                : 'Return this component to the Activity.',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: Text(tt('Keep')),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(tt(remove ? tt('Remove') : tt('Restore'))),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    await run(() async {
      final rows = await db
          .from('activity_components')
          .update({
            'archived_at': remove
                ? DateTime.now().toUtc().toIso8601String()
                : null,
          })
          .eq('id', item['id'].toString())
          .eq('updated_at', item['updated_at'].toString())
          .select('id');
      if (rows.isEmpty) throw StateError('Component changed. Please retry.');
    });
  }

  Future<void> _setActivityArchived(
    Map<String, dynamic> item,
    bool archive,
  ) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        scrollable: true,
        title: Text(
          tt(
            archive
                ? tt('Remove this Activity?')
                : tt('Restore this Activity?'),
          ),
        ),
        content: Text(
          tt(
            archive
                ? 'Hide this Activity from active lists while keeping its '
                      'comments, evidence, decisions, and audit trail.'
                : 'Restore this Activity without losing history.',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: Text(tt('Cancel')),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(tt(archive ? tt('Remove') : tt('Restore'))),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    await run(() async {
      final rows = await db
          .from('activities')
          .update({
            'archived_at': archive
                ? DateTime.now().toUtc().toIso8601String()
                : null,
          })
          .eq('id', widget.id)
          .eq('updated_at', item['updated_at'].toString())
          .select('id');
      if (rows.isEmpty) throw StateError('Activity changed. Please retry.');
    });
  }

  Future<void> _finishActivity(Map<String, dynamic> item) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        scrollable: true,
        title: Text(tt('Mark Activity completed?')),
        content: Text(
          tt(
            'Every comment, component, decision and edit '
            'remains available. You can reopen it later.',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: Text(tt('Not yet')),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(tt('Mark completed')),
          ),
        ],
      ),
    );
    if (confirmed == true && mounted) {
      await changeField(item, 'stage', 'completed');
    }
  }

  Future<void> componentMenu(
    Map<String, dynamic> item,
    List<Map<String, dynamic>> votes,
  ) async {
    final kind = item['kind']?.toString() ?? '';
    final id = item['id'] as String;
    final title = item['label']?.toString();
    final payload = item['payload'] as Map? ?? const {};
    final current =
        votes
                .where(
                  (vote) => vote['component_id'] == id && vote['user_id'] == me,
                )
                .firstOrNull?['opinion']
            as num? ??
        0;

    final action = await showModalBottomSheet<String>(
      context: context,
      showDragHandle: true,
      builder: (ctx) => SafeArea(
        child: ConstrainedBox(
          constraints: BoxConstraints(
            maxHeight: MediaQuery.sizeOf(ctx).height * 0.72,
          ),
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (kind == 'link')
                  ListTile(
                    leading: const SpaceIcon(Icons.open_in_new),
                    title: Text(tt('Open website')),
                    onTap: () => Navigator.pop(ctx, 'open-link'),
                  ),
                if (kind == 'location')
                  ListTile(
                    leading: const SpaceIcon(Icons.map_outlined),
                    title: Text(tt('Open in Maps')),
                    onTap: () => Navigator.pop(ctx, 'open-location'),
                  ),
                if (kind == 'reminder')
                  ListTile(
                    leading: SpaceIcon(
                      payload['status'] == 'done'
                          ? Icons.restart_alt
                          : Icons.done_all,
                    ),
                    title: Text(
                      tt(
                        payload['status'] == 'done'
                            ? 'Reopen shared reminder'
                            : 'Mark reminder handled for both of us',
                      ),
                    ),
                    onTap: () => Navigator.pop(ctx, 'reminder'),
                  ),
                if (kind == 'step')
                  ListTile(
                    leading: SpaceIcon(
                      payload['status'] == 'done'
                          ? Icons.restart_alt
                          : Icons.check_circle_outline,
                    ),
                    title: Text(
                      tt(
                        payload['status'] == 'done'
                            ? 'Reopen step'
                            : 'Mark step completed',
                      ),
                    ),
                    onTap: () => Navigator.pop(ctx, 'step'),
                  ),
                if (kind == 'option') ...[
                  ListTile(
                    leading: const SpaceIcon(Icons.fact_check_outlined),
                    title: Text(tt('Choose this option')),
                    onTap: () => Navigator.pop(ctx, 'choose'),
                  ),
                  ListTile(
                    leading: const SpaceIcon(Icons.tune_outlined),
                    title: Text(tt('Add a specification')),
                    onTap: () => Navigator.pop(ctx, 'add-spec'),
                  ),
                  ListTile(
                    leading: const SpaceIcon(Icons.payments_outlined),
                    title: Text(tt('Add or update a price observation')),
                    onTap: () => Navigator.pop(ctx, 'add-price'),
                  ),
                  ListTile(
                    leading: const SpaceIcon(Icons.note_add_outlined),
                    title: Text(tt('Add a note or response')),
                    onTap: () => Navigator.pop(ctx, 'add-note'),
                  ),
                  ListTile(
                    leading: const SpaceIcon(Icons.link),
                    title: Text(tt('Attach another source link')),
                    onTap: () => Navigator.pop(ctx, 'add-link'),
                  ),
                  ListTile(
                    leading: const SpaceIcon(Icons.mic_none_outlined),
                    title: Text(tt('Attach voice note')),
                    onTap: () => Navigator.pop(ctx, 'add-voice'),
                  ),
                  ListTile(
                    leading: const SpaceIcon(Icons.contact_phone_outlined),
                    title: Text(tt('Attach contact information')),
                    onTap: () => Navigator.pop(ctx, 'add-contact'),
                  ),
                ],
                if (!_personalActivity)
                  ListTile(
                    leading: const SpaceIcon(Icons.chat_bubble_outline),
                    title: Text(tt('Discuss this item')),
                    onTap: () => Navigator.pop(ctx, 'comment'),
                  ),
                if (kind != 'step') ...[
                  ListTile(
                    leading: const SpaceIcon(Icons.thumb_up_outlined),
                    title: Text(tt('Like')),
                    trailing: current == 1
                        ? const SpaceIcon(Icons.check)
                        : null,
                    onTap: () => Navigator.pop(ctx, 'like'),
                  ),
                  ListTile(
                    leading: const SpaceIcon(Icons.thumb_down_outlined),
                    title: Text(tt('Dislike')),
                    trailing: current == -1
                        ? const SpaceIcon(Icons.check)
                        : null,
                    onTap: () => Navigator.pop(ctx, 'dislike'),
                  ),
                ],
                ListTile(
                  leading: const SpaceIcon(Icons.add_outlined),
                  title: Text(tt('Attach another component')),
                  onTap: () => Navigator.pop(ctx, 'child'),
                ),
                ListTile(
                  leading: const SpaceIcon(Icons.edit_outlined),
                  title: Text(tt('Edit')),
                  onTap: () => Navigator.pop(ctx, 'edit'),
                ),
                ListTile(
                  leading: const SpaceIcon(Icons.history),
                  title: Text(tt('Edit & removal history')),
                  onTap: () => Navigator.pop(ctx, 'history'),
                ),
                ListTile(
                  leading: SpaceIcon(
                    item['archived_at'] == null
                        ? Icons.remove_circle_outline
                        : Icons.restore_outlined,
                  ),
                  title: Text(
                    tt(
                      item['archived_at'] == null
                          ? 'Remove from Activity'
                          : 'Restore component',
                    ),
                  ),
                  onTap: () => Navigator.pop(ctx, 'toggle-removed'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
    if (!mounted) return;
    switch (action) {
      case 'open-link':
        await openExternal(payload['value']?.toString() ?? '');
      case 'open-location':
        await openMap(payload['value']?.toString() ?? '');
      case 'step':
        await toggleStep(item);
      case 'reminder':
        await toggleReminder(item);
      case 'choose':
        await recordDecision('chosen', componentId: id);
      case 'comment':
        focusOnComponent(item);
      case 'like':
        await opinion(item, current == 1 ? 0 : 1);
      case 'dislike':
        await opinion(item, current == -1 ? 0 : -1);
      case 'add-spec':
        await openEditor('spec', parent: id);
      case 'add-price':
        await openEditor('price', parent: id);
      case 'add-note':
        await openEditor('note', parent: id);
      case 'add-link':
        await openEditor('link', parent: id);
      case 'add-contact':
        await openEditor('contact', parent: id);
      case 'add-voice':
        await recordVoice(
          destination: VoiceDestination.component,
          parentComponentId: id,
          contextLabel: title == null ? null : 'Attached to $title',
        );
      case 'child':
        await chooseAdd(under: id, underTitle: title);
      case 'edit':
        await openEditor(kind, existing: item);
      case 'history':
        await showComponentHistory(item);
      case 'toggle-removed':
        await _setComponentRemoved(item, item['archived_at'] == null);
    }
  }

  Future<void> showComponentHistory(Map<String, dynamic> item) async {
    await run(() async {
      final changes = await db
          .from('activity_component_revisions')
          .select()
          .eq('component_id', item['id'] as String)
          .order('changed_at', ascending: false);
      if (!mounted) return;
      await showDialog<void>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: Text(tt('Component history')),
          content: SizedBox(
            width: 420,
            child: ListView(
              shrinkWrap: true,
              children: [
                if (changes.isEmpty) Text(tt('No edits yet.')),
                for (final change in changes)
                  ListTile(
                    title: Text(
                      tt(
                        (change['change_kind']?.toString() ?? 'Edited') +
                            ' · ' +
                            when(change['changed_at']),
                      ),
                    ),
                    subtitle: Text(
                      '${change['old_label']} → ${change['new_label']}\n'
                      '${change['old_payload']} → ${change['new_payload']}',
                    ),
                  ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: Text(tt('Close')),
            ),
          ],
        ),
      );
    });
  }

  Future<void> compare(
    List<Map<String, dynamic>> items,
    List<Map<String, dynamic>> votes,
  ) async {
    final matrix = ActivityComparisonMatrix.build(
      items,
      reactions: votes,
      currentUserId: me,
    );
    if (matrix.columns.length < 2) {
      if (mounted) {
        setState(() => issue = 'Add two or more options before comparing.');
      }
      return;
    }
    await showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (_) => ActivityComparisonSheet(
        matrix: matrix,
        onChoose: (optionId) {
          recordDecision('chosen', componentId: optionId);
        },
        onOpenSource: (url) {
          openExternal(url);
        },
      ),
    );
  }

  Future<void> send() async {
    if (sending || composer.text.trim().isEmpty) return;
    setState(() => sending = true);
    final message = composer.text.trim();
    try {
      await db.from('activity_comments').insert({
        'activity_id': widget.id,
        'body': message,
        'reply_to': replyingTo,
        'component_id': onComponent,
      });
      composer.clear();
      if (mounted) {
        setState(() {
          replyingTo = null;
          replyPreview = null;
          onComponent = null;
          onComponentTitle = null;
        });
      }
    } catch (_) {
      if (mounted) {
        setState(() => issue = 'Message was not sent. Please retry.');
      }
    } finally {
      if (mounted) setState(() => sending = false);
    }
  }

  IconData typeIcon(String kind) {
    switch (kind) {
      case 'option':
        return Icons.compare_arrows;
      case 'link':
        return Icons.link;
      case 'image':
        return Icons.image_outlined;
      case 'voice':
        return Icons.mic_none_outlined;
      case 'note':
        return Icons.subject;
      case 'step':
        return Icons.check_circle_outline;
      case 'price':
        return Icons.payments_outlined;
      case 'spec':
        return Icons.tune;
      case 'date':
        return Icons.event_outlined;
      case 'countdown':
        return Icons.hourglass_bottom_outlined;
      case 'location':
        return Icons.place_outlined;
      case 'contact':
        return Icons.contact_phone_outlined;
      case 'tag':
        return Icons.sell_outlined;
      case 'reminder':
        return Icons.notifications_outlined;
      case 'mention':
        return Icons.alternate_email;
      default:
        return Icons.extension_outlined;
    }
  }

  String valueFor(Map<String, dynamic> item) {
    final kind = item['kind'] as String? ?? 'note';
    final payload = item['payload'] as Map? ?? const {};
    final value = payload['value']?.toString() ?? '';
    if (kind == 'countdown' ||
        (kind == 'date' && payload['countdown'] == true)) {
      return ActivityCountdownRules.summary(
        value,
        repeatYearly: payload['repeat_yearly'] == true,
        now: DateTime.now(),
      );
    }
    if (kind == 'price') return '${payload['currency'] ?? ''} $value';
    if (kind == 'contact' || kind == 'voice') return '';
    if (kind == 'option') {
      final price = payload['price']?.toString() ?? '';
      final currency = payload['currency']?.toString() ?? '';
      final specs = payload['specs']?.toString() ?? '';
      return [
        if (price.isNotEmpty) '$currency $price',
        if (value.isNotEmpty) value,
        if (specs.isNotEmpty) specs,
      ].join('\n');
    }
    return value;
  }

  Widget componentCard(
    Map<String, dynamic> item,
    List<Map<String, dynamic>> allVotes,
  ) {
    final kind = item['kind'] as String? ?? 'note';
    final payload = item['payload'] as Map? ?? const {};
    final value = valueFor(item);
    final note = payload['note']?.toString() ?? '';
    final done = payload['status'] == 'done';
    final removed = item['archived_at'] != null;
    final votes = allVotes.where((v) => v['component_id'] == item['id']);
    final likes = votes.where((v) => v['opinion'] == 1).length;
    final dislikes = votes.where((v) => v['opinion'] == -1).length;
    final url = kind == 'link'
        ? payload['value']?.toString() ?? ''
        : kind == 'option'
        ? payload['url']?.toString() ?? ''
        : '';
    final location = kind == 'location'
        ? payload['value']?.toString() ?? ''
        : '';
    final isNested = item['parent_component_id'] != null;
    final contact = kind == 'contact'
        ? ActivityContact.fromPayload(Map<String, dynamic>.from(payload))
        : null;

    Future<void> primaryAction() async {
      if (kind == 'link' && url.isNotEmpty) {
        await openExternal(url);
      } else if (kind == 'location') {
        await openMap(location);
      } else if (kind == 'step') {
        await toggleStep(item);
      } else if (kind == 'reminder') {
        await componentMenu(item, allVotes);
      } else {
        await componentMenu(item, allVotes);
      }
    }

    return Padding(
      padding: EdgeInsetsDirectional.only(start: isNested ? 14 : 0, bottom: 9),
      child: Card(
        elevation: 0,
        margin: EdgeInsets.zero,
        clipBehavior: Clip.antiAlias,
        color: done
            ? Theme.of(context).colorScheme.surfaceContainerLow
            : kind == 'option'
            ? Color.alphaBlend(
                Theme.of(context).colorScheme.tertiary.withValues(alpha: .09),
                Theme.of(context).colorScheme.surface,
              )
            : null,
        child: InkWell(
          borderRadius: BorderRadius.circular(20),
          // Voice content is controlled by its player, not by a card tap.
          onTap: kind == 'voice' || removed ? null : primaryAction,
          onLongPress: () => componentMenu(item, allVotes),
          child: Padding(
            padding: const EdgeInsetsDirectional.fromSTEB(11, 10, 7, 10),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (kind == 'step')
                  SizedBox(
                    width: 30,
                    height: 30,
                    child: Checkbox(
                      value: done,
                      onChanged: (_) => toggleStep(item),
                    ),
                  )
                else if (kind == 'reminder')
                  SizedBox(
                    width: 30,
                    height: 30,
                    child: Checkbox(
                      value: done,
                      onChanged: (_) => toggleReminder(item),
                    ),
                  )
                else
                  Padding(
                    padding: const EdgeInsetsDirectional.only(top: 4, end: 8),
                    child: SpaceIcon(
                      typeIcon(kind),
                      size: 19,
                      color: Theme.of(context).colorScheme.secondary,
                    ),
                  ),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        tt(item['label']?.toString() ?? ''),
                        style: TextStyle(
                          fontWeight: FontWeight.w600,
                          color: removed
                              ? Theme.of(context).colorScheme.outline
                              : null,
                          decoration: done ? TextDecoration.lineThrough : null,
                        ),
                      ),
                      if (removed) Text(tt('Removed · kept in history')),
                      if (value.isNotEmpty) ...[
                        const SizedBox(height: 4),
                        SelectableText(
                          value,
                          style: TextStyle(
                            fontSize: kind == 'price' ? 17 : 14,
                            height: 1.35,
                            fontWeight: kind == 'price'
                                ? FontWeight.w600
                                : null,
                          ),
                        ),
                      ],
                      if (kind == 'countdown' ||
                          (kind == 'date' && payload['countdown'] == true)) ...[
                        const SizedBox(height: 5),
                        Text(
                          tt('Milestone: ') +
                              (payload['value']?.toString() ?? ''),
                          style: Theme.of(context).textTheme.labelSmall,
                        ),
                        if (payload['repeat_yearly'] == true)
                          Text(
                            tt('Repeats every year'),
                            style: Theme.of(context).textTheme.bodySmall,
                          ),
                      ],
                      if (contact != null) ...[
                        const SizedBox(height: 5),
                        ActivityContactView(
                          contact: contact,
                          onPhone: openContactAction,
                          onEmail: openContactAction,
                          onMap: openMap,
                        ),
                      ],
                      if (kind == 'voice' &&
                          (payload['voice_path']?.toString() ?? '')
                              .isNotEmpty) ...[
                        const SizedBox(height: 4),
                        ActivityVoicePlayer(
                          objectPath: payload['voice_path'].toString(),
                          seconds:
                              (payload['voice_seconds'] as num?)?.toInt() ?? 0,
                        ),
                      ],
                      if (kind == 'image' &&
                          (payload['object_path']?.toString() ?? '')
                              .isNotEmpty) ...[
                        const SizedBox(height: 7),
                        ActivityImagePreview(
                          objectPath: payload['object_path'].toString(),
                          label: item['label']?.toString() ?? 'Activity photo',
                        ),
                      ],
                      if (note.isNotEmpty) ...[
                        const SizedBox(height: 4),
                        Text(
                          tt(note),
                          style: Theme.of(context).textTheme.bodySmall,
                        ),
                      ],
                      if (url.isNotEmpty)
                        TextButton.icon(
                          onPressed: () => openExternal(url),
                          icon: const SpaceIcon(Icons.open_in_new, size: 15),
                          label: Text(tt('Open link')),
                          style: TextButton.styleFrom(
                            padding: const EdgeInsets.symmetric(horizontal: 0),
                          ),
                        ),
                      if (location.isNotEmpty)
                        TextButton.icon(
                          onPressed: () => openMap(location),
                          icon: const SpaceIcon(Icons.map_outlined, size: 15),
                          label: Text(tt('Open in Maps')),
                          style: TextButton.styleFrom(
                            padding: const EdgeInsets.symmetric(horizontal: 0),
                          ),
                        ),
                      if (kind == 'option' && !removed)
                        TextButton.icon(
                          onPressed: () => showModalBottomSheet<void>(
                            context: context,
                            isScrollControlled: true,
                            showDragHandle: true,
                            builder: (_) => SendOptionToOccasionSheet(
                              activityId: widget.id,
                              option: item,
                            ),
                          ),
                          icon: const SpaceIcon(
                            Icons.card_giftcard_outlined,
                            size: 16,
                          ),
                          label: Text(tt('Send to occasion plan')),
                        ),
                      if (kind == 'reminder')
                        Text(
                          tt('Notification not active'),
                          style: Theme.of(context).textTheme.labelSmall,
                        ),
                      if (likes > 0 || dislikes > 0)
                        Padding(
                          padding: const EdgeInsets.only(top: 4),
                          child: Text(
                            '${likes > 0 ? '👍 $likes ' : ''}'
                            '${dislikes > 0 ? '👎 $dislikes' : ''}',
                            style: Theme.of(context).textTheme.labelSmall,
                          ),
                        ),
                    ],
                  ),
                ),
                SizedBox(
                  width: 33,
                  height: 33,
                  child: IconButton(
                    tooltip: 'More options for ${item['label']}',
                    padding: EdgeInsets.zero,
                    iconSize: 19,
                    onPressed: () => componentMenu(item, allVotes),
                    icon: const SpaceIcon(Icons.more_horiz),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  List<Widget> attachedTree(
    Map<String, dynamic> root,
    List<Map<String, dynamic>> items,
    List<Map<String, dynamic>> votes, {
    int depth = 0,
  }) {
    if (depth >= 8) return [componentCard(root, votes)];
    return [
      componentCard(root, votes),
      for (final child in items.where(
        (item) => item['parent_component_id'] == root['id'],
      ))
        ...attachedTree(child, items, votes, depth: depth + 1),
    ];
  }

  Widget componentSection() => StreamBuilder<List<Map<String, dynamic>>>(
    stream: components,
    builder: (context, snapshot) {
      if (snapshot.hasError) return Text(tt('Could not load attached items.'));
      if (!snapshot.hasData) return const LinearProgressIndicator();
      final items = snapshot.data!;
      final visible = showRemovedComponents
          ? items
          : items.where((i) => i['archived_at'] == null).toList();
      final roots = visible
          .where((i) => i['parent_component_id'] == null)
          .toList();
      final options = roots.where((i) => i['kind'] == 'option').toList();
      final steps = roots.where((i) => i['kind'] == 'step').toList();
      final references = roots
          .where((i) => i['kind'] != 'option' && i['kind'] != 'step')
          .toList();
      return StreamBuilder<List<Map<String, dynamic>>>(
        stream: reactions,
        builder: (context, r) {
          final votes = r.data ?? [];
          return Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (items.any((i) => i['archived_at'] != null))
                Align(
                  alignment: AlignmentDirectional.centerEnd,
                  child: TextButton.icon(
                    onPressed: () => setState(
                      () => showRemovedComponents = !showRemovedComponents,
                    ),
                    icon: SpaceIcon(
                      showRemovedComponents
                          ? Icons.visibility_off_outlined
                          : Icons.history_toggle_off,
                    ),
                    label: Text(
                      tt(
                        showRemovedComponents
                            ? 'Hide removed items'
                            : 'View removed items',
                      ),
                    ),
                  ),
                ),
              if (items.isEmpty) ...[
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        tt('Add to this Activity'),
                        style: Theme.of(context).textTheme.titleMedium,
                      ),
                    ),
                    IconButton(
                      tooltip: tt('Add a component'),
                      onPressed: chooseAdd,
                      icon: const SpaceIcon(Icons.add_circle_outline),
                    ),
                  ],
                ),
                Padding(
                  padding: EdgeInsets.symmetric(vertical: 8),
                  child: Text(
                    tt('Add a product, link, note, step or map location.'),
                  ),
                ),
              ],
              if (options.isNotEmpty) ...[
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        '${tt('Options')} · ${options.length}',
                        style: Theme.of(context).textTheme.titleMedium,
                      ),
                    ),
                    if (options.length >= 2)
                      IconButton(
                        tooltip: tt('Compare options'),
                        onPressed: () => compare(items, votes),
                        icon: const SpaceIcon(Icons.compare_arrows),
                      ),
                    IconButton(
                      tooltip: tt('Add option'),
                      onPressed: () => openEditor('option'),
                      icon: const SpaceIcon(Icons.add),
                    ),
                  ],
                ),
                for (final option in options)
                  ...attachedTree(option, visible, votes),
                const SizedBox(height: 10),
              ],
              if (steps.isNotEmpty) ...[
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        tt(
                          'Next steps · ${steps.where((i) => (i['payload'] as Map?)?['status'] != 'done').length} open',
                        ),
                        style: Theme.of(context).textTheme.titleMedium,
                      ),
                    ),
                    IconButton(
                      tooltip: tt('Add step'),
                      onPressed: () => openEditor('step'),
                      icon: const SpaceIcon(Icons.add),
                    ),
                  ],
                ),
                Padding(
                  padding: const EdgeInsets.only(bottom: 12),
                  child: LinearProgressIndicator(
                    value:
                        steps
                            .where(
                              (i) =>
                                  (i['payload'] as Map?)?['status'] == 'done',
                            )
                            .length /
                        steps.length,
                    borderRadius: BorderRadius.circular(6),
                    minHeight: 6,
                  ),
                ),
                for (final step in steps) ...attachedTree(step, visible, votes),
                const SizedBox(height: 10),
              ],
              if (references.isNotEmpty) ...[
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        tt('Notes & references'),
                        style: Theme.of(context).textTheme.titleMedium,
                      ),
                    ),
                    IconButton(
                      tooltip: tt('Add reference'),
                      onPressed: chooseAdd,
                      icon: const SpaceIcon(Icons.add),
                    ),
                  ],
                ),
                for (final reference in references)
                  ...attachedTree(reference, visible, votes),
              ],
            ],
          );
        },
      );
    },
  );

  Widget conversation(String? spaceId) =>
      StreamBuilder<List<Map<String, dynamic>>>(
        stream: comments,
        builder: (context, messagesSnapshot) {
          if (messagesSnapshot.hasError) {
            return Text(tt('Could not load the conversation.'));
          }
          if (!messagesSnapshot.hasData) return const LinearProgressIndicator();
          final messages = messagesSnapshot.data!;
          if (widget.focusConversation && !_conversationFocused) {
            _conversationFocused = true;
            WidgetsBinding.instance.addPostFrameCallback((_) {
              final target = _conversationKey.currentContext;
              if (target != null && target.mounted) {
                Scrollable.ensureVisible(
                  target,
                  duration: const Duration(milliseconds: 350),
                  alignment: 1.0,
                );
              }
            });
          }
          return StreamBuilder<List<Map<String, dynamic>>>(
            stream: components,
            builder: (context, componentSnapshot) {
              final componentItems = componentSnapshot.data ?? const [];
              return Column(
                key: _conversationKey,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const SizedBox(height: 18),
                  Text(
                    tt('Conversation'),
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                  const SizedBox(height: 6),
                  if (messages.isEmpty)
                    Padding(
                      padding: EdgeInsets.symmetric(vertical: 10),
                      child: Text(
                        tt(
                          'Start talking here. Every message stays with this Activity.',
                        ),
                      ),
                    ),
                  for (final message in messages)
                    commentBubble(message, spaceId, messages, componentItems),
                ],
              );
            },
          );
        },
      );

  Widget commentBubble(
    Map<String, dynamic> msg,
    String? spaceId,
    List<Map<String, dynamic>> messages,
    List<Map<String, dynamic>> componentItems,
  ) {
    final owner = msg['author_id']?.toString();
    final mine = owner == me;
    final memberNames = CurrentSpaceCache.instance.memberNamesFor(
      spaceId ?? '',
    );
    final avatarText = ActivityMessageIdentity.initials(
      authorId: owner,
      currentUserId: me,
      memberNames: memberNames,
    );
    final isVoice = (msg['voice_path']?.toString() ?? '').isNotEmpty;
    final replyQuote = ActivityConversationReferences.quotedMessage(
      msg,
      messages,
    );
    final target = ActivityConversationReferences.componentName(
      msg,
      componentItems,
    );

    return Align(
      alignment: mine
          ? AlignmentDirectional.centerEnd
          : AlignmentDirectional.centerStart,
      child: GestureDetector(
        // Let tapping a voice bubble control playback; long-press still replies.
        onTap: isVoice ? null : () => startReply(msg),
        onLongPress: () async {
          final action = await showModalBottomSheet<String>(
            context: context,
            showDragHandle: true,
            builder: (ctx) => SafeArea(
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    ListTile(
                      leading: const SpaceIcon(Icons.reply_outlined),
                      title: Text(tt('Reply')),
                      onTap: () => Navigator.pop(ctx, 'reply'),
                    ),
                    if (!isVoice)
                      ListTile(
                        leading: const SpaceIcon(Icons.copy_outlined),
                        title: Text(tt('Copy message')),
                        onTap: () => Navigator.pop(ctx, 'copy'),
                      ),
                  ],
                ),
              ),
            ),
          );
          if (!mounted) return;
          if (action == 'copy') {
            await Clipboard.setData(
              ClipboardData(text: msg['body']?.toString() ?? ''),
            );
          } else if (action == 'reply') {
            startReply(msg);
          }
        },
        child: Container(
          constraints: const BoxConstraints(maxWidth: 350),
          margin: const EdgeInsets.only(bottom: 7),
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
          decoration: BoxDecoration(
            color: mine
                ? Theme.of(context).colorScheme.primaryContainer
                : Theme.of(context).colorScheme.surfaceContainerHigh,
            borderRadius: BorderRadius.circular(13),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Wrap(
                crossAxisAlignment: WrapCrossAlignment.center,
                spacing: 6,
                children: [
                  CircleAvatar(
                    radius: 12,
                    backgroundColor: Theme.of(context).colorScheme.surface,
                    child: Text(
                      tt(avatarText),
                      style: Theme.of(context).textTheme.labelSmall?.copyWith(
                        fontWeight: FontWeight.bold,
                        color: Theme.of(context).colorScheme.primary,
                      ),
                    ),
                  ),
                  Text(
                    tt(when(msg['created_at'])),
                    style: Theme.of(context).textTheme.labelSmall,
                  ),
                ],
              ),
              if (replyQuote != null || target != null) ...[
                const SizedBox(height: 4),
                Container(
                  padding: const EdgeInsetsDirectional.fromSTEB(8, 4, 6, 4),
                  decoration: BoxDecoration(
                    border: Border(
                      left: BorderSide(
                        width: 2,
                        color: Theme.of(context).colorScheme.outline,
                      ),
                    ),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      if (target != null)
                        Text(
                          '${tt('About')}: $target',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: Theme.of(context).textTheme.labelSmall,
                        ),
                      if (replyQuote != null)
                        Text(
                          tt(replyQuote),
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: Theme.of(context).textTheme.labelSmall,
                        ),
                    ],
                  ),
                ),
              ],
              const SizedBox(height: 4),
              if ((msg['voice_path']?.toString() ?? '').isNotEmpty)
                ActivityVoicePlayer(
                  objectPath: msg['voice_path'].toString(),
                  seconds: (msg['voice_seconds'] as num?)?.toInt() ?? 0,
                )
              else
                Text(
                  tt(msg['body']?.toString() ?? ''),
                  style: Theme.of(context).textTheme.bodyMedium,
                ),
            ],
          ),
        ),
      ),
    );
  }

  Widget bottomComposer() => SafeArea(
    top: false,
    child: Container(
      padding: const EdgeInsetsDirectional.fromSTEB(12, 10, 12, 10),
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.surface,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(26)),
        boxShadow: [
          BoxShadow(
            color: Theme.of(context).colorScheme.shadow.withValues(alpha: .08),
            blurRadius: 22,
            offset: const Offset(0, -3),
          ),
        ],
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (replyingTo != null || onComponent != null)
            Row(
              children: [
                Expanded(
                  child: Text(
                    tt(
                      replyingTo != null
                          ? 'Replying to: ' + (replyPreview ?? 'message')
                          : tt('Discussing: ') +
                                (onComponentTitle ?? tt('attached item')),
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: Theme.of(context).textTheme.labelSmall,
                  ),
                ),
                IconButton(
                  icon: const SpaceIcon(Icons.close, size: 16),
                  tooltip: tt('Cancel reply'),
                  onPressed: () => setState(() {
                    replyingTo = null;
                    replyPreview = null;
                    onComponent = null;
                    onComponentTitle = null;
                  }),
                ),
              ],
            ),
          if (mentionSuggestion != null)
            Align(
              alignment: AlignmentDirectional.centerStart,
              child: Card(
                elevation: 2,
                child: InkWell(
                  onTap: _acceptMention,
                  child: Padding(
                    padding: const EdgeInsets.all(10),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const SpaceIcon(Icons.alternate_email, size: 18),
                        const SizedBox(width: 8),
                        Flexible(child: Text(tt(mentionSuggestion!))),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          if (voiceMode)
            ActivityInlineVoiceComposer(
              activityId: widget.id,
              replyToId: replyingTo,
              componentId: onComponent,
              onFinished: () {
                setState(() {
                  voiceMode = false;
                  replyingTo = null;
                  replyPreview = null;
                  onComponent = null;
                  onComponentTitle = null;
                });
              },
              onCancel: () => setState(() => voiceMode = false),
            )
          else
            Row(
              children: [
                IconButton(
                  tooltip: tt('Record voice message'),
                  onPressed: sending
                      ? null
                      : () {
                          FocusScope.of(context).unfocus();
                          setState(() => voiceMode = true);
                        },
                  icon: const SpaceIcon(Icons.mic_none_outlined),
                ),
                Expanded(
                  child: TextField(
                    controller: composer,
                    focusNode: composerFocus,
                    onChanged: _onComposerChanged,
                    minLines: 1,
                    maxLines: 4,
                    maxLength: 5000,
                    textCapitalization: TextCapitalization.sentences,
                    textInputAction: TextInputAction.newline,
                    decoration: InputDecoration(
                      hintText: tt('Message your partner…'),
                      isDense: true,
                      counterText: '',
                      contentPadding: EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 10,
                      ),
                    ),
                  ),
                ),
                IconButton.filled(
                  tooltip: tt('Send message'),
                  onPressed: sending ? null : send,
                  icon: const SpaceIcon(Icons.send_rounded),
                ),
              ],
            ),
        ],
      ),
    ),
  );

  static String activityWord(String v) => ActivityScreenWords.word(v);

  Widget toolbar(Map<String, dynamic> item) {
    final priority = item['priority']?.toString() ?? 'normal';
    final stage = item['stage']?.toString() ?? 'exploring';
    final due = item['due_on']?.toString();
    final scheme = Theme.of(context).colorScheme;
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: scheme.surfaceContainerLow,
        borderRadius: BorderRadius.circular(22),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            children: [
              AnchoredMenuButton<String>(
                tooltip: '${tt('Priority')}: ${activityWord(priority)}',
                icon: SpaceIcon(
                  Icons.flag_outlined,
                  size: 22,
                  color: priority == 'high' || priority == 'urgent'
                      ? Theme.of(context).colorScheme.error
                      : null,
                ),
                onSelected: (value) => changeField(item, 'priority', value),
                itemBuilder: (_) => [
                  for (final v in ['low', 'normal', 'high', 'urgent'])
                    PopupMenuItem(
                      value: v,
                      child: Text('${tt('Priority')} · ${activityWord(v)}'),
                    ),
                ],
              ),
              AnchoredMenuButton<String>(
                tooltip: '${tt('Status')}: ${activityWord(stage)}',
                icon: const SpaceIcon(Icons.task_alt, size: 22),
                onSelected: (value) {
                  if (value == 'decision') {
                    chooseDecisionOption();
                  } else if (value == 'outcome') {
                    recordDecision('reopened');
                  } else {
                    changeField(item, 'stage', value);
                  }
                },
                itemBuilder: (_) => [
                  for (final v in ['exploring', 'comparing'])
                    PopupMenuItem(
                      value: v,
                      child: Text('${tt('Status')} · ${activityWord(v)}'),
                    ),
                  PopupMenuItem(
                    value: 'decision',
                    child: Text(tt('Choose an option…')),
                  ),
                  PopupMenuItem(
                    value: 'outcome',
                    child: Text(tt('Reopen Activity…')),
                  ),
                ],
              ),
              if (people != null && item['visibility'] != 'private')
                AnchoredMenuButton<String>(
                  tooltip: tt('Belongs to'),
                  icon: SpaceIcon(
                    item['for_user_id'] == null
                        ? Icons.group_outlined
                        : Icons.person_outline,
                    size: 22,
                  ),
                  onSelected: (v) =>
                      changeField(item, 'for_user_id', v.isEmpty ? null : v),
                  itemBuilder: (_) => [
                    PopupMenuItem(value: '', child: Text(tt('Both of us'))),
                    PopupMenuItem(value: people!.me, child: Text(tt('Me'))),
                    if (people!.partnerId != null)
                      PopupMenuItem(
                        value: people!.partnerId!,
                        child: Text(people!.partnerName),
                      ),
                  ],
                ),
              IconButton(
                tooltip: tt('Set due date'),
                icon: const SpaceIcon(Icons.event_outlined),
                onPressed: () => pickDueDate(item),
              ),
              if (due != null)
                IconButton(
                  tooltip: tt('Remove due date'),
                  icon: const SpaceIcon(Icons.event_busy_outlined),
                  onPressed: () => changeField(item, 'due_on', null),
                ),
              FilledButton.tonalIcon(
                label: Text(tt('Add')),
                icon: const SpaceIcon(Icons.add_rounded),
                onPressed: chooseAdd,
              ),
            ],
          ),
          const SizedBox(height: 6),
          Wrap(
            spacing: 8,
            runSpacing: 6,
            children: [
              for (final value in [
                activityWord(stage),
                "${tt('Priority')}: ${activityWord(priority)}",
                if (due != null) tt('Due {}').replaceFirst('{}', due),
                if (item['for_user_id'] != null && people != null)
                  (item['for_user_id'] == people!.me
                      ? tt('Me')
                      : people!.partnerName),
              ])
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 7,
                  ),
                  decoration: BoxDecoration(
                    color: scheme.surface,
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: Text(
                    value,
                    style: Theme.of(context).textTheme.labelMedium
                        ?.copyWith(color: scheme.onSurface),
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }

  Future<void> showActivityHistory(Map<String, dynamic> item) async {
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (ctx) => SafeArea(
        child: FractionallySizedBox(
          heightFactor: 0.7,
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: StreamBuilder<List<Map<String, dynamic>>>(
              stream: revisions,
              builder: (context, s) => ListView(
                children: [
                  Text(
                    tt('Activity edit history'),
                    style: Theme.of(ctx).textTheme.titleLarge,
                  ),
                  const SizedBox(height: 12),
                  ListTile(
                    title: Text(tt('Original')),
                    subtitle: Text(
                      '${item['original_title']}\n'
                      '${item['original_body']}\n'
                      '${when(item['created_at'])}',
                    ),
                  ),
                  if (s.hasData)
                    for (final rev in s.data!)
                      ListTile(
                        title: Text(
                          tt(
                            (rev['change_kind']?.toString() ?? 'Edited') +
                                ' · ' +
                                when(rev['changed_at']),
                          ),
                        ),
                        subtitle: Text(
                          '${rev['old_title']} → ${rev['new_title']}\n'
                          '${rev['old_body']} → ${rev['new_body']}\n'
                          '${rev['old_stage']} → ${rev['new_stage']}',
                        ),
                      ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(
    BuildContext context,
  ) => StreamBuilder<List<Map<String, dynamic>>>(
    stream: activity,
    builder: (context, s) {
      if (s.hasError) {
        return Scaffold(
          appBar: AppBar(title: Text(tt('Activity'))),
          body: PlanNotice(
            message: tt('This Activity could not be loaded.'),
            mode: SceneMode.plan,
            onRetry: () async => setState(() {
              activity = db
                  .from('activities')
                  .stream(primaryKey: ['id'])
                  .eq('id', widget.id);
            }),
          ),
        );
      }
      if (!s.hasData) {
        return Scaffold(
          appBar: AppBar(title: Text(tt('Activity'))),
          body: const Center(child: CircularProgressIndicator()),
        );
      }
      if (s.data!.isEmpty) {
        return Scaffold(
          appBar: AppBar(title: Text(tt('Activity'))),
          body: PlanNotice(
            message: tt('Activity not available.'),
            icon: Icons.hub_outlined,
            mode: SceneMode.plan,
          ),
        );
      }
      final item = s.data!.first;
      // Only me (personal, or private in our space): no one to chat with.
      _personalActivity =
          item['private_space_id'] != null || item['visibility'] == 'private';
      conversationSpaceId = item['space_id']?.toString();
      return Scaffold(
        resizeToAvoidBottomInset: true,
        appBar: AppBar(
          title: Text(tt('Activity')),
          actions: [
            Builder(
              builder: (_) {
                final stage = item['stage']?.toString() ?? 'exploring';
                final archived = item['archived_at'] != null;
                final finished =
                    stage == 'completed' ||
                    stage == 'cancelled' ||
                    stage == 'on_hold';
                return ItemMenu(
                  kind: 'activity',
                  recordId: widget.id,
                  title: item['title']?.toString(),
                  statusActions: [
                    if (!archived && !finished)
                      ItemMenuAction(
                        tt('Mark completed'),
                        Icons.task_alt,
                        () => _finishActivity(item),
                      ),
                    if (!archived && finished)
                      ItemMenuAction(
                        tt('Reopen'),
                        Icons.undo,
                        () => recordDecision('reopened'),
                      ),
                  ],
                  onOpen: () => editActivity(item),
                  moreActions: [
                    if (item['space_id'] != null)
                      ItemMenuAction(
                        tt('Create from this'),
                        Icons.add_link,
                        () => createFromThis(
                          context,
                          kind: LinkKind.activity,
                          id: widget.id,
                          spaceId: item['space_id'].toString(),
                          title: item['title']?.toString() ?? 'Activity',
                          date: DateTime.tryParse(
                            item['due_on']?.toString() ?? '',
                          ),
                          shared: item['visibility'] != 'private',
                          onLinked: () => _links.currentState?.reload(),
                        ),
                      ),
                  ],
                  removed: archived,
                  onRemove: () => _setActivityArchived(item, !archived),
                );
              },
            ),
          ],
        ),
        body: Column(
          children: [
            Expanded(
              child: ListView(
                keyboardDismissBehavior:
                    ScrollViewKeyboardDismissBehavior.onDrag,
                padding: const EdgeInsetsDirectional.fromSTEB(12, 0, 12, 15),
                children: [
                  SceneHeader(
                    title: tt(item['title']?.toString() ?? 'Activity'),
                    icon: _personalActivity
                        ? Icons.lock_outline
                        : Icons.hub_outlined,
                    mode: SceneMode.plan,
                    detail: _personalActivity ? tt('Only me') : tt('Shared'),
                  ),
                  const SizedBox(height: 12),
                  LinkedItemsStrip(
                    key: _links,
                    kind: LinkKind.activity,
                    id: widget.id,
                  ),
                  toolbar(item),
                  if (issue != null)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 8),
                      child: Text(
                        tt(issue!),
                        style: TextStyle(
                          color: Theme.of(context).colorScheme.error,
                        ),
                      ),
                    ),
                  Padding(
                    padding: const EdgeInsetsDirectional.fromSTEB(4, 4, 4, 12),
                    child: InkWell(
                      onTap: () => editBody(item),
                      child: Text(
                        tt(
                          (item['body']?.toString() ?? '').isEmpty
                              ? 'Tap to add details…'
                              : item['body'].toString(),
                        ),
                        style: Theme.of(context).textTheme.bodyLarge,
                      ),
                    ),
                  ),
                  componentSection(),
                  decisionSection(item['space_id']?.toString()),
                  // A personal activity has no one to talk to: no chat, no voice notes.
                  if (!_personalActivity)
                    conversation(item['space_id']?.toString()),
                  const SizedBox(height: 12),
                  Text(
                    tt(
                      'Created by ${author(item['created_by']?.toString(), item['space_id']?.toString())}'
                      ' · ${when(item['created_at'])}',
                    ),
                    style: Theme.of(context).textTheme.labelSmall,
                  ),
                ],
              ),
            ),
            if (!_personalActivity) bottomComposer(),
          ],
        ),
      );
    },
  );
}
