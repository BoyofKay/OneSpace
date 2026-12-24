import 'package:onespace/features/subscriptions/subscription_access.dart';
import 'package:onespace/theme/space_design.dart';
import 'package:onespace/theme/space_icon.dart';
import 'package:onespace/theme/scene.dart';
import 'package:onespace/features/coordinate/plan_palette.dart';

import 'trip_journal.dart';
import 'journey_sections.dart';
import '../coordinate/conversation_scroll.dart';
import '../coordinate/conversation_surfaces.dart';
import 'journey_route.dart';
import '../plans/plan_surfaces.dart';
import '../../core/saved_reads.dart';
import '../../core/form_kit.dart';
import '../counters/counter_sources.dart';
import '../counters/counter_source_actions.dart';
import '../../core/item_menu.dart';
import '../../core/editor_scaffold.dart';
import '../../core/linked_items.dart';

import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/current_space_cache.dart';
import '../../core/app_env.dart';
import '../../core/record_collection_search_rules.dart';
import '../../core/record_list_top_actions.dart';
import '../calendar/calendar_rules.dart';
import 'trip_item_editor.dart';
import 'trip_rules.dart';
import 'trip_documents_section.dart';
import 'trip_flight_options_section.dart';
import 'trip_preparation_section.dart';
import 'airports.dart';
import 'trip_widgets.dart';

import 'package:onespace/l10n/phrases.dart';
import 'package:onespace/core/storage_scopes_cache.dart';

class TripsScreen extends StatefulWidget {
  const TripsScreen({
    super.key,
    this.initialTripId,
    this.embedded = false,
    this.focusConversation = false,
  });
  final bool focusConversation;
  final String? initialTripId;

  /// R61: shown as the "Trips" tab inside Coordinate (no own app bar).
  final bool embedded;
  @override
  State<TripsScreen> createState() => _TripsScreenState();
}

class _TripsScreenState extends State<TripsScreen> {
  final db = Supabase.instance.client;
  String? space, error;
  bool personalReady = false;
  bool loading = true, openedDeepLink = false, showArchived = false;
  String filter = 'upcoming', query = '';
  List<Map<String, dynamic>> trips = [];
  RealtimeChannel? _changes;
  Timer? _debounce;
  String? _watchedSpace;
  int _loadVersion = 0;

  @override
  void initState() {
    super.initState();
    unawaited(SavedReads.open(load));
    Airports.load().then((_) {
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    _loadVersion++;
    _debounce?.cancel();
    final channel = _changes;
    if (channel != null) unawaited(db.removeChannel(channel));
    super.dispose();
  }

  void _watch(String spaceId) {
    if (_watchedSpace == spaceId) return;
    final prior = _changes;
    if (prior != null) unawaited(db.removeChannel(prior));
    _watchedSpace = spaceId;
    _changes = db
        .channel('trips-list-' + spaceId)
        .onPostgresChanges(
          event: PostgresChangeEvent.all,
          schema: 'public',
          table: 'shared_trips',
          filter: PostgresChangeFilter(
            type: PostgresChangeFilterType.eq,
            column: 'space_id',
            value: spaceId,
          ),
          callback: (_) => _scheduleRefresh(),
        )
        .subscribe();
  }

  void _scheduleRefresh() {
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 700), () {
      if (mounted) load();
    });
  }

