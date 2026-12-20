import 'package:onespace/theme/space_icon.dart';
import 'package:material_ui/material_ui.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'current_space_cache.dart';
import 'app_env.dart';

import 'package:onespace/l10n/phrases.dart';

/// R57 (Ahmed, 15 Nov): one form language for every editor.
///
/// * Small sets (≤ 6 options) → [ChoiceRow] (chips).
/// * Long sets → [ChoicePickerField] (one tile that opens a searchable list).
/// * No dropdowns.
/// * Visibility and ownership live in [MetaStrip] above Cancel/Save.
/// * Deadlines belong in a [DateField] alongside scheduling controls.

// Pickers can also be opened by assistive activation without a touch event.
// Keep keyboard focus on a trigger reached through Tab, but do not return
// focus to an unrelated text field after a picker is closed.
void _releaseTextFocus() {
  final focus = FocusManager.instance.primaryFocus;
  if (focus?.context?.findAncestorStateOfType<EditableTextState>() != null) {
    focus!.unfocus();
  }
}

/// Who is in the space: me and my partner (with the name I use for them).
class SpacePeople {
  const SpacePeople({
    required this.me,
    this.partnerId,
    this.partnerName = 'Partner',
  });
  final String me;
  final String? partnerId;
  final String partnerName;

  /// True when a current partner shares the space with me.
  bool get paired => partnerId != null;

  static SpacePeople? _cached;
  static DateTime? _cachedAt;
  static bool _watching = false;
  static Future<SpacePeople?> load() async {
    // A partner joining or leaving changes who "partner" is: forget the cache.
    if (!_watching) {
      _watching = true;
      CurrentSpaceCache.paired.addListener(reset);
    }
    final SupabaseClient db;
    try {
      db = Supabase.instance.client;
    } catch (_) {
      return null;
    }
    final me = db.auth.currentUser?.id;
    if (me == null) return null;
    // The partner may leave from their own phone, so never trust an old
    // answer for long: re-check membership after 2 minutes (D148; was 20 s,
    // which re-asked on almost every screen). Pairing changes on this phone
    // clear the cache at once, and the server checks every shared action.
    if (_cached != null &&
        _cached!.me == me &&
        _cachedAt != null &&
        DateTime.now().difference(_cachedAt!) < const Duration(minutes: 2)) {
      return _cached;
    }
    try {
      final space = await CurrentSpaceCache.instance.get(
        refresh: _cached != null,
      );
      if (space == null) return SpacePeople(me: me);
      final rows = await db
          .from('space_members')
          .select('user_id')
          .eq('space_id', space);
      final partner = rows
          .map((r) => r['user_id']?.toString())
          .where((id) => id != null && id != me)
          .firstOrNull;
      var name = 'Partner';
      if (partner != null) {
        // D148: both profiles in one request.
        final rows = await db
            .from('profiles')
            .select('id,partner_label,display_name')
            .inFilter('id', [me, partner]);
        Map<String, dynamic>? row(String id) =>
            rows.where((r) => r['id']?.toString() == id).firstOrNull;
        final label = row(me)?['partner_label']?.toString().trim() ?? '';
        if (label.isNotEmpty) {
          name = label;
        } else {
          final first = (row(partner)?['display_name']?.toString().trim() ?? '')
              .split(RegExp(r'\s+'))
              .first;
          if (first.isNotEmpty) name = first;
        }
      }
      CurrentSpaceCache.paired.value = partner != null;
      _cachedAt = DateTime.now();
      return _cached = SpacePeople(
        me: me,
        partnerId: partner,
        partnerName: name,
      );
    } catch (_) {
      return SpacePeople(me: me);
    }
  }

  /// Forget the cache (sign-out, partner change).
  static void reset() {
    _cached = null;
    _cachedAt = null;
  }
}

/// The values the [MetaStrip] edits.
class MetaValues {
  const MetaValues({this.shared = true, this.belongsTo, this.date});
  final bool shared;

  /// null = both of us; otherwise a user id.
  final String? belongsTo;
  final DateTime? date;

  MetaValues copyWith({
    bool? shared,
    Object? belongsTo = _keep,
    Object? date = _keep,
  }) => MetaValues(
    shared: shared ?? this.shared,
    belongsTo: identical(belongsTo, _keep)
        ? this.belongsTo
        : belongsTo as String?,
    date: identical(date, _keep) ? this.date : date as DateTime?,
  );
  static const _keep = Object();

