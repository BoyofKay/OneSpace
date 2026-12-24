import 'package:onespace/theme/space_icon.dart';

import '../profile/account_surfaces.dart';

import 'dart:io' show Platform;

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:image_picker/image_picker.dart';

import '../../core/editor_scaffold.dart';
import '../../core/installed_build.dart';
import '../../core/app_env.dart';
import '../../core/form_kit.dart';
import '../../core/performance_timings.dart';
import '../../l10n/onespace_strings.dart';

import 'package:onespace/l10n/phrases.dart';

import 'faq_content.dart';
import 'faq_refresh.dart';

/// R64: Help & support — FAQs, Contact us, Report a technical issue.
/// Messages go to public.support_requests (each person sees only their own;
/// the OneSpace team reads them in the Supabase dashboard).
class AppInfo {
  const AppInfo._();

  /// Fall back to the build define until the native lookup has completed.
  static String get version => InstalledBuild.cached?.version ?? _declared;
  static const _declared = String.fromEnvironment(
    'ONESPACE_VERSION',
    defaultValue: 'dev',
  );
  static String get platform => Platform.isIOS
      ? 'ios'
      : Platform.isAndroid
      ? 'android'
      : 'other';
}

/// Anonymous technical details: app version, phone type, language, screen
/// timings and one API round trip. No content, names or IDs.
Future<String> collectDiagnostics(BuildContext context) async {
  final db = Supabase.instance.client;
  final id = db.auth.currentUser?.id;
  if (id != null) {
    final sample = Stopwatch()..start();
    try {
      await db
          .from('space_members')
          .select('space_id')
          .eq('user_id', id)
          .limit(1)
          .timeout(const Duration(seconds: 12));
      PerformanceTimings.instance.record(
        OneSpaceEnv.diagnosticRoundTripLabel,
        sample.elapsed,
      );
    } catch (_) {
      PerformanceTimings.instance.record(
        'API failed or timed out',
        sample.elapsed,
      );
    }
  }
  final media = context.mounted ? MediaQuery.maybeOf(context) : null;
  return [
    '${tt('App')}: ${OneSpaceEnv.label} ${AppInfo.version}',
    '${tt('Environment')}: ${tt(OneSpaceEnv.isProduction ? 'Production' : 'QA')} · ${OneSpaceEnv.backendRegion}',
    '${tt('Phone')}: ${AppInfo.platform} ${Platform.operatingSystemVersion}',
    '${tt('Language')}: ${OneSpacePhrases.lang}',
    if (media != null)
      '${tt('Screen')}: ${media.size.width.round()}×${media.size.height.round()} · ${tt('Text size')} ${media.textScaler.scale(10) / 10}x',
    '${tt('Time zone')}: ${DateTime.now().timeZoneName} (UTC${DateTime.now().timeZoneOffset.isNegative ? '' : '+'}${DateTime.now().timeZoneOffset.inMinutes / 60})',
    '',
    if (PerformanceTimings.instance.measurements.value.isEmpty)
      tt('No timings collected yet.')
    else
      ...PerformanceTimings.instance.measurements.value.entries.map(
        (entry) => '${tt(entry.key)}: ${entry.value} ${tt('ms')}',
      ),
  ].join('\n');
}

/// The old "Troubleshooting" timings dialog, now reachable from Me (top bar).
Future<void> showTroubleshooting(BuildContext context) async {
  final report = await collectDiagnostics(context);
  if (!context.mounted) return;
  await showDialog<void>(
    context: context,
    builder: (ctx) => AlertDialog(
      scrollable: true,
      icon: const SpaceIcon(Icons.speed_outlined, size: 32),
      title: Text(tt('Troubleshooting')),
      content: SingleChildScrollView(
        child: AccountPanel(
          padding: const EdgeInsets.all(12),
          child: SelectableText(
            report,
            style: Theme.of(ctx).textTheme.bodySmall?.copyWith(height: 1.55),
          ),
        ),
      ),
      actions: [
        TextButton.icon(
          onPressed: () {
            Clipboard.setData(ClipboardData(text: report));
            Navigator.of(ctx).pop();
          },
          icon: const SpaceIcon(Icons.copy_outlined),
          label: Text(tr(context, 'copyDiagnostics')),
        ),
        TextButton(
          onPressed: () => Navigator.of(ctx).pop(),
          child: Text(tr(context, 'done')),
        ),
      ],
    ),
  );
}

// ---------------------------------------------------------------- FAQs

class FaqScreen extends StatefulWidget {
  const FaqScreen({super.key, this.refresh = const FaqRefresh()});
  final FaqRefresh refresh;
  @override
  State<FaqScreen> createState() => _FaqScreenState();
}

