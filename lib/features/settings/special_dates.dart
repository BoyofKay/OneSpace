import 'package:onespace/theme/space_icon.dart';

import '../../core/editor_scaffold.dart' show EditorHeading, EditorScaffold;

import '../profile/account_surfaces.dart';

import 'package:material_ui/material_ui.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:onespace/l10n/phrases.dart';

import '../../core/current_space_cache.dart';
import '../counters/counter_sources.dart';
import '../counters/counter_source_actions.dart';
import '../../core/form_kit.dart';
import '../../core/app_env.dart';

/// R69: one saved date in Settings › Birthdays, anniversary & special dates.
class SpecialDate {
  const SpecialDate({
    required this.id,
    required this.kind,
    this.personId,
    this.title = '',
    required this.month,
    required this.day,
    this.year,
    this.spaceId,
  });
  final String id, kind, title;
  final String? personId, spaceId;
  final int month, day;
  final int? year;

  factory SpecialDate.fromRow(Map<String, dynamic> r) => SpecialDate(
    id: r['id'].toString(),
    kind: r['kind'].toString(),
    personId: r['person_id']?.toString(),
    title: (r['title'] ?? '').toString(),
    month: (r['month'] as num).toInt(),
    day: (r['day'] as num).toInt(),
    year: (r['year'] as num?)?.toInt(),
    spaceId: r['space_id']?.toString(),
  );
}

class SpecialDateRules {
  const SpecialDateRules._();

  /// The next time it comes round (29 Feb falls on 28 Feb in other years).
  static DateTime nextOn(SpecialDate d, DateTime today) {
    final base = DateTime(today.year, today.month, today.day);
    for (var y = base.year; y <= base.year + 1; y++) {
      final last = DateTime(y, d.month + 1, 0).day;
      final date = DateTime(y, d.month, d.day > last ? last : d.day);
      if (!date.isBefore(base)) return date;
    }
    return DateTime(base.year + 1, d.month, d.day);
  }

  /// "Ahmed's birthday", "Our anniversary", or the title of your own date.
  static String label(
    SpecialDate d,
    String Function(String? personId) nameOf,
  ) => switch (d.kind) {
    'birthday' =>
      nameOf(d.personId).isEmpty
          ? 'My birthday'
          : "${nameOf(d.personId)}'s birthday",
    'anniversary' => 'Our anniversary',
    _ => d.title,
  };

  /// "turns 41", "6 years" — when the year is known.
  static String? milestone(SpecialDate d, DateTime on) {
    final y = d.year;
    if (y == null || on.year <= y) return null;
    final n = on.year - y;
    return switch (d.kind) {
      'birthday' => 'turns $n',
      'anniversary' => '$n ${n == 1 ? 'year' : 'years'}',
      _ => '$n ${n == 1 ? 'year' : 'years'}',
    };
  }

  /// The occasion kind it starts.
  static String occasionKind(SpecialDate d) => d.kind == 'birthday'
      ? 'birthday'
      : d.kind == 'anniversary'
      ? 'anniversary'
      : 'celebration';
}

/// Loads the special dates I can see: the ones we share, and the ones I keep in
/// my private space (D230). Row security returns exactly those.
///
/// QA: birthdays belong to each person (account_birthdays). Mine always
/// shows to me; my partner's shows only when they chose to share it, and its
/// year only when they chose that too.
Future<List<SpecialDate>> loadSpecialDates() async {
  final db = Supabase.instance.client;
  final rows = await db
      .from('space_special_dates')
      .select()
      .isFilter('archived_at', null)
      .order('month')
      .order('day');
  final list = [for (final r in rows) SpecialDate.fromRow(r)];
  list.removeWhere((d) => d.kind == 'birthday');
  // One anniversary at a time: the one we share. The one I kept in my private
  // space stays there and shows again if the shared space ends.
  if (list.where((d) => d.kind == 'anniversary').length > 1) {
    final current = await CurrentSpaceCache.instance.get();
    list.removeWhere((d) => d.kind == 'anniversary' && d.spaceId != current);
  }
  list.addAll(await loadPersonBirthdays());
  return list;
}

