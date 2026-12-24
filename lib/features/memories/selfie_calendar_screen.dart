import 'dart:async';

import '../../core/saved_reads.dart';
import '../../core/editor_scaffold.dart';
import '../remember/folio.dart';

import 'package:material_ui/material_ui.dart';
import 'package:onespace/l10n/onespace_strings.dart';
import 'package:onespace/l10n/phrases.dart';
import 'package:onespace/theme/calendar_landscape.dart';
import 'package:onespace/theme/space_icon.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../core/app_env.dart';
import '../calendar/calendar_rules.dart';
import 'memory_cover.dart';
import 'memory_view_screen.dart';
import 'selfie_studio_screen.dart';

class SelfieCalendarScreen extends StatefulWidget {
  const SelfieCalendarScreen({super.key, required this.spaceId});
  final String spaceId;
  @override
  State<SelfieCalendarScreen> createState() => _SelfieCalendarScreenState();
}

class SelfieDay {
  const SelfieDay(this.memoryId, this.createdBy, this.cover);
  final String memoryId, createdBy;
  final MemoryCover? cover;
}

class _SelfieCalendarScreenState extends State<SelfieCalendarScreen> {
  final db = Supabase.instance.client;
  DateTime month = DateTime(DateTime.now().year, DateTime.now().month);
  Map<int, List<SelfieDay>> days = const {};
  bool loading = true, opening = false;
  int generation = 0;
  DateTime? _shown;
  String? error;

  @override
  void initState() {
    super.initState();
    unawaited(SavedReads.open(_load));
  }

  Future<void> _load() async {
    if (!mounted) return;
    final request = ++generation;
    final viewer = db.auth.currentUser?.id;
    final start = month;
    bool current() =>
        mounted && generation == request && db.auth.currentUser?.id == viewer;
    setState(() {
      // The month on screen stays while it is refreshed.
      if (_shown != start) {
        loading = true;
        days = const {};
      }
      error = null;
    });
    try {
      if (viewer == null) throw StateError('Signed out');
      // One snapshot covers each visible memory and both contributors.
      // Neither archived photos nor another month's results can reappear.
      var query = db
          .from('memories')
          .select(
            'id,created_by,memory_date,memory_type,visibility,'
            'memory_photos(memory_id,created_by,object_path,archived_at,display_order)',
          );
      if (OneSpaceEnv.usesLegacyBackend) {
        query = query.eq('space_id', widget.spaceId);
      }
      final rows = await query
          .eq('memory_type', 'daily_selfie')
          .isFilter('archived_at', null)
          .gte('memory_date', CalendarRules.sqlDate(start))
          .lt(
            'memory_date',
            CalendarRules.sqlDate(DateTime(start.year, start.month + 1)),
          )
          .order('memory_date');
      if (!current()) return;
      final out = <int, List<SelfieDay>>{};
      for (final row in rows) {
        final date = DateTime.tryParse(row['memory_date']?.toString() ?? '');
        if (date == null) continue;
        final cover = memoryCover(
          memory: row,
          photos: (row['memory_photos'] as List? ?? const [])
              .whereType<Map<String, dynamic>>(),
          viewer: viewer,
        );
        (out[date.day] ??= []).add(
          SelfieDay(
            row['id'].toString(),
            row['created_by']?.toString() ?? '',
            cover,
          ),
        );
      }
      setState(() {
        days = out;
        _shown = start;
        loading = false;
      });
    } catch (_) {
      if (SavedReads.showing) return;
      if (current()) {
        setState(() {
          loading = false;
          error = 'Could not load your selfies. Pull to try again.';
        });
      }
    }
  }

  void _shift(int by) {
    month = DateTime(month.year, month.month + by);
    unawaited(SavedReads.open(_load));
  }

  Future<void> _add() async {
    if (opening) return;
    setState(() => opening = true);
    try {
      final saved = await openDailySelfie(context, widget.spaceId);
      if (mounted && saved) {
        final today = DateTime.now();
        month = DateTime(today.year, today.month);
        await _load();
      }
    } finally {
      if (mounted) setState(() => opening = false);
    }
  }

  Future<void> _open(List<SelfieDay> entries) async {
    // A private and a shared entry on the same date are still independent.
    final selected = entries.length == 1
        ? entries.first
        : await showModalBottomSheet<SelfieDay>(
            context: context,
            useSafeArea: true,
            showDragHandle: true,
            builder: (context) => ListView(
              shrinkWrap: true,
              children: [
                for (final e in entries)
                  ListTile(
                    leading: SizedBox.square(
                      dimension: 48,
                      child: _Portrait(e, 48),
                    ),
                    title: Text(
                      tt(
                        e.createdBy == db.auth.currentUser?.id
                            ? 'You'
                            : 'Your partner',
                      ),
                    ),
                    trailing: const SpaceIcon(Icons.arrow_forward_rounded),
                    onTap: () => Navigator.pop(context, e),
                  ),
              ],
            ),
          );
    if (!mounted || selected == null) return;
    await Navigator.of(context).push<void>(
      MaterialPageRoute<void>(
        builder: (_) => MemoryViewScreen(
          spaceId: widget.spaceId,
          memoryId: selected.memoryId,
        ),
      ),
    );
    if (mounted) _load();
  }

