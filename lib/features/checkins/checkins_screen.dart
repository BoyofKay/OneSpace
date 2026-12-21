import 'package:onespace/theme/space_design.dart';
import 'package:onespace/theme/space_icon.dart';

import '../connect/paper_sky.dart';

import 'package:onespace/features/connect/connect_surfaces.dart';

import '../../core/form_kit.dart';
import '../../core/item_menu.dart';
import '../../core/record_list_top_actions.dart';
import '../../core/editor_scaffold.dart';

import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../core/current_space_cache.dart';
import '../../core/scoped_stream.dart';
import '../../core/app_env.dart';
import '../../l10n/onespace_strings.dart';
import '../sharing/private_share_button.dart';
import '../sharing/share_grant_watcher.dart';
import '../connection/connection_rules.dart';
import 'checkin_request_rules.dart';
import 'checkin_acknowledgement_rules.dart';

import 'package:onespace/l10n/phrases.dart';
import 'package:onespace/core/space_members_cache.dart';
import 'package:onespace/core/storage_scopes_cache.dart';

/// Each person may make one personal check-in per local calendar date. The
/// partner can view shared entries, but only the author can edit their entry.
class CheckinsScreen extends StatefulWidget {
  const CheckinsScreen({
    super.key,
    this.initialRequestId,
    this.journal = false,
  });
  final bool journal;
  final String? initialRequestId;
  @override
  State<CheckinsScreen> createState() => _CheckinsScreenState();
}

class _CheckinsScreenState extends State<CheckinsScreen> {
  bool get _isJournal => widget.journal || (_personalReady && _space == null);
  int? _filterMood;
  String? _viewRequest;
  String? _partnerName;
  final _client = Supabase.instance.client;
  String? _space;
  bool _personalReady = false;
  Stream<List<Map<String, dynamic>>>? _stream;
  Stream<List<Map<String, dynamic>>>? _requests;
  String? _error;
  bool _loading = true;
  StreamSubscription<List<Map<String, dynamic>>>? _grants, _ackSubscription;
  List<Map<String, dynamic>> _ackRows = [];
  String? _ackWatchedSpace;
  bool _ackBusy = false;
  String _filter = 'all', _requestFilter = 'all';
  String _journalSearch = '', _conversationSearch = '';
  bool _openedInitialRequest = false;
  Timer? _requestClock;