/// QA: my own birthday and, when shared, my partner's.
Future<List<SpecialDate>> loadPersonBirthdays() async {
  final db = Supabase.instance.client;
  final me = db.auth.currentUser?.id;
  if (me == null) return const [];
  final out = <SpecialDate>[];
  try {
    final mine = await db
        .from('account_birthdays')
        .select('month,day,year')
        .eq('user_id', me)
        .maybeSingle();
    if (mine != null) {
      out.add(
        SpecialDate.fromRow({
          ...mine,
          'id': 'birthday-$me',
          'kind': 'birthday',
          'person_id': me,
        }),
      );
    }
    final theirs = await db.rpc('partner_birthday');
    for (final r in (theirs as List? ?? const [])) {
      final row = Map<String, dynamic>.from(r as Map);
      out.add(
        SpecialDate.fromRow({
          ...row,
          'id': 'birthday-${row['person_id']}',
          'kind': 'birthday',
        }),
      );
    }
  } catch (_) {
    /* birthdays are optional */
  }
  return out;
}

/// R69 (Ahmed): a configuration, not another way into Occasions. Built-in
/// places wait to be filled — your birthday, your partner's birthday, your
/// anniversary — and you can add your own special dates. They show in the
/// calendar every year and can start an occasion plan.
enum SpecialDateAction { birthday, anniversary, custom }

typedef _Draft = ({
  String title,
  int month,
  int day,
  int? year,
  bool? share,
  bool? shareYear,
});

/// All controls share one draft. Closing the page never changes a saved date
/// or toggles birthday visibility behind the user's back.
class _DateEditor extends StatefulWidget {
  const _DateEditor({
    required this.title,
    required this.current,
    this.custom = false,
    this.share,
    this.shareYear,
    this.anniversary = false,
  });
  final String title;
  final SpecialDate? current;
  final bool custom, anniversary;
  final bool? share, shareYear;
  @override
  State<_DateEditor> createState() => _DateEditorState();
}

class _DateEditorState extends State<_DateEditor> {
  late final name = TextEditingController(text: widget.current?.title ?? '');
  late final initial = widget.current == null
      ? null
      : DateTime(
          widget.current!.year ?? 2000,
          widget.current!.month,
          widget.current!.day,
        );
  late DateTime? date = initial;
  late bool year = widget.current == null || widget.current!.year != null;
  late bool pickedYear = year;
  Future<void> chooseDate({bool include = false}) async {
    FocusManager.instance.primaryFocus?.unfocus();
    final chosen = await showDatePicker(
      context: context,
      initialDate: date ?? DateTime.now(),
      firstDate: DateTime(1900),
      lastDate: DateTime(2100, 12, 31),
    );
    if (!mounted || chosen == null) return;
    setState(() {
      date = chosen;
      pickedYear = include;
      year = include;
    });
  }

  late bool share = widget.share ?? false;
  late bool includeYear = widget.shareYear ?? false;
  @override
  void dispose() {
    name.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final ar = OneSpacePhrases.arabic;
    final current = widget.current;
    return EditorScaffold(
      title: widget.title,
      illustration: widget.anniversary
          ? Icons.favorite_border
          : Icons.auto_awesome_rounded,
      isNew: current == null,
      isChanged: () =>
          date != initial ||
          (widget.custom && name.text.trim() != (current?.title ?? '')) ||
          year != (current == null || current.year != null) ||
          share != (widget.share ?? false) ||
          includeYear != (widget.shareYear ?? false),
      isComplete: () =>
          date != null && (!widget.custom || name.text.trim().isNotEmpty),
      listenTo: [name],
      onSave: () => Navigator.of(context).pop<_Draft>((
        title: name.text.trim(),
        month: date!.month,
        day: date!.day,
        year: year ? date!.year : null,
        share: widget.share == null ? null : share,
        shareYear: widget.share == null ? null : share && year && includeYear,
      )),
      saveLabel: widget.custom
          ? (ar ? 'حفظ التاريخ' : 'Save date')
          : widget.anniversary
          ? (ar ? 'حفظ الذكرى' : 'Save anniversary')
          : (ar ? 'حفظ الميلاد' : 'Save birthday'),
      body: ListView(
        padding: const EdgeInsets.all(18),
        children: [
          if (widget.custom) ...[
            LeadField(
              controller: name,
              label: ar ? 'بماذا نحتفل؟' : 'What are we celebrating?',
              hint: ar ? 'اختر اسمًا لهذا اليوم' : 'Give this day a name',
              maxLength: 120,
            ),
            const SizedBox(height: 12),
          ],
          if (year)
            DateField(
              label: tt('Date'),
              value: date,
              required: true,
              first: DateTime(1900),
              last: DateTime(2100, 12, 31),
              onChanged: (v) => setState(() {
                date = v;
                pickedYear = true;
              }),
            )
          else
            ListTile(
              leading: const SpaceIcon(Icons.event_outlined),
              title: Text(tt('Date')),
              subtitle: Text(
                date == null
                    ? tt('Choose')
                    : MaterialLocalizations.of(context)
                          .formatShortMonthDay(date!),
              ),
              trailing: const SpaceIcon(Icons.edit_calendar_outlined),
              onTap: () => chooseDate(),
            ),
          SwitchListTile(
            title: Text(tt('Keep the year')),
            subtitle: Text(
              year
                  ? (ar
                        ? 'يمكن للتطبيق حساب السنوات.'
                        : 'OneSpace can count the years.')
                  : (ar
                        ? 'سيتم حفظ اليوم والشهر فقط.'
                        : 'Only the day and month will be saved.'),
            ),
            value: year,
            onChanged: (v) {
              // The leap-year reference for a month/day is never a birth year.
              if (v && !pickedYear && date != null) {
                chooseDate(include: true);
                return;
              }
              setState(() {
                year = v;
                if (!v) includeYear = false;
              });
            },
          ),
          if (widget.share != null) ...[
            SwitchListTile(
              key: const Key('qaShareBirthday'),
              title: Text(tt('Show my birthday to my partner')),
              value: share,
              onChanged: (v) => setState(() {
                share = v;
                if (!v) includeYear = false;
              }),
            ),
            if (share && year)
              SwitchListTile(
                key: const Key('qaShareBirthYear'),
                title: Text(tt('Also show my birth year')),
                value: includeYear,
                onChanged: (v) => setState(() => includeYear = v),
              ),
          ],
        ],
      ),
    );
  }
}