  Future<void> load() async {
    final request = ++_loadVersion;
    final user = db.auth.currentUser?.id;
    if (user == null) {
      if (mounted) {
        setState(() {
          loading = false;
          space = null;
          trips = [];
          error = null;
        });
      }
      return;
    }
    try {
      var id = await CurrentSpaceCache.instance.get();
      var ownScope = false;
      if (!OneSpaceEnv.usesLegacyBackend) {
        final scopes = await StorageScopesCache.get(db);
        if (scopes is! Map || scopes['private_space_id']?.toString() != user) {
          throw StateError('Account-owned Trips scope unavailable');
        }
        id = scopes['shared_space_id']?.toString();
        ownScope = true;
      }
      if (!mounted ||
          request != _loadVersion ||
          db.auth.currentUser?.id != user) {
        return;
      }
      if (id == null && !ownScope) {
        setState(() {
          loading = false;
          space = null;
          personalReady = false;
          trips = [];
          error = null;
        });
        final prior = _changes;
        if (prior != null) unawaited(db.removeChannel(prior));
        _changes = null;
        _watchedSpace = null;
        return;
      }
      final tripQuery = OneSpaceEnv.usesLegacyBackend
          ? db.from('shared_trips').select().eq('space_id', id!)
          : db.from('shared_trips').select();
      final data = await tripQuery
          .order('updated_at', ascending: false)
          .limit(200);
      if (!mounted ||
          request != _loadVersion ||
          db.auth.currentUser?.id != user) {
        return;
      }
      setState(() {
        space = id;
        personalReady = ownScope;
        loading = false;
        error = null;
        trips = List<Map<String, dynamic>>.from(data);
      });
      if (SavedReads.showing) return;
      if (id != null) {
        _watch(id);
      } else {
        final prior = _changes;
        if (prior != null) unawaited(db.removeChannel(prior));
        _changes = null;
        _watchedSpace = null;
      }
      if (!openedDeepLink && widget.initialTripId != null) {
        openedDeepLink = true;
        final match = trips
            .where((t) => t['id'] == widget.initialTripId)
            .firstOrNull;
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (!mounted) return;
          if (match != null) {
            open(match, focusConversation: widget.focusConversation);
          } else {
            // A valid deep link may point past the first 200 list rows.
            // The detail query remains protected by the trip's RLS policy.
            Navigator.of(context).push<void>(
              MaterialPageRoute(
                builder: (_) => TripDetail(
                  tripId: widget.initialTripId!,
                  focusConversation: widget.focusConversation,
                ),
              ),
            );
          }
        });
      }
    } catch (_) {
      if (SavedReads.showing) return;
      if (mounted &&
          request == _loadVersion &&
          db.auth.currentUser?.id == user) {
        setState(() {
          error = 'Unable to load journeys. Pull down to retry.';
          loading = false;
        });
      }
    }
  }

  Future<void> edit([Map<String, dynamic>? trip]) async {
    if (space == null && !personalReady) return;
    final saved = await Navigator.of(context).push<bool>(
      MaterialPageRoute(
        builder: (_) => TripEditor(spaceId: space ?? '', existing: trip),
      ),
    );
    if (saved == true && mounted) await load();
  }

  Future<void> open(
    Map<String, dynamic> trip, {
    bool focusConversation = false,
  }) async {
    await Navigator.of(context).push<void>(
      MaterialPageRoute(
        builder: (_) => TripDetail(
          tripId: trip['id'].toString(),
          focusConversation: focusConversation,
        ),
      ),
    );
    if (mounted) await load();
  }

  static const _periods = {
    'upcoming': 'Upcoming',
    'past': 'Past',
    'all': 'All',
  };

  @override
  Widget build(BuildContext context) {
    final now = CalendarRules.day(DateTime.now());
    final visible = trips.where((trip) {
      if (!RecordCollectionSearchRules.inHistory(trip, showArchived)) {
        return false;
      }
      // The route shows city names beside airport codes. Search the same
      // labels locally while keeping the stored route unchanged.
      if (query.trim().isNotEmpty &&
          !RecordCollectionSearchRules.matches(
            {
              'title': trip['title'],
              'destination': TripOverview.endpoint(trip['destination']),
              'origin': TripOverview.endpoint(trip['origin']),
              'notes': trip['notes'],
            },
            query,
            fields: const ['title', 'destination', 'origin', 'notes'],
          )) {
        return false;
      }
      if (showArchived || filter == 'all') return true;
      final st = TripRules.status(trip, now);
      if (filter == 'past') return st == 'completed' || st == 'cancelled';
      return st != 'completed' && st != 'cancelled';
    }).toList();
    final actions = [
      RecordListTopActions(
        historyKinds: const ['trip'],
        historyTitle: tt('Trips'),
        showHistory: showArchived,
        onToggleHistory: () => setState(() => showArchived = !showArchived),
      ),
    ];
    return SpacePaper(
      'plan',
      child: Scaffold(
        backgroundColor: Colors.transparent,
        appBar: widget.embedded
            ? null
            : planBar(
                context,
                art: 'trips',
                title: tt('Trips'),
                actions: actions,
                bottom: filterShowingBar(
                  const [],
                  removed: showArchived,
                  onClear: () => setState(() => showArchived = false),
                ),
              ),
        floatingActionButton: (space != null || personalReady) && !showArchived
            ? PlanAddAction(label: tt('Add trip'), onPressed: () => edit())
            : null,
        body: RefreshIndicator(
          onRefresh: load,
          child: ListView(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: EdgeInsetsDirectional.fromSTEB(
              16,
              12,
              16,
              100 + MediaQuery.paddingOf(context).bottom,
            ),
            children: [
              if (widget.embedded) ...[
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        tt('Trips'),
                        style: SpaceDesign.of(context).title(28),
                      ),
                    ),
                    const SpaceArt('trips', width: 74),
                    ...actions,
                  ],
                ),
                if (showArchived)
                  FilterShowingLine(
                    labels: FilterGroupSpec.showing(const [], removed: true),
                    onClear: () => setState(() => showArchived = false),
                  ),
                const SizedBox(height: 10),
              ],
              if (!showArchived)
                PlanTabs(
                  segmented: true,
                  options: _periods,
                  value: filter,
                  onChanged: (v) => setState(() => filter = v),
                ),
              PlanSearch(
                key: const ValueKey('trips-query'),
                label: tt('Search trips'),
                hint: tt('Trips or destinations'),
                onChanged: (v) => setState(() => query = v),
              ),
              const SizedBox(height: 14),
              if (showArchived)
                Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: Text(
                    tt('Removed trips · Use ⋮ › Restore to bring one back.'),
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                ),
              if (error != null) PlanNotice(message: tt(error!), onRetry: load),
              if (loading)
                const Padding(
                  padding: EdgeInsets.all(24),
                  child: Center(child: CircularProgressIndicator()),
                )
              else if (space == null && !personalReady)
                if (error == null)
                  PlanNotice(
                    message: tt('Connect your shared space first.'),
                    icon: Icons.people_outline_rounded,
                  )
                else
                  const SizedBox.shrink()
              else if (visible.isEmpty)
                Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 24,
                  ),
                  child: Text(
                    query.trim().isNotEmpty
                        ? journeyCopy(
                            'No trips match your search.',
                            'لا توجد رحلات تطابق بحثك.',
                          )
                        : showArchived
                        ? journeyCopy(
                            'No removed trips.',
                            'لا توجد رحلات محذوفة.',
                          )
                        : filter == 'past'
                        ? journeyCopy(
                            'No past trips yet.',
                            'لا توجد رحلات سابقة بعد.',
                          )
                        : tt(
                            'No trips in this view yet. Your next adventure can start here.',
                          ),
                    textAlign: TextAlign.center,
                  ),
                )
              else
                for (final trip in visible)
                  TripEntry(
                    key: ValueKey(trip['id']),
                    trip: trip,
                    status: TripRules.status(trip, now),
                    onOpen: () => open(trip),
                    menu: ItemMenu(
                      kind: 'trip',
                      recordId: trip['id'].toString(),
                      title: trip['title']?.toString(),
                      onOpen: () => open(trip),
                      openLabel: tt('Open'),
                      table: 'shared_trips',
                      moreActions: [
                        if ((OneSpaceEnv.usesLegacyBackend ||
                                trip['private_space_id'] == null) &&
                            space != null &&
                            trip['archived_at'] == null &&
                            CounterSource.trip(trip) != null)
                          ItemMenuAction(
                            'Add to counters',
                            Icons.hourglass_bottom_outlined,
                            () => CounterSourceActions.open(
                              context,
                              space!,
                              CounterSource.trip(trip),
                            ),
                          ),
                      ],
                      removed: trip['archived_at'] != null,
                      onChanged: load,
                    ),
                  ),
            ],
          ),
        ),
      ),
    );
  }
}

const tripModes = <String, String>{
  'flight': 'Flight',
  'road': 'Road trip',
  'train': 'Train',
  'other': 'Other',
};

/// R67 (forms review): the trip's first step. Everything that shapes the
/// search sits here: how we travel, one way or round trip, airports (as
/// 3-letter codes for flights), dates, flexible dates, who is traveling and
/// how many passengers. A new trip says Next: it is saved and its page opens.
class TripEditor extends StatefulWidget {
  const TripEditor({
    super.key,
    required this.spaceId,
    this.existing,
    this.prefill,
    this.onCreated,
  });

  /// R53: called with the new trip's id so "Create from this" can link it.
  final Future<void> Function(String id)? onCreated;
  final String spaceId;
  final Map<String, dynamic>? existing;

  /// R52: fields pre-filled for a new trip (from shared content); never an id.
  final Map<String, String>? prefill;
  @override
  State<TripEditor> createState() => _TripEditorState();
}

