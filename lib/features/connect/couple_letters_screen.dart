import 'package:onespace/theme/space_icon.dart';

import 'paper_sky.dart';

import 'dart:async';

import 'package:onespace/features/connect/connect_surfaces.dart';
import 'package:material_ui/material_ui.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../core/current_space_cache.dart';
import '../../core/app_env.dart';
import '../../core/editor_scaffold.dart'
    show EditorIllustration, EditorScaffold;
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
    load();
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
        loading = false;
        error = null;
        letters = rows;
      });
    } catch (_) {
      if (mounted) {
        setState(() {
          loading = false;
          error = 'Could not load your letters.';
        });
      }
    }
  }

  /// "Received Sun 15 Nov, 2:30 PM" / "Sent …" / "Edited …".
  String _stamp(Map<String, dynamic> letter) {
    final draft = letter['status'] == 'draft';
    final at = DateTime.tryParse(
      (draft
                  ? letter['updated_at']
                  : (letter['sent_at'] ?? letter['updated_at']))
              ?.toString() ??
          '',
    )?.toLocal();
    if (at == null) return '';
    final days = OneSpacePhrases.weekdaysShort;
    final months = OneSpacePhrases.monthsShort;
    final h = at.hour % 12 == 0 ? 12 : at.hour % 12;
    final when =
        '${days[at.weekday - 1]} ${at.day} ${months[at.month - 1]} ${at.year}, '
        '$h:${at.minute.toString().padLeft(2, '0')} ${at.hour >= 12 ? tt('PM') : tt('AM')}';
    final mine = letter['author_id'] == db.auth.currentUser?.id;
    return draft
        ? 'Edited $when'
        : mine
        ? 'Sent $when'
        : 'Received $when';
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

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: Text(tt('Letters'))),
    floatingActionButton: spaceId == null && !personalReady
        ? null
        : FloatingActionButton.extended(
            heroTag: 'fab-couple-letters',
            icon: const SpaceIcon(Icons.edit_outlined),
            label: Text(tt('Write')),
            onPressed: compose,
          ),
    body: RefreshIndicator(
      onRefresh: load,
      child: ListView(
        padding: const EdgeInsetsDirectional.fromSTEB(15, 10, 15, 95),
        physics: const AlwaysScrollableScrollPhysics(),
        children: [
          ConnectCover(
            title: tt('Words worth keeping'),
            icon: Icons.mark_email_read_outlined,
            accent: rose,
            caption: tt(
              'Send a letter to your partner, save a private draft, '
              'or write back. Sent letters cannot be edited.',
            ),
          ),
          Wrap(
            spacing: 8,
            runSpacing: 4,
            children: [
              for (final mailbox in [
                ('inbox', 'Received'),
                ('sent', 'Sent'),
                ('drafts', 'Drafts'),
              ])
                ChoiceChip(
                  avatar: SpaceIcon(switch (mailbox.$1) {
                    'inbox' => Icons.mark_email_unread_outlined,
                    'sent' => Icons.outgoing_mail,
                    _ => Icons.draw_outlined,
                  }, size: 18),
                  showCheckmark: false,
                  selected: view == mailbox.$1,
                  label: Text(tt(mailbox.$2)),
                  onSelected: (_) => setState(() => view = mailbox.$1),
                ),
            ],
          ),
          const SizedBox(height: 12),
          if (loading)
            const Center(child: CircularProgressIndicator())
          else if (error != null)
            Text(tt(error!))
          else if (spaceId == null && !personalReady)
            Text(tt('Connect your shared space first.'))
          else
            Builder(
              builder: (ctx) {
                final data = CoupleLetterRules.filter(
                  letters ?? const [],
                  view,
                  db.auth.currentUser?.id ?? '',
                );
                if (data.isEmpty && !(view == 'inbox' && sealed.isNotEmpty)) {
                  return PaperSky(
                    post: true,
                    tint: rose,
                    child: Padding(
                      padding: const EdgeInsetsDirectional.fromSTEB(
                        18,
                        42,
                        128,
                        42,
                      ),
                      child: Text(
                        tt(
                          view == 'inbox'
                              ? 'No letters received yet.'
                              : view == 'drafts'
                              ? 'No private drafts yet.'
                              : 'No letters sent yet.',
                        ),
                        style: Theme.of(context).textTheme.titleMedium,
                      ),
                    ),
                  );
                }
                final loc = MaterialLocalizations.of(context);
                return Column(
                  children: [
                    if (view == 'inbox')
                      for (final s in sealed)
                        Card(
                          elevation: 0,
                          color: Theme.of(context)
                              .colorScheme
                              .tertiaryContainer,
                          child: ListTile(
                            leading: const SpaceIcon(
                              Icons.mark_email_unread_outlined,
                            ),
                            title: Text(tt('A letter is waiting for you')),
                            subtitle: Text(
                              tt('It opens on ') +
                                  loc.formatFullDate(
                                    DateTime.parse(s['open_on'].toString()),
                                  ),
                            ),
                            trailing: const SpaceIcon(
                              Icons.lock_clock_outlined,
                            ),
                          ),
                        ),
                    for (final letter in data)
                      LetterPaper(
                        draft: letter['status'] == 'draft',
                        onTap: () => letter['status'] == 'draft'
                            ? compose(draft: letter)
                            : read(letter),
                        children: [
                          Text(
                            letter['title']?.toString() ?? tt('Letter'),
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: Theme.of(context).textTheme.titleLarge
                                ?.copyWith(
                                  fontFamily: OneSpacePhrases.arabic
                                      ? null
                                      : 'Editorial',
                                  fontWeight: FontWeight.bold,
                                ),
                          ),
                          const SizedBox(height: 6),
                          Text(
                            CoupleLetterRules.snippet(
                              letter['body']?.toString() ?? '',
                            ),
                            maxLines: 3,
                            overflow: TextOverflow.ellipsis,
                            style: Theme.of(context).textTheme.bodyLarge
                                ?.copyWith(
                                  fontFamily: OneSpacePhrases.arabic
                                      ? null
                                      : 'Editorial',
                                  height: 1.5,
                                ),
                          ),
                          const SizedBox(height: 14),
                          Text(
                            tt(_stamp(letter)) +
                                (letter['open_on'] != null &&
                                        letter['status'] == 'sent'
                                    ? ' · ' +
                                          tt('Opens on ') +
                                          loc.formatMediumDate(
                                            DateTime.parse(
                                              letter['open_on'].toString(),
                                            ),
                                          )
                                    : ''),
                            style: Theme.of(context).textTheme.labelMedium,
                          ),
                        ],
                      ),
                  ],
                );
              },
            ),
          const SizedBox(height: 15),
          Text(
            tt(
              'Your drafts are visible only to you. Sent letters '
              'are private to your shared space.',
            ),
            style: Theme.of(context).textTheme.bodySmall,
          ),
        ],
      ),
    ),
  );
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

  Widget _editor(BuildContext context) => Scaffold(
    appBar: AppBar(
      flexibleSpace: const EditorIllustration(Icons.mail_outline_rounded),
      title: Text(
        tt(
          widget.parent != null
              ? 'Write a reply'
              : widget.existing != null
              ? 'Edit private draft'
              : 'Write a letter',
        ),
      ),
    ),
    body: ListView(
      padding: const EdgeInsets.all(16),
      children: [
        if (widget.parent != null)
          Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: Text(tt('Replying to: ${widget.parent!['title']}')),
          ),
        LetterPaper(
          draft: true,
          children: [
            TextField(
              controller: title,
              style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                fontFamily: OneSpacePhrases.arabic ? null : 'Editorial',
                fontWeight: FontWeight.bold,
              ),
              maxLength: 160,
              textCapitalization: TextCapitalization.sentences,
              decoration: InputDecoration(
                labelText: tt('Title'),
                filled: false,
                border: const UnderlineInputBorder(),
                enabledBorder: const UnderlineInputBorder(),
                focusedBorder: UnderlineInputBorder(
                  borderSide: BorderSide(
                    color: Theme.of(context).colorScheme.primary,
                    width: 2,
                  ),
                ),
              ),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: body,
              style: Theme.of(context).textTheme.bodyLarge?.copyWith(
                fontSize: 19,
                height: 1.6,
                fontFamily: OneSpacePhrases.arabic ? null : 'Editorial',
              ),
              maxLength: 16000,
              minLines: 6,
              maxLines: 20,
              textCapitalization: TextCapitalization.sentences,
              decoration: InputDecoration(
                labelText: tt('Your letter'),
                hintText: tt('What do you want them to know?'),
                alignLabelWithHint: true,
                filled: false,
                border: const UnderlineInputBorder(),
                enabledBorder: const UnderlineInputBorder(),
                focusedBorder: UnderlineInputBorder(
                  borderSide: BorderSide(
                    color: Theme.of(context).colorScheme.primary,
                    width: 2,
                  ),
                ),
              ),
            ),
          ],
        ),
        // R72: a letter can wait for a special day.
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
                    onPressed: () => setState(() => openOn = null),
                  ),
            onTap: () async {
              final now = DateTime.now();
              final d = await showDatePicker(
                context: context,
                initialDate: openOn ?? now.add(const Duration(days: 1)),
                firstDate: now.add(const Duration(days: 1)),
                lastDate: now.add(const Duration(days: 3650)),
              );
              if (d != null) setState(() => openOn = d);
            },
          ),
        ),
        if (error != null)
          Text(
            tt(error!),
            style: TextStyle(color: Theme.of(context).colorScheme.error),
          ),
        const SizedBox(height: 12),
        if (saving) LinearProgressIndicator(semanticsLabel: tt('Saving…')),
        FilledButton.icon(
          icon: const SpaceIcon(Icons.lock_outline),
          onPressed: saving ? null : () => save(send: false),
          label: Text(tt('Save privately as draft')),
        ),
        const SizedBox(height: 7),
        OutlinedButton.icon(
          icon: SpaceIcon(
            openOn == null ? Icons.send_outlined : Icons.schedule_send_outlined,
          ),
          onPressed:
              saving ||
                  (!OneSpaceEnv.usesLegacyBackend && widget.spaceId.isEmpty)
              ? null
              : () => save(send: true),
          label: Text(
            tt(
              !OneSpaceEnv.usesLegacyBackend && widget.spaceId.isEmpty
                  ? 'Connect with a partner to send'
                  : (widget.existing?['private_space_id'] != null)
                  ? 'Send a copy (keep my draft)'
                  : openOn == null
                  ? 'Send to my partner'
                  : 'Send for that day',
            ),
          ),
        ),
        if (widget.existing != null)
          TextButton.icon(
            icon: const SpaceIcon(Icons.delete_outline),
            onPressed: saving ? null : deleteDraft,
            label: Text(tt('Delete draft')),
          ),
        const SizedBox(height: 12),
        Text(
          tt(
            'Sent letters are permanent, shared with your partner '
            'and cannot be silently changed afterward.',
          ),
          style: Theme.of(context).textTheme.bodySmall,
        ),
      ],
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
    final theme = Theme.of(context);
    final address = mine ? tt('You') : _author ?? tt('Your partner');
    final paper = theme.brightness == Brightness.dark
        ? const Color(0xff251a20)
        : const Color(0xfffaf3ed);
    return Scaffold(
      backgroundColor: paper,
      appBar: AppBar(
        backgroundColor: paper,
        centerTitle: true,
        title: Text(
          tt('Letters'),
          style: TextStyle(
            fontFamily: OneSpacePhrases.arabic ? null : 'Editorial',
            fontWeight: FontWeight.w600,
          ),
        ),
        actions: [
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
              WritingSheet(
                tint: rose,
                children: [
                  LetterStationery(
                    author: address,
                    title: letter['title']?.toString() ?? tt('Letter'),
                    body: letter['body']?.toString() ?? '',
                    sent: DateTime.tryParse(letter['sent_at']?.toString() ?? '')
                        ?.toLocal(),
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
  });
  final String author, title, body;
  final DateTime? sent;
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final ar = OneSpacePhrases.arabic;
    final topStyle = theme.textTheme.headlineMedium?.copyWith(
      fontFamily: ar ? null : 'Editorial',
      fontSize: 30,
      height: 1.12,
      fontWeight: FontWeight.w600,
    );
    final loc = MaterialLocalizations.of(context);
    final date = sent;
    final showArt =
        theme.brightness == Brightness.light &&
        MediaQuery.textScalerOf(context).scale(14) < 21;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            CircleAvatar(
              radius: 30,
              backgroundColor: theme.colorScheme.tertiaryContainer,
              child: Text(
                author.trim().isEmpty
                    ? ''
                    : author.trim().characters.first.toUpperCase(),
                style: topStyle?.copyWith(
                  color: theme.colorScheme.onTertiaryContainer,
                ),
              ),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(author, style: topStyle),
                  const SizedBox(height: 5),
                  Text(
                    date == null
                        ? tt('Date unavailable')
                        : '${loc.formatMediumDate(date)} · ${loc.formatTimeOfDay(TimeOfDay.fromDateTime(date))}',
                    style: theme.textTheme.bodyMedium,
                  ),
                ],
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),
        LayoutBuilder(
          builder: (context, box) {
            final artwork = showArt && box.maxWidth >= 290;
            return Stack(
              children: [
                if (artwork)
                  PositionedDirectional(
                    end: 0,
                    top: 0,
                    width: box.maxWidth * .32,
                    height: 144,
                    child: ShaderMask(
                      shaderCallback: (rect) => const RadialGradient(
                        radius: .69,
                        colors: [
                          Colors.white,
                          Colors.white,
                          Colors.transparent,
                        ],
                        stops: [0, .49, 1],
                      ).createShader(rect),
                      blendMode: BlendMode.dstIn,
                      child: Image.asset(
                        'assets/editorial/flower.jpg',
                        excludeFromSemantics: true,
                        fit: BoxFit.cover,
                        errorBuilder: (_, _, _) => const SizedBox.shrink(),
                      ),
                    ),
                  ),
                Padding(
                  padding: EdgeInsetsDirectional.only(
                    end: artwork ? box.maxWidth * .33 : 0,
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      const Divider(height: 1),
                      SizedBox(height: artwork ? 46 : 22),
                      Text(
                        title,
                        style: theme.textTheme.headlineMedium?.copyWith(
                          fontFamily: ar ? null : 'Script',
                          fontSize: ar ? 27 : 36,
                          height: 1.26,
                          fontWeight: FontWeight.w400,
                          color: theme.colorScheme.primary,
                        ),
                      ),
                    ],
                  ),
                ),
                if (artwork) const SizedBox(height: 148),
              ],
            );
          },
        ),
        const SizedBox(height: 15),
        SelectableText(
          body,
          style: theme.textTheme.bodyLarge?.copyWith(
            fontFamily: ar ? null : 'Editorial',
            fontWeight: FontWeight.w400,
            fontSize: 21,
            height: 1.48,
          ),
        ),
      ],
    );
  }
}
