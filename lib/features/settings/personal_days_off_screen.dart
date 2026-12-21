import 'package:onespace/theme/space_icon.dart';

import '../../core/form_kit.dart';
import '../../theme/space_design.dart';

import '../profile/account_surfaces.dart';
import '../../core/editor_scaffold.dart';

import 'package:material_ui/material_ui.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../core/current_space_cache.dart';
import '../../core/app_env.dart';
import '../calendar/calendar_rules.dart';

import 'package:onespace/l10n/phrases.dart';
import 'package:onespace/core/storage_scopes_cache.dart';

/// Workdays off are shared calendar dates; optional local sleep overrides
/// apply only to the specified night-before and morning-of.
class PersonalDaysOffScreen extends StatefulWidget {
  const PersonalDaysOffScreen({super.key});
  @override
  State<PersonalDaysOffScreen> createState() => _PersonalDaysOffScreenState();
}

class _PersonalDaysOffScreenState extends State<PersonalDaysOffScreen> {
  final db = Supabase.instance.client;
  List<Map<String, dynamic>> days = const [];
  String? space, error;
  bool personalReady = false;
  bool busy = true;
  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    if (mounted) {
      setState(() {
        busy = true;
        error = null;
        days = const [];
        space = null;
        personalReady = false;
      });
    }
    try {
      var id = await CurrentSpaceCache.instance.get();
      var hasPersonalScope = false;
      if (!OneSpaceEnv.usesLegacyBackend) {
        final scopes = await StorageScopesCache.get(db);
        if (scopes is! Map ||
            scopes['private_space_id']?.toString() != db.auth.currentUser?.id) {
          throw StateError('Personal days-off storage unavailable');
        }
        id = scopes['shared_space_id']?.toString();
        hasPersonalScope = true;
      }
      if (id == null && !hasPersonalScope) {
        throw StateError('Please connect your shared space.');
      }
      final dayQuery = OneSpaceEnv.usesLegacyBackend
          ? db
                .from('personal_days_off')
                .select(
                  'id,off_date,label,night_before_sleep_at,off_day_wake_at',
                )
                .eq('space_id', id!)
          : db
                .from('personal_days_off')
                .select(
                  'id,private_space_id,off_date,label,night_before_sleep_at,off_day_wake_at',
                );
      final rows = await dayQuery
          .eq('user_id', db.auth.currentUser!.id)
          .order('off_date', ascending: false)
          .limit(150);
      if (mounted) {
        setState(() {
          space = id;
          personalReady = hasPersonalScope;
          days = List<Map<String, dynamic>>.from(rows);
          error = null;
          busy = false;
        });
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          error = 'Could not load days off. Check your connection.';
          busy = false;
        });
      }
    }
  }

  Future<void> _edit([Map<String, dynamic>? existing]) async {
    if (space == null && !personalReady) return;
    var date =
        DateTime.tryParse(existing?['off_date']?.toString() ?? '') ??
        DateTime.now();
    final shared = existing == null
        ? space != null
        : (OneSpaceEnv.usesLegacyBackend ||
              existing['private_space_id'] == null);
    final result = await Navigator.of(context)
        .push<(DateTime, String, DateTime?, bool)>(
          MaterialPageRoute(
            builder: (_) => DayOffEditorPage(
              date: date,
              label: existing?['label']?.toString() ?? '',
              isNew: existing == null,
              initialShared: shared,
              allowShared: space != null,
            ),
          ),
        );
    try {
      if (result == null || !mounted) return;
      date = result.$1;
      final label = result.$2;
      setState(() => busy = true);
      final values = <String, dynamic>{
        if (!OneSpaceEnv.usesLegacyBackend && !result.$4)
          'private_space_id': db.auth.currentUser!.id
        else
          'space_id': space,
        'user_id': db.auth.currentUser!.id,
        'off_date': CalendarRules.sqlDate(date),
        'label': label.isEmpty ? 'Day off' : label,
      };
      if (existing == null) {
        // R71: a range adds one day off per day (days already set are kept).
        final until = result.$3;
        final taken = {for (final d in days) d['off_date'].toString()};
        final rows = <Map<String, dynamic>>[];
        for (
          var d = date;
          !d.isAfter(until ?? date) && rows.length < 62;
          d = DateTime(d.year, d.month, d.day + 1)
        ) {
          final key = CalendarRules.sqlDate(d);
          if (taken.contains(key)) continue;
          rows.add({...values, 'off_date': key});
        }
        if (rows.isNotEmpty) await db.from('personal_days_off').insert(rows);
      } else {
        await db
            .from('personal_days_off')
            .update({
              'off_date': CalendarRules.sqlDate(date),
              'label': values['label'],
            })
            .eq('id', existing['id'].toString())
            .eq('user_id', db.auth.currentUser!.id);
      }
      await _load();
    } on PostgrestException catch (e) {
      if (mounted) {
        setState(() {
          busy = false;
          error = e.message;
        });
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          busy = false;
          error = 'Could not save this day off.';
        });
      }
    }
  }

  Future<void> _remove(Map<String, dynamic> row) async {
    final yes = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        scrollable: true,
        icon: SpaceIcon(
          Icons.event_busy_outlined,
          color: Theme.of(ctx).colorScheme.error,
          size: 30,
        ),
        title: Text(tt('Remove this day off?')),
        content: Text(tt('Your usual schedule will apply again.')),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: Text(tt('Keep')),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(tt('Remove')),
          ),
        ],
      ),
    );
    if (yes != true) return;
    try {
      await db
          .from('personal_days_off')
          .delete()
          .eq('id', row['id'].toString())
          .eq('user_id', db.auth.currentUser!.id);
      await _load();
    } catch (_) {
      if (mounted) setState(() => error = 'Could not remove day off.');
    }
  }

  @override
  Widget build(BuildContext context) => SpacePaper(
    'plan',
    child: Scaffold(
      backgroundColor: Colors.transparent,
      appBar: AppBar(
        toolbarHeight: 92,
        titleSpacing: 0,
        leadingWidth: 46,
        title: EditorHeading(
          title: tt('My days off'),
          icon: Icons.wb_sunny_outlined,
        ),
      ),
      floatingActionButton: AddFab(
        heroTag: 'fab-personal-days-off',
        onPressed: busy ? null : () => _edit(),
        label: tt('Day off'),
      ),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(18),
          children: [
            Text(
              tt(
                'Choose whether a day off is personal or shared. '
                'Shared dates appear on both calendars; personal dates stay with your account. '
                'Your normal sleep and notification schedule remains in Settings.',
              ),
              style: Theme.of(context).textTheme.bodySmall,
            ),
            const SizedBox(height: 16),
            if (error != null)
              Text(
                tt(error!),
                style: TextStyle(color: Theme.of(context).colorScheme.error),
              ),
            if (busy) const Center(child: CircularProgressIndicator()),
            if (!busy && days.isEmpty)
              Padding(
                padding: EdgeInsets.all(25),
                child: AccountNotice(
                  tt('No days off added. Tap Day off to create one.'),
                  icon: Icons.event_available_outlined,
                ),
              ),
            for (final day in days)
              Material(
                type: MaterialType.transparency,
                child: ListTile(
                  leading: AccountGlyph(
                    OneSpaceEnv.usesLegacyBackend ||
                            day['private_space_id'] == null
                        ? Icons.people_outline
                        : Icons.lock_outline_rounded,
                  ),
                  title: Text(tt(day['label']?.toString() ?? 'Day off')),
                  subtitle: Text(
                    tt(
                      [
                        day['off_date'].toString(),
                        if (!OneSpaceEnv.usesLegacyBackend)
                          day['private_space_id'] != null
                              ? 'Only me'
                              : 'Both of us',
                      ].join(' · '),
                    ),
                  ),
                  onTap: () => _edit(day),
                  trailing: IconButton(
                    tooltip: tt('Remove day off'),
                    icon: const SpaceIcon(Icons.delete_outline),
                    onPressed: () => _remove(day),
                  ),
                ),
              ),
            const SizedBox(height: 90),
          ],
        ),
      ),
    ),
  );
}