/// 27 Nov 2026: an answer as short paragraphs, numbered steps and bullets,
/// with a link to the website's step-by-step tutorial where there is one.
class FaqAnswer extends StatelessWidget {
  const FaqAnswer({super.key, required this.entry, required this.arabic});
  final FaqEntry entry;
  final bool arabic;

  @override
  Widget build(BuildContext context) {
    final style = Theme.of(context).textTheme.bodyMedium;
    final children = <Widget>[];
    for (final b in entry.blocks) {
      final lines = b.lines(arabic);
      if (b.kind == 'p') {
        children.add(Text(lines.first, style: style));
      } else {
        for (var i = 0; i < lines.length; i++) {
          children.add(
            Padding(
              padding: const EdgeInsetsDirectional.only(start: 4, bottom: 4),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  SizedBox(
                    width: 22,
                    child: Text(
                      b.kind == 'steps' ? '${i + 1}.' : '•',
                      style: style,
                    ),
                  ),
                  Expanded(child: Text(lines[i], style: style)),
                ],
              ),
            ),
          );
        }
      }
      children.add(const SizedBox(height: 8));
    }
    if (entry.tutorial) {
      children.add(
        Align(
          alignment: AlignmentDirectional.centerStart,
          child: TextButton.icon(
            icon: const SpaceIcon(Icons.open_in_new, size: 18),
            label: Text(tt('Step-by-step tutorial')),
            onPressed: () => launchUrl(
              Uri.parse(faqTutorialUrl),
              mode: LaunchMode.externalApplication,
            ),
          ),
        ),
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: children,
    );
  }
}