  /// The linked rules: a private item belongs to me; an item that belongs to
  /// my partner must be shared (otherwise they could never see it).

  String get signature => '$shared|$belongsTo|${date?.toIso8601String()}';
}

/// Pure rules behind the strip (tested).
class MetaRules {
  const MetaRules._();
  static MetaValues setShared(MetaValues v, bool shared, String me) => shared
      ? v.copyWith(shared: true)
      : v.copyWith(shared: false, belongsTo: me);

  /// "Both of us" or my partner can only be chosen for a shared item.
  static MetaValues setBelongsTo(MetaValues v, String? who, String me) =>
      who != me
      ? v.copyWith(belongsTo: who, shared: true)
      : v.copyWith(belongsTo: who);
  static String belongsLabel(String? who, SpacePeople? people) => who == null
      ? 'Both of us'
      : who == people?.me
      ? 'Me'
      : (people?.partnerName ?? 'Partner');
}

/// The three fixed chips above Cancel/Save.
class MetaStrip extends StatelessWidget {
  const MetaStrip({
    super.key,
    required this.value,
    required this.onChanged,
    this.people,
    this.showVisibility = true,
    this.showBelongs = true,
    this.showDate = true,
    this.dateLabel = 'Date',
    this.withTime = false,
    this.enabled = true,
    this.extras = const [],
    this.linked = true,
    this.personal = false,
  });

  /// QA: the item lives in my personal space, so it can only be "Only me".
  /// The visibility chip still shows "Shared" (disabled) so people learn it
  /// exists in the shared space.
  final bool personal;

  /// false: who can see it and who it is for are chosen independently
  /// (calendar events: a private event can still be for both of us).
  final bool linked;

  /// false = shown but not changeable (e.g. who can see a saved reminder).
  final bool enabled;

  /// R66: extra chips that live in the strip too (e.g. Pin on notes).
  final List<Widget> extras;
  final MetaValues value;
  final ValueChanged<MetaValues> onChanged;
  final SpacePeople? people;
  final bool showVisibility, showBelongs, showDate, withTime;
  final String dateLabel;

  Future<void> _pickDate(BuildContext context) async {
    _releaseTextFocus();
    final now = DateTime.now();
    final first = DateTime(now.year - 2);
    final last = DateTime(now.year + 10);
    final day = await showDatePicker(
      context: context,
      initialDate: _pickerStart(value.date ?? now, first, last),
      firstDate: first,
      lastDate: last,
    );
    if (day == null || !context.mounted) return;
    var picked = day;
    if (withTime) {
      final t = await showTimePicker(
        context: context,
        initialTime: TimeOfDay.fromDateTime(
          value.date ?? now.add(const Duration(hours: 1)),
        ),
      );
      if (t == null) return;
      picked = DateTime(day.year, day.month, day.day, t.hour, t.minute);
    }
    if (context.mounted) onChanged(value.copyWith(date: picked));
  }