class SpecialDatesScreen extends StatefulWidget {
  const SpecialDatesScreen({super.key, this.action});
  final SpecialDateAction? action;
  @override
  State<SpecialDatesScreen> createState() => _SpecialDatesScreenState();
}

class _SpecialDatesScreenState extends State<SpecialDatesScreen> {
  final db = Supabase.instance.client;
  String? space, error, myName;
  SpacePeople? people;
  List<SpecialDate> dates = [];
  bool loading = true, busy = false;
  // QA: my birthday's sharing choices (both default to off).
  bool shareBirthday = false, shareYear = false, hasBirthday = false;

  @override
  void initState() {
    super.initState();
    load().then((_) async {
      if (!mounted ||
          error != null ||
          ModalRoute.of(context)?.isCurrent != true) {
        return;
      }
      final action = widget.action;
      final person = people;
      if (action == null || person == null) return;
      if (action == SpecialDateAction.birthday) {
        if (OneSpaceEnv.usesLegacyBackend) {
          await setSlot('birthday', 'Your birthday', person: person.me);
        } else {
          await setMyBirthday();
        }
      } else if (space != null) {
        if (action == SpecialDateAction.anniversary) {
          await setSlot('anniversary', 'Our anniversary');
        } else {
          await editCustom();
        }
      }
    });
  }

  Future<void> load() async {
    try {
      // Always re-check the partner here: a former partner's birthday slot
      // must disappear as soon as the pairing ends.
      SpacePeople.reset();
      final id = await CurrentSpaceCache.instance.get(refresh: true);
      final me = db.auth.currentUser?.id;
      // D149 (speed): the four look-ups in one round (still fresh, see above).
      final round = await Future.wait<dynamic>([
        SpacePeople.load(),
        me == null
            ? Future<dynamic>.value(null)
            : db
                  .from('profiles')
                  .select('display_name')
                  .eq('id', me)
                  .maybeSingle(),
        loadSpecialDates(),
        OneSpaceEnv.usesLegacyBackend || me == null
            ? Future<dynamic>.value(null)
            : db
                  .from('account_birthdays')
                  .select('share_with_partner,share_year')
                  .eq('user_id', me)
                  .maybeSingle(),
      ]);
      final p = round[0] as SpacePeople?;
      final mineRow = round[1] as Map<String, dynamic>?;
      final mine = mineRow == null
          ? null
          : (mineRow['display_name'] ?? '')
                .toString()
                .trim()
                .split(RegExp(r'\s+'))
                .first;
      final list = round[2] as List<SpecialDate>;
      if (!OneSpaceEnv.usesLegacyBackend && me != null) {
        final row = round[3] as Map<String, dynamic>?;
        hasBirthday = row != null;
        shareBirthday = row?['share_with_partner'] == true;
        shareYear = row?['share_year'] == true;
      }
      if (!mounted) return;
      setState(() {
        space = id;
        people = p;
        myName = (mine ?? '').isEmpty ? null : mine;
        dates = list;
        loading = false;
        error = null;
      });
    } catch (_) {
      if (mounted) {
        setState(() {
          loading = false;
          error = 'Could not load your special dates.';
        });
      }
    }
  }