  @override
  Widget build(BuildContext context) {
    final now = DateTime.now();
    final isCurrent = month.year == now.year && month.month == now.month;
    final label = OneSpacePhrases.arabic
        ? 'أضف سيلفي اليوم'
        : 'Add today’s selfie';
    return folioPage(
      pillar: 'connect',
      appBar: folioBar(
        context,
        art: 'selfie',
        title: Text(tt('Daily selfies')),
      ),
      floatingActionButton: AddFab(
        label: label,
        onPressed: opening ? null : _add,
      ),
      body: RefreshIndicator(
        onRefresh: _load,
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.fromLTRB(16, 6, 16, 110),
          children: [
            SelfieMonthHeading(
              month: month,
              previous: () => _shift(-1),
              next: isCurrent ? null : () => _shift(1),
            ),
            if (loading)
              const Padding(
                padding: EdgeInsets.all(24),
                child: Center(child: CircularProgressIndicator()),
              )
            else ...[
              if (error != null)
                Text(
                  tt(error!),
                  style: TextStyle(color: Theme.of(context).colorScheme.error),
                ),
            ],
            if (!loading && (error == null || _shown == month)) ...[
              SelfieMonthGrid(
                month: month,
                now: now,
                days: days,
                onOpen: _open,
                onAdd: _add,
              ),
              const SizedBox(height: 16),
              Text(
                tt('Days with a selfie this month: ') +
                    MaterialLocalizations.of(context)
                        .formatDecimal(days.length),
                style: Theme.of(context).textTheme.bodyMedium,
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// Use the same print and period controls as Plan's calendar, including RTL.
class SelfieMonthHeading extends StatelessWidget {
  const SelfieMonthHeading({
    super.key,
    required this.month,
    required this.previous,
    required this.next,
  });
  final DateTime month;
  final VoidCallback previous;
  final VoidCallback? next;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    Widget arrow(bool back) => IconButton(
      style: IconButton.styleFrom(
        backgroundColor: colors.surface.withValues(alpha: .75),
        foregroundColor: colors.onSurface,
      ),
      tooltip: tr(context, back ? 'previousMonth' : 'nextMonth'),
      onPressed: back ? previous : next,
      icon: SpaceIcon(back ? Icons.chevron_left : Icons.chevron_right),
    );
    return Stack(
      children: [
        Positioned.fill(
          child: IgnorePointer(
            child: ExcludeSemantics(
              child: CalendarLandscape(month: month.month),
            ),
          ),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 9),
          child: Row(
            children: [
              arrow(true),
              Expanded(
                flex: 5,
                child: Semantics(
                  header: true,
                  child: Text(
                    MaterialLocalizations.of(context).formatMonthYear(month),
                    style: theme.textTheme.titleLarge?.copyWith(
                      fontFamily: OneSpacePhrases.arabic ? null : 'Editorial',
                      fontWeight: FontWeight.w700,
                      height: 1.2,
                    ),
                  ),
                ),
              ),
              if (MediaQuery.textScalerOf(context).scale(16) <= 21)
                const Spacer(flex: 2),
              arrow(false),
            ],
          ),
        ),
      ],
    );
  }
}

class SelfieMonthGrid extends StatelessWidget {
  const SelfieMonthGrid({
    super.key,
    required this.month,
    required this.now,
    required this.days,
    required this.onOpen,
    required this.onAdd,
  });
  final DateTime month, now;
  final Map<int, List<SelfieDay>> days;
  final ValueChanged<List<SelfieDay>> onOpen;
  final VoidCallback onAdd;

  @override
  Widget build(BuildContext context) {
    final lead = DateTime(month.year, month.month).weekday % 7;
    final count = DateUtils.getDaysInMonth(month.year, month.month);
    final theme = Theme.of(context);
    final c = theme.colorScheme;
    final loc = MaterialLocalizations.of(context);
    return Column(
      children: [
        Row(
          children: [
            for (final day in const [
              'sun',
              'mon',
              'tue',
              'wed',
              'thu',
              'fri',
              'sat',
            ])
              Expanded(
                child: Center(
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(
                      tr(context, day),
                      style: theme.textTheme.labelSmall,
                    ),
                  ),
                ),
              ),
          ],
        ),
        const SizedBox(height: 8),
        LayoutBuilder(
          builder: (context, box) {
            final size = (box.maxWidth / 7 - 4).clamp(24.0, 110.0);
            return GridView.builder(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                crossAxisCount: 7,
                mainAxisExtent:
                    size + MediaQuery.textScalerOf(context).scale(16) * 1.6 + 6,
              ),
              itemCount: lead + count,
              itemBuilder: (context, index) {
                final day = index - lead + 1;
                if (day < 1) return const SizedBox.shrink();
                final entries = days[day] ?? const <SelfieDay>[];
                final date = DateTime(month.year, month.month, day);
                final today = DateUtils.isSameDay(date, now);
                final tap = entries.isNotEmpty
                    ? () => onOpen(entries)
                    : today
                    ? onAdd
                    : null;
                return Semantics(
                  label: entries.isEmpty && today
                      ? tt('Add your selfie')
                      : loc.formatFullDate(date),
                  button: tap != null,
                  child: InkWell(
                    key: ValueKey('selfie-day-$day'),
                    onTap: tap,
                    borderRadius: BorderRadius.circular(10),
                    child: Padding(
                      padding: const EdgeInsets.all(2),
                      child: Column(
                        children: [
                          FittedBox(
                            fit: BoxFit.scaleDown,
                            child: Text(
                              loc.formatDecimal(day),
                              style: theme.textTheme.labelSmall?.copyWith(
                                fontWeight: today ? FontWeight.bold : null,
                                color: today ? c.primary : null,
                              ),
                            ),
                          ),
                          const SizedBox(height: 2),
                          Expanded(
                            child: entries.isEmpty
                                ? Center(
                                    child: today
                                        ? CircleAvatar(
                                            backgroundColor: c.primaryContainer,
                                            child: SpaceIcon(
                                              Icons.add_a_photo_outlined,
                                              color: c.onPrimaryContainer,
                                              size: 20,
                                            ),
                                          )
                                        : Container(
                                            width: 6,
                                            height: 6,
                                            decoration: BoxDecoration(
                                              shape: BoxShape.circle,
                                              color: c.outlineVariant,
                                            ),
                                          ),
                                  )
                                : Stack(
                                    fit: StackFit.expand,
                                    children: [
                                      _Portrait(entries.first, size),
                                      if (entries.length > 1)
                                        Align(
                                          alignment:
                                              AlignmentDirectional.topEnd,
                                          child: CircleAvatar(
                                            radius: 10,
                                            backgroundColor: c.primary,
                                            child: SpaceIcon(
                                              Icons.collections_outlined,
                                              color: c.onPrimary,
                                              size: 13,
                                            ),
                                          ),
                                        ),
                                    ],
                                  ),
                          ),
                        ],
                      ),
                    ),
                  ),
                );
              },
            );
          },
        ),
      ],
    );
  }
}

class _Portrait extends StatelessWidget {
  const _Portrait(this.entry, this.size);
  final SelfieDay entry;
  final double size;
  @override
  Widget build(BuildContext context) {
    final photo = entry.cover;
    return IgnorePointer(
      child: ExcludeSemantics(
        child: photo == null
            ? SpaceIcon(
                Icons.photo_camera_front_outlined,
                color: Theme.of(context).colorScheme.primary,
              )
            : SelfieFrame(
                first: SignedMemoryPhoto(
                  key: ValueKey(photo.path),
                  path: photo.path,
                  height: photo.otherPath == null
                      ? size
                      : size * SelfieFrame.pairScale,
                ),
                second: photo.otherPath == null
                    ? null
                    : SignedMemoryPhoto(
                        key: ValueKey(photo.otherPath),
                        path: photo.otherPath!,
                        height: size * SelfieFrame.pairScale,
                      ),
              ),
      ),
    );
  }
}

/// One square per person for a single visible memory. Only the corners overlap,
/// so neither contributor is squeezed into half of a narrow calendar column.
class SelfieFrame extends StatelessWidget {
  const SelfieFrame({super.key, required this.first, this.second});
  final Widget first;
  final Widget? second;
  static const pairScale = .62;

  @override
  Widget build(BuildContext context) {
    Widget image(Widget child, AlignmentDirectional alignment) =>
        FractionallySizedBox(
          alignment: alignment,
          widthFactor: second == null ? 1 : pairScale,
          heightFactor: second == null ? 1 : pairScale,
          child: DecoratedBox(
            decoration: BoxDecoration(
              color: Theme.of(context).colorScheme.surface,
              borderRadius: BorderRadius.circular(10),
            ),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(10),
              child: child,
            ),
          ),
        );
    return Center(
      child: AspectRatio(
        aspectRatio: 1,
        child: Stack(
          fit: StackFit.expand,
          children: [
            image(first, AlignmentDirectional.topStart),
            if (second != null) image(second!, AlignmentDirectional.bottomEnd),
          ],
        ),
      ),
    );
  }
}
