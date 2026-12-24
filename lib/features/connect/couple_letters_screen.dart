import 'package:onespace/features/subscriptions/subscription_access.dart';
import 'package:onespace/theme/space_design.dart';
import 'package:onespace/theme/space_icon.dart';

import 'dart:async';

import 'package:onespace/features/connect/connect_surfaces.dart';
import 'package:material_ui/material_ui.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../core/saved_reads.dart';
import '../../core/current_space_cache.dart';
import '../../core/app_env.dart';
import '../../core/editor_scaffold.dart' show AddFab, EditorScaffold;
import 'couple_letter_rules.dart';

import 'package:onespace/l10n/phrases.dart';
import 'package:onespace/core/storage_scopes_cache.dart';

class CoupleLettersScreen extends StatefulWidget {
  const CoupleLettersScreen({super.key});
  @override
  State<CoupleLettersScreen> createState() => _CoupleLettersScreenState();
}

class _CoupleLettersScreenState extends State<CoupleLettersScreen> {
  final db = Supabase.instance.client;
  String? spaceId;
  bool personalReady = false;
  // R55: a plain load, not a realtime stream. couple_letters is not in the
  // realtime publication, so the stream failed a little after opening
  // ("Unable to load letters"). Reloads on return and pull-to-refresh.
  List<Map<String, dynamic>>? letters;

  /// R72: letters waiting for their day (no title or words, just the date).
  List<Map<String, dynamic>> sealed = const [];
  String view = 'inbox';
  String? error;
  bool loading = true;

  @override
  void initState() {
    super.initState();
    unawaited(SavedReads.open(load));
  }

  Future<void> load() async {
    try {
      var id = await CurrentSpaceCache.instance.get();
      var ownScope = false;
      if (!OneSpaceEnv.usesLegacyBackend) {
        final scopes = await StorageScopesCache.get(db);
        if (scopes is! Map ||
            scopes['private_space_id']?.toString() != db.auth.currentUser?.id) {
          throw StateError('Personal draft space unavailable');
        }
        id = scopes['shared_space_id']?.toString();
        ownScope = true;
      }
      // D149 (speed): letters and sealed letters in one round.
      final sealedFuture = id == null
          ? Future<List<Map<String, dynamic>>>.value(const [])
          : db
                .rpc('sealed_letters')
                .then((v) => List<Map<String, dynamic>>.from(v as List))
                .catchError((Object _) => const <Map<String, dynamic>>[]);
      final rows = (id == null && !ownScope)
          ? null
          : List<Map<String, dynamic>>.from(
              await (OneSpaceEnv.usesLegacyBackend
                      ? db.from('couple_letters').select().eq('space_id', id!)
                      : db.from('couple_letters').select())
                  .order('updated_at', ascending: false)
                  .limit(300),
            );
      final waiting = await sealedFuture;
      if (!mounted) return;
      setState(() {
        sealed = waiting;
        spaceId = id;
        personalReady = ownScope;
        if (ownScope && id == null) view = 'drafts';
        loading = false;
        error = null;
        letters = rows;
      });
    } catch (_) {
      if (SavedReads.showing) return;
      if (mounted) {
        setState(() {
          loading = false;
          error = 'Could not load your letters.';
        });
      }
    }
  }

  String _stamp(Map<String, dynamic> letter) {
    final at = DateTime.tryParse(
      (letter['sent_at'] ?? letter['updated_at'])?.toString() ?? '',
    )?.toLocal();
    final action = tt(
      view == 'drafts'
          ? 'Private draft'
          : view == 'sent'
          ? 'Sent'
          : 'Received',
    );
    return at == null
        ? action
        : '$action · ${MaterialLocalizations.of(context).formatMediumDate(at)}';
  }

  Future<void> compose({Map<String, dynamic>? draft}) async {
    if (spaceId == null && !personalReady) return;
    await Navigator.push<void>(
      context,
      MaterialPageRoute(
        builder: (_) =>
            CoupleLetterEditor(spaceId: spaceId ?? '', existing: draft),
      ),
    );
    if (mounted) await load();
  }