  SpecialDate? find(String kind, [String? person]) {
    final found = dates.where(
      (d) => d.kind == kind && (person == null || d.personId == person),
    );
    // The date we share comes first; one I kept private is only a fallback.
    return found.where((d) => d.spaceId == space).firstOrNull ??
        found.firstOrNull;
  }

  /// Saved while I had no partner: only I see it until I choose to share it.
  bool onlyMine(SpecialDate d) =>
      people?.paired == true && d.spaceId != null && d.spaceId != space;

  Future<void> share(SpecialDate d) => run(() async {
    await db
        .from('space_special_dates')
        .update({'space_id': space})
        .eq('id', d.id);
  });

  Future<_Draft?> askDate({
    SpecialDate? current,
    required String title,
    bool custom = false,
    bool birthday = false,
    bool anniversary = false,
  }) {
    final canShare = birthday && people?.paired == true;
    return Navigator.of(context).push<_Draft>(
      MaterialPageRoute<_Draft>(
        builder: (_) => _DateEditor(
          current: current,
          title: title,
          custom: custom,
          anniversary: anniversary,
          share: canShare ? shareBirthday : null,
          shareYear: canShare ? shareYear : null,
        ),
      ),
    );
  }

  Future<void> run(Future<void> Function() work) async {
    if (busy) return;
    setState(() {
      busy = true;
      error = null;
    });
    try {
      await work();
      await load();
    } on PostgrestException catch (e) {
      if (mounted) setState(() => error = e.message);
    } catch (_) {
      if (mounted) setState(() => error = 'Could not save. Please try again.');
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  /// QA: my birthday is mine, saved on my account.
  Future<void> setMyBirthday() async {
    final me = db.auth.currentUser?.id;
    if (me == null) return;
    final current = find('birthday', me);
    final picked = await askDate(
      current: current,
      title: 'Your birthday',
      birthday: true,
    );
    if (picked == null || !mounted) return;
    final partner = people?.partnerId;
    await run(() async {
      // An open editor must never turn sharing back on for a new partner.
      if (picked.share == true) {
        final fresh = await CurrentSpaceCache.instance.get(refresh: true);
        SpacePeople.reset();
        final currentPeople = await SpacePeople.load();
        if (fresh == null ||
            fresh != space ||
            partner == null ||
            currentPeople?.me != me ||
            currentPeople?.partnerId != partner) {
          throw StateError('Space changed');
        }
      }
      if (!mounted || db.auth.currentUser?.id != me) return;
      await db.from('account_birthdays').upsert({
        'user_id': me,
        'month': picked.month,
        'day': picked.day,
        'year': picked.year,
        'share_with_partner': ?picked.share,
        'share_year': ?picked.shareYear,
        'updated_at': DateTime.now().toUtc().toIso8601String(),
      });
    });
  }

  Future<void> setSlot(String kind, String title, {String? person}) async {
    final s = space;
    if (s == null) return;
    final current = find(kind, person);
    final picked = await askDate(
      current: current,
      title: title,
      anniversary: kind == 'anniversary',
    );
    if (picked == null || !mounted) return;
    await run(() async {
      final values = {
        'month': picked.month,
        'day': picked.day,
        'year': picked.year,
      };
      if (current != null) {
        await db
            .from('space_special_dates')
            .update(values)
            .eq('id', current.id);
      } else {
        await db.from('space_special_dates').insert({
          ...values,
          'space_id': s,
          'kind': kind,
          'person_id': ?person,
        });
      }
    });
  }

  Future<void> remove(SpecialDate d) async {
    if (!OneSpaceEnv.usesLegacyBackend && d.kind == 'birthday') {
      await run(() async {
        await db
            .from('account_birthdays')
            .delete()
            .eq('user_id', db.auth.currentUser!.id);
      });
      return;
    }
    await run(() async {
      await db
          .from('space_special_dates')
          .update({'archived_at': DateTime.now().toUtc().toIso8601String()})
          .eq('id', d.id);
    });
  }

  Future<void> editCustom([SpecialDate? d]) async {
    final s = space;
    if (s == null) return;
    final picked = await askDate(
      current: d,
      title: OneSpacePhrases.arabic ? 'تاريخ مميز' : 'Special date',
      custom: true,
    );
    if (picked == null || !mounted) return;
    final title = picked.title;
    await run(() async {
      final values = {
        'title': title,
        'month': picked.month,
        'day': picked.day,
        'year': picked.year,
      };
      if (d != null) {
        await db.from('space_special_dates').update(values).eq('id', d.id);
      } else {
        await db.from('space_special_dates').insert({
          ...values,
          'space_id': s,
          'kind': 'custom',
        });
      }
    });
  }

  String nameOf(String? id) {
    final p = people;
    if (id != null && id == p?.me) return myName ?? '';
    return p?.partnerName ?? 'Partner';
  }

  Widget slot({
    required IconData icon,
    required String title,
    required SpecialDate? value,
    required VoidCallback onTap,
    VoidCallback? onRemove,
    String? empty,
    bool readOnly = false,
  }) {
    final theme = Theme.of(context);
    final loc = MaterialLocalizations.of(context);
    String text = tt(empty ?? 'Tap to add');
    if (value != null) {
      final next = SpecialDateRules.nextOn(value, DateTime.now());
      final shown = value.year != null
          ? DateTime(value.year!, value.month, value.day)
          : next;
      final m = SpecialDateRules.milestone(value, next);
      text =
          (value.year != null
              ? loc.formatMediumDate(shown)
              : '${value.day} ${tt(OnespaceMonths.name(value.month))}') +
          (m == null ? '' : ' · ${tt('next:')} ${tt(m)}') +
          (onlyMine(value) ? ' · ${tt('Only me')}' : '');
    }
    return Material(
      type: MaterialType.transparency,
      child: ListTile(
        contentPadding: const EdgeInsets.symmetric(horizontal: 3, vertical: 6),
        leading: AccountGlyph(icon, inverted: value != null),
        title: Text(tt(title)),
        subtitle: Text(
          text,
          style: value == null ? TextStyle(color: theme.hintColor) : null,
        ),
        trailing: readOnly
            ? null
            : value == null
            ? const SpaceIcon(Icons.add_circle_outline)
            : onRemove == null
            ? const SpaceIcon(Icons.edit_outlined)
            : PopupMenuButton<String>(
                tooltip: tt('More'),
                onSelected: (v) {
                  if (v == 'edit') {
                    onTap();
                  } else if (v == 'share') {
                    share(value);
                  } else if (v == 'counter' && space != null) {
                    CounterSourceActions.open(
                      context,
                      space!,
                      CounterSource.special(
                        value,
                        people,
                        sharedSpaceId: people?.paired == true ? space : null,
                      ),
                    );
                  } else {
                    onRemove();
                  }
                },
                itemBuilder: (_) => [
                  PopupMenuItem(value: 'edit', child: Text(tt('Change'))),
                  if (onlyMine(value))
                    PopupMenuItem(
                      value: 'share',
                      child: Text(tt('Share with my partner')),
                    ),
                  PopupMenuItem(
                    value: 'counter',
                    child: Row(
                      children: [
                        const SpaceIcon(Icons.hourglass_bottom_outlined),
                        const SizedBox(width: 8),
                        Text(tt('Add to counters')),
                      ],
                    ),
                  ),
                  PopupMenuItem(value: 'remove', child: Text(tt('Remove'))),
                ],
              ),
        onTap: busy || readOnly ? null : onTap,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final p = people;
    final custom = dates.where((d) => d.kind == 'custom').toList();
    final mine = p == null ? null : find('birthday', p.me);
    final theirs = p?.partnerId == null ? null : find('birthday', p!.partnerId);
    final anniversary = find('anniversary');
    return Scaffold(
      appBar: AppBar(
        title: Text(OneSpacePhrases.arabic ? 'تواريخ مميزة' : 'Special dates'),
      ),
      body: SafeArea(
        child: loading
            ? const Center(child: CircularProgressIndicator())
            : ListView(
                padding: const EdgeInsets.all(16),
                children: [
                  EditorHeading(
                    title: tt('Birthdays, anniversary & special dates'),
                    icon: Icons.auto_awesome_rounded,
                    detail: tt(
                      'Fill these once. They show in the calendar every year, and you can start planning an occasion from any of them.',
                    ),
                  ),
                  const SizedBox(height: 14),
                  if (!OneSpaceEnv.usesLegacyBackend && p != null)
                    ..._qaBirthdays(theme, p, mine, theirs),
                  if (space == null)
                    Text(tt('Could not load your special dates.'))
                  else ...[
                    if (OneSpaceEnv.usesLegacyBackend) ...[
                      AccountSectionTitle(tt('Birthdays')),
                      if (p != null)
                        slot(
                          icon: Icons.cake_outlined,
                          title: 'Your birthday',
                          value: mine,
                          onTap: () => setSlot(
                            'birthday',
                            'Your birthday',
                            person: p.me,
                          ),
                          onRemove: mine == null ? null : () => remove(mine),
                        ),
                      if (p?.partnerId != null)
                        slot(
                          icon: Icons.cake_outlined,
                          title: "${p!.partnerName}'s birthday",
                          value: theirs,
                          onTap: () => setSlot(
                            'birthday',
                            "${p.partnerName}'s birthday",
                            person: p.partnerId,
                          ),
                          onRemove: theirs == null
                              ? null
                              : () => remove(theirs),
                        ),
                    ],
                    const SizedBox(height: 12),
                    AccountSectionTitle(tt('Us')),
                    slot(
                      icon: Icons.favorite_border,
                      title: 'Our anniversary',
                      value: anniversary,
                      onTap: () => setSlot('anniversary', 'Our anniversary'),
                      onRemove: anniversary == null
                          ? null
                          : () => remove(anniversary),
                    ),
                    const SizedBox(height: 12),
                    Row(
                      children: [
                        Expanded(
                          child: AccountSectionTitle(
                            tt(
                              p?.paired == true
                                  ? 'Our own special dates'
                                  : 'My special dates',
                            ),
                          ),
                        ),
                        TextButton.icon(
                          onPressed: busy ? null : () => editCustom(),
                          icon: const SpaceIcon(Icons.add),
                          label: Text(tt('Add')),
                        ),
                      ],
                    ),
                    if (custom.isEmpty)
                      Padding(
                        padding: const EdgeInsets.symmetric(vertical: 6),
                        child: Text(
                          tt(
                            'First date, the day you met, adoption day, moving-in day… add the days that matter to you.',
                          ),
                          style: theme.textTheme.bodySmall,
                        ),
                      ),
                    for (final d in custom)
                      slot(
                        icon: Icons.star_outline,
                        title: d.title,
                        value: d,
                        onTap: () => editCustom(d),
                        onRemove: () => remove(d),
                      ),
                  ],
                  if (error != null)
                    Padding(
                      padding: const EdgeInsets.only(top: 10),
                      child: Text(
                        tt(error!),
                        style: TextStyle(color: theme.colorScheme.error),
                      ),
                    ),
                ],
              ),
      ),
    );
  }
}

extension on _SpecialDatesScreenState {
  /// QA: each person keeps their own birthday and decides what the partner sees.
  List<Widget> _qaBirthdays(
    ThemeData theme,
    SpacePeople p,
    SpecialDate? mine,
    SpecialDate? theirs,
  ) => [
    AccountSectionTitle(tt('Birthdays')),
    slot(
      icon: Icons.cake_outlined,
      title: 'Your birthday',
      value: mine,
      onTap: setMyBirthday,
      onRemove: mine == null ? null : () => remove(mine),
    ),
    if (hasBirthday)
      Padding(
        padding: const EdgeInsets.all(12),
        child: Text(
          p.paired && shareBirthday
              ? shareYear && mine?.year != null
                    ? (OneSpacePhrases.arabic
                          ? 'يظهر تاريخ الميلاد بالكامل للشريك.'
                          : 'Your partner can see your full birthday.')
                    : (OneSpacePhrases.arabic
                          ? 'يظهر اليوم والشهر فقط للشريك.'
                          : 'Your partner can see the day and month.')
              : (OneSpacePhrases.arabic
                    ? 'أنت وحدك من يرى تاريخ ميلادك.'
                    : 'Only you can see your birthday.'),
          style: theme.textTheme.bodySmall,
        ),
      ),
    if (p.partnerId != null)
      slot(
        icon: Icons.cake_outlined,
        title: "${p.partnerName}'s birthday",
        value: theirs,
        empty: '${p.partnerName} has not shared their birthday',
        readOnly: true,
        onTap: () {},
      ),
    const SizedBox(height: 12),
  ];
}

/// Month names for "14 March" when the year is not kept.
class OnespaceMonths {
  const OnespaceMonths._();
  static const _en = [
    'January',
    'February',
    'March',
    'April',
    'May',
    'June',
    'July',
    'August',
    'September',
    'October',
    'November',
    'December',
  ];
  static String name(int month) => _en[(month - 1).clamp(0, 11)];
}