class _FaqScreenState extends State<FaqScreen> {
  final search = TextEditingController();
  String? topic;
  List<FaqEntry> _entries = faqEntries;
  bool _reading = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      widget.refresh.load().then((entries) {
        // Once someone is reading or searching, leave the screen alone.
        // The refreshed copy will be ready next time they open the FAQ.
        if (!mounted ||
            _reading ||
            search.text.isNotEmpty ||
            topic != null ||
            identical(entries, _entries)) {
          return;
        }
        setState(() => _entries = entries);
      });
    });
  }

  @override
  void dispose() {
    search.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final ar = OneSpacePhrases.arabic;
    final q = search.text.trim().toLowerCase();
    final groups = <String, List<FaqEntry>>{};
    final topics = _entries.map((f) => f.topic(ar)).toSet();
    for (final f in _entries) {
      final text = '${f.q(ar)} ${f.a(ar)}'.toLowerCase();
      if (q.isNotEmpty && !text.contains(q)) continue;
      if (q.isEmpty &&
          topic != null &&
          topics.contains(topic) &&
          f.topic(ar) != topic) {
        continue;
      }
      groups.putIfAbsent(f.topic(ar), () => []).add(f);
    }
    return Scaffold(
      appBar: AppBar(title: Text(tt('Questions and answers'))),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
        children: [
          AccountOrbit(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  AccountSectionTitle(
                    ar ? 'كيف يمكننا مساعدتك؟' : 'How can we help?',
                  ),
                  TextField(
                    controller: search,
                    textInputAction: TextInputAction.search,
                    onChanged: (_) => setState(() => topic = null),
                    decoration: InputDecoration(
                      prefixIcon: const SpaceIcon(Icons.search),
                      labelText: tt('Search questions'),
                      suffixIcon: search.text.isEmpty
                          ? null
                          : IconButton(
                              tooltip: MaterialLocalizations.of(context)
                                  .clearButtonTooltip,
                              onPressed: () => setState(search.clear),
                              icon: const SpaceIcon(Icons.close_rounded),
                            ),
                    ),
                  ),
                ],
              ),
            ),
          ),
          if (q.isEmpty) ...[
            const SizedBox(height: 12),
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: [
                  ChoiceChip(
                    side: BorderSide.none,
                    backgroundColor: Colors.transparent,
                    shape: const StadiumBorder(),
                    label: Text(ar ? 'الكل' : 'All'),
                    selected: topic == null || !topics.contains(topic),
                    onSelected: (_) => setState(() => topic = null),
                  ),
                  for (final t in topics) ...[
                    const SizedBox(width: 8),
                    ChoiceChip(
                      side: BorderSide.none,
                      backgroundColor: Colors.transparent,
                      shape: const StadiumBorder(),
                      label: Text(t),
                      selected: topic == t,
                      onSelected: (on) => setState(() => topic = on ? t : null),
                    ),
                  ],
                ],
              ),
            ),
          ],
          const SizedBox(height: 12),
          if (groups.isEmpty)
            Padding(
              padding: const EdgeInsets.all(24),
              child: Text(
                tt('No answer matches. Ask us with Contact us.'),
                textAlign: TextAlign.center,
              ),
            ),
          for (final g in groups.entries) ...[
            AccountSectionTitle(g.key),
            AccountPanel(
              padding: EdgeInsets.zero,
              child: Column(
                children: [
                  for (final f in g.value)
                    ExpansionTile(
                      key: PageStorageKey(f.id),
                      onExpansionChanged: (_) => _reading = true,
                      title: Text(
                        f.q(ar),
                        style: Theme.of(context).textTheme.titleSmall?.copyWith(
                          height: 1.4,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      childrenPadding: const EdgeInsetsDirectional.fromSTEB(
                        16,
                        0,
                        16,
                        14,
                      ),
                      expandedCrossAxisAlignment: CrossAxisAlignment.start,
                      children: [FaqAnswer(entry: f, arabic: ar)],
                    ),
                ],
              ),
            ),
          ],
          const SizedBox(height: 16),
          OutlinedButton.icon(
            icon: const SpaceIcon(Icons.mail_outline),
            label: Text(tt('Still need help? Contact us')),
            onPressed: () => Navigator.of(context).push<void>(
              MaterialPageRoute<void>(
                builder: (_) => const SupportFormScreen(kind: 'contact'),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

// ---------------------------------------------------------- Contact / issue

class SupportFormScreen extends StatefulWidget {
  const SupportFormScreen({super.key, required this.kind});

  /// 'contact' (question, feedback, idea) or 'issue' (something is broken).
  final String kind;
  @override
  State<SupportFormScreen> createState() => _SupportFormScreenState();
}

class _SupportFormScreenState extends State<SupportFormScreen> {
  final subject = TextEditingController();
  final message = TextEditingController();
  final email = TextEditingController();
  late String kind = widget.kind;
  String topic = '';
  bool attachDetails = true;
  bool saving = false;

  /// R73: an optional screenshot (private; only you and support can see it).
  XFile? screenshot;
  Uint8List? screenshotBytes;
  String? error;

  bool get issue => kind == 'issue';

  /// R74: the form also works from the sign-in screen (no account needed).
  bool get signedOut => Supabase.instance.client.auth.currentUser == null;

  @override
  void initState() {
    super.initState();
    email.text = Supabase.instance.client.auth.currentUser?.email ?? '';
  }

  @override
  void dispose() {
    subject.dispose();
    message.dispose();
    email.dispose();
    super.dispose();
  }

  Future<void> _send() async {
    final mail = email.text.trim();
    if (signedOut && mail.isEmpty) {
      setState(() => error = tt('Enter your email so we can reply.'));
      return;
    }
    if (mail.isNotEmpty &&
        !RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch(mail)) {
      setState(() => error = tt('Enter a valid email address.'));
      return;
    }
    setState(() {
      saving = true;
      error = null;
    });
    try {
      final details = issue && attachDetails
          ? await collectDiagnostics(context)
          : null;
      String? shotPath;
      final shot = screenshot, bytes = screenshotBytes;
      if (issue && shot != null && bytes != null) {
        final db = Supabase.instance.client;
        final ext = shot.name.toLowerCase().endsWith('.png') ? 'png' : 'jpg';
        shotPath =
            '${db.auth.currentUser!.id}/${DateTime.now().millisecondsSinceEpoch}.$ext';
        await db.storage
            .from('onespace-support')
            .uploadBinary(
              shotPath,
              bytes,
              fileOptions: FileOptions(
                contentType: ext == 'png' ? 'image/png' : 'image/jpeg',
              ),
            );
      }
      final title = [
        if (topic.isNotEmpty) topic,
        subject.text.trim(),
      ].join(' · ');
      if (signedOut) {
        await Supabase.instance.client.rpc(
          'submit_public_support',
          params: {
            'p_kind': topic == 'I cannot sign in'
                ? 'account'
                : issue
                ? 'issue'
                : topic == 'Complaint'
                ? 'complaint'
                : 'contact',
            'p_subject': title.length > 160 ? title.substring(0, 160) : title,
            'p_message': message.text.trim(),
            'p_reply_email': mail,
            'p_app_version': AppInfo.version,
            'p_platform': AppInfo.platform,
            'p_locale': OneSpacePhrases.lang,
            'p_diagnostics': details == null
                ? null
                : (details.length > 4000
                      ? details.substring(0, 4000)
                      : details),
          },
        );
        if (!mounted) return;
        await showDialog<void>(
          context: context,
          builder: (ctx) => AlertDialog(
            scrollable: true,
            icon: const SpaceIcon(Icons.mark_email_read_outlined, size: 36),
            title: Text(tt('Thank you — we got it')),
            content: Text(
              tt('We will reply to {} as soon as we can.')
                  .replaceFirst('{}', mail),
            ),
            actions: [
              FilledButton(
                onPressed: () => Navigator.pop(ctx),
                child: Text(tt('Done')),
              ),
            ],
          ),
        );
        if (mounted) Navigator.of(context).pop(true);
        return;
      }
      await Supabase.instance.client.from('support_requests').insert({
        'kind': issue
            ? 'issue'
            : (topic == 'Idea'
                  ? 'idea'
                  : topic == 'Complaint'
                  ? 'complaint'
                  : 'contact'),
        'subject': title.length > 160 ? title.substring(0, 160) : title,
        'message': message.text.trim(),
        'reply_email': mail.isEmpty ? null : mail,
        'app_version': AppInfo.version,
        'platform': AppInfo.platform,
        'locale': OneSpacePhrases.lang,
        'diagnostics': details == null
            ? null
            : (details.length > 8000 ? details.substring(0, 8000) : details),
        'screenshot_path': ?shotPath,
      });
      if (!mounted) return;
      await showDialog<void>(
        context: context,
        builder: (ctx) => AlertDialog(
          scrollable: true,
          icon: const SpaceIcon(Icons.mark_email_read_outlined, size: 36),
          title: Text(tt('Thank you — we got it')),
          content: Text(
            tt(
              issue
                  ? 'We will look into it and reply by email. You can see what you sent under Your messages.'
                  : 'We read every message and will reply by email. You can see what you sent under Your messages.',
            ),
          ),
          actions: [
            FilledButton(
              onPressed: () => Navigator.pop(ctx),
              child: Text(tt('Done')),
            ),
          ],
        ),
      );
      if (mounted) Navigator.of(context).pop(true);
    } on PostgrestException catch (e) {
      if (mounted) {
        setState(
          () => error = e.message.contains('Too many')
              ? tt('Too many messages. Please try again later.')
              : e.message.contains('several messages')
              ? tt(
                  'You have sent several messages today. Please try again tomorrow.',
                )
              : tt('Could not send. Check your connection and try again.'),
        );
      }
    } catch (_) {
      if (mounted) {
        setState(
          () => error = tt(
            'Could not send. Check your connection and try again.',
          ),
        );
      }
    } finally {
      if (mounted) setState(() => saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final topics = issue
        ? const {
            'Crash or freeze': 'Crash or freeze',
            'Something looks wrong': 'Something looks wrong',
            'Notifications': 'Notifications',
            'Sign-in or partner': 'Sign-in or partner',
            'Photos or files': 'Photos or files',
            'Other': 'Other',
          }
        : const {
            'Question': 'Question',
            'Feedback': 'Feedback',
            'Idea': 'Idea',
            'Complaint': 'Complaint',
            'Account or privacy': 'Account or privacy',
            'Other': 'Other',
          };
    final shown = signedOut
        ? {'I cannot sign in': 'I cannot sign in', ...topics}
        : topics;
    return EditorScaffold(
      requiresSubscription: false,
      illustration: Icons.mail_outline,
      title: issue ? 'Report a technical issue' : 'Contact us',
      isNew: true,
      saving: saving,
      saveLabel: 'Send',
      listenTo: [subject, message, email],
      isChanged: () =>
          subject.text.trim().isNotEmpty || message.text.trim().isNotEmpty,
      isComplete: () =>
          subject.text.trim().isNotEmpty &&
          message.text.trim().isNotEmpty &&
          (!signedOut || email.text.trim().isNotEmpty),
      missingHint: 'Fill in the fields marked *',
      onSave: _send,
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
        children: [
          LeadField(
            controller: subject,
            label: tt(issue ? 'Short summary *' : 'Subject *'),
            hint: tt(
              issue
                  ? 'The calendar does not open'
                  : 'How do I invite my partner?',
            ),
            maxLength: 120,
            next: true,
          ),
          const SizedBox(height: 12),
          ChoicePickerField<String>(
            label: issue ? 'What kind of problem?' : 'What is it about?',
            options: shown,
            selected: topic.isEmpty ? null : topic,
            icon: Icons.sell_outlined,
            noneLabel: tt('Choose'),
            onSelected: (v) => setState(() => topic = v ?? ''),
          ),
          const SizedBox(height: 6),
          TextField(
            controller: message,
            maxLength: 4000,
            minLines: 5,
            maxLines: 12,
            textCapitalization: TextCapitalization.sentences,
            decoration: InputDecoration(
              labelText: tt(issue ? 'What happened? *' : 'Your message *'),
              hintText: tt(
                issue
                    ? 'What you tapped, what you expected and what you saw instead.'
                    : 'Write as much as you like.',
              ),
              alignLabelWithHint: true,
              hintMaxLines: 4,
            ),
          ),
          const SizedBox(height: 8),
          TextField(
            controller: email,
            keyboardType: TextInputType.emailAddress,
            decoration: InputDecoration(
              labelText: tt(signedOut ? 'Your email *' : 'Reply to (email)'),
              helperText: tt('We only use it to answer you.'),
              helperMaxLines: 3,
              prefixIcon: const SpaceIcon(Icons.alternate_email),
            ),
          ),
          const SizedBox(height: 10),
          Text(
            tt(
              issue
                  ? 'Tell us what happened and we will fix it. Your notes, photos and messages are never included.'
                  : 'Questions, feedback or ideas — we read everything and reply by email.',
            ),
            style: Theme.of(context).textTheme.bodySmall,
          ),
          if (issue) ...[
            const SizedBox(height: 12),
            OptionChip(
              label: 'Include technical details',
              value: attachDetails,
              icon: Icons.memory,
              help: 'App version, phone type, language and loading times. No content or names.',
              onChanged: (v) => setState(() => attachDetails = v),
            ),
            const SizedBox(height: 10),
            if (signedOut)
              const SizedBox.shrink()
            else if (screenshotBytes == null)
              OutlinedButton.icon(
                icon: const SpaceIcon(Icons.add_photo_alternate_outlined),
                label: Text(tt('Add a screenshot')),
                onPressed: saving
                    ? null
                    : () async {
                        final picked = await ImagePicker().pickImage(
                          source: ImageSource.gallery,
                          imageQuality: 85,
                          maxWidth: 2000,
                          maxHeight: 2000,
                        );
                        if (picked == null) return;
                        final bytes = await picked.readAsBytes();
                        if (bytes.length > 6 * 1024 * 1024) {
                          if (mounted) {
                            setState(
                              () => error = tt(
                                'That picture is too large (6 MB at most).',
                              ),
                            );
                          }
                          return;
                        }
                        if (mounted) {
                          setState(() {
                            screenshot = picked;
                            screenshotBytes = bytes;
                          });
                        }
                      },
              )
            else
              Card(
                elevation: 0,
                child: ListTile(
                  leading: ClipRRect(
                    borderRadius: BorderRadius.circular(6),
                    child: Image.memory(
                      screenshotBytes!,
                      width: 48,
                      height: 48,
                      fit: BoxFit.cover,
                    ),
                  ),
                  title: Text(tt('Screenshot attached')),
                  subtitle: Text(
                    tt('Only you and the support team can see it.'),
                  ),
                  trailing: IconButton(
                    tooltip: tt('Remove'),
                    icon: const SpaceIcon(Icons.close),
                    onPressed: () => setState(() {
                      screenshot = null;
                      screenshotBytes = null;
                    }),
                  ),
                ),
              ),
          ],
          if (error != null)
            Padding(
              padding: const EdgeInsets.only(top: 12),
              child: AccountNotice(error!, error: true),
            ),
        ],
      ),
    );
  }
}

// ------------------------------------------------------------ Your messages

class MySupportRequestsScreen extends StatefulWidget {
  const MySupportRequestsScreen({super.key});
  @override
  State<MySupportRequestsScreen> createState() =>
      _MySupportRequestsScreenState();
}

class _MySupportRequestsScreenState extends State<MySupportRequestsScreen> {
  List<Map<String, dynamic>>? rows;
  bool failed = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final db = Supabase.instance.client;
    try {
      List<dynamic> r;
      try {
        r = await db
            .from('support_requests')
            .select(
              'kind,subject,message,status,outcome,support_reply,support_reply_at,created_at',
            )
            .order('created_at', ascending: false)
            .limit(50);
      } on PostgrestException {
        // A backend without replies yet (before 0323): show what it has.
        r = await db
            .from('support_requests')
            .select('kind,subject,message,status,created_at')
            .order('created_at', ascending: false)
            .limit(50);
      }
      if (mounted) {
        setState(() {
          rows = List<Map<String, dynamic>>.from(r);
          failed = false;
        });
      }
    } catch (_) {
      if (mounted) setState(() => failed = true);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(tt('Your messages'))),
      body: RefreshIndicator(
        onRefresh: _load,
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.all(16),
          children: [
            if (failed)
              AccountNotice(
                tt('Could not load your messages. Pull down to retry.'),
                error: true,
              )
            else if (rows == null)
              const Center(
                child: Padding(
                  padding: EdgeInsets.all(24),
                  child: CircularProgressIndicator(),
                ),
              )
            else if (rows!.isEmpty)
              AccountCover(
                title: tt('You have not sent anything yet.'),
                emblem: const AccountGlyph(
                  Icons.forum_outlined,
                  inverted: true,
                ),
              )
            else ...[
              AccountNotice(
                tt(
                  'Replies from OneSpace support appear here. Pull down to refresh.',
                ),
                icon: Icons.forum_outlined,
              ),
              const SizedBox(height: 8),
              for (final r in rows!) ...[
                SupportRequestCard(row: r),
                const SizedBox(height: 11),
              ],
            ],
          ],
        ),
      ),
    );
  }
}

/// UAT 26 Nov 2026 (D105): one sent message with its status, outcome and the
/// reply support wrote for this person. Never shows support's internal note.
class SupportRequestCard extends StatelessWidget {
  const SupportRequestCard({super.key, required this.row});
  final Map<String, dynamic> row;

  static String kindLabel(String? kind) => switch (kind) {
    'issue' => 'Technical issue',
    'idea' => 'Idea',
    'complaint' => 'Complaint',
    'account' => 'Sign-in help',
    _ => 'Message',
  };
  static String statusLabel(String? status) => switch (status) {
    'in_progress' => 'We are working on it',
    'answered' => 'Answered',
    'closed' => 'Closed',
    _ => 'Received',
  };
  static String? outcomeLabel(String? outcome) => switch (outcome) {
    'solved' => 'Solved',
    'not_a_bug' => 'Working as intended',
    'feature_request' => 'Added to our list of ideas',
    'duplicate' => 'Already reported',
    'no_reply' => 'Closed without a reply from you',
    'other' => 'Closed',
    _ => null,
  };

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final loc = MaterialLocalizations.of(context);
    String date(Object? v) {
      final d = DateTime.tryParse(v?.toString() ?? '');
      return d == null ? '' : loc.formatMediumDate(d.toLocal());
    }

    final reply = row['support_reply']?.toString().trim() ?? '';
    final outcome = outcomeLabel(row['outcome']?.toString());
    final closed = row['status'] == 'closed';
    return AccountPanel(
      padding: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                AccountGlyph(
                  row['kind'] == 'issue'
                      ? Icons.bug_report_outlined
                      : Icons.mail_outline,
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        '${tt(kindLabel(row['kind']?.toString()))} · ${date(row['created_at'])}',
                        style: theme.textTheme.bodySmall,
                      ),
                      const SizedBox(height: 3),
                      Text(
                        tt(statusLabel(row['status']?.toString())),
                        style: theme.textTheme.labelLarge?.copyWith(
                          color: closed
                              ? theme.colorScheme.onSurfaceVariant
                              : theme.colorScheme.primary,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 6),
            Text(
              tt(row['subject']?.toString() ?? ''),
              style: theme.textTheme.titleSmall,
            ),
            const SizedBox(height: 4),
            Text(
              row['message']?.toString() ?? '',
              maxLines: 4,
              overflow: TextOverflow.ellipsis,
            ),
            if (outcome != null) ...[
              const SizedBox(height: 10),
              Row(
                children: [
                  SpaceIcon(
                    Icons.check_circle_outline,
                    size: 18,
                    color: theme.colorScheme.primary,
                  ),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      '${tt('Outcome')}: ${tt(outcome)}',
                      style: theme.textTheme.bodyMedium,
                    ),
                  ),
                ],
              ),
            ],
            if (reply.isNotEmpty) ...[
              const SizedBox(height: 10),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: theme.colorScheme.primaryContainer.withValues(
                    alpha: 0.5,
                  ),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '${tt('Reply from OneSpace support')}${row['support_reply_at'] == null ? '' : ' · ${date(row['support_reply_at'])}'}',
                      style: theme.textTheme.labelMedium,
                    ),
                    const SizedBox(height: 4),
                    SelectableText(reply),
                  ],
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

// ------------------------------------------------------------ About & privacy

/// R64: plain-language privacy summary (also needed for the app stores).
class AboutPrivacyScreen extends StatelessWidget {
  const AboutPrivacyScreen({super.key});

  static const _en = <(String, String)>[
    (
      'What OneSpace is',
      'Your own private space for everyday life, on your own or as a couple. It gathers what you save in different apps in one place. If you invite a partner, what you mark "Shared" is visible to both of you.',
    ),
    (
      'What we store',
      'Your account (name, email, language, time zone), and what you create: notes, lists, reminders, events, trips, occasions, memories, photos, letters, check-ins and gestures. Items marked "Only me" are visible only to you.',
    ),
    (
      'Free access and subscription data',
      'We use your account ID, sign-up date, verified Founder status, access dates and any linked partnership to determine who can create new items. A linked partner may see that you cover their access and when it ends. This does not reveal your private items or payment details.\n\nIf you subscribe, Google Play or the App Store handles payment. We exchange purchase identifiers and subscription status with the store to verify and restore access, track renewals and resolve billing issues. We keep access records with your account. We never receive your full card number. The store keeps its own transaction records under its privacy policy.',
    ),
    (
      'Usage statistics and notifications',
      'With “Share usage statistics” on, we record which screens you open, time in the app and notification taps. We link the platform, app version, build, a random installation ID and the last report time to your account for up to 180 days from the latest report or until account deletion. This helps us monitor versions and send relevant updates if News and ideas is on. These reports exclude your content. Turn this off on this device under Me → Your data and account.\n\nNews and ideas from OneSpace (ideas for using the app, holiday wishes, tips and offers) start on for Android and off for iPhone. To choose which to send and when, we use the time you last opened the app, your time zone, sleep hours, language, holiday countries and whether you share a space, never your content. We store your choice and a record of the automatic messages sent with your account. Turn them on or off under Me → Your data and account without changing reminders. Push alerts also require permission on your phone.',
    ),
    (
      'What we never do',
      'We do not sell data, show ads, track your location or phone activity, or read your content to profile you. Voice commands are handled by your phone\'s speech service and are not stored.',
    ),
    (
      'Where it is kept',
      'In our database and file storage (Supabase), protected by access rules checked for every item, so only you, and the partner you invite, can reach your items. The live app is hosted in the European Union (Frankfurt); test versions may use servers in South Korea. Push notifications go through Firebase Cloud Messaging.',
    ),
    (
      'If you separate',
      'If either of you leaves the shared space, removes the other or deletes it, everything shared in it is permanently deleted for both of you and cannot be restored. Each person keeps their own "Only me" items.',
    ),
    (
      'Removed items',
      'When you remove something, you can restore it for 30 days; a shared item can be restored by either of you. After 30 days it is deleted for good, with its photos, files and change history. Older versions of an item are kept for one year, and the latest 5 versions of every item are always kept. A short note that an item was changed or removed (never its content) stays in the change log for up to one year. Our hosting provider\'s daily database backups can still hold a deleted item for up to 7 days; after that it is gone.',
    ),
    (
      'Your choices',
      'Download a copy of your account information at any time, and delete your account from Me → Your data and account. Nothing is deleted for 7 days and you can cancel in that time. After that your account and your "Only me" items are deleted, together with what you share with your current partner; your partner keeps their own "Only me" items.',
    ),
    (
      'Help and support',
      'Messages you send from Contact us or Report a technical issue are kept so we can answer you. Technical details are only attached when you allow it. If the app hits an error, the error message (never your content) is sent to us automatically so we can fix it.',
    ),
  ];
  static const _ar = <(String, String)>[
    (
      'ما هو OneSpace',
      'مساحتك الخاصة لحياتك اليومية، بمفردك أو مع شريكك. يجمع ما تحفظه في تطبيقات مختلفة في مكان واحد. وإذا دعوت شريكًا، فما تجعله «مشتركًا» يراه كلاكما.',
    ),
    (
      'ما الذي نحفظه',
      'حسابك (الاسم والبريد واللغة والمنطقة الزمنية)، وما تنشئه: الملاحظات والقوائم والتذكيرات والمواعيد والرحلات والمناسبات والذكريات والصور والرسائل والتواصل اليومي واللفتات. العناصر المعلّمة «أنا فقط» تظهر لك وحدك.',
    ),
    (
      'بيانات الاستخدام المجاني والاشتراك',
      'نستخدم معرّف حسابك وتاريخ إنشائه وحالة عضويتك التأسيسية المؤكدة وتواريخ السماح بالاستخدام وارتباطك بشريك لتحديد من يحق له إنشاء عناصر جديدة. قد يعرف شريكك المرتبط بحسابك أنك توفر له الاشتراك ومتى تنتهي استفادته منه، دون الاطلاع على عناصرك الخاصة أو بيانات الدفع.\n\nإذا اشتركت، يتولى Google Play أو App Store معالجة الدفع. نتبادل مع المتجر معرّفات الشراء وحالة الاشتراك للتحقق من حق الاستخدام واستعادته ومتابعة التجديد وحل مشكلات الفوترة. نحتفظ بسجلات الاشتراك مع حسابك. لا نتلقى رقم بطاقتك الكامل. يحتفظ المتجر بسجلات المعاملات وفق سياسة الخصوصية الخاصة به.',
    ),
    (
      'إحصاءات الاستخدام والإشعارات',
      'عند تفعيل «مشاركة إحصاءات الاستخدام»، نسجّل الشاشات التي تفتحها والوقت الذي تقضيه في التطبيق ونقراتك على الإشعارات. ونربط بحسابك نوع النظام وإصدار التطبيق ورقم البناء ومعرّفًا عشوائيًا للتثبيت ووقت آخر تقرير لمدة تصل إلى 180 يومًا من آخر تقرير أو حتى حذف الحساب. تساعدنا هذه البيانات على متابعة الإصدارات وإرسال أخبار تناسب إصدارك إذا كان خيار «أخبار وأفكار» مفعّلًا. لا تشمل هذه التقارير محتواك. يمكنك إيقاف المشاركة على هذا الجهاز من «أنا» ← «بياناتك وحسابك».\n\nتبدأ «أخبار وأفكار» من OneSpace (أفكار لاستخدام التطبيق وتهانٍ بالمناسبات ونصائح وعروض) مفعّلة على Android ومتوقفة على iPhone. لاختيار ما نرسله وموعده، نستخدم وقت آخر فتح للتطبيق ومنطقتك الزمنية وساعات نومك ولغتك ودول العطلات التي اخترتها وما إذا كانت لديك مساحة مشتركة، ولا نستخدم محتواك أبدًا. نحفظ اختيارك وسجلًا بالرسائل التلقائية المرسلة في حسابك. يمكنك تفعيلها أو إيقافها من «أنا» ← «بياناتك وحسابك» دون التأثير على التذكيرات. وتتطلب إشعارات الهاتف أيضًا إذنك على الجهاز.',
    ),
    (
      'ما لا نفعله أبدًا',
      'لا نبيع البيانات ولا نعرض إعلانات ولا نتتبع موقعك أو نشاط هاتفك ولا نقرأ محتواك لبناء ملف عنك. الأوامر الصوتية تعالجها خدمة الكلام في هاتفك ولا تُحفظ.',
    ),
    (
      'أين تُحفظ',
      'في قاعدة بياناتنا وتخزين الملفات (Supabase)، بحماية قواعد وصول تُفحص لكل عنصر، فلا يصل إلى عناصرك سواك وسوى الشريك الذي تدعوه. النسخة الرسمية مستضافة في الاتحاد الأوروبي (فرانكفورت)، وقد تستخدم النسخ التجريبية خوادم في كوريا الجنوبية. تمر الإشعارات عبر Firebase Cloud Messaging.',
    ),
    (
      'إذا انفصلتما',
      'إذا غادر أحدكما المساحة المشتركة أو أزال الآخر أو حذفها، يُحذف كل ما شاركتماه فيها نهائيًا لكليكما ولا يمكن استعادته. ويحتفظ كل منكما بعناصره «أنا فقط».',
    ),
    (
      'العناصر المحذوفة',
      'عندما تحذف شيئًا يمكنك استعادته خلال 30 يومًا، ويمكن لأيٍّ منكما استعادة العنصر المشترك. بعد 30 يومًا يُحذف نهائيًا مع صوره وملفاته وسجل تغييراته. تُحفظ النسخ الأقدم من العنصر لمدة سنة، وتُحفظ دائمًا آخر 5 نسخ من كل عنصر. وتبقى في سجل التغييرات ملاحظة قصيرة بأن العنصر عُدّل أو حُذف (دون محتواه) لمدة تصل إلى سنة. وقد تبقى نسخة من العنصر المحذوف في النسخ الاحتياطية اليومية لقاعدة البيانات لدى مزوّد الاستضافة لمدة تصل إلى 7 أيام، ثم تختفي.',
    ),
    (
      'خياراتك',
      'نزّل نسخة من معلومات حسابك في أي وقت، واحذف حسابك من «أنا» ← «بياناتك وحسابك». لا يُحذف شيء لمدة 7 أيام ويمكنك الإلغاء خلالها. بعد ذلك يُحذف حسابك وعناصرك «أنا فقط»، ومعها ما تشاركه مع شريكك الحالي؛ ويحتفظ شريكك بعناصره «أنا فقط».',
    ),
    (
      'المساعدة والدعم',
      'نحتفظ بالرسائل التي ترسلها عبر «تواصل معنا» أو «الإبلاغ عن مشكلة تقنية» لنرد عليك. لا تُرفق التفاصيل التقنية إلا بإذنك. وإذا واجه التطبيق خطأً تصلنا رسالة الخطأ تلقائيًا (دون أي من محتواك) لنصلحه.',
    ),
  ];

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final items = OneSpacePhrases.arabic ? _ar : _en;
    return Scaffold(
      appBar: AppBar(title: Text(tt('About and privacy'))),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 32),
        children: [
          AccountCover(
            title: 'OneSpace',
            brand: true,
            detail: "${tr(context, 'tagline')} · ${AppInfo.version}",
          ),
          const SizedBox(height: 16),
          for (final (title, body) in items)
            Material(
              type: MaterialType.transparency,
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  vertical: 12,
                  horizontal: 3,
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: theme.textTheme.titleLarge?.copyWith(
                        fontFamily: OneSpacePhrases.arabic ? null : 'Editorial',
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      body,
                      style: theme.textTheme.bodyLarge?.copyWith(height: 1.55),
                    ),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }
}