  Future<void> read(Map<String, dynamic> letter) async {
    await Navigator.push<void>(
      context,
      MaterialPageRoute(builder: (_) => CoupleLetterDetail(letter: letter)),
    );
    if (mounted) await load();
  }

  Widget _letter(Map<String, dynamic> item, bool featured) {
    final d = SpaceDesign.of(context);
    final draft = item['status'] == 'draft';
    final sent = item['status'] == 'sent' && view == 'sent';
    final openOn = DateTime.tryParse(item['open_on']?.toString() ?? '');
    final content = CoupleLetterRules.snippet(item['body']?.toString() ?? '');
    void open() => draft ? compose(draft: item) : read(item);
    final widgetBody = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      SpaceIcon(
                        draft
                            ? Icons.edit_outlined
                            : sent
                            ? Icons.done
                            : Icons.mail_outline,
                        size: 16,
                        color: featured ? d.pink : d.sub,
                      ),
                      const SizedBox(width: 6),
                      Expanded(
                        child: Text(
                          _stamp(item),
                          style: TextStyle(
                            color: featured ? d.pink : d.sub,
                            fontSize: 12,
                            fontWeight: featured
                                ? FontWeight.w700
                                : FontWeight.w400,
                          ),
                        ),
                      ),
                    ],
                  ),
                  SizedBox(height: featured ? 10 : 5),
                  Text(
                    item['title']?.toString() ?? tt('Letter'),
                    style: d.title(featured ? 24 : 19),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
                ],
              ),
            ),
            if (featured) const ConnectStamp(),
          ],
        ),
        if (content.isNotEmpty) ...[
          SizedBox(height: featured ? 10 : 5),
          Text(
            content,
            style: featured && !OneSpacePhrases.arabic
                ? TextStyle(
                    fontFamily: 'Script',
                    fontSize: 23,
                    fontWeight: FontWeight.w700,
                    height: 1.22,
                    color: d.ink,
                  )
                : TextStyle(
                    fontSize: featured ? 17 : 14,
                    height: 1.42,
                    color: d.sub,
                  ),
            maxLines: featured ? 3 : 2,
            overflow: TextOverflow.ellipsis,
          ),
        ],
        if (sent && openOn != null)
          Text(
            tt('Opens on ') +
                MaterialLocalizations.of(context).formatMediumDate(openOn),
            style: TextStyle(fontSize: 12, color: d.sub),
          ),
        if (featured) ...[
          const SizedBox(height: 12),
          Row(
            children: [
              Flexible(
                child: Text(
                  draft
                      ? connectText('Continue writing', 'متابعة الكتابة')
                      : connectText('Read letter', 'قراءة الرسالة'),
                  style: TextStyle(
                    fontSize: 13,
                    color: d.link,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              SpaceIcon(Icons.arrow_forward, size: 17, color: d.link),
            ],
          ),
        ],
      ],
    );
    if (featured) return LetterPaper(onTap: open, children: [widgetBody]);
    return InkWell(
      onTap: open,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 14),
        child: Row(
          children: [
            Expanded(child: widgetBody),
            SpaceIcon(Icons.chevron_right, color: d.sub, size: 18),
          ],
        ),
      ),
    );
  }

  Widget _sealed(Map<String, dynamic> item) {
    final date = DateTime.tryParse(item['open_on']?.toString() ?? '');
    if (date == null) return const SizedBox.shrink();
    final d = SpaceDesign.of(context);
    final dateLabel = MaterialLocalizations.of(context).formatFullDate(date);
    final title = connectText('Sealed letter', 'رسالة مغلقة');
    return Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: Material(
        color: d.tint('amber'),
        borderRadius: BorderRadius.circular(18),
        child: ListTile(
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(18),
          ),
          leading: const CircleAvatar(
            backgroundColor: Color(0xffffbb68),
            child: SpaceIcon(Icons.lock_outline, color: midnight, size: 20),
          ),
          title: Text(
            title,
            style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700),
          ),
          subtitle: Text(
            tt('It opens on ') + dateLabel,
            style: TextStyle(color: d.sub, fontSize: 13),
          ),
          trailing: const SpaceIcon(Icons.chevron_right, size: 18),
          onTap: () => Navigator.of(context).push(
            MaterialPageRoute<void>(
              builder: (context) => SpacePaper(
                'connect',
                child: Scaffold(
                  appBar: AppBar(title: Text(title)),
                  body: ListView(
                    padding: const EdgeInsets.all(20),
                    children: [
                      Material(
                        color: d.soft,
                        borderRadius: BorderRadius.circular(22),
                        child: Padding(
                          padding: const EdgeInsets.all(24),
                          child: Column(
                            children: [
                              const SpaceArt('sealed', width: 146),
                              const SizedBox(height: 16),
                              Text(
                                connectText(
                                  'Still sealed',
                                  'الرسالة مغلقة حاليًا',
                                ),
                                textAlign: TextAlign.center,
                                style: d.title(24),
                              ),
                              const SizedBox(height: 14),
                              Text(
                                tt('It opens on ') + dateLabel,
                                textAlign: TextAlign.center,
                              ),
                            ],
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final d = SpaceDesign.of(context);
    final solo = personalReady && spaceId == null;
    final data = CoupleLetterRules.filter(
      letters ?? const [],
      view,
      db.auth.currentUser?.id ?? '',
    );
    final waiting = view == 'inbox' && sealed.isNotEmpty;
    return SpacePaper(
      'connect',
      child: Scaffold(
        appBar: connectBar(
          context,
          tt('Letters'),
          'letter',
          sub: solo
              ? connectText('Private drafts', 'مسودات خاصة')
              : view == 'drafts'
              ? tt('Only me')
              : null,
        ),
        floatingActionButton: spaceId == null && !personalReady
            ? null
            : AddFab(
                heroTag: 'fab-couple-letters',
                label: 'Write',
                onPressed: compose,
              ),
        body: RefreshIndicator(
          onRefresh: load,
          child: ListView(
            padding: const EdgeInsetsDirectional.fromSTEB(19, 3, 19, 96),
            physics: const AlwaysScrollableScrollPhysics(),
            children: [
              if (!solo) ...[
                ConnectTabs(
                  options: {
                    'inbox': tt('Received'),
                    'sent': tt('Sent'),
                    'drafts': tt('Drafts'),
                  },
                  value: view,
                  onChange: (v) => setState(() => view = v),
                ),
                const SizedBox(height: 14),
              ],
              if (error != null) Text(tt(error!)),
              if (loading)
                const Center(child: CircularProgressIndicator())
              else if (error != null && letters == null)
                const SizedBox.shrink()
              else if (spaceId == null && !personalReady)
                Text(tt('Connect your shared space first.'))
              else if (data.isEmpty && !waiting)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 36),
                  child: Column(
                    children: [
                      const SpaceArt('notes', width: 84),
                      const SizedBox(height: 14),
                      Text(
                        tt(
                          view == 'inbox'
                              ? 'No letters received yet.'
                              : view == 'drafts'
                              ? 'No private drafts yet.'
                              : 'No letters sent yet.',
                        ),
                        style: d.title(20),
                        textAlign: TextAlign.center,
                      ),
                    ],
                  ),
                )
              else ...[
                if (data.isNotEmpty) _letter(data.first, true),
                if (waiting)
                  for (final item in sealed) _sealed(item),
                if (data.length > 1) ...[
                  Text(
                    view == 'drafts'
                        ? connectText('More drafts', 'مسودات أخرى')
                        : connectText('Earlier', 'سابقًا'),
                    style: d.title(21),
                  ),
                  for (var i = 1; i < data.length; i++) ...[
                    if (i > 1) Divider(color: d.line, height: 1),
                    _letter(data[i], false),
                  ],
                ],
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class CoupleLetterEditor extends StatefulWidget {
  const CoupleLetterEditor({
    super.key,
    required this.spaceId,
    this.existing,
    this.parent,
  });
  final String spaceId;
  final Map<String, dynamic>? existing;
  final Map<String, dynamic>? parent;
  @override
  State<CoupleLetterEditor> createState() => _CoupleLetterEditorState();
}

class _CoupleLetterEditorState extends State<CoupleLetterEditor> {
  late final TextEditingController title;
  late final TextEditingController body;
  late final (String, String, DateTime?) initial;
  (String, String, DateTime?) get values => (title.text, body.text, openOn);

  /// R72: deliver on a chosen day (null = now).
  DateTime? openOn;
  bool saving = false;
  String? error;

  @override
  void initState() {
    super.initState();
    title = TextEditingController(
      text:
          widget.existing?['title']?.toString() ??
          (widget.parent == null
              ? ''
              : CoupleLetterRules.replyTitle(
                  widget.parent!['title']?.toString() ?? 'Letter',
                )),
    );
    body = TextEditingController(
      text: widget.existing?['body']?.toString() ?? '',
    );
    openOn = DateTime.tryParse(widget.existing?['open_on']?.toString() ?? '');
    initial = values;
  }

  @override
  void dispose() {
    title.dispose();
    body.dispose();
    super.dispose();
  }

  Future<void> save({required bool send}) async {
    if ((widget.existing == null ||
            (send && widget.existing?['private_space_id'] != null)) &&
        !SubscriptionScope.allowNew(context)) {
      return;
    }
    if (saving) return;
    final failure = CoupleLetterRules.validate(
      title.text,
      body.text,
      sending: send,
    );
    if (failure != null) {
      setState(() => error = failure);
      return;
    }
    setState(() {
      saving = true;
      error = null;
    });
    try {
      final db = Supabase.instance.client;
      final fields = {
        'title': title.text.trim(),
        'body': body.text.trim(),
        'status': send ? 'sent' : 'draft',
        'open_on': openOn == null
            ? null
            : '${openOn!.year.toString().padLeft(4, '0')}-${openOn!.month.toString().padLeft(2, '0')}-${openOn!.day.toString().padLeft(2, '0')}',
      };
      final old = widget.existing;
      if (send && widget.spaceId.isEmpty && !OneSpaceEnv.usesLegacyBackend) {
        throw StateError('Connect with a partner before sending a letter.');
      }
      final personal = !OneSpaceEnv.usesLegacyBackend && !send;
      final copyingPersonalDraft =
          !OneSpaceEnv.usesLegacyBackend &&
          send &&
          (old?['private_space_id'] != null);
      if (old != null && !copyingPersonalDraft) {
        final updated = await db
            .from('couple_letters')
            .update(fields)
            .eq('id', old['id'] as String)
            .eq('status', 'draft')
            .select('id');
        if (updated.isEmpty) throw StateError('Draft changed elsewhere.');
      } else {
        await db.from('couple_letters').insert({
          ...fields,
          if (personal)
            'private_space_id': db.auth.currentUser!.id
          else
            'space_id': widget.spaceId,
          'author_id': db.auth.currentUser!.id,
          'reply_to': personal ? null : widget.parent?['id'],
        });
      }
      if (mounted) {
        if (copyingPersonalDraft) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(
                tt(
                  'A copy was sent to your current partner. '
                  'Your personal draft stays in your account.',
                ),
              ),
            ),
          );
        }
        Navigator.pop(context);
      }
    } catch (_) {
      if (mounted) {
        setState(
          () => error =
              'Unable to save this letter. '
              'Your text is still here. Try again.',
        );
      }
    } finally {
      if (mounted) setState(() => saving = false);
    }
  }

  Future<void> deleteDraft() async {
    final id = widget.existing?['id'];
    if (id == null) return;
    setState(() => saving = true);
    try {
      await Supabase.instance.client
          .from('couple_letters')
          .delete()
          .eq('id', id as String)
          .eq('status', 'draft');
      if (mounted) Navigator.pop(context);
    } catch (_) {
      if (mounted) setState(() => error = 'Unable to delete this draft.');
    } finally {
      if (mounted) setState(() => saving = false);
    }
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: Listenable.merge([title, body]),
    builder: (context, child) => PopScope(
      canPop: !saving && values == initial,
      onPopInvokedWithResult: (didPop, _) async {
        if (didPop || saving) return;
        if (await EditorScaffold.confirmDiscard(context) && context.mounted) {
          Navigator.of(context).pop();
        }
      },
      child: child!,
    ),
    child: _editor(context),
  );

  Widget _editor(BuildContext context) => SpacePaper(
    'connect',
    child: Scaffold(
      appBar: connectBar(
        context,
        tt(
          widget.parent != null
              ? 'Write a reply'
              : widget.existing != null
              ? 'Edit private draft'
              : 'Write a letter',
        ),
        widget.parent != null ? 'airmail' : 'letters',
        sub: widget.spaceId.isEmpty ? tt('Only me') : null,
      ),
      body: SafeArea(
        top: false,
        child: LayoutBuilder(
          builder: (context, box) => Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Expanded(
                child: ListView(
                  keyboardDismissBehavior:
                      ScrollViewKeyboardDismissBehavior.onDrag,
                  padding: const EdgeInsets.all(16),
                  children: [
                    if (widget.parent != null)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 12),
                        child: Text(
                          tt('Replying to: ${widget.parent!['title']}'),
                        ),
                      ),
                    TextField(
                      controller: title,
                      style: TextStyle(
                        fontSize: 20,
                        fontWeight: FontWeight.bold,
                        color: SpaceDesign.of(context).ink,
                      ),
                      maxLength: 160,
                      textCapitalization: TextCapitalization.sentences,
                      decoration: InputDecoration(
                        labelText: tt('Title'),
                        filled: true,
                        fillColor: SpaceDesign.of(context).tint('blue'),
                        floatingLabelBehavior: FloatingLabelBehavior.always,
                      ),
                    ),
                    const SizedBox(height: 10),
                    TextField(
                      controller: body,
                      style: Theme.of(context).textTheme.bodyLarge?.copyWith(
                        fontSize: OneSpacePhrases.arabic ? 18 : 24,
                        height: 1.32,
                        fontFamily: OneSpacePhrases.arabic ? null : 'Script',
                      ),
                      maxLength: 16000,
                      minLines: 6,
                      maxLines: 20,
                      textCapitalization: TextCapitalization.sentences,
                      decoration: InputDecoration(
                        labelText: tt('Your letter'),
                        hintText: tt('What do you want them to know?'),
                        alignLabelWithHint: true,
                        filled: true,
                        fillColor: SpaceDesign.of(context).soft,
                        floatingLabelBehavior: FloatingLabelBehavior.always,
                      ),
                    ),
                    const SizedBox(height: 12),
                    // R72: a letter can wait for a special day.
                    if (widget.spaceId.isNotEmpty)
                      Card(
                        elevation: 0,
                        child: ListTile(
                          leading: SpaceIcon(
                            openOn == null
                                ? Icons.schedule_send_outlined
                                : Icons.lock_clock_outlined,
                          ),
                          title: Text(
                            openOn == null
                                ? tt('Open on a special day (optional)')
                                : tt('Opens on ') +
                                      MaterialLocalizations.of(context)
                                          .formatFullDate(openOn!),
                          ),
                          subtitle: Text(
                            tt(
                              openOn == null
                                  ? 'Your partner sees a sealed envelope until that day.'
                                  : 'Until then your partner sees only a sealed envelope with the date.',
                            ),
                          ),
                          trailing: openOn == null
                              ? const SpaceIcon(Icons.chevron_right)
                              : IconButton(
                                  tooltip: tt('Clear'),
                                  icon: const SpaceIcon(Icons.close),
                                  onPressed: () =>
                                      setState(() => openOn = null),
                                ),
                          onTap: () async {
                            FocusManager.instance.primaryFocus?.unfocus();
                            final now = DateTime.now();
                            final d = await showDatePicker(
                              context: context,
                              initialDate:
                                  openOn != null && openOn!.isAfter(now)
                                  ? openOn!
                                  : now.add(const Duration(days: 1)),
                              firstDate: now.add(const Duration(days: 1)),
                              lastDate: now.add(const Duration(days: 3650)),
                            );
                            if (d != null && mounted)
                              setState(() => openOn = d);
                          },
                        ),
                      ),
                    if (error != null)
                      Text(
                        tt(error!),
                        style: TextStyle(
                          color: Theme.of(context).colorScheme.error,
                        ),
                      ),
                    const SizedBox(height: 12),
                    if (widget.existing != null)
                      TextButton.icon(
                        icon: const SpaceIcon(Icons.delete_outline),
                        onPressed: saving ? null : deleteDraft,
                        label: Text(tt('Delete draft')),
                      ),
                    const SizedBox(height: 12),
                    if (widget.spaceId.isNotEmpty)
                      Text(
                        tt(
                          'Sent letters are permanent, shared with your partner '
                          'and cannot be silently changed afterward.',
                        ),
                        style: Theme.of(context).textTheme.bodySmall,
                      ),
                  ],
                ),
              ),
              ConstrainedBox(
                constraints: BoxConstraints(maxHeight: box.maxHeight * .45),
                child: ColoredBox(
                  color: SpaceDesign.of(context).nav,
                  child: SingleChildScrollView(
                    primary: false,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 18,
                      vertical: 9,
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        if (saving)
                          LinearProgressIndicator(
                            semanticsLabel: tt('Saving…'),
                          ),
                        FilledButton.icon(
                          icon: const SpaceIcon(Icons.lock_outline),
                          onPressed: saving ? null : () => save(send: false),
                          label: Text(tt('Save privately as draft')),
                        ),
                        const SizedBox(height: 7),
                        OutlinedButton.icon(
                          icon: SpaceIcon(
                            openOn == null
                                ? Icons.send_outlined
                                : Icons.schedule_send_outlined,
                          ),
                          onPressed:
                              saving ||
                                  (!OneSpaceEnv.usesLegacyBackend &&
                                      widget.spaceId.isEmpty)
                              ? null
                              : () => save(send: true),
                          label: Text(
                            tt(
                              !OneSpaceEnv.usesLegacyBackend &&
                                      widget.spaceId.isEmpty
                                  ? 'Connect with a partner to send'
                                  : (widget.existing?['private_space_id'] !=
                                        null)
                                  ? 'Send a copy (keep my draft)'
                                  : openOn == null
                                  ? 'Send to my partner'
                                  : 'Send for that day',
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    ),
  );
}

class CoupleLetterDetail extends StatefulWidget {
  const CoupleLetterDetail({super.key, required this.letter});
  final Map<String, dynamic> letter;
  @override
  State<CoupleLetterDetail> createState() => _CoupleLetterDetailState();
}

class _CoupleLetterDetailState extends State<CoupleLetterDetail> {
  final db = Supabase.instance.client;
  bool? partnerRead;
  String? _author;
  bool plain = false;
  Future<void> _resolveAuthor(String author, String user) async {
    try {
      final profile = await db
          .from('profiles')
          .select('display_name')
          .eq('id', author)
          .maybeSingle();
      final name = profile?['display_name']?.toString().trim();
      if (mounted &&
          me == user &&
          fresh?['author_id'] == author &&
          name != null &&
          name.isNotEmpty) {
        setState(() => _author = name);
      }
    } catch (_) {
      /* Missing profile is handled with a neutral byline. */
    }
  }

  List<Map<String, dynamic>> replies = const [];
  Map<String, dynamic>? fresh;
  bool reading = true;
  String? error;
  String get me => db.auth.currentUser?.id ?? '';
  bool get mine => widget.letter['author_id'] == me;

  @override
  void initState() {
    super.initState();
    load();
  }

  Future<void> load() async {
    final id = widget.letter['id']?.toString();
    if (id == null) return;
    if (mounted) {
      setState(() {
        reading = true;
        error = null;
      });
    }
    try {
      // Always load the letter by ID with its original RLS. Stream list
      // snapshots may be incomplete or stale after inbox/sent navigation.
      final row = await db
          .from('couple_letters')
          .select('id,space_id,author_id,title,body,status,sent_at,reply_to')
          .eq('id', id)
          .single();
      if (!mounted) return;
      setState(() => fresh = Map<String, dynamic>.from(row));
      if (!mine && row['author_id'] is String) {
        unawaited(_resolveAuthor(row['author_id'] as String, me));
      }
      // The read receipt is independent; a failure must never block a letter.
      if (!mine) {
        try {
          await db.from('couple_letter_reads').insert({
            'letter_id': id,
            'reader_id': me,
          });
        } on PostgrestException catch (e) {
          if (e.code != '23505') {
            // A read-receipt problem must not block the letter itself.
          }
        } catch (_) {
          /* Reading remains available even without a receipt. */
        }
      } else {
        try {
          final receipts = await db
              .from('couple_letter_reads')
              .select('reader_id')
              .eq('letter_id', id)
              .limit(5);
          if (mounted) setState(() => partnerRead = receipts.isNotEmpty);
        } catch (_) {
          if (mounted) setState(() => partnerRead = null);
        }
      }
      try {
        final children = await db
            .from('couple_letters')
            .select('id,title,body,status,author_id,space_id,sent_at,reply_to')
            .eq('reply_to', id)
            .eq('status', 'sent')
            .order('sent_at', ascending: true)
            .limit(100);
        if (mounted) {
          setState(
            () => replies = [
              for (final child in children) Map<String, dynamic>.from(child),
            ],
          );
        }
      } catch (_) {
        // Replies may be inaccessible without preventing the main letter read.
      }
    } on PostgrestException catch (e) {
      if (mounted) {
        setState(() => error = 'Could not open this letter: ' + e.message);
      }
    } catch (_) {
      if (mounted) {
        setState(() => error = 'Could not open this letter. Refresh to retry.');
      }
    } finally {
      if (mounted) setState(() => reading = false);
    }
  }

  Future<void> reply() async {
    await Navigator.push<void>(
      context,
      MaterialPageRoute(
        builder: (_) => CoupleLetterEditor(
          spaceId: widget.letter['space_id'].toString(),
          parent: widget.letter,
        ),
      ),
    );
    if (mounted) await load();
  }

  @override
  Widget build(BuildContext context) {
    final letter = fresh;
    final address = mine ? tt('You') : _author ?? tt('Your partner');
    return SpacePaper(
      'connect',
      child: Scaffold(
        appBar: AppBar(
          title: Text(tt('Letters')),
          actions: [
            IconButton(
              tooltip: plain
                  ? connectText('Use handwriting', 'خط اليد')
                  : connectText('Use plain type', 'خط عادي'),
              onPressed: () => setState(() => plain = !plain),
              icon: const SpaceIcon(Icons.text_fields),
            ),
            IconButton(
              onPressed: reading ? null : load,
              tooltip: tt('Refresh'),
              icon: const SpaceIcon(Icons.refresh_rounded),
            ),
          ],
        ),
        body: RefreshIndicator(
          onRefresh: load,
          child: ListView(
            padding: const EdgeInsets.all(18),
            physics: const AlwaysScrollableScrollPhysics(),
            children: [
              if (reading) const LinearProgressIndicator(),
              if (error != null) ...[
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(12),
                    child: Text(
                      tt(error!),
                      style: TextStyle(
                        color: Theme.of(context).colorScheme.error,
                      ),
                    ),
                  ),
                ),
                TextButton.icon(
                  onPressed: load,
                  icon: const SpaceIcon(Icons.refresh),
                  label: Text(tt('Retry opening letter')),
                ),
              ],
              if (letter != null && error == null) ...[
                LetterPaper(
                  children: [
                    LetterStationery(
                      author: address,
                      plain: plain,
                      title: letter['title']?.toString() ?? tt('Letter'),
                      body: letter['body']?.toString() ?? '',
                      sent: DateTime.tryParse(
                        letter['sent_at']?.toString() ?? '',
                      )?.toLocal(),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                if (mine && partnerRead != null)
                  Row(
                    children: [
                      SpaceIcon(
                        partnerRead! ? Icons.done_all : Icons.done,
                        size: 17,
                      ),
                      const SizedBox(width: 6),
                      Expanded(
                        child: Text(
                          tt(
                            partnerRead!
                                ? 'Read by your partner'
                                : 'Sent · not marked read yet',
                          ),
                        ),
                      ),
                    ],
                  ),
                const Divider(height: 40),
                FilledButton.icon(
                  onPressed: reading ? null : reply,
                  icon: const SpaceIcon(Icons.edit_outlined),
                  label: Text(
                    mine || _author == null
                        ? tt('Write a reply')
                        : OneSpacePhrases.arabic
                        ? 'ردّ على $address'
                        : 'Reply to $address',
                    textAlign: TextAlign.center,
                  ),
                ),
                if (replies.isNotEmpty) ...[
                  const Divider(height: 30),
                  Text(
                    tt('Replies'),
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                  for (final item in replies)
                    Card(
                      elevation: 0,
                      child: ListTile(
                        title: Text(tt(item['title']?.toString() ?? 'Reply')),
                        subtitle: Text(
                          tt(
                            CoupleLetterRules.snippet(
                              item['body']?.toString() ?? '',
                            ),
                          ),
                          maxLines: 2,
                        ),
                        onTap: () => Navigator.push<void>(
                          context,
                          MaterialPageRoute(
                            builder: (_) => CoupleLetterDetail(letter: item),
                          ),
                        ),
                      ),
                    ),
                ],
              ],
            ],
          ),
        ),
      ),
    );
  }
}

/// Render only the author's own subject and body. Letter text is never
/// translated, prefixed with a greeting or signed on their behalf.
class LetterStationery extends StatelessWidget {
  const LetterStationery({
    super.key,
    required this.author,
    required this.title,
    required this.body,
    required this.sent,
    this.plain = false,
  });
  final String author, title, body;
  final DateTime? sent;
  final bool plain;
  @override
  Widget build(BuildContext context) {
    final d = SpaceDesign.of(context);
    final loc = MaterialLocalizations.of(context);
    final date = sent;
    final useHand = !plain && !OneSpacePhrases.arabic;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    author,
                    style: TextStyle(
                      color: d.pink,
                      fontWeight: FontWeight.w700,
                      fontSize: 13,
                    ),
                  ),
                  Text(
                    date == null
                        ? tt('Date unavailable')
                        : '${loc.formatMediumDate(date)} · ${loc.formatTimeOfDay(TimeOfDay.fromDateTime(date))}',
                    style: TextStyle(fontSize: 12, color: d.sub),
                  ),
                  const SizedBox(height: 12),
                  Text(title, style: d.title(24)),
                ],
              ),
            ),
            const ConnectStamp(),
          ],
        ),
        const SizedBox(height: 18),
        SelectableText(
          body,
          style: TextStyle(
            color: d.ink,
            fontFamily: useHand ? 'Script' : null,
            fontSize: useHand ? 25 : 17,
            height: useHand ? 1.28 : 1.6,
            fontWeight: useHand ? FontWeight.w700 : FontWeight.w400,
          ),
        ),
      ],
    );
  }
}