  @override
  void initState() {
    super.initState();
    _load();
    // Recalculate expiry while the screen stays open, without polling the
    // backend or resending an existing request.
    _requestClock = Timer.periodic(const Duration(minutes: 1), (_) {
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    _requestClock?.cancel();

    _grants?.cancel();
    _ackSubscription?.cancel();
    super.dispose();
  }

  void _watchAcks(String spaceId) {
    if (_ackWatchedSpace == spaceId) return;
    _ackSubscription?.cancel();
    _ackWatchedSpace = spaceId;
    // One RLS-scoped realtime stream for the whole history, not one
    // subscription per expanded card. No extra notification transport.
    _ackSubscription = _client
        .from('partner_checkin_acknowledgements')
        .stream(primaryKey: ['request_id'])
        .order('updated_at', ascending: false)
        .limit(500)
        .listen(
          (rows) {
            if (mounted && _space == spaceId) {
              setState(() => _ackRows = List<Map<String, dynamic>>.from(rows));
            }
          },
          onError: (Object error, StackTrace stack) {
            // Reply history remains readable even if this optional stream fails.
          },
        );
  }

  void _watchGrants(String id) {
    _grants?.cancel();
    _grants = watchObjectShares(
      client: _client,
      spaceId: id,
      objectType: 'checkin',
      onChanged: () {
        if (!mounted || _space != id) return;
        setState(() {
          _stream = OneSpaceEnv.usesLegacyBackend
              ? _client
                    .from('daily_checkins')
                    .stream(primaryKey: ['id'])
                    .eq('space_id', id)
                    .order('checkin_date', ascending: false)
              : _scopedCheckins();
          _requests = _client
              .from('partner_checkin_requests')
              .stream(primaryKey: ['id'])
              .eq('space_id', id)
              .order('requested_at', ascending: false);
        });
      },
    );
  }

  Future<void> _openInitialRequest() async {
    final requestId = widget.initialRequestId;
    if (_openedInitialRequest || requestId == null || _space == null) return;
    _openedInitialRequest = true;
    try {
      final rows = await _client
          .from('partner_checkin_requests')
          .select(
            'id,space_id,sender_id,recipient_id,note,requested_at,responded_at,expires_at',
          )
          .eq('id', requestId)
          .eq('space_id', _space!)
          .limit(1);
      if (!mounted || rows.isEmpty) return;
      final row = rows.first;
      if (CheckinRequestRules.canRespond(
        row,
        _client.auth.currentUser?.id,
        DateTime.now(),
      )) {
        await _respond(row);
      }
    } catch (_) {
      // The check-in log remains available if the request has been removed
      // or cannot be opened; do not trap the user in an error dialog.
    }
  }

  String? _memberSpaceId;

  /// D147: only this couple's and this person's check-ins, not every change.
  Stream<List<Map<String, dynamic>>> _scopedCheckins() => scopedTableStream(
    _client,
    'daily_checkins',
    memberSpaceId: _memberSpaceId,
    privateSpaceId: _client.auth.currentUser?.id,
    orderBy: 'checkin_date',
  );

  Future<void> _load() async {
    if (mounted) {
      setState(() {
        _loading = true;
        _error = null;
        _stream = null;
        _requests = null;
        _space = null;
        _personalReady = false;
        _ackRows = [];
      });
    }
    try {
      var id = await CurrentSpaceCache.instance.get();
      var personal = false;
      if (!OneSpaceEnv.usesLegacyBackend) {
        final scopes = await StorageScopesCache.get(_client);
        if (scopes is! Map ||
            scopes['private_space_id']?.toString() !=
                _client.auth.currentUser?.id) {
          throw StateError('Personal feelings scope unavailable');
        }
        id = scopes['shared_space_id']?.toString();
        _memberSpaceId = scopes['legacy_space_id']?.toString();
        personal = true;
      }
      if (!mounted) return;
      setState(() {
        _space = id;
        _personalReady = personal;
        _stream = id == null && !personal
            ? null
            : (OneSpaceEnv.usesLegacyBackend
                  ? _client
                        .from('daily_checkins')
                        .stream(primaryKey: ['id'])
                        .eq('space_id', id!)
                        .order('checkin_date', ascending: false)
                  : _scopedCheckins());
        _loading = false;
        _requests = id == null
            ? null
            : _client
                  .from('partner_checkin_requests')
                  .stream(primaryKey: ['id'])
                  .eq('space_id', id)
                  .order('requested_at', ascending: false);
      });
      if (id != null) {
        unawaited(_loadPartnerName(id));
        _watchGrants(id);
        _watchAcks(id);
        unawaited(_openInitialRequest());
      } else {
        _grants?.cancel();
        _grants = null;
        _ackSubscription?.cancel();
        _ackSubscription = null;
        _ackWatchedSpace = null;
        if (mounted) setState(() => _ackRows = []);
      }
    } catch (_) {
      if (mounted) setState(() => _error = tr(context, 'loadFailed'));
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _edit([Map<String, dynamic>? record]) async {
    final id = _space;
    if (id == null && !_personalReady) return;
    await Navigator.of(context).push<void>(
      MaterialPageRoute<void>(
        builder: (_) => CheckinEditor(spaceId: id ?? '', existing: record),
      ),
    );
  }

  String _dateTime(Object? raw) {
    final date = DateTime.tryParse(raw?.toString() ?? '')?.toLocal();
    if (date == null) return 'Date unavailable';
    return MaterialLocalizations.of(context).formatMediumDate(date) +
        ' · ' +
        MaterialLocalizations.of(context)
            .formatTimeOfDay(TimeOfDay.fromDateTime(date));
  }

  Future<void> _loadPartnerName(String space) async {
    try {
      final me = _client.auth.currentUser?.id;
      final rows = await SpaceMembersCache.of(_client, space);
      final peer = rows
          .where((r) => r['user_id'] != me)
          .firstOrNull?['user_id'];
      if (peer == null) return;
      final p = await _client
          .from('profiles')
          .select('display_name')
          .eq('id', peer)
          .maybeSingle();
      final mine = me == null
          ? null
          : await _client
                .from('profiles')
                .select('partner_label')
                .eq('id', me)
                .maybeSingle();
      final label = mine?['partner_label']?.toString().trim() ?? '';
      final first = (p?['display_name']?.toString().trim() ?? '')
          .split(RegExp(r'\s+'))
          .first;
      if (mounted) {
        setState(
          () => _partnerName = label.isNotEmpty
              ? label
              : first.isNotEmpty
              ? first
              : null,
        );
      }
    } catch (_) {}
  }

  static const _moodWords = ['Very low', 'Low', 'Okay', 'Good', 'Great'];
  Color _moodColor(int mood) {
    final c = Theme.of(context).colorScheme;
    return mood <= 2
        ? c.error
        : mood == 3
        ? c.tertiary
        : c.primary;
  }

  Future<void> _askPartner() async {
    final space = _space, me = _client.auth.currentUser?.id;
    if (space == null || me == null) return;
    try {
      final people = await SpaceMembersCache.of(_client, space);
      final peer = people.where((p) => p['user_id'] != me).firstOrNull;
      if (!mounted) return;
      if (peer == null) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              tt('Connect your partner before sending a check-in.'),
            ),
          ),
        );
        return;
      }
      // R55: a page with Cancel/Send at the bottom, not a pop-up.
      final note = await Navigator.of(context).push<String>(
        MaterialPageRoute(
          builder: (_) => CheckinRequestPage(partnerName: _partnerName),
        ),
      );
      {
        if (note == null || !mounted) return;
        await _client.from('partner_checkin_requests').insert({
          'space_id': space,
          'sender_id': me,
          'recipient_id': peer['user_id'],
          'note': note.trim(),
        });
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text(tt('Your check-in was sent.'))),
          );
        }
      }
    } on PostgrestException catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(tt('Check-in could not be sent: ') + e.message),
          ),
        );
      }
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(tt('Could not send check-in. Please retry.'))),
        );
      }
    }
  }

  Future<void> _acknowledge(Map<String, dynamic> request, String kind) async {
    final me = _client.auth.currentUser?.id;
    if (_ackBusy ||
        !CheckinAcknowledgementRules.canAcknowledge(request, me) ||
        !CheckinAcknowledgementRules.labels.containsKey(kind)) {
      return;
    }
    final requestId = request['id'].toString();
    final existing = CheckinAcknowledgementRules.forRequest(
      _ackRows,
      request['id'],
    );
    if (existing?['kind'] == kind) return;
    setState(() => _ackBusy = true);
    try {
      if (existing != null) {
        await _client
            .from('partner_checkin_acknowledgements')
            .update({'kind': kind})
            .eq('request_id', requestId);
      } else {
        try {
          await _client.from('partner_checkin_acknowledgements').insert({
            'request_id': requestId,
            'kind': kind,
          });
        } on PostgrestException catch (e) {
          if (e.code != '23505') rethrow;
          await _client
              .from('partner_checkin_acknowledgements')
              .update({'kind': kind})
              .eq('request_id', requestId);
        }
      }
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(tt('Could not save your acknowledgment. Try again.')),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _ackBusy = false);
    }
  }

  Future<void> _respond(Map<String, dynamic> request) async {
    await Navigator.of(context).push<void>(
      MaterialPageRoute<void>(
        builder: (_) => PartnerCheckinReplyScreen(request: request),
      ),
    );
  }

  IconData _ackIcon(String kind, bool on) => switch (kind) {
    'heart' => on ? Icons.favorite : Icons.favorite_border,
    'hug' => on ? Icons.volunteer_activism : Icons.volunteer_activism_outlined,
    _ => on ? Icons.thumb_up : Icons.thumb_up_outlined,
  };

  Widget _detail(String label, String value) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 7),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(tt(label), style: Theme.of(context).textTheme.labelMedium),
        const SizedBox(height: 5),
        SelectableText(value, style: Theme.of(context).textTheme.bodyMedium),
      ],
    ),
  );

  Widget _requestHistory() {
    if (_space == null) {
      return Padding(
        padding: const EdgeInsets.all(20),
        child: Text(
          tt(
            'Connect with a partner to exchange daily check-ins. '
            'Your personal feelings journal is available anytime.',
          ),
        ),
      );
    }
    final me = _client.auth.currentUser?.id;
    return StreamBuilder<List<Map<String, dynamic>>>(
      stream: _requests,
      builder: (ctx, snapshot) {
        if (snapshot.hasError) {
          return Text(
            tt('Could not load partner check-ins. Pull down to retry.'),
          );
        }
        if (!snapshot.hasData) {
          return const Center(child: CircularProgressIndicator());
        }
        final rows = snapshot.data!;
        if (_viewRequest != null) {
          final entry = rows
              .where((e) => e['id'].toString() == _viewRequest)
              .firstOrNull;
          if (entry == null) return Center(child: Text(tt('Not found')));
          return _checkinDetail(entry, me, DateTime.now());
        }
        if (rows.isEmpty) {
          return ConnectCover(
            title: tt('No conversations yet. Check on each other anytime.'),
            icon: Icons.forum_outlined,
            accent: rose,
          );
        }
        final now = DateTime.now();
        final term = _conversationSearch.trim().toLowerCase();
        final visible =
            CheckinRequestRules.filter(rows, _requestFilter, me, now)
                .where(
                  (row) =>
                      term.isEmpty ||
                      [
                            row['note'],
                            row['response_message'],
                            row['response_topic'],
                            row['requested_at'],
                            row['response_mood'],
                          ]
                          .map((x) => x?.toString().toLowerCase() ?? '')
                          .join(' ')
                          .contains(term),
                )
                .take(60);
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            ConnectTabs(
              value: _requestFilter,
              options: {
                'all': tt('All'),
                'to_answer': tt('To answer'),
                'waiting': tt('Sent'),
                'history': tt('Past'),
              },
              onChange: (v) => setState(() => _requestFilter = v),
            ),
            const SizedBox(height: 14),
            TextFormField(
              initialValue: _conversationSearch,
              onChanged: (value) => setState(() => _conversationSearch = value),
              decoration: InputDecoration(
                prefixIcon: SpaceIcon(Icons.search),
                hintText: connectText(
                  'Search conversations',
                  'البحث في المحادثات',
                ),
              ),
            ),
            const SizedBox(height: 7),
            if (visible.isEmpty)
              Padding(
                padding: EdgeInsets.symmetric(vertical: 16),
                child: Text(
                  tt('Nothing in this part of your check-in history.'),
                ),
              )
            else
              for (final item in visible)
                Card(
                  color: CheckinRequestRules.canRespond(item, me, now)
                      ? SpaceDesign.of(context).tint('rose')
                      : SpaceDesign.of(context).soft,
                  margin: const EdgeInsets.only(bottom: 14),
                  key: ValueKey('request-${item['id']}'),
                  elevation: 0,
                  clipBehavior: Clip.antiAlias,
                  child: ListTile(
                    onTap: () {
                      FocusManager.instance.primaryFocus?.unfocus();
                      setState(() => _viewRequest = item['id'].toString());
                    },
                    leading: item['response_mood'] is num
                        ? JournalFace(
                            mood: (item['response_mood'] as num).toInt(),
                            size: 42,
                          )
                        : null,
                    title: Text(
                      tt(
                        item['sender_id'] == me
                            ? 'You checked on ${_partnerName ?? 'your partner'}'
                            : '${_partnerName ?? 'Your partner'} checked on you',
                      ),
                      style: Theme.of(context).textTheme.titleSmall
                          ?.copyWith(fontWeight: FontWeight.w700),
                    ),
                    subtitle: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        if (CheckinRequestRules.canRespond(item, me, now))
                          Container(
                            margin: const EdgeInsets.only(top: 4, bottom: 2),
                            padding: const EdgeInsets.symmetric(
                              horizontal: 8,
                              vertical: 2,
                            ),
                            decoration: BoxDecoration(
                              color: Theme.of(context)
                                  .colorScheme
                                  .primaryContainer,
                              borderRadius: BorderRadius.circular(20),
                            ),
                            child: Text(
                              tt('Waiting for your answer'),
                              style: Theme.of(context).textTheme.labelSmall
                                  ?.copyWith(
                                    color: Theme.of(context)
                                        .colorScheme
                                        .onPrimaryContainer,
                                    fontWeight: FontWeight.w700,
                                  ),
                            ),
                          ),
                        if ((item['note']?.toString() ?? '').isNotEmpty)
                          Text(
                            '“${item['note']}”',
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: Theme.of(context).textTheme.bodyMedium
                                ?.copyWith(fontStyle: FontStyle.italic),
                          ),
                        if (item['response_mood'] != null)
                          Text(
                            tt(
                              'Felt ${_moodWords[(item['response_mood'] as num).toInt().clamp(1, 5).toInt() - 1].toLowerCase()}',
                            ),
                            style: Theme.of(context).textTheme.bodyMedium
                                ?.copyWith(
                                  color: _moodColor(
                                    (item['response_mood'] as num).toInt(),
                                  ),
                                  fontWeight: FontWeight.w600,
                                ),
                          ),
                        Text(
                          tt(
                            _dateTime(item['requested_at']) +
                                ' · ' +
                                CheckinRequestRules.label(item, now) +
                                (CheckinRequestRules.status(item, now) ==
                                        CheckinRequestRules.pending
                                    ? ' · ' +
                                          CheckinRequestRules.expiryHint(
                                            item,
                                            now,
                                          )
                                    : ''),
                          ),
                          style: Theme.of(context).textTheme.labelSmall,
                        ),
                      ],
                    ),
                    trailing: ItemMenu(
                      kind: 'checkin_request',
                      recordId: item['id'].toString(),
                      statusActions: [
                        if (CheckinRequestRules.canRespond(item, me, now))
                          ItemMenuAction(
                            tt('Respond'),
                            Icons.reply_outlined,
                            () => _respond(item),
                          ),
                      ],
                    ),
                  ),
                ),
          ],
        );
      },
    );
  }

  // Read the selected question from the live, authorized rows each time.
  // Opening an answer neither copies the record nor subscribes again.
  Widget _checkinDetail(Map<String, dynamic> item, String? me, DateTime now) {
    final d = SpaceDesign.of(context);
    final mine = item['sender_id'] == me;
    final note = item['note']?.toString().trim() ?? '';
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Container(
          padding: const EdgeInsets.all(15),
          margin: const EdgeInsets.only(bottom: 14),
          decoration: BoxDecoration(
            color: d.tint(mine ? 'blue' : 'rose'),
            borderRadius: BorderRadius.circular(20),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                mine
                    ? connectText('You asked', 'سألت')
                    : connectText('Your partner asked', 'سألك شريكك'),
                style: TextStyle(fontWeight: FontWeight.bold, color: d.ink),
              ),
              const SizedBox(height: 10),
              Text(
                note.isEmpty
                    ? connectText('How are you feeling?', 'كيف تشعر؟')
                    : note,
                style: TextStyle(fontSize: 16, height: 1.5, color: d.ink),
              ),
              const SizedBox(height: 10),
              Text(
                _dateTime(item['requested_at']),
                style: TextStyle(fontSize: 13, color: d.sub),
              ),
            ],
          ),
        ),
        if (CheckinRequestRules.status(item, now) ==
            CheckinRequestRules.pending)
          Padding(
            padding: const EdgeInsets.only(bottom: 14),
            child: Text(
              tt(CheckinRequestRules.expiryHint(item, now)),
              style: TextStyle(fontSize: 14, color: d.sub),
            ),
          ),
        if (item['response_mood'] != null)
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: JournalFace(
              mood: (item['response_mood'] as num).toInt(),
              size: 52,
            ),
            title: Text(
              tt('How they felt · ') +
                  tt(
                    _moodWords[(item['response_mood'] as num)
                            .toInt()
                            .clamp(1, 5)
                            .toInt() -
                        1],
                  ),
            ),
            subtitle: Text(tt('Answered ') + _dateTime(item['responded_at'])),
          ),
        if ((item['response_message']?.toString() ?? '').isNotEmpty)
          _detail(
            tt('What’s on their mind'),
            item['response_message'].toString(),
          ),
        if ((item['response_topic']?.toString() ?? '').isNotEmpty)
          _detail(
            tt('Something to talk about'),
            item['response_topic'].toString(),
          ),
        if (item['responded_at'] != null &&
            CheckinAcknowledgementRules.canAcknowledge(item, me)) ...[
          const Divider(height: 22),
          Row(
            children: [
              Expanded(
                child: Text(
                  tt('Reply with a gesture'),
                  style: Theme.of(context).textTheme.labelMedium,
                ),
              ),
              for (final entry in CheckinAcknowledgementRules.labels.entries)
                IconButton(
                  tooltip: entry.value,
                  isSelected:
                      CheckinAcknowledgementRules.forRequest(
                        _ackRows,
                        item['id'],
                      )?['kind'] ==
                      entry.key,
                  icon: SpaceIcon(_ackIcon(entry.key, false)),
                  selectedIcon: SpaceIcon(
                    _ackIcon(entry.key, true),
                    color: Theme.of(context).colorScheme.primary,
                  ),
                  onPressed: _ackBusy
                      ? null
                      : () async {
                          final ok = await showDialog<bool>(
                            context: context,
                            builder: (ctx) => AlertDialog(
                              scrollable: true,
                              icon: SpaceIcon(_ackIcon(entry.key, true)),
                              title: Text(tt(entry.value)),
                              content: Text(tt('Send this to your partner?')),
                              actions: [
                                TextButton(
                                  onPressed: () => Navigator.pop(ctx, false),
                                  child: Text(tt('Cancel')),
                                ),
                                FilledButton(
                                  onPressed: () => Navigator.pop(ctx, true),
                                  child: Text(tt('Send')),
                                ),
                              ],
                            ),
                          );
                          if (ok == true) {
                            await _acknowledge(item, entry.key);
                          }
                        },
                ),
            ],
          ),
        ],
        if (item['responded_at'] != null &&
            item['recipient_id'] == me &&
            CheckinAcknowledgementRules.forRequest(_ackRows, item['id']) !=
                null)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Row(
              children: [
                const SpaceIcon(Icons.favorite_outline, size: 19),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    tt('Your partner: ') +
                        (CheckinAcknowledgementRules.label(
                              CheckinAcknowledgementRules.forRequest(
                                _ackRows,
                                item['id'],
                              )?['kind'],
                            ) ??
                            'Acknowledged'),
                  ),
                ),
              ],
            ),
          ),
        if (CheckinRequestRules.canRespond(item, me, now))
          Align(
            alignment: AlignmentDirectional.centerEnd,
            child: FilledButton.icon(
              onPressed: () => _respond(item),
              icon: const SpaceIcon(Icons.reply_outlined),
              label: Text(tt('Respond to your love')),
            ),
          ),
        if (CheckinRequestRules.status(item, now) ==
            CheckinRequestRules.expired)
          Padding(
            padding: EdgeInsets.only(top: 8),
            child: Text(
              tt(
                'This invitation has expired. Your history is '
                'preserved, and either partner can start a new check-in.',
              ),
            ),
          ),
      ],
    );
  }

  List<FilterGroupSpec> _filterGroups() => [
    if (!_isJournal)
      FilterGroupSpec(
        id: 'talks',
        label: tt('Check-ins'),
        options: const {
          'all': 'All',
          'to_answer': 'To answer',
          'waiting': 'Sent',
          'history': 'Past',
        },
        selected: _requestFilter,
        defaultValue: 'all',
      )
    else
      FilterGroupSpec(
        id: 'who',
        label: tt('Who can see'),
        options: const {'all': 'All', 'shared': 'Shared', 'private': 'Only me'},
        selected: _filter,
        defaultValue: 'all',
      ),
  ];

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: _viewRequest == null,
    onPopInvokedWithResult: (popped, _) {
      if (!popped && _viewRequest != null) setState(() => _viewRequest = null);
    },
    child: SpacePaper(
      'connect',
      child: Scaffold(
        appBar: connectBar(
          context,
          _viewRequest != null
              ? tt('Daily check-in')
              : _isJournal
              ? tt('Feelings journal')
              : connectText('Daily check-ins', 'الاطمئنان اليومي'),
          _isJournal ? 'feelings' : 'checkin',
          actions: [
            if (_viewRequest == null)
              RecordListTopActions(
                historyKinds: !_isJournal
                    ? const ['checkin_request']
                    : const ['checkin'],
                historyTitle: !_isJournal
                    ? 'Daily check-in'
                    : 'Feelings journal',
                showHistory: false,
                onToggleHistory: () {},
                allowRemoved: false,
                groups: _filterGroups(),
                onApply: (v) => setState(() {
                  if (v.containsKey('talks')) _requestFilter = v['talks']!;
                  if (v.containsKey('who')) _filter = v['who']!;
                }),
              ),
          ],
        ),
        floatingActionButton: _viewRequest != null
            ? null
            : !_isJournal
            ? (_space == null
                  ? null
                  : AddFab(
                      label: 'Check on ${_partnerName ?? 'your partner'}',
                      onPressed: _askPartner,
                      heroTag: 'fab-checkin',
                    ))
            : (_space == null && !_personalReady
                  ? null
                  : AddFab(
                      label: tt('Record my feeling'),
                      onPressed: () => _edit(),
                      heroTag: 'fab-feeling',
                    )),
        body: _loading
            ? const Center(child: CircularProgressIndicator())
            : _space == null && !_personalReady
            ? Center(child: Text(tr(context, 'noSpace')))
            : RefreshIndicator(
                onRefresh: _load,
                child: ListView(
                  key: PageStorageKey(_viewRequest ?? 'checkins'),
                  physics: const AlwaysScrollableScrollPhysics(),
                  padding: const EdgeInsetsDirectional.fromSTEB(18, 4, 18, 96),
                  children: [
                    if (_error != null)
                      Text(
                        tt(_error!),
                        style: TextStyle(
                          color: Theme.of(context).colorScheme.error,
                        ),
                      ),
                    if (!_isJournal) ...[
                      if (_viewRequest == null)
                        ListTile(
                          contentPadding: EdgeInsets.zero,
                          leading: const SpaceArt('feelings', width: 53),
                          title: Text(
                            tt('Feelings journal'),
                            style: const TextStyle(
                              fontWeight: FontWeight.bold,
                              fontSize: 16,
                            ),
                          ),
                          subtitle: Text(
                            connectText(
                              'Your entries and shared feelings',
                              'مشاعرك والمشاعر المشتركة',
                            ),
                          ),
                          trailing: const SpaceIcon(
                            Icons.chevron_right,
                            size: 18,
                          ),
                          onTap: () => Navigator.push(
                            context,
                            MaterialPageRoute<void>(
                              builder: (_) =>
                                  const CheckinsScreen(journal: true),
                            ),
                          ),
                        ),
                      _requestHistory(),
                    ] else ...[
                      if (_space != null) ...[
                        ConnectTabs(
                          value: _filter,
                          options: {
                            'all': tt('All'),
                            'shared': tt('Shared'),
                            'private': tt('Only me'),
                          },
                          onChange: (v) => setState(() => _filter = v),
                        ),
                        const SizedBox(height: 14),
                      ],
                      TextFormField(
                        initialValue: _journalSearch,
                        onChanged: (value) =>
                            setState(() => _journalSearch = value),
                        decoration: InputDecoration(
                          prefixIcon: const SpaceIcon(Icons.search),
                          hintText: connectText(
                            'Search feelings',
                            'البحث في المشاعر',
                          ),
                        ),
                      ),
                      const SizedBox(height: 14),
                      _journal(),
                    ],
                  ],
                ),
              ),
      ),
    ),
  );

  /// R55: journal cards lead with who and how they felt, in words and colour.
  Widget _journal() => StreamBuilder<List<Map<String, dynamic>>>(
    stream: _stream,
    builder: (context, snapshot) {
      if (snapshot.hasError) {
        return Text(tr(context, 'loadFailed'));
      }
      if (!snapshot.hasData) {
        return const Center(child: CircularProgressIndicator());
      }
      final term = _journalSearch.trim().toLowerCase();
      final entries = snapshot.data!
          .where(
            (x) =>
                (_filter == 'all' || x['visibility'] == _filter) &&
                (term.isEmpty ||
                    [x['checkin_date'], x['message'], x['gratitude']]
                        .map((v) => v?.toString().toLowerCase() ?? '')
                        .join(' ')
                        .contains(term)),
          )
          .toList();
      final me = _client.auth.currentUser?.id ?? '';
      final d = SpaceDesign.of(context);
      final shown = entries.where(
        (e) => _filterMood == null || e['mood'] == _filterMood,
      );
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          DecoratedBox(
            decoration: BoxDecoration(
              color: d.soft,
              borderRadius: BorderRadius.circular(19),
            ),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 9),
              child: MoodFaces(
                selected: _filterMood,
                onChanged: (m) =>
                    setState(() => _filterMood = m == _filterMood ? null : m),
                counts: [
                  for (int m = 1; m <= 5; m++)
                    entries.where((e) => e['mood'] == m).length,
                ],
              ),
            ),
          ),
          const SizedBox(height: 14),
          if (shown.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 30),
              child: Text(
                tr(context, 'noCheckins'),
                textAlign: TextAlign.center,
              ),
            ),
          ...shown.map((entry) {
            final own = (entry['created_by'] as String? ?? '') == me;
            final private = entry['visibility'] == 'private';
            final mood = (entry['mood'] as num).toInt().clamp(1, 5).toInt();

            final date = DateTime.tryParse(
              entry['checkin_date']?.toString() ?? '',
            );
            final message = entry['message']?.toString() ?? '';
            final gratitude = entry['gratitude']?.toString() ?? '';
            final author = own ? tt('You') : _partnerName ?? tt('Your partner');
            final label = '$author · ${tt(_moodWords[mood - 1])}';
            final when = date == null
                ? entry['checkin_date']?.toString() ?? ''
                : MaterialLocalizations.of(context).formatMediumDate(date);
            final tone = d.tint(
              const ['blue', 'blue', 'amber', 'jade', 'rose'][mood - 1],
            );
            final scope = Row(
              children: [
                SpaceIcon(
                  private ? Icons.lock_outline : Icons.people_outline,
                  size: 15,
                  color: d.sub,
                ),
                const SizedBox(width: 6),
                Flexible(
                  child: Text(
                    tt(private ? 'Only me' : 'Shared'),
                    style: TextStyle(fontSize: 12, color: d.sub),
                  ),
                ),
              ],
            );
            void details() {
              Navigator.of(context).push(
                MaterialPageRoute<void>(
                  builder: (ctx) => SpacePaper(
                    'connect',
                    child: Scaffold(
                      appBar: connectBar(
                        ctx,
                        connectText('Journal entry', 'تدوينة'),
                        'book',
                        sub: when,
                        actions: [
                          if (own)
                            ItemMenu(
                              kind: 'checkin',
                              recordId: entry['id'].toString(),
                              title: entry['checkin_date']?.toString(),
                              onOpen: () {
                                Navigator.pop(ctx);
                                _edit(entry);
                              },
                            ),
                        ],
                      ),
                      body: ListView(
                        padding: const EdgeInsets.all(18),
                        children: [
                          Container(
                            padding: const EdgeInsets.all(15),
                            decoration: BoxDecoration(
                              color: tone,
                              borderRadius: BorderRadius.circular(20),
                            ),
                            child: Row(
                              children: [
                                JournalFace(mood: mood, size: 70),
                                const SizedBox(width: 10),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(label, style: d.title(21)),
                                      const SizedBox(height: 6),
                                      scope,
                                    ],
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(height: 18),
                          if (message.isNotEmpty)
                            _detail(
                              own
                                  ? tt('What’s on my mind')
                                  : tt('What’s on their mind'),
                              message,
                            ),
                          if (gratitude.isNotEmpty)
                            _detail(
                              connectText('Grateful for', 'ممتنّ لأجل'),
                              gratitude,
                            ),
                          if (own)
                            Align(
                              alignment: AlignmentDirectional.centerStart,
                              child: TextButton.icon(
                                icon: const SpaceIcon(Icons.edit_outlined),
                                label: Text(tt('Edit my feeling')),
                                onPressed: () {
                                  Navigator.pop(ctx);
                                  _edit(entry);
                                },
                              ),
                            ),
                          if (own &&
                              private &&
                              (OneSpaceEnv.usesLegacyBackend ||
                                  entry['private_space_id'] == null))
                            Align(
                              alignment: AlignmentDirectional.centerEnd,
                              child: PrivateShareButton(
                                objectType: 'checkin',
                                objectId: entry['id'] as String,
                              ),
                            ),
                        ],
                      ),
                    ),
                  ),
                ),
              );
            }

            return Padding(
              padding: const EdgeInsets.only(bottom: 14),
              child: Material(
                color: tone,
                clipBehavior: Clip.antiAlias,
                borderRadius: BorderRadius.circular(20),
                child: InkWell(
                  onTap: details,
                  child: Padding(
                    padding: const EdgeInsets.all(15),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Wrap(
                          alignment: WrapAlignment.spaceBetween,
                          spacing: 8,
                          children: [
                            Text(
                              label,
                              style: TextStyle(
                                fontSize: 15,
                                color: d.ink,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                            Text(
                              when,
                              style: TextStyle(fontSize: 13, color: d.sub),
                            ),
                          ],
                        ),
                        const SizedBox(height: 10),
                        Text(
                          message.isNotEmpty
                              ? message
                              : gratitude.isNotEmpty
                              ? gratitude
                              : tt(_moodWords[mood - 1]),
                          maxLines: 3,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            color: d.ink,
                            fontSize: 15,
                            height: 1.45,
                          ),
                        ),
                        const SizedBox(height: 10),
                        Row(
                          children: [
                            Expanded(child: scope),
                            const SpaceIcon(Icons.chevron_right, size: 17),
                          ],
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            );
          }),
        ],
      );
    },
  );
}

/// R55: "Check on your partner" as a page with Cancel/Send at the bottom.
class CheckinRequestPage extends StatefulWidget {
  const CheckinRequestPage({super.key, this.partnerName});
  final String? partnerName;
  @override
  State<CheckinRequestPage> createState() => _CheckinRequestPageState();
}

class _CheckinRequestPageState extends State<CheckinRequestPage> {
  final note = TextEditingController();
  @override
  void dispose() {
    note.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => EditorScaffold(
    illustration: Icons.forum_outlined,
    title: 'Check on ${widget.partnerName ?? 'your partner'}',
    isNew: true,
    isChanged: () => note.text.trim().isNotEmpty,
    isComplete: () => true,
    listenTo: [note],
    saveLabel: tt('Send'),
    onSave: () => Navigator.pop(context, note.text),
    body: ListView(
      padding: const EdgeInsets.all(18),
      children: [
        WritingSheet(
          tint: rose,
          children: [
            TextField(
              controller: note,
              maxLength: 500,
              minLines: 3,
              maxLines: 6,
              decoration: InputDecoration(
                labelText: tt('Personal message (optional)'),
                hintText: tt('How are you doing, my love?'),
                alignLabelWithHint: true,
              ),
            ),
          ],
        ),
        Text(
          connectText(
            'Your partner has seven days to reply. No reminders will be sent.',
            'لشريكك سبعة أيام للرد. لن يتم إرسال تذكيرات.',
          ),
          style: Theme.of(context).textTheme.bodySmall,
        ),
      ],
    ),
  );
}

class CheckinEditor extends StatefulWidget {
  const CheckinEditor({
    super.key,
    required this.spaceId,
    this.existing,
    this.initialMood = 3,
  }) : assert(initialMood >= 1 && initialMood <= 5);
  final int initialMood;
  final String spaceId;
  final Map<String, dynamic>? existing;
  @override
  State<CheckinEditor> createState() => _CheckinEditorState();
}

class _CheckinEditorState extends State<CheckinEditor> {
  final _client = Supabase.instance.client;
  late final TextEditingController _message, _gratitude;
  late DateTime _date;
  late int _mood;
  late String _visibility;
  bool _saving = false;
  String? _error;

  bool get _canEdit =>
      widget.existing == null ||
      widget.existing!['created_by'] == _client.auth.currentUser?.id;
  @override
  void initState() {
    super.initState();
    _message = TextEditingController(
      text: widget.existing?['message'] as String? ?? '',
    );
    _gratitude = TextEditingController(
      text: widget.existing?['gratitude'] as String? ?? '',
    );
    _date =
        DateTime.tryParse(widget.existing?['checkin_date'] as String? ?? '') ??
        DateTime.now();
    _mood = (widget.existing?['mood'] as num?)?.toInt() ?? widget.initialMood;
    _visibility =
        widget.existing?['visibility'] as String? ??
        (!OneSpaceEnv.usesLegacyBackend && widget.spaceId.isEmpty
            ? 'private'
            : 'shared');
  }

  @override
  void dispose() {
    _message.dispose();
    _gratitude.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (!_canEdit || _saving) return;
    if (!ConnectionRules.validCheckin(
      day: _date,
      now: DateTime.now(),
      mood: _mood,
      message: _message.text,
      gratitude: _gratitude.text,
    )) {
      setState(() => _error = tr(context, 'checkinValidation'));
      return;
    }
    setState(() {
      _saving = true;
      _error = null;
    });
    final date =
        '${_date.year}-${_date.month.toString().padLeft(2, '0')}-'
        '${_date.day.toString().padLeft(2, '0')}';
    try {
      final fields = <String, dynamic>{
        'mood': _mood,
        'message': _message.text.trim(),
        'gratitude': _gratitude.text.trim(),
      };
      if (widget.existing == null) {
        // Check uniqueness explicitly for a friendly message.
        var query = _client
            .from('daily_checkins')
            .select('id')
            .eq('created_by', _client.auth.currentUser!.id)
            .eq('checkin_date', date);
        // QA: one private and one shared feeling per day.
        if (!OneSpaceEnv.usesLegacyBackend) {
          query = query.eq('visibility', _visibility);
        }
        final previous = await query.limit(1);
        if (previous.isNotEmpty) {
          if (mounted) {
            setState(() => _error = tr(context, 'checkinAlreadyExists'));
          }
          return;
        }
        await _client.from('daily_checkins').insert({
          ...fields,
          if (!OneSpaceEnv.usesLegacyBackend && _visibility == 'private')
            'private_space_id': _client.auth.currentUser!.id
          else
            'space_id': widget.spaceId,
          'created_by': _client.auth.currentUser!.id,
          'checkin_date': date,
          'visibility': _visibility,
        });
      } else {
        final rows = await _client
            .from('daily_checkins')
            .update(fields)
            .eq('id', widget.existing!['id'] as String)
            .select('id');
        if (rows.isEmpty) throw StateError('No editable checkin');
      }
      if (mounted) Navigator.of(context).pop();
    } on PostgrestException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } catch (_) {
      if (mounted) setState(() => _error = tr(context, 'saveFailed'));
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  String get _signature =>
      '${_message.text}|${_gratitude.text}|$_mood|$_visibility|$_date';
  late final String _start = _signature;

  @override
  Widget build(BuildContext context) => EditorScaffold(
    illustration: Icons.mood_outlined,
    title: widget.existing == null
        ? tt('Record my feeling')
        : tt('Edit my feeling'),
    isNew: widget.existing == null,
    isChanged: () => _signature != _start,
    isComplete: () => _canEdit,
    listenTo: [_message, _gratitude],
    saving: _saving,
    onSave: _save,
    missingHint: null,
    detailsInBody: true,
    meta: MetaStrip(
      personal: widget.spaceId.isEmpty,
      value: MetaValues(shared: _visibility == 'shared', date: _date),
      showBelongs: false,
      dateLabel: tt('Day'),
      enabled: widget.existing == null && _canEdit && !_saving,
      onChanged: (v) => setState(() {
        _visibility = (!OneSpaceEnv.usesLegacyBackend && widget.spaceId.isEmpty)
            ? 'private'
            : (v.shared ? 'shared' : 'private');
        final now = DateTime.now();
        final d = v.date ?? now;
        _date = d.isAfter(now) ? now : d;
      }),
    ),
    body: SafeArea(
      child: ListView(
        padding: const EdgeInsets.all(18),
        children: [
          const EditorDetails(),
          if (!_canEdit)
            Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: Text(tr(context, 'viewOnly')),
            ),
          WritingSheet(
            tint: FeelingScale.tones[_mood.clamp(1, 5) - 1],
            children: [
              FeelingScale(
                value: _mood.clamp(1, 5),
                onChanged: !_canEdit || _saving
                    ? null
                    : (m) => setState(() => _mood = m),
              ),
            ],
          ),
          WritingSheet(
            children: [
              TextField(
                controller: _message,
                readOnly: !_canEdit,
                maxLength: 2000,
                minLines: 3,
                maxLines: 6,
                textCapitalization: TextCapitalization.sentences,
                decoration: InputDecoration(
                  labelText: tt('What’s on your mind?'),
                  alignLabelWithHint: true,
                ),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: _gratitude,
                readOnly: !_canEdit,
                maxLength: 500,
                minLines: 1,
                maxLines: 3,
                textCapitalization: TextCapitalization.sentences,
                decoration: InputDecoration(
                  labelText: tt('Something I’m grateful for'),
                  prefixIcon: SpaceIcon(Icons.favorite_border),
                ),
              ),
            ],
          ),
          if (widget.existing != null)
            Text(
              tt('The day and who can see it were set when it was recorded.'),
              style: Theme.of(context).textTheme.bodySmall,
            ),
          if (_error != null)
            Padding(
              padding: const EdgeInsets.only(top: 10),
              child: Text(
                tt(_error!),
                style: TextStyle(color: Theme.of(context).colorScheme.error),
              ),
            ),
        ],
      ),
    ),
  );
}

class PartnerCheckinReplyScreen extends StatefulWidget {
  const PartnerCheckinReplyScreen({super.key, required this.request});
  final Map<String, dynamic> request;
  @override
  State<PartnerCheckinReplyScreen> createState() =>
      _PartnerCheckinReplyScreenState();
}

class _PartnerCheckinReplyScreenState extends State<PartnerCheckinReplyScreen> {
  final mind = TextEditingController();
  final topic = TextEditingController();
  int mood = 3;
  bool saving = false;
  String? error;
  @override
  void dispose() {
    mind.dispose();
    topic.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (saving) return;
    setState(() {
      saving = true;
      error = null;
    });
    try {
      final db = Supabase.instance.client;
      if (!CheckinRequestRules.canRespond(
        widget.request,
        db.auth.currentUser?.id,
        DateTime.now(),
      )) {
        throw StateError(
          'This invitation has already been answered or expired.',
        );
      }
      final rows = await db
          .from('partner_checkin_requests')
          .update({
            'response_mood': mood,
            'response_message': mind.text.trim(),
            'response_topic': topic.text.trim(),
          })
          .eq('id', widget.request['id'].toString())
          .eq('recipient_id', db.auth.currentUser!.id)
          .isFilter('responded_at', null)
          .select('id');
      if (rows.isEmpty) throw StateError('This request was already answered.');
      if (mounted) Navigator.pop(context);
    } on PostgrestException catch (e) {
      if (mounted) setState(() => error = e.message);
    } catch (e) {
      if (mounted) setState(() => error = e.toString());
    } finally {
      if (mounted) setState(() => saving = false);
    }
  }

  @override
  Widget build(BuildContext context) => EditorScaffold(
    illustration: Icons.chat_bubble_outline,
    title: tt('Answer the check-in'),
    isNew: true,
    isChanged: () => mind.text.isNotEmpty || topic.text.isNotEmpty || mood != 3,
    isComplete: () => true,
    listenTo: [mind, topic],
    saving: saving,
    onSave: _save,
    saveLabel: tt('Send'),
    missingHint: null,
    body: SafeArea(
      child: ListView(
        padding: const EdgeInsets.all(18),
        children: [
          Text(
            tt('Your partner wants to know how you are doing.'),
            style: Theme.of(context).textTheme.titleLarge
                ?.copyWith(fontWeight: FontWeight.bold),
          ),
          if ((widget.request['note']?.toString() ?? '').isNotEmpty)
            Card(
              elevation: 0,
              color: Theme.of(context).colorScheme.primaryContainer,
              margin: const EdgeInsets.only(top: 10),
              child: Padding(
                padding: const EdgeInsets.all(14),
                child: Text(
                  '“${widget.request['note']}”',
                  style: const TextStyle(fontStyle: FontStyle.italic),
                ),
              ),
            ),
          const SizedBox(height: 16),
          WritingSheet(
            tint: FeelingScale.tones[mood - 1],
            children: [
              FeelingScale(
                value: mood,
                onChanged: saving ? null : (m) => setState(() => mood = m),
              ),
            ],
          ),
          WritingSheet(
            children: [
              TextField(
                controller: mind,
                maxLength: 2000,
                minLines: 3,
                maxLines: 6,
                textCapitalization: TextCapitalization.sentences,
                decoration: InputDecoration(
                  labelText: tt('What’s on your mind?'),
                  alignLabelWithHint: true,
                ),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: topic,
                maxLength: 1000,
                minLines: 2,
                maxLines: 4,
                textCapitalization: TextCapitalization.sentences,
                decoration: InputDecoration(
                  labelText: tt('Something we should talk about?'),
                  floatingLabelBehavior: FloatingLabelBehavior.always,
                  alignLabelWithHint: true,
                ),
              ),
            ],
          ),
          Text(
            tt('Only your partner sees your answer.'),
            style: Theme.of(context).textTheme.bodySmall,
          ),
          if (error != null)
            Padding(
              padding: const EdgeInsets.only(top: 10),
              child: Text(
                tt(error!),
                style: TextStyle(color: Theme.of(context).colorScheme.error),
              ),
            ),
        ],
      ),
    ),
  );
}