  @override
  Widget build(BuildContext context) {
    final me = people?.me ?? '';
    final loc = MaterialLocalizations.of(context);
    final chips = <Widget>[
      if (showVisibility)
        ValueListenableBuilder<bool?>(
          valueListenable: CurrentSpaceCache.paired,
          builder: (context, paired, _) {
            // QA: alone in a space, new content is "Only me" and "Shared" is
            // unavailable until a partner joins. Existing records keep theirs.
            final privateOnly =
                !OneSpaceEnv.usesLegacyBackend && (personal || paired == false);
            final soloNew = privateOnly && enabled;
            if (soloNew && value.shared) {
              WidgetsBinding.instance.addPostFrameCallback((_) {
                if (value.shared) {
                  onChanged(
                    linked
                        ? MetaRules.setShared(value, false, me)
                        : value.copyWith(shared: false),
                  );
                }
              });
            }
            return _MenuChip<bool>(
              enabled: enabled,
              icon: value.shared ? Icons.people_outline : Icons.lock_outline,
              label: value.shared ? tt('Shared') : tt('Only me'),
              tooltip: tt('Who can see it'),
              options: const {true: 'Shared', false: 'Only me'},
              icons: const {
                true: Icons.people_outline,
                false: Icons.lock_outline,
              },
              disabled: privateOnly ? const {true} : const {},
              selected: value.shared,
              onSelected: (v) => onChanged(
                linked
                    ? MetaRules.setShared(value, v, me)
                    : value.copyWith(shared: v),
              ),
            );
          },
        ),
      if (showBelongs)
        ValueListenableBuilder<bool?>(
          valueListenable: CurrentSpaceCache.paired,
          builder: (context, paired, _) {
            // QA: with no partner (alone, or after a separation) only "Me" can
            // be chosen for new items, and a former partner is never listed.
            // A private item in my personal space is mine alone (calendar
            // events, which are not linked, may still be for both of us).
            final solo =
                !OneSpaceEnv.usesLegacyBackend &&
                (paired == false || (personal && linked));
            final partnerId = solo ? null : people?.partnerId;
            return _MenuChip<String>(
              enabled: enabled,
              icon: value.belongsTo == null
                  ? Icons.group_outlined
                  : Icons.person_outline,
              label: MetaRules.belongsLabel(value.belongsTo, people),
              tooltip: tt('Belongs to'),
              options: {
                '': 'Both of us',
                if (me.isNotEmpty) me: 'Me',
                if (partnerId != null) partnerId: people!.partnerName,
              },
              icons: {
                '': Icons.group_outlined,
                if (me.isNotEmpty) me: Icons.person_outline,
                if (partnerId != null) partnerId: Icons.favorite_border,
              },
              disabled: solo && enabled ? const {''} : const {},
              selected: value.belongsTo ?? '',
              onSelected: (v) => onChanged(
                linked
                    ? MetaRules.setBelongsTo(value, v.isEmpty ? null : v, me)
                    : value.copyWith(belongsTo: v.isEmpty ? null : v),
              ),
            );
          },
        ),
      if (showDate)
        InputChip(
          avatar: const SpaceIcon(Icons.event_outlined, size: 18),
          label: Text(
            value.date == null
                ? (OneSpacePhrases.arabic
                      ? '${tt('Add')} ${tt(dateLabel)}'
                      : 'Add ${dateLabel.toLowerCase()}')
                : tt(
                    value.date == null
                        ? ''
                        : withTime
                        ? '${loc.formatShortDate(value.date!)} ${loc.formatTimeOfDay(TimeOfDay.fromDateTime(value.date!))}'
                        : loc.formatShortDate(value.date!),
                  ),
          ),
          tooltip: tt(dateLabel),
          onPressed: () => _pickDate(context),
          onDeleted: value.date == null
              ? null
              : () => onChanged(value.copyWith(date: null)),
        ),
      ...extras,
    ];
    if (chips.isEmpty) return const SizedBox.shrink();
    return Wrap(
      spacing: 7,
      runSpacing: 2,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: chips,
    );
  }
}

class _MenuChip<T> extends StatelessWidget {
  const _MenuChip({
    required this.icon,
    required this.label,
    required this.tooltip,
    required this.options,
    required this.selected,
    required this.onSelected,
    this.icons = const {},
    this.enabled = true,
    this.disabled = const {},
  });
  final bool enabled;

  /// Options shown but not selectable (e.g. "Shared" before a partner joins).
  final Set<T> disabled;
  final IconData icon;
  final String label, tooltip;
  final Map<T, String> options;
  final Map<T, IconData> icons;
  final T selected;
  final ValueChanged<T> onSelected;
  @override
  Widget build(BuildContext context) => !enabled
      ? Tooltip(
          message: '$tooltip (${tt('set when it was created')})',
          child: Chip(
            avatar: SpaceIcon(icon, size: 18),
            label: Text(tt(label)),
          ),
        )
      : PopupMenuButton<T>(
          tooltip: tooltip,
          onOpened: _releaseTextFocus,
          initialValue: selected,
          onSelected: onSelected,
          itemBuilder: (_) => [
            for (final e in options.entries)
              CheckedPopupMenuItem<T>(
                value: e.key,
                checked: e.key == selected,
                enabled: !disabled.contains(e.key),
                child: Row(
                  children: [
                    if (icons[e.key] != null) ...[
                      SpaceIcon(icons[e.key], size: 20),
                      const SizedBox(width: 10),
                    ],
                    Flexible(child: Text(tt(e.value))),
                  ],
                ),
              ),
          ],
          child: Chip(
            avatar: SpaceIcon(icon, size: 18),
            label: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Flexible(child: Text(tt(label))),
                const SizedBox(width: 2),
                const SpaceIcon(Icons.arrow_drop_down, size: 18),
              ],
            ),
          ),
        );
}