/// R56: add/edit a day off as a page (Cancel/Save pinned at the bottom).
class DayOffEditorPage extends StatefulWidget {
  const DayOffEditorPage({
    super.key,
    required this.date,
    required this.label,
    this.isNew = false,
    this.initialShared = true,
    this.allowShared = true,
  });
  final DateTime date;
  final String label;
  final bool isNew, initialShared, allowShared;
  @override
  State<DayOffEditorPage> createState() => _DayOffEditorPageState();
}

class _DayOffEditorPageState extends State<DayOffEditorPage> {
  late DateTime date = widget.date;
  DateTime? until;
  late bool shared = widget.initialShared;
  late final label = TextEditingController(text: widget.label);
  @override
  void dispose() {
    label.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => EditorScaffold(
    illustration: Icons.wb_sunny_outlined,
    title: widget.isNew ? tt('Add day off') : tt('Edit day off'),
    isNew: widget.isNew,
    isChanged: () =>
        label.text != widget.label ||
        !DateUtils.isSameDay(date, widget.date) ||
        until != null ||
        shared != widget.initialShared,
    isComplete: () => true,
    listenTo: [label],
    saveLabel: tt('Save day off'),
    onSave: () =>
        Navigator.pop(context, (date, label.text.trim(), until, shared)),
    meta: OneSpaceEnv.usesLegacyBackend
        ? null
        : MetaStrip(
            personal: !widget.allowShared,
            enabled: widget.isNew,
            showBelongs: false,
            showDate: false,
            value: MetaValues(shared: shared),
            onChanged: (next) =>
                setState(() => shared = widget.allowShared && next.shared),
          ),
    body: ListView(
      keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
      padding: const EdgeInsets.all(18),
      children: [
        LeadField(
          controller: label,
          maxLength: 120,
          label: tt('Name or reason (optional)'),
        ),
        const SizedBox(height: 12),
        DateField(
          label: tt('Date'),
          required: true,
          value: date,
          first: DateTime(2020),
          last: DateTime(2100),
          onChanged: (picked) {
            if (picked == null) return;
            setState(() {
              date = picked;
              if (until != null &&
                  (until!.isBefore(date) ||
                      until!.isAfter(date.add(const Duration(days: 61))))) {
                until = null;
              }
            });
          },
        ),
        if (widget.isNew) ...[
          DateField(
            label: tt('Until (for several days)'),
            value: until,
            first: date,
            last: date.add(const Duration(days: 61)),
            onChanged: (picked) => setState(() => until = picked),
          ),
          Padding(
            padding: const EdgeInsets.only(bottom: 14),
            child: Text(
              tt(
                until == null
                    ? 'Optional: a vacation or a long weekend'
                    : '${until!.difference(date).inDays + 1} days off',
              ),
              style: Theme.of(context).textTheme.bodySmall,
            ),
          ),
        ],
        AccountNotice(
          tt(
            shared
                ? 'This date appears on both calendars.'
                : 'This date belongs to your account and stays private.',
          ),
          icon: shared ? Icons.people_outline : Icons.lock_outline,
        ),
      ],
    ),
  );
}
