import 'package:onespace/theme/space_design.dart';
import 'package:onespace/theme/space_icon.dart';
import 'package:material_ui/material_ui.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'current_space_cache.dart';
import 'saved_reads.dart';
import 'app_env.dart';

import 'package:onespace/l10n/phrases.dart';

/// R57 (Ahmed, 15 Nov): one form language for every editor.
///
/// * Small sets (≤ 6 options) → [ChoiceRow] (chips).
/// * Long sets → [ChoicePickerField] (one tile that opens a searchable list).
/// * No dropdowns.
/// * Visibility lives under the title and ownership in the form body.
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
      if (SavedReads.showing) {
        return SpacePeople(me: me, partnerId: partner, partnerName: name);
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

/// Visibility, assignment and other metadata share a single source of truth.
/// [build] paints visibility. [details] supplies the inline fields.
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

  /// A personal item cannot be shared from this editor.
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

  @override
  Widget build(BuildContext context) {
    if (!showVisibility) return const SizedBox.shrink();
    final me = people?.me ?? '';
    return ValueListenableBuilder<bool?>(
      valueListenable: CurrentSpaceCache.paired,
      builder: (context, paired, _) {
        final privateOnly =
            !OneSpaceEnv.usesLegacyBackend && (personal || paired == false);
        final shared = value.shared && !(privateOnly && enabled);
        if (privateOnly && enabled && value.shared) {
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (context.mounted &&
                value.shared &&
                (personal || CurrentSpaceCache.paired.value == false)) {
              onChanged(
                linked
                    ? MetaRules.setShared(value, false, me)
                    : value.copyWith(shared: false),
              );
            }
          });
        }
        final canChange = enabled && !privateOnly;
        final palette = SpaceDesign.of(context);
        final color = canChange ? palette.link : palette.sub;
        final label = shared ? tt('Shared') : tt('Only me');
        final partner = people?.partnerName;
        final detail = shared && people?.paired == true && partner != null
            ? (OneSpacePhrases.arabic
                  ? 'مشترك مع $partner'
                  : 'Shared with $partner')
            : label;
        final scope = ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 32),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              SpaceIcon(
                shared ? Icons.people_outline : Icons.lock_outline,
                size: 15,
                color: color,
              ),
              const SizedBox(width: 5),
              Flexible(
                child: Text(
                  detail,
                  overflow: TextOverflow.ellipsis,
                  maxLines: 1,
                  style: TextStyle(
                    color: color,
                    fontSize: 12,
                    fontWeight: canChange ? FontWeight.w700 : FontWeight.w500,
                  ),
                ),
              ),
              if (canChange)
                SpaceIcon(
                  Icons.keyboard_arrow_down_rounded,
                  size: 16,
                  color: color,
                ),
            ],
          ),
        );
        if (!canChange) {
          return Tooltip(message: tt('Who can see it'), child: scope);
        }
        return PopupMenuButton<bool>(
          tooltip: tt('Who can see it'),
          onOpened: _releaseTextFocus,
          initialValue: value.shared,
          onSelected: (next) => onChanged(
            linked
                ? MetaRules.setShared(value, next, me)
                : value.copyWith(shared: next),
          ),
          itemBuilder: (_) => [
            for (final v in [false, true])
              CheckedPopupMenuItem<bool>(
                value: v,
                checked: value.shared == v,
                child: Row(
                  children: [
                    SpaceIcon(
                      v ? Icons.people_outline : Icons.lock_outline,
                      size: 20,
                    ),
                    const SizedBox(width: 10),
                    Flexible(child: Text(v ? tt('Shared') : tt('Only me'))),
                  ],
                ),
              ),
          ],
          child: scope,
        );
      },
    );
  }

  bool get hasDetails => showBelongs || showDate || extras.isNotEmpty;

  Widget details() {
    final me = people?.me ?? '';
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        if (showDate)
          DateField(
            label: dateLabel,
            value: value.date,
            withTime: withTime,
            first: DateTime(DateTime.now().year - 2),
            onChanged: (day) => onChanged(value.copyWith(date: day)),
          ),
        if (showBelongs)
          ValueListenableBuilder<bool?>(
            valueListenable: CurrentSpaceCache.paired,
            builder: (context, paired, _) {
              final solo =
                  !OneSpaceEnv.usesLegacyBackend &&
                  (paired == false || (personal && linked));
              if (solo && enabled) return const SizedBox.shrink();
              final partner = solo ? null : people?.partnerId;
              if (!enabled || me.isEmpty) {
                return _FormRow(
                  icon: Icons.person_outline,
                  label: tt('Belongs to'),
                  text: tt(
                    MetaRules.belongsLabel(
                      value.belongsTo,
                      solo ? null : people,
                    ),
                  ),
                  enabled: false,
                );
              }
              return ChoiceRow<String>(
                label: tt('Belongs to'),
                options: {
                  me: 'Me',
                  ?partner: people!.partnerName,
                  '': 'Both of us',
                },
                selected: value.belongsTo ?? '',
                onSelected: (id) {
                  final next = id == '' ? null : id;
                  onChanged(
                    linked
                        ? MetaRules.setBelongsTo(value, next, me)
                        : value.copyWith(belongsTo: next),
                  );
                },
              );
            },
          ),
        if (extras.isNotEmpty)
          Wrap(spacing: 7, runSpacing: 2, children: extras),
      ],
    );
  }
}