/// A labelled row of choice chips (≤ 6 options).
class ChoiceRow<T> extends StatelessWidget {
  const ChoiceRow({
    super.key,
    required this.label,
    required this.options,
    required this.selected,
    required this.onSelected,
    this.icons = const {},
    this.required = false,
    this.allowNone = false,
  });
  final String label;
  final Map<T, String> options;
  final Map<T, IconData> icons;
  final T? selected;
  final ValueChanged<T?> onSelected;
  final bool required, allowNone;
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 14),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          tt(required ? '$label *' : label),
          style: Theme.of(context).textTheme.labelLarge,
        ),
        const SizedBox(height: 6),
        Wrap(
          spacing: 8,
          runSpacing: 6,
          children: [
            for (final e in options.entries)
              ChoiceChip(
                avatar: icons[e.key] == null
                    ? null
                    : SpaceIcon(icons[e.key], size: 18),
                showCheckmark: false,
                label: Text(tt(e.value)),
                selected: selected == e.key,
                onSelected: (on) =>
                    onSelected(on ? e.key : (allowNone ? null : e.key)),
              ),
          ],
        ),
      ],
    ),
  );
}

/// A long list (category, currency, time zone…): one tile showing the
/// choice; tapping opens a searchable list in a bottom sheet.
class ChoicePickerField<T> extends StatelessWidget {
  const ChoicePickerField({
    super.key,
    required this.label,
    required this.options,
    required this.selected,
    required this.onSelected,
    this.icon,
    this.icons = const {},
    this.required = false,
    this.noneLabel,
    this.shownAs,
    this.enabled = true,
  });
  final String label;
  final Map<T, String> options;

  /// Optional short text for the closed field (e.g. only the currency code);
  /// the list still shows the full names.
  final String Function(T value)? shownAs;
  final Map<T, IconData> icons;
  final T? selected;
  final ValueChanged<T?> onSelected;
  final IconData? icon;
  final bool required;

  /// When set, the list starts with this "none" choice (selected = null).
  final bool enabled;
  final String? noneLabel;

  Future<void> _open(BuildContext context) async {
    _releaseTextFocus();
    final result = await showModalBottomSheet<_Pick<T>>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      useSafeArea: true,
      builder: (_) => _PickerSheet<T>(
        title: label,
        options: options,
        icons: icons,
        selected: selected,
        noneLabel: noneLabel,
      ),
    );
    if (context.mounted && result != null) onSelected(result.value);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final T? value = selected;
    final text = value == null
        ? (noneLabel ?? 'Choose')
        : (shownAs != null ? shownAs!(value) : (options[value] ?? 'Choose'));
    return Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: InkWell(
        borderRadius: BorderRadius.circular(19),
        onTap: enabled ? () => _open(context) : null,
        child: InputDecorator(
          decoration: InputDecoration(
            enabled: enabled,
            labelText: tt(required ? '$label *' : label),
            prefixIcon: SpaceIcon(
              icons[selected] ?? icon ?? Icons.list_alt_outlined,
            ),
            suffixIcon: const SpaceIcon(Icons.keyboard_arrow_down_rounded),
          ),
          child: Text(tt(text), style: theme.textTheme.bodyLarge),
        ),
      ),
    );
  }
}

class _Pick<T> {
  const _Pick(this.value);
  final T? value;
}

class _PickerSheet<T> extends StatefulWidget {
  const _PickerSheet({
    required this.title,
    required this.options,
    required this.icons,
    required this.selected,
    this.noneLabel,
  });
  final String title;
  final Map<T, String> options;
  final Map<T, IconData> icons;
  final T? selected;
  final String? noneLabel;
  @override
  State<_PickerSheet<T>> createState() => _PickerSheetState<T>();
}