class _TripEditorState extends State<TripEditor>
    with FormChangeTracker<TripEditor> {
  @override
  String get signature => [
    title.text,
    origin,
    destination,
    originText.text,
    destinationText.text,
    notes.text,
    from,
    to,
    visibility,
    mode,
    tripType,
    traveler,
    adults,
    children,
    infants,
    flexible,
  ].join('|');

  final db = Supabase.instance.client;
  late final TextEditingController title, notes, originText, destinationText;
  String? origin, destination, traveler;
  late String visibility, mode, tripType;
  DateTime? from, to;
  int adults = 2, children = 0, infants = 0;
  bool flexible = false, saving = false, adultsTouched = false;
  SpacePeople? people;
  String? error;
  @override
  void initState() {
    super.initState();
    final x = widget.existing ?? widget.prefill ?? {};
    title = TextEditingController(text: (x['title'] ?? '').toString());
    notes = TextEditingController(text: (x['notes'] ?? '').toString());
    mode = (x['travel_mode'] ?? 'flight').toString();
    tripType = (x['trip_type'] ?? 'round').toString();
    final o = (x['origin'] ?? '').toString().trim(),
        d = (x['destination'] ?? '').toString().trim();
    origin = o.isEmpty ? null : o;
    destination = d.isEmpty ? null : d;
    originText = TextEditingController(text: o);
    destinationText = TextEditingController(text: d);
    visibility =
        (x['visibility'] ??
                (!OneSpaceEnv.usesLegacyBackend && widget.spaceId.isEmpty
                    ? 'private'
                    : 'shared'))
            .toString();
    from = DateTime.tryParse((x['start_on'] ?? '').toString());
    to = DateTime.tryParse((x['end_on'] ?? '').toString());
    traveler = x['traveler_id']?.toString();
    final e = widget.existing;
    if (e != null) {
      adults = (e['adults'] as num?)?.toInt() ?? 2;
      children = (e['children'] as num?)?.toInt() ?? 0;
      infants = (e['infants'] as num?)?.toInt() ?? 0;
      flexible = e['flexible_dates'] == true;
      adultsTouched = true;
    }
    SpacePeople.load().then((p) {
      if (mounted) setState(() => people = p);
    });
    Airports.load().then((_) {
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    title.dispose();
    notes.dispose();
    originText.dispose();
    destinationText.dispose();
    super.dispose();
  }

  Future<void> save() async {
    if (saving) return;
    if (title.text.trim().isEmpty) {
      setState(() => error = 'Give the trip a name.');
      return;
    }
    if (from != null && to != null && to!.isBefore(from!)) {
      setState(() => error = 'The return date cannot be before departure.');
      return;
    }
    if (adults + children + infants == 0) {
      setState(() => error = 'Add at least one passenger.');
      return;
    }
    final flight = mode == 'flight';
    final o = flight ? (origin ?? '') : originText.text.trim();
    final d = flight ? (destination ?? '') : destinationText.text.trim();
    setState(() {
      saving = true;
      error = null;
    });
    try {
      final values = <String, dynamic>{
        'title': title.text.trim(),
        'origin': o,
        'destination': d,
        'notes': notes.text.trim(),
        'travel_mode': mode,
        'trip_type': tripType,
        'traveler_id': traveler,
        'adults': adults,
        'children': children,
        'infants': infants,
        'flexible_dates': flexible,
        'start_on': from == null ? null : CalendarRules.sqlDate(from!),
        'end_on': to == null || tripType == 'one_way'
            ? null
            : CalendarRules.sqlDate(to!),
      };
      if (widget.existing == null) {
        final personal =
            !OneSpaceEnv.usesLegacyBackend && visibility == 'private';
        if (!personal && widget.spaceId.isEmpty) {
          throw StateError('Connect with a partner before sharing Trips');
        }
        final created = await db
            .from('shared_trips')
            .insert({
              ...values,
              // A private trip is always the account owner's own trip.
              if (personal) 'traveler_id': db.auth.currentUser!.id,
              if (personal)
                'private_space_id': db.auth.currentUser!.id
              else
                'space_id': widget.spaceId,
              'created_by': db.auth.currentUser!.id,
              'visibility': visibility, 'status': 'planning',
            })
            .select('id')
            .single();
        final id = created['id'].toString();
        await widget.onCreated?.call(id);
        if (!mounted) return;
        // Next: the trip is saved; its page is the next step.
        Navigator.of(context).pushReplacement(
          MaterialPageRoute<void>(builder: (_) => TripDetail(tripId: id)),
          result: true,
        );
        return;
      }
      await db
          .from('shared_trips')
          .update(values)
          .eq('id', widget.existing!['id']);
      if (mounted) Navigator.pop(context, true);
    } on PostgrestException catch (e) {
      if (mounted) setState(() => error = e.message);
    } catch (_) {
      if (mounted) setState(() => error = 'Unable to save trip.');
    } finally {
      if (mounted) setState(() => saving = false);
    }
  }

  void setTraveler(String? v) {
    setState(() {
      traveler = v;
      if (!adultsTouched) adults = v == null ? 2 : 1;
    });
  }

  @override
  Widget build(BuildContext context) {
    final editing = widget.existing != null;
    final flight = mode == 'flight';
    final p = people;
    return EditorScaffold(
      illustration: Icons.flight_takeoff_rounded,
      title: editing ? tt('Edit trip') : tt('New trip'),
      isNew: !editing,
      isChanged: () => changed,
      isComplete: () => title.text.trim().isNotEmpty,
      listenTo: [title, notes, originText, destinationText],
      saving: saving,
      onSave: save,
      saveLabel: editing ? 'Save' : 'Next',
      meta: MetaStrip(
        personal: widget.spaceId.isEmpty,
        value: MetaValues(shared: visibility == 'shared'),
        showBelongs: false,
        showDate: false,
        enabled: !editing,
        onChanged: (v) => setState(
          () => visibility =
              (!OneSpaceEnv.usesLegacyBackend && widget.spaceId.isEmpty)
              ? 'private'
              : (v.shared ? 'shared' : 'private'),
        ),
      ),
      body: ListView(
        padding: const EdgeInsets.all(18),
        children: [
          PlanTitleField(
            icon: tripModeIcon(mode),
            child: TextField(
              controller: title,
              style: Theme.of(context).textTheme.titleLarge
                  ?.copyWith(fontSize: 21, fontWeight: FontWeight.w700),
              decoration: InputDecoration(
                filled: false,
                contentPadding: EdgeInsets.zero,
                floatingLabelBehavior: FloatingLabelBehavior.always,
                floatingLabelStyle: TextStyle(
                  color: Theme.of(context).colorScheme.primary,
                  fontSize: 16,
                  fontWeight: FontWeight.w700,
                ),
                enabledBorder: InputBorder.none,
                focusedBorder: InputBorder.none,
                hintStyle: Theme.of(context).textTheme.bodyMedium?.copyWith(
                  color: Theme.of(context).colorScheme.onSurfaceVariant,
                ),
                labelText: tt('Trip name *'),
                hintText: tt(
                  'A family visit, a weekend away, a summer holiday…',
                ),
                border: InputBorder.none,
              ),
            ),
          ),
          ChapterLabel(tt('How are we traveling?'), Icons.explore_outlined),
          PlanPalette(
            columns: 4,
            children: [
              for (final (i, option) in tripModes.entries.indexed)
                PaletteTile(
                  icon: tripModeIcon(option.key),
                  label: tt(option.value),
                  tone: i,
                  selected: mode == option.key,
                  onTap: () => setState(() => mode = option.key),
                ),
            ],
          ),
          const SizedBox(height: 12),
          ChoiceRow<String>(
            label: tt('Trip type'),
            options: const {'round': 'Round trip', 'one_way': 'One way'},
            selected: tripType,
            icons: const {
              'round': Icons.sync_alt,
              'one_way': Icons.arrow_right_alt,
            },
            onSelected: (v) {
              if (v != null) setState(() => tripType = v);
            },
          ),
          ChapterLabel(tt('Where'), Icons.map_outlined),
          if (flight) ...[
            AirportField(
              label: tt('From'),
              value: origin,
              onChanged: (v) => setState(() => origin = v),
            ),
            AirportField(
              label: tt('To'),
              value: destination,
              icon: Icons.flight_land_outlined,
              onChanged: (v) => setState(() => destination = v),
            ),
          ] else ...[
            TextField(
              controller: originText,
              maxLength: 160,
              decoration: InputDecoration(
                labelText: tt('From'),
                prefixIcon: const SpaceIcon(Icons.trip_origin),
              ),
            ),
            const SizedBox(height: 6),
            TextField(
              controller: destinationText,
              maxLength: 160,
              decoration: InputDecoration(
                labelText: tt('To'),
                prefixIcon: const SpaceIcon(Icons.place_outlined),
              ),
            ),
          ],
          ChapterLabel(tt('When'), Icons.date_range_outlined),
          DateField(
            label: tt('Leaving'),
            value: from,
            first: DateTime(2000),
            last: DateTime(2100),
            onChanged: (v) => setState(() => from = v),
          ),
          if (tripType == 'round')
            DateField(
              label: tt('Coming back'),
              value: to,
              first: from ?? DateTime(2000),
              last: DateTime(2100),
              onChanged: (v) => setState(() => to = v),
            ),
          Align(
            alignment: AlignmentDirectional.centerStart,
            child: OptionChip(
              label: tt('Flexible dates'),
              icon: Icons.date_range_outlined,
              value: flexible,
              onChanged: (v) => setState(() => flexible = v),
            ),
          ),
          Padding(
            padding: const EdgeInsets.only(top: 4),
            child: Text(
              tt(
                'Dates can wait while you plan. Booking a flight fills them in.',
              ),
              style: Theme.of(context).textTheme.bodySmall,
            ),
          ),
          if (!OneSpaceEnv.usesLegacyBackend && visibility == 'private') ...[
            ChapterLabel(tt("Who's traveling"), Icons.group_outlined),
            Text(
              tt(
                'Only you can see this trip, so it is planned for you. Choose Both of us to plan a trip for your partner.',
              ),
              style: Theme.of(context).textTheme.bodySmall,
            ),
          ] else ...[
            ChapterLabel(tt("Who's traveling"), Icons.group_outlined),
            if (p != null && p.partnerId != null)
              Wrap(
                spacing: 8,
                runSpacing: 6,
                children: [
                  ChoiceChip(
                    label: Text(tt('Both of us')),
                    selected: traveler == null,
                    onSelected: (_) => setTraveler(null),
                  ),
                  ChoiceChip(
                    label: Text(tt('Me')),
                    selected: traveler == p.me,
                    onSelected: (_) => setTraveler(p.me),
                  ),
                  ChoiceChip(
                    label: Text(tt(p.partnerName)),
                    selected: traveler == p.partnerId,
                    onSelected: (_) => setTraveler(p.partnerId),
                  ),
                ],
              ),
          ],
          const SizedBox(height: 10),
          CountStepper(
            label: tt('Adults'),
            help: tt('12 and over'),
            value: adults,
            icon: Icons.person_outline,
            onChanged: (v) => setState(() {
              adults = v;
              adultsTouched = true;
            }),
          ),
          CountStepper(
            label: tt('Children'),
            help: tt('2 to 11'),
            value: children,
            icon: Icons.child_care_outlined,
            onChanged: (v) => setState(() => children = v),
          ),
          CountStepper(
            label: tt('Infants'),
            help: tt('Under 2'),
            value: infants,
            icon: Icons.baby_changing_station_outlined,
            onChanged: (v) => setState(() => infants = v),
          ),
          ChapterLabel(tt('Notes'), Icons.edit_note_rounded),
          TextField(
            controller: notes,
            maxLength: 5000,
            minLines: 3,
            maxLines: 8,
            decoration: InputDecoration(
              labelText: tt('Plans, ideas and things to remember'),
              alignLabelWithHint: true,
            ),
          ),
          if (editing)
            Text(
              tt(
                'Who can see it stays as it was created, to protect travel documents.',
              ),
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
    );
  }
}

class TripDetail extends StatefulWidget {
  const TripDetail({
    super.key,
    required this.tripId,
    this.focusConversation = false,
  });
  final bool focusConversation;
  final String tripId;
  @override
  State<TripDetail> createState() => _TripDetailState();
}

class _TripDetailState extends State<TripDetail> {
  final _links = GlobalKey<LinkedItemsStripState>();
  final db = Supabase.instance.client;
  final message = TextEditingController();
  Map<String, dynamic>? trip;
  List<Map<String, dynamic>> items = [], messages = [];
  bool loading = true, busy = false, showRemoved = false, flightBooked = false;
  JourneySection? _selected;
  Timer? _midnight;
  late final AppLifecycleListener _lifecycle;
  final _scroll = InlineThreadScroll();
  final _composerFocus = FocusNode();
  int _messageLimit = 250;
  bool _attaching = false;

  Future<void> _attach() async {
    if (_attaching) return;
    setState(() => _attaching = true);
    try {
      await TripDocumentsSection.attach(context, widget.tripId, items);
    } finally {
      if (mounted) setState(() => _attaching = false);
    }
  }

  // A paused phone can miss the timer. Refresh both on resume and when
  // local midnight passes, even when a long trip remains open.
  void _watchDay() {
    _midnight?.cancel();
    final now = DateTime.now();
    final tomorrow = DateTime(now.year, now.month, now.day + 1);
    _midnight = Timer(tomorrow.difference(now), _newDay);
  }

  void _newDay() {
    if (!mounted) return;
    _watchDay();
    setState(() {});
  }

  final previews = <String, String>{};
  bool? flightsOpen;
  SpacePeople? people;
  String? error;
  RealtimeChannel? _changes;
  Timer? _debounce;
  int _request = 0;

  @override
  void initState() {
    super.initState();
    _composerFocus.addListener(() {
      if (_composerFocus.hasFocus) _scroll.showLatest();
    });
    _watchDay();
    _lifecycle = AppLifecycleListener(onResume: _newDay);
    _changes = db
        .channel('trip-detail-' + widget.tripId)
        .onPostgresChanges(
          event: PostgresChangeEvent.all,
          schema: 'public',
          table: 'shared_trips',
          filter: PostgresChangeFilter(
            type: PostgresChangeFilterType.eq,
            column: 'id',
            value: widget.tripId,
          ),
          callback: (_) => _scheduleRefresh(),
        )
        .onPostgresChanges(
          event: PostgresChangeEvent.all,
          schema: 'public',
          table: 'trip_items',
          filter: PostgresChangeFilter(
            type: PostgresChangeFilterType.eq,
            column: 'trip_id',
            value: widget.tripId,
          ),
          callback: (_) => _scheduleRefresh(),
        )
        .onPostgresChanges(
          event: PostgresChangeEvent.all,
          schema: 'public',
          table: 'trip_flight_options',
          filter: PostgresChangeFilter(
            type: PostgresChangeFilterType.eq,
            column: 'trip_id',
            value: widget.tripId,
          ),
          callback: (_) => _scheduleRefresh(),
        )
        .onPostgresChanges(
          event: PostgresChangeEvent.all,
          schema: 'public',
          table: 'trip_messages',
          filter: PostgresChangeFilter(
            type: PostgresChangeFilterType.eq,
            column: 'trip_id',
            value: widget.tripId,
          ),
          callback: (_) => _scheduleRefresh(),
        )
        .subscribe();
    SpacePeople.load().then((p) {
      if (mounted) setState(() => people = p);
    });
    Airports.load().then((_) {
      if (mounted) setState(() {});
    });
    load();
  }

  void _scheduleRefresh() {
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 700), () {
      if (mounted) load();
    });
  }

  @override
  void dispose() {
    _request++;
    _debounce?.cancel();
    final channel = _changes;
    if (channel != null) unawaited(db.removeChannel(channel));
    _midnight?.cancel();
    _lifecycle.dispose();
    _composerFocus.dispose();
    _scroll.dispose();
    message.dispose();
    super.dispose();
  }

  Future<void> load() async {
    final request = ++_request;
    final user = db.auth.currentUser?.id;
    if (user == null) return;
    try {
      final t = await db
          .from('shared_trips')
          .select()
          .eq('id', widget.tripId)
          .single();
      var failures = 0;
      Future<dynamic> safe(dynamic task) async {
        try {
          return await task;
        } catch (_) {
          failures++;
          return null;
        }
      }

      final results = await Future.wait([
        safe(
          db
              .from('trip_items')
              .select()
              .eq('trip_id', widget.tripId)
              .limit(250),
        ),
        safe(
          db
              .from('trip_messages')
              .select()
              .eq('trip_id', widget.tripId)
              .isFilter('archived_at', null)
              .order('created_at', ascending: false)
              .limit(_messageLimit),
        ),
        safe(
          db
              .from('trip_flight_options')
              .select('id')
              .eq('trip_id', widget.tripId)
              .eq('status', 'booked')
              .isFilter('archived_at', null)
              .limit(1),
        ),
      ]);
      if (!mounted || request != _request || db.auth.currentUser?.id != user) {
        return;
      }
      final ordered = List<Map<String, dynamic>>.from(results[0] ?? items)
        ..sort((a, b) {
          final da = (a['local_date'] ?? '9999-12-31').toString();
          final db = (b['local_date'] ?? '9999-12-31').toString();
          final d = da.compareTo(db);
          return d != 0
              ? d
              : (a['local_time'] ?? '99:99').toString().compareTo(
                  (b['local_time'] ?? '99:99').toString(),
                );
        });
      final firstOpen = trip == null;
      final followChat = firstOpen
          ? widget.focusConversation
          : _scroll.readingLatest &&
                results[1] != null &&
                (results[1] as List).firstOrNull?['id'] !=
                    messages.lastOrNull?['id'];
      setState(() {
        previews.clear();
        trip = t;
        items = ordered;
        if (results[1] != null) {
          messages = List<Map<String, dynamic>>.from(results[1]).reversed
              .toList();
        }
        if (results[2] != null) flightBooked = (results[2] as List).isNotEmpty;
        loading = false;
        error = failures == 0 ? null : 'Some trip sections could not refresh. Existing information is kept; pull down to retry.';
      });
      if (followChat) _scroll.showLatest();
    } on PostgrestException catch (e) {
      if (mounted && request == _request && db.auth.currentUser?.id == user) {
        setState(() {
          loading = false;
          error = e.message;
        });
      }
    } catch (_) {
      if (mounted && request == _request && db.auth.currentUser?.id == user) {
        setState(() {
          loading = false;
          error = 'Unable to open this trip.';
        });
      }
    }
  }

  Future<void> mutate(Future<void> Function() work) async {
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
      if (mounted) setState(() => error = 'Unable to save this change.');
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> editTrip() async {
    if (trip == null) return;
    final saved = await Navigator.of(context).push<bool>(
      MaterialPageRoute(
        builder: (_) => TripEditor(
          spaceId: trip!['space_id']?.toString() ?? '',
          existing: trip,
        ),
      ),
    );
    if (saved == true && mounted) await load();
  }

  Future<void> editItem([Map<String, dynamic>? item]) async {
    if (item == null && !SubscriptionScope.allowNew(context)) return;
    final saved = await Navigator.of(context).push<bool>(
      MaterialPageRoute(
        builder: (_) => TripItemEditor(
          tripId: widget.tripId,
          existing: item,
          trip: trip,
          fromBookings: _selected == JourneySection.bookings,
        ),
      ),
    );
    if (saved == true && mounted) await load();
  }

  Future<void> setTripRemoved() async {
    final t = trip;
    if (t == null) return;
    if (t['archived_at'] == null) {
      final ok = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          scrollable: true,
          title: Text(tt('Remove this trip?')),
          content: Text(
            tt(
              'It moves to Removed. You can restore it from the filter anytime.',
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: Text(tt('Cancel')),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: Text(tt('Remove')),
            ),
          ],
        ),
      );
      if (ok != true) return;
    }
    await mutate(() async {
      await db
          .from('shared_trips')
          .update({
            'archived_at': t['archived_at'] == null
                ? DateTime.now().toUtc().toIso8601String()
                : null,
          })
          .eq('id', widget.tripId);
    });
  }

  Future<void> setCancelled(bool cancel) async {
    await mutate(() async {
      // Reopening hands the status back to the automatic rules.
      await db
          .from('shared_trips')
          .update({'status': cancel ? 'cancelled' : 'planning'})
          .eq('id', widget.tripId);
    });
  }

  Future<void> setItemRemoved(Map<String, dynamic> item) async {
    await mutate(() async {
      await db
          .from('trip_items')
          .update({
            'archived_at': item['archived_at'] == null
                ? DateTime.now().toUtc().toIso8601String()
                : null,
          })
          .eq('id', item['id'])
          .eq('trip_id', widget.tripId);
    });
  }

  Future<void> postMessage() async {
    if (!SubscriptionScope.allowNew(context)) return;
    final body = message.text.trim();
    if (body.isEmpty) return;
    await mutate(() async {
      await db.from('trip_messages').insert({
        'trip_id': widget.tripId,
        'body': body,
      });
      if (!mounted) return;
      if (message.text.trim() == body) message.clear();
    });
    if (mounted && error == null) _scroll.showLatest();
  }

  Future<void> retract(Map<String, dynamic> item) async {
    await mutate(() async {
      await db
          .from('trip_messages')
          .update({'archived_at': DateTime.now().toUtc().toIso8601String()})
          .eq('id', item['id'])
          .eq('created_by', db.auth.currentUser!.id);
    });
  }

  Future<void> openLink(String text) async {
    final uri = Uri.tryParse(text);
    if (uri == null || !['http', 'https'].contains(uri.scheme)) return;
    try {
      if (!await launchUrl(uri, mode: LaunchMode.externalApplication) &&
          mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(tt('Could not open this link.'))),
        );
      }
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(tt('Could not open this link.'))),
        );
      }
    }
  }

  String _date(Object? raw) {
    final d = DateTime.tryParse((raw ?? '').toString());
    return d == null
        ? ''
        : MaterialLocalizations.of(context).formatMediumDate(d);
  }

  IconData kindIcon(String kind) => switch (kind) {
    'flight' => Icons.flight_outlined,
    'stay' => Icons.hotel_outlined,
    'transport' => Icons.directions_car_outlined,
    'activity' => Icons.place_outlined,
    'booking' => Icons.book_online_outlined,
    _ => Icons.note_alt_outlined,
  };
  String place(Object? v) {
    final s = (v ?? '').toString();
    return Airports.isCode(s) ? Airports.label(s) : s;
  }

  void directions(String destination) => openLink(
    Uri.https('www.google.com', '/maps/dir/', {
      'api': '1',
      'destination': destination,
    }).toString(),
  );

  Widget itineraryCard(
    Map<String, dynamic> entry, {
    required bool first,
    required bool last,
  }) {
    final deleted = entry['archived_at'] != null;
    final amount = entry['estimated_cost'] == null
        ? ''
        : entry['currency'].toString() +
              ' ' +
              entry['estimated_cost'].toString();
    final from = place(entry['location']), to = place(entry['destination']);

    return JourneyStop(
      first: first,
      last: last,
      removed: deleted,
      time: journeyTime(context, entry['local_time']),
      title: journeyValue(entry['title']),
      icon: kindIcon(journeyValue(entry['kind'])),
      actions: AnchoredMenuButton<String>(
        tooltip: tt('More'),
        onSelected: (v) {
          if (v == 'edit') {
            editItem(entry);
          } else if (v == 'link') {
            openLink(entry['source_url'].toString());
          } else if (v == 'counter' && trip != null) {
            CounterSourceActions.open(
              context,
              trip!['space_id'].toString(),
              CounterSource.itinerary(
                entry,
                shared: trip!['visibility'] != 'private',
              ),
            );
          } else if (v == 'remove') {
            setItemRemoved(entry);
          }
        },
        itemBuilder: (_) => [
          if (!deleted && CounterSource.itinerary(entry) != null)
            iconMenuItem(
              'counter',
              Icons.hourglass_bottom_outlined,
              'Add to counters',
            ),
          if (!deleted) iconMenuItem('edit', MenuIcons.edit, 'Edit'),
          if (journeyValue(entry['source_url']).isNotEmpty)
            iconMenuItem('link', Icons.open_in_new, 'Open booking link'),
          iconMenuItem(
            'remove',
            deleted ? MenuIcons.restore : MenuIcons.remove,
            deleted ? 'Restore' : 'Remove',
          ),
        ],
      ),
      details: [
        if (!deleted)
          if (previews[journeyValue(entry['id'])] case final String doc)
            TripPhotoPreview(
              key: ValueKey(doc),
              tripId: widget.tripId,
              itemId: journeyValue(entry['id']),
              documentId: doc,
              onClose: () => setState(() => previews.remove(entry['id'])),
            ),
        if (from.isNotEmpty || to.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(top: 4, bottom: 2),
            child: Text(
              [if (from.isNotEmpty) from, if (to.isNotEmpty) to].join(' → '),
            ),
          ),
        if (entry['end_date'] != null)
          Text(
            tt('Ends / arrives: ') +
                _date(entry['end_date']) +
                (entry['end_time'] != null
                    ? ' · ' + entry['end_time'].toString().substring(0, 5)
                    : ''),
          ),
        if (journeyValue(entry['provider']).isNotEmpty)
          Text(tt(entry['provider'].toString())),
        if (journeyValue(entry['booking_reference']).isNotEmpty)
          Row(
            children: [
              Expanded(
                child: Text(
                  tt('Reference: ') + entry['booking_reference'].toString(),
                ),
              ),
              IconButton(
                tooltip: tt('Copy booking reference'),
                icon: const SpaceIcon(Icons.copy_outlined, size: 18),
                onPressed: () => Clipboard.setData(
                  ClipboardData(text: entry['booking_reference'].toString()),
                ),
              ),
            ],
          ),
        if (amount.isNotEmpty) Text(tt('Cost: ') + amount),
        if (journeyValue(entry['details']).isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(top: 4),
            child: SelectableText(entry['details'].toString()),
          ),
        if (!deleted && (from.isNotEmpty || to.isNotEmpty))
          Align(
            alignment: AlignmentDirectional.centerStart,
            child: TextButton.icon(
              onPressed: () => directions(to.isEmpty ? from : to),
              icon: const SpaceIcon(Icons.directions_outlined, size: 18),
              label: Text(journeyCopy('Directions', 'الاتجاهات')),
            ),
          ),
      ],
    );
  }

  Widget _journeyInfo(
    Map<String, dynamic> t,
    String status,
    JourneyPhase phase,
  ) {
    final theme = Theme.of(context);
    final p = people;
    final who = t['visibility'] == 'private' || t['private_space_id'] != null
        ? tt('Me')
        : t['traveler_id'] == null
        ? tt('Both of us')
        : t['traveler_id'] == p?.me
        ? tt('Me')
        : (p?.partnerName ?? tt('Partner'));
    final pax = TripRules.passengers(t)
        .map(tt)
        .join(OneSpacePhrases.arabic ? '، ' : ', ');
    final start = DateTime.tryParse(journeyValue(t['start_on']));
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        TripOverview(trip: t, status: status),
        const SizedBox(height: 15),
        Row(
          children: [
            SpaceIcon(
              Icons.group_outlined,
              color: theme.colorScheme.onSurfaceVariant,
              size: 18,
            ),
            const SizedBox(width: 6),
            Expanded(
              child: Text(
                [who, if (pax.isNotEmpty) pax].join(' · '),
                style: theme.textTheme.bodyMedium,
              ),
            ),
          ],
        ),
        if (t['flexible_dates'] == true)
          Text(tt('Flexible dates'), style: theme.textTheme.bodyMedium),
        if (start != null && status != 'completed' && status != 'cancelled')
          Padding(
            padding: const EdgeInsets.only(top: 6),
            child: Text(
              switch (phase) {
                JourneyPhase.returning => journeyCopy(
                  'Returning today',
                  'العودة اليوم',
                ),
                JourneyPhase.sameDay => journeyCopy(
                  'Departure and return today',
                  'الذهاب والعودة اليوم',
                ),
                JourneyPhase.away => journeyCopy(
                  'Day ${CalendarRules.calendarDaysUntil(start, DateTime.now()) + 1}',
                  'اليوم ${CalendarRules.calendarDaysUntil(start, DateTime.now()) + 1}',
                ),
                _ => tt(TripRules.countdownLabel(start, DateTime.now())),
              },
              style: theme.textTheme.titleSmall?.copyWith(
                color: theme.colorScheme.primary,
              ),
            ),
          ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final t = trip;
    final active = items.where((i) => i['archived_at'] == null).toList();
    final stops = items
        .where((i) => showRemoved || i['archived_at'] == null)
        .toList();
    final amounts = TripRules.sumByCurrency(active);
    final isFlight = (t?['travel_mode'] ?? 'flight') == 'flight';
    final now = DateTime.now();
    final st = t == null ? 'planning' : TripRules.status(t, now);
    final phase = JourneyPhase.forTrip(t ?? const {}, now);
    final section = _selected ?? phase.initialSection;
    final personal =
        t?['private_space_id'] != null || t?['visibility'] == 'private';
    final me = db.auth.currentUser?.id ?? '';
    final spaceId = personal ? null : t?['space_id']?.toString();
    final names = spaceId == null
        ? null
        : CurrentSpaceCache.instance.memberNamesFor(spaceId);
    final withPreparation =
        OneSpaceEnv.usesLegacyBackend || t?['private_space_id'] == null;
    final VoidCallback? add = switch (section) {
      JourneySection.itinerary || JourneySection.bookings => () => editItem(),
      JourneySection.documents => _attaching ? null : _attach,
      JourneySection.plans when withPreparation =>
        () => TripPreparationSection.addChecklist(context, widget.tripId),
      _ => null,
    };
    final reservations = active.where(journeyHasReservation).toList();
    final places = <String>{
      for (final e in active) ...[
        place(e['location']).trim(),
        place(e['destination']).trim(),
      ],
    }..remove('');
    bool sameDay(int a, int b) =>
        b >= 0 &&
        b < stops.length &&
        stops[a]['local_date'] == stops[b]['local_date'];
    return SpacePaper(
      'plan',
      child: Scaffold(
        backgroundColor: Colors.transparent,
        appBar: loading || t == null ? AppBar(title: Text(tt('Trip'))) : null,
        body: loading
            ? const Center(child: CircularProgressIndicator())
            : t == null
            ? PlanNotice(
                message: tt(error ?? 'Trip not available'),
                mode: SceneMode.travel,
                onRetry: load,
              )
            : ConversationBody(
                onAdd: t['archived_at'] == null ? add : null,
                addLabel: switch (section) {
                  JourneySection.documents => 'Attach',
                  JourneySection.plans => 'Checklist',
                  JourneySection.bookings => 'Reservation',
                  _ => 'Add',
                },
                composer: ConversationComposer(
                  spaceId: spaceId,
                  controller: message,
                  focusNode: _composerFocus,
                  maxLength: 3000,
                  onSend: busy ? null : postMessage,
                  hint: personal
                      ? tt('Add my note')
                      : tt('Message your partner…'),
                  sendLabel: personal ? tt('Add my note') : tt('Send message'),
                ),
                content: RefreshIndicator(
                  onRefresh: load,
                  child: ListView(
                    controller: _scroll,
                    keyboardDismissBehavior:
                        ScrollViewKeyboardDismissBehavior.onDrag,
                    physics: const AlwaysScrollableScrollPhysics(),
                    padding: EdgeInsets.zero,
                    children: [
                      JourneyMasthead(
                        art: isFlight ? 'flight' : 'trips',
                        overview: _journeyInfo(t, st, phase),
                        menu: ItemMenu(
                          kind: 'trip',
                          recordId: widget.tripId,
                          title: t['title']?.toString(),
                          statusActions: [
                            if (t['archived_at'] == null &&
                                st != 'cancelled' &&
                                st != 'completed')
                              ItemMenuAction(
                                tt('Cancel trip'),
                                MenuIcons.cancel,
                                () => setCancelled(true),
                              ),
                            if (t['archived_at'] == null && st == 'cancelled')
                              ItemMenuAction(
                                tt('Reopen'),
                                MenuIcons.reopen,
                                () => setCancelled(false),
                              ),
                          ],
                          onOpen: editTrip,
                          moreActions: [
                            if ((OneSpaceEnv.usesLegacyBackend ||
                                    t['private_space_id'] == null) &&
                                t['space_id'] != null &&
                                t['archived_at'] == null &&
                                CounterSource.trip(t) != null)
                              ItemMenuAction(
                                'Add to counters',
                                Icons.hourglass_bottom_outlined,
                                () => CounterSourceActions.open(
                                  context,
                                  t['space_id'].toString(),
                                  CounterSource.trip(t),
                                ),
                              ),
                            if (isFlight)
                              ItemMenuAction(
                                tt('Search on Google Flights'),
                                Icons.travel_explore,
                                () => openLink(tripGoogleFlights(t).toString()),
                              ),
                            if (t['space_id'] != null)
                              ItemMenuAction(
                                tt('Create from this'),
                                MenuIcons.createFrom,
                                () => createFromThis(
                                  context,
                                  kind: LinkKind.trip,
                                  id: widget.tripId,
                                  spaceId: t['space_id'].toString(),
                                  title: t['title'].toString(),
                                  date: DateTime.tryParse(
                                    t['start_on']?.toString() ?? '',
                                  ),
                                  shared: t['visibility'] != 'private',
                                  onLinked: () => _links.currentState?.reload(),
                                ),
                              ),
                          ],
                          removed: t['archived_at'] != null,
                          onRemove: busy ? null : setTripRemoved,
                        ),
                      ),
                      ...<Widget>[
                        JourneyTabs(
                          phase: phase,
                          selected: section,
                          itineraryCount: active.length,
                          onChanged: (tab) {
                            FocusScope.of(context).unfocus();
                            setState(() => _selected = tab);
                          },
                        ),
                        if (section == JourneySection.itinerary) ...[
                          const SizedBox(height: 12),
                          Wrap(
                            spacing: 10,
                            runSpacing: 4,
                            alignment: WrapAlignment.spaceBetween,
                            crossAxisAlignment: WrapCrossAlignment.center,
                            children: [
                              Text(
                                tt('Local times, exactly as on the booking.'),
                                style: Theme.of(context).textTheme.bodySmall,
                              ),
                              if (items.any((i) => i['archived_at'] != null))
                                IconButton(
                                  tooltip: tt(
                                    showRemoved
                                        ? 'Hide removed'
                                        : 'Show removed',
                                  ),
                                  isSelected: showRemoved,
                                  icon: const SpaceIcon(Icons.delete_outline),
                                  selectedIcon: const SpaceIcon(Icons.delete),
                                  onPressed: () => setState(
                                    () => showRemoved = !showRemoved,
                                  ),
                                ),
                            ],
                          ),
                          const SizedBox(height: 6),
                        ],
                        if (section == JourneySection.places) ...[
                          const SizedBox(height: 16),
                          if (places.isEmpty)
                            Text(
                              journeyCopy(
                                'Add a location to an itinerary item to see it here.',
                                'أضف موقعاً إلى خطة الرحلة ليظهر هنا.',
                              ),
                            ),
                          for (final (i, address) in places.indexed)
                            ListTile(
                              contentPadding: EdgeInsets.zero,
                              leading: CircleAvatar(
                                child: Text(
                                  MaterialLocalizations.of(context)
                                      .formatDecimal(i + 1),
                                ),
                              ),
                              onTap: () => directions(address),
                              title: Text(address),
                              trailing: SpaceIcon(
                                Icons.directions_outlined,
                                semanticLabel: journeyCopy(
                                  'Directions',
                                  'الاتجاهات',
                                ),
                              ),
                            ),
                        ] else if (section == JourneySection.bookings) ...[
                          const SizedBox(height: 16),
                          if (reservations.isEmpty)
                            Text(
                              journeyCopy(
                                'Reservations and confirmation numbers will appear here.',
                                'ستظهر هنا الحجوزات وأرقام التأكيد.',
                              ),
                            ),
                          for (final reservation in reservations)
                            JourneyReservation(
                              key: ValueKey(reservation['id']),
                              entry: reservation,
                              onOpen: () => editItem(reservation),
                              onCopy: () => Clipboard.setData(
                                ClipboardData(
                                  text: journeyValue(
                                    reservation['booking_reference'],
                                  ),
                                ),
                              ),
                              onLink: () => openLink(
                                journeyValue(reservation['source_url']),
                              ),
                            ),
                        ] else if (section == JourneySection.itinerary) ...[
                          if (stops.isEmpty)
                            Card(
                              elevation: 0,
                              child: Padding(
                                padding: const EdgeInsets.all(18),
                                child: Text(
                                  tt(
                                    'Add a flight, stay, activity or reservation to build the journey.',
                                  ),
                                ),
                              ),
                            ),
                          for (int i = 0; i < stops.length; i++) ...[
                            if (!sameDay(i, i - 1))
                              JourneyDay(
                                date: DateTime.tryParse(
                                  journeyValue(stops[i]['local_date']),
                                ),
                                start: DateTime.tryParse(
                                  journeyValue(t['start_on']),
                                ),
                              ),
                            itineraryCard(
                              stops[i],
                              first: !sameDay(i, i - 1),
                              last: !sameDay(i, i + 1),
                            ),
                          ],
                        ],
                        const SizedBox(height: 12),
                        if (section == JourneySection.documents && _attaching)
                          const LinearProgressIndicator(),
                        if (section == JourneySection.documents)
                          TripDocumentsSection(
                            onPreview: (doc) {
                              setState(() {
                                previews[journeyValue(doc['item_id'])] =
                                    journeyValue(doc['id']);
                                _selected = JourneySection.itinerary;
                              });
                            },
                            tripId: widget.tripId,
                            itineraryItems: items,
                          ),
                        if (section == JourneySection.bookings && isFlight) ...[
                          const SizedBox(height: 12),
                          Card(
                            elevation: 0,
                            clipBehavior: Clip.antiAlias,
                            child: ExpansionTile(
                              key: PageStorageKey(
                                'flights-${widget.tripId}-$flightBooked',
                              ),
                              initiallyExpanded: flightsOpen ?? !flightBooked,
                              onExpansionChanged: (v) => flightsOpen = v,
                              leading: SpaceIcon(
                                flightBooked
                                    ? Icons.check_circle
                                    : Icons.travel_explore,
                                color: flightBooked
                                    ? const Color(0xFF2E7D32)
                                    : null,
                              ),
                              title: Text(
                                tt('Flights'),
                                style: journeyHeading(context, 24),
                              ),
                              subtitle: Text(
                                tt(
                                  flightBooked
                                      ? 'Booked · tap to see the options'
                                      : 'Search, save and compare',
                                ),
                              ),
                              childrenPadding: const EdgeInsets.fromLTRB(
                                12,
                                0,
                                12,
                                12,
                              ),
                              children: [
                                TripFlightOptionsSection(
                                  tripId: widget.tripId,
                                  trip: t,
                                ),
                              ],
                            ),
                          ),
                        ],
                        if (section == JourneySection.plans) ...[
                          ListTile(
                            contentPadding: EdgeInsets.zero,
                            leading: const SpaceIcon(Icons.edit_note_outlined),
                            title: Text(
                              tt('Plans, ideas and things to remember'),
                            ),
                            subtitle: journeyValue(t['notes']).isEmpty
                                ? null
                                : SelectableText(t['notes'].toString()),
                            trailing: const SpaceIcon(Icons.edit_outlined),
                            onTap: editTrip,
                          ),
                          if (amounts.isNotEmpty)
                            Padding(
                              padding: const EdgeInsets.symmetric(vertical: 10),
                              child: Text(
                                tt('Costs so far: ') +
                                    TripRules.formatTotals(amounts),
                                style: Theme.of(context).textTheme.titleSmall,
                              ),
                            ),
                          if (withPreparation) ...[
                            LinkedItemsStrip(
                              key: _links,
                              kind: LinkKind.trip,
                              id: widget.tripId,
                            ),
                            TripPreparationSection(tripId: widget.tripId),
                          ],
                        ],
                        JourneyThreadHeading(personal: personal),
                        if (messages.isEmpty)
                          Text(
                            tt(
                              personal
                                  ? 'Keep personal notes about this trip.'
                                  : 'Share ideas or updates for this trip.',
                            ),
                          ),
                        if (messages.length == _messageLimit)
                          TextButton(
                            onPressed: () {
                              _messageLimit += 250;
                              load();
                            },
                            child: Text(
                              journeyCopy(
                                'Earlier messages',
                                'الرسائل السابقة',
                              ),
                            ),
                          ),
                        for (final m in messages)
                          ConversationBubble(
                            key: ValueKey(m['id']),
                            author: m['created_by']?.toString(),
                            me: me,
                            memberNames: names,
                            body: m['body']?.toString() ?? '',
                            createdAt: m['created_at'],
                            onRetract: !busy && m['created_by'] == me
                                ? () => retract(m)
                                : null,
                          ),
                        if (error != null)
                          Text(
                            tt(error!),
                            style: TextStyle(
                              color: Theme.of(context).colorScheme.error,
                            ),
                          ),

                        SizedBox(
                          height:
                              add == null ||
                                  MediaQuery.viewInsetsOf(context).bottom > 0
                              ? 16
                              : 96,
                        ),
                      ].map(
                        (w) => Center(
                          child: ConstrainedBox(
                            constraints: const BoxConstraints(maxWidth: 850),
                            child: SafeArea(
                              top: false,
                              bottom: false,
                              child: Padding(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 20,
                                ),
                                child: SizedBox(
                                  width: double.infinity,
                                  child: w,
                                ),
                              ),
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
}