/// Small choice sets use one segmented well. Longer labels wrap onto further
/// rows without clipping translated words or requiring a horizontal scroll.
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
  Widget build(BuildContext context) {
    final colors = SpaceDesign.of(context);
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            tt(required ? '$label *' : label),
            style: TextStyle(
              color: colors.ink,
              fontSize: 14,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 8),
          Container(
            decoration: BoxDecoration(
              color: colors.well,
              borderRadius: BorderRadius.circular(15),
            ),
            padding: const EdgeInsets.all(4),
            child: LayoutBuilder(
              builder: (context, box) {
                final scale = MediaQuery.textScalerOf(context).scale(13) / 13;
                final width = box.maxWidth.isFinite ? box.maxWidth : 256.0;
                final capacity = (width / ((icons.isEmpty ? 79 : 97) * scale))
                    .floor();
                final columns = capacity.clamp(1, options.length.clamp(1, 4));
                final optionWidth = (width - (columns - 1) * 4) / columns;
                return Wrap(
                  spacing: 4,
                  runSpacing: 4,
                  children: [
                    for (final e in options.entries)
                      SizedBox(
                        width: optionWidth,
                        child: Semantics(
                          selected: selected == e.key,
                          child: TextButton(
                            onPressed: () {
                              _releaseTextFocus();
                              onSelected(
                                allowNone && selected == e.key ? null : e.key,
                              );
                            },
                            style: TextButton.styleFrom(
                              foregroundColor: selected == e.key
                                  ? colors.link
                                  : colors.sub,
                              backgroundColor: selected == e.key
                                  ? (colors.dark
                                        ? const Color(0xFF383E48)
                                        : Colors.white)
                                  : Colors.transparent,
                              minimumSize: const Size(0, 40),
                              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                              padding: const EdgeInsets.symmetric(
                                horizontal: 5,
                                vertical: 8,
                              ),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(11),
                              ),
                              textStyle: TextStyle(
                                fontSize: 13,
                                height: 1.25,
                                fontWeight: selected == e.key
                                    ? FontWeight.w700
                                    : FontWeight.w500,
                              ),
                            ),
                            child: Row(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                if (icons[e.key] != null &&
                                    optionWidth >= 88) ...[
                                  SpaceIcon(icons[e.key], size: 17),
                                  const SizedBox(width: 5),
                                ],
                                Flexible(
                                  child: Text(
                                    tt(e.value),
                                    textAlign: TextAlign.center,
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
          ),
        ],
      ),
    );
  }
}

/// Compact readout of a picker or date. Use separate tap targets for the
/// field and its clear action so clearing never reopens the picker.
class _FormRow extends StatelessWidget {
  const _FormRow({
    required this.icon,
    required this.label,
    required this.text,
    this.enabled = true,
    this.clear,
  });
  final IconData icon;
  final String label, text;
  final bool enabled;
  final VoidCallback? clear;
  @override
  Widget build(BuildContext context) {
    final colors = SpaceDesign.of(context);
    return Container(
      decoration: BoxDecoration(
        color: colors.soft,
        borderRadius: BorderRadius.circular(16),
      ),
      padding: const EdgeInsetsDirectional.only(start: 14, end: 6),
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 52),
        child: Row(
          children: [
            SpaceIcon(
              icon,
              color: enabled ? colors.link : colors.sub,
              size: 19,
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 10),
                child: Row(
                  children: [
                    Expanded(
                      flex: 4,
                      child: Text(
                        label,
                        style: TextStyle(fontSize: 14, color: colors.ink),
                      ),
                    ),
                    const SizedBox(width: 6),
                    Expanded(
                      flex: 5,
                      child: Text(
                        text,
                        textAlign: TextAlign.end,
                        style: TextStyle(
                          color: enabled ? colors.ink : colors.sub,
                          fontWeight: FontWeight.w700,
                          fontSize: 13,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            if (clear != null)
              IconButton(
                tooltip: tt('Clear'),
                icon: const SpaceIcon(Icons.close, size: 18),
                onPressed: enabled ? clear : null,
              )
            else if (enabled)
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 7),
                child: SpaceIcon(
                  Icons.keyboard_arrow_down_rounded,
                  size: 18,
                  color: colors.sub,
                ),
              ),
          ],
        ),
      ),
    );
  }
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
    final T? value = selected;
    final text = value == null
        ? (noneLabel ?? 'Choose')
        : (shownAs != null ? shownAs!(value) : (options[value] ?? 'Choose'));
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: InkWell(
        borderRadius: BorderRadius.circular(19),
        onTap: enabled ? () => _open(context) : null,
        child: _FormRow(
          enabled: enabled,
          label: tt(required ? '$label *' : label),
          icon: icons[selected] ?? icon ?? Icons.list_alt_outlined,
          text: tt(text),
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
        : loc.formatShortDate(value!);
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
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
        child: _FormRow(
          enabled: enabled,
          label: tt(required ? '$label *' : label),
          icon: withTime ? Icons.schedule : Icons.event_outlined,
          text: tt(text),
          clear: !required && value != null ? () => onChanged(null) : null,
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
    padding: const EdgeInsets.only(top: 12, bottom: 10),
    child: Semantics(
      header: true,
      child: Text(tt(title), style: SpaceDesign.of(context).title(21)),
    ),
  );
}

/// Binary options are full-row toggles, separate from mutually exclusive choices.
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
  Widget build(BuildContext context) {
    final colors = SpaceDesign.of(context);
    final toggle = Material(
      color: colors.soft,
      borderRadius: BorderRadius.circular(16),
      child: SwitchListTile.adaptive(
        contentPadding: const EdgeInsetsDirectional.only(start: 14, end: 8),
        dense: true,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        secondary: icon == null
            ? null
            : SpaceIcon(icon!, color: colors.link, size: 19),
        title: Text(
          tt(label),
          style: TextStyle(fontSize: 14, color: colors.ink),
        ),
        value: value,
        activeTrackColor: SpaceDesign.blue,
        activeThumbColor: Colors.white,
        onChanged: onChanged,
      ),
    );
    return help == null ? toggle : Tooltip(message: tt(help!), child: toggle);
  }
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
    final colors = SpaceDesign.of(context);
    const faces = ['very-low', 'low', 'okay', 'good', 'great'];
    return Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(tt(label), style: Theme.of(context).textTheme.labelLarge),
          const SizedBox(height: 8),
          Container(
            decoration: BoxDecoration(
              color: colors.soft,
              borderRadius: BorderRadius.circular(18),
            ),
            padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 7),
            child: Row(
              children: [
                for (var m = 1; m <= 5; m++)
                  Expanded(
                    child: Semantics(
                      button: true,
                      selected: value == m,
                      child: InkWell(
                        key: Key('mood-$m'),
                        borderRadius: BorderRadius.circular(14),
                        onTap: onChanged == null ? null : () => onChanged!(m),
                        child: Container(
                          padding: const EdgeInsets.symmetric(vertical: 9),
                          decoration: BoxDecoration(
                            color: value == m
                                ? colors.tint(m == 5 ? 'jade' : 'rose')
                                : null,
                            borderRadius: BorderRadius.circular(14),
                          ),
                          child: Column(
                            children: [
                              SpaceArt(faces[m - 1], width: 46),
                              const SizedBox(height: 2),
                              Text(
                                tt(words[m - 1]),
                                textAlign: TextAlign.center,
                                style: TextStyle(
                                  fontSize: 11,
                                  color: value == m
                                      ? (m == 5 ? colors.green : colors.pink)
                                      : colors.sub,
                                  fontWeight: value == m
                                      ? FontWeight.w700
                                      : FontWeight.w500,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
              ],
            ),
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

/// A prominent first field for simple editors that do not have their own
/// specialized title input. The character cap applies even when unfocused.
class LeadField extends StatelessWidget {
  const LeadField({
    super.key,
    required this.controller,
    required this.label,
    required this.maxLength,
    this.hint,
    this.words = false,
    this.next = false,
  });
  final TextEditingController controller;
  final String label;
  final String? hint;
  final int maxLength;
  final bool words, next;
  @override
  Widget build(BuildContext context) {
    final colors = SpaceDesign.of(context);
    return TextField(
      controller: controller,
      maxLength: maxLength,
      textInputAction: next ? TextInputAction.next : TextInputAction.done,
      textCapitalization: words
          ? TextCapitalization.words
          : TextCapitalization.sentences,
      minLines: 1,
      maxLines: 3,
      style: TextStyle(
        color: colors.ink,
        fontSize: 20,
        height: 1.45,
        fontWeight: FontWeight.w700,
        letterSpacing: colors.rtl ? 0 : -.56,
      ),
      buildCounter:
          (
            context, {
            required currentLength,
            required isFocused,
            required maxLength,
          }) => isFocused
          ? Text(
              '$currentLength/$maxLength',
              style: TextStyle(color: colors.sub, fontSize: 11),
            )
          : null,
      decoration: InputDecoration(
        filled: true,
        fillColor: colors.dark
            ? const Color(0xff272c34)
            : const Color(0xffe8effe),
        labelText: label,
        hintText: hint,
        hintMaxLines: 2,
        alignLabelWithHint: true,
        hintStyle: TextStyle(
          fontWeight: FontWeight.w500,
          color: colors.sub,
          fontSize: 15,
        ),
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 17,
          vertical: 16,
        ),
        floatingLabelBehavior: FloatingLabelBehavior.always,
        floatingLabelStyle: TextStyle(
          color: colors.link,
          fontSize: 16,
          fontWeight: FontWeight.w700,
        ),
      ),
    );
  }
}