class _PickerSheetState<T> extends State<_PickerSheet<T>> {
  String q = '';
  @override
  Widget build(BuildContext context) {
    final query = q.trim().toLowerCase();
    final entries = widget.options.entries
        .where(
          (entry) =>
              query.isEmpty || tt(entry.value).toLowerCase().contains(query),
        )
        .toList();
    final searchable = widget.options.length > 8;
    // Keep the search and the choices on a single scrollable surface. The
    // keyboard can leave less space than the combined title and search field.
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: SafeArea(
        top: false,
        child: ConstrainedBox(
          constraints: BoxConstraints(
            maxHeight: MediaQuery.sizeOf(context).height * .76,
          ),
          child: ListView(
            shrinkWrap: true,
            keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
            padding: const EdgeInsetsDirectional.fromSTEB(14, 0, 14, 14),
            children: [
              Semantics(
                header: true,
                child: Text(
                  tt(widget.title),
                  style: Theme.of(context).textTheme.headlineSmall,
                ),
              ),
              if (searchable)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 10),
                  child: TextField(
                    onChanged: (v) => setState(() => q = v),
                    textInputAction: TextInputAction.search,
                    decoration: InputDecoration(
                      prefixIcon: const SpaceIcon(Icons.search),
                      hintText: tt('Search'),
                      isDense: true,
                    ),
                  ),
                ),
              if (widget.noneLabel != null && query.isEmpty)
                ListTile(
                  leading: const SpaceIcon(Icons.remove_circle_outline),
                  title: Text(tt(widget.noneLabel!)),
                  selected: widget.selected == null,
                  trailing: widget.selected == null
                      ? const SpaceIcon(Icons.check)
                      : null,
                  onTap: () => Navigator.pop(context, _Pick<T>(null)),
                ),
              if (entries.isEmpty && query.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 18),
                  child: Text(
                    OneSpacePhrases.arabic
                        ? 'لا توجد نتائج مطابقة'
                        : 'No matches found',
                    textAlign: TextAlign.center,
                  ),
                ),
              for (final entry in entries)
                ListTile(
                  leading: SpaceIcon(
                    widget.icons[entry.key] ?? Icons.circle_outlined,
                  ),
                  title: Text(tt(entry.value)),
                  selected: entry.key == widget.selected,
                  trailing: entry.key == widget.selected
                      ? const SpaceIcon(Icons.check)
                      : null,
                  onTap: () => Navigator.pop(context, _Pick<T>(entry.key)),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

/// The selected date may predate today's lower bound when editing an overdue
/// reminder. Clamp the calendar's initial page only. Cancel keeps the original.
DateTime _pickerStart(DateTime value, DateTime first, DateTime last) {
  final day = DateUtils.dateOnly(value);
  if (day.isBefore(DateUtils.dateOnly(first))) return first;
  if (day.isAfter(DateUtils.dateOnly(last))) return last;
  return day;
}

/// A required or optional date (or date + time) inside the form body —
/// used when the date is the point of the item (event, occasion, trip).
class DateField extends StatelessWidget {
  const DateField({
    super.key,
    required this.label,
    required this.value,
    required this.onChanged,
    this.required = false,
    this.withTime = false,
    this.enabled = true,
    this.first,
    this.last,
  });
  final String label;
  final DateTime? value;
  final ValueChanged<DateTime?> onChanged;
  final bool required, withTime, enabled;
  final DateTime? first, last;
  @override
  Widget build(BuildContext context) {
    final loc = MaterialLocalizations.of(context);
    final now = DateTime.now();
    final text = value == null
        ? 'Choose'
        : withTime
        ? '${loc.formatMediumDate(value!)} · ${loc.formatTimeOfDay(TimeOfDay.fromDateTime(value!))}'
        : loc.formatFullDate(value!);
    return Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: InkWell(
        borderRadius: BorderRadius.circular(19),
        onTap: !enabled
            ? null
            : () async {
                _releaseTextFocus();
                final start = first ?? DateTime(now.year - 5);
                final end = last ?? DateTime(now.year + 10);
                final d = await showDatePicker(
                  context: context,
                  initialDate: _pickerStart(value ?? now, start, end),
                  firstDate: start,
                  lastDate: end,
                );
                if (d == null || !context.mounted) return;
                var picked = d;
                if (withTime) {
                  final t = await showTimePicker(
                    context: context,
                    initialTime: TimeOfDay.fromDateTime(value ?? now),
                  );
                  if (t == null) return;
                  picked = DateTime(d.year, d.month, d.day, t.hour, t.minute);
                }
                if (context.mounted) onChanged(picked);
              },
        child: InputDecorator(
          decoration: InputDecoration(
            enabled: enabled,
            labelText: tt(required ? '$label *' : label),
            prefixIcon: SpaceIcon(
              withTime ? Icons.schedule : Icons.event_outlined,
            ),
            suffixIcon: !required && value != null
                ? IconButton(
                    tooltip: tt('Clear'),
                    icon: const SpaceIcon(Icons.close),
                    onPressed: enabled ? () => onChanged(null) : null,
                  )
                : const SpaceIcon(Icons.keyboard_arrow_down_rounded),
          ),
          child: Text(tt(text)),
        ),
      ),
    );
  }
}

/// Section title inside a form.
class FormSection extends StatelessWidget {
  const FormSection(this.title, {super.key});
  final String title;
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: 20, bottom: 10),
    child: Semantics(
      header: true,
      child: Row(
        children: [
          Container(
            width: 5,
            height: 20,
            decoration: BoxDecoration(
              color: Theme.of(context).colorScheme.primary,
              borderRadius: BorderRadius.circular(4),
            ),
          ),
          const SizedBox(width: 9),
          Expanded(
            child: Text(
              tt(title),
              style: Theme.of(context).textTheme.titleLarge
                  ?.copyWith(fontSize: 21, fontWeight: FontWeight.w700),
            ),
          ),
        ],
      ),
    ),
  );
}

/// A yes/no option as one chip (Urgent, Flexible dates, Every year…).
class OptionChip extends StatelessWidget {
  const OptionChip({
    super.key,
    required this.label,
    required this.value,
    required this.onChanged,
    this.icon,
    this.help,
  });
  final String label;
  final bool value;
  final ValueChanged<bool>? onChanged;
  final IconData? icon;
  final String? help;
  @override
  Widget build(BuildContext context) => Tooltip(
    message: help ?? label,
    child: FilterChip(
      avatar: icon == null ? null : SpaceIcon(icon, size: 18),
      label: Text(tt(label)),
      selected: value,
      onSelected: onChanged,
    ),
  );
}

/// Mood 1–5 as faces with words (used by check-ins and responses).
class MoodPicker extends StatelessWidget {
  const MoodPicker({
    super.key,
    required this.value,
    required this.onChanged,
    this.label = 'How do you feel? *',
  });
  final int value;
  final ValueChanged<int>? onChanged;
  final String label;
  static const words = ['Very low', 'Low', 'Okay', 'Good', 'Great'];
  static const icons = [
    Icons.sentiment_very_dissatisfied,
    Icons.sentiment_dissatisfied,
    Icons.sentiment_neutral,
    Icons.sentiment_satisfied,
    Icons.sentiment_very_satisfied,
  ];
  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    Color tone(int m) => m <= 2
        ? scheme.error
        : m == 3
        ? scheme.tertiary
        : scheme.primary;
    return Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(tt(label), style: Theme.of(context).textTheme.labelLarge),
          const SizedBox(height: 8),
          Row(
            children: [
              for (var m = 1; m <= 5; m++)
                Expanded(
                  child: InkWell(
                    key: Key('mood-$m'),
                    borderRadius: BorderRadius.circular(19),
                    onTap: onChanged == null ? null : () => onChanged!(m),
                    child: Container(
                      margin: const EdgeInsets.symmetric(horizontal: 3),
                      padding: const EdgeInsets.symmetric(vertical: 8),
                      decoration: BoxDecoration(
                        color: value == m
                            ? tone(m).withValues(alpha: .14)
                            : null,
                        border: Border.all(
                          color: value == m ? tone(m) : scheme.outlineVariant,
                        ),
                        borderRadius: BorderRadius.circular(19),
                      ),
                      child: Column(
                        children: [
                          SpaceIcon(
                            icons[m - 1],
                            color: value == m
                                ? tone(m)
                                : scheme.onSurfaceVariant,
                            size: 28,
                          ),
                          const SizedBox(height: 4),
                          Text(
                            tt(words[m - 1]),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: Theme.of(context).textTheme.labelSmall,
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }
}

/// R60: five stars that always fit on one line (they share the width
/// instead of wrapping), filled in amber; tap the same star again to clear.
class StarRating extends StatelessWidget {
  const StarRating({
    super.key,
    required this.value,
    required this.onChanged,
    this.maxSize = 40,
  });
  final int? value;
  final ValueChanged<int?>? onChanged;
  final double maxSize;
  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, box) {
      final size = ((box.maxWidth.isFinite ? box.maxWidth : 5 * maxSize) / 5)
          .clamp(24.0, maxSize);
      return Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          for (var i = 1; i <= 5; i++)
            SizedBox(
              width: size,
              height: size,
              child: InkResponse(
                radius: size / 2,
                onTap: onChanged == null
                    ? null
                    : () => onChanged!(value == i ? null : i),
                child: Tooltip(
                  message: '$i ${tt('of')} 5',
                  child: SpaceIcon(
                    (value ?? 0) >= i
                        ? Icons.star_rounded
                        : Icons.star_outline_rounded,
                    size: size * .82,
                    color: (value ?? 0) >= i
                        ? Colors.amber.shade600
                        : Theme.of(context).colorScheme.outline,
                  ),
                ),
              ),
            ),
        ],
      );
    },
  );
}
