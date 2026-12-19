import 'package:onespace/theme/space_icon.dart';

import '../plans/plan_surfaces.dart';

import 'package:material_ui/material_ui.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'holiday_calendar_service.dart';
import '../../l10n/onespace_strings.dart';

import 'package:onespace/l10n/phrases.dart';
import 'package:onespace/core/space_members_cache.dart';

/// Holiday calendars are overlays, not copied or duplicated as editable events.
/// R69: holidays follow the countries the two of you live in. When a space
/// has never chosen any, each member's country (from their time zone) is
/// turned on by itself; after that the choice is yours.
class HolidayDefaults {
  const HolidayDefaults._();
  static final Set<String> _done = {};
  static Future<void> ensure(String spaceId) async {
    if (_done.contains(spaceId)) return;
    _done.add(spaceId);
    final db = Supabase.instance.client;
    try {
      final rows = await db
          .from('space_holiday_sources')
          .select('country_code')
          .eq('space_id', spaceId)
          .limit(1);
      if (rows.isNotEmpty) return;
      final members = await SpaceMembersCache.of(db, spaceId);
      final ids = [for (final m in members) m['user_id'].toString()];
      if (ids.isEmpty) return;
      final profiles = await db
          .from('profiles')
          .select('time_zone')
          .inFilter('id', ids);
      final codes = <String>{
        for (final p in profiles)
          if (HolidayCatalog.countryForTimeZone(p['time_zone']?.toString())
              case final String c)
            c,
      };
      for (final code in codes) {
        await db.from('space_holiday_sources').insert({
          'space_id': spaceId,
          'country_code': code,
          'enabled': true,
        });
      }
    } catch (_) {
      _done.remove(spaceId);
    }
  }
}

class HolidaySourcesPanel extends StatefulWidget {
  const HolidaySourcesPanel({
    super.key,
    required this.spaceId,
    required this.onChanged,
  });
  final String spaceId;
  final VoidCallback onChanged;
  @override
  State<HolidaySourcesPanel> createState() => _HolidaySourcesPanelState();
}

class _HolidaySourcesPanelState extends State<HolidaySourcesPanel> {
  final db = Supabase.instance.client;
  Map<String, bool> enabled = {};
  bool busy = false, loading = true;
  String? error;
  @override
  void initState() {
    super.initState();
    load();
  }

  Future<void> load() async {
    try {
      await HolidayDefaults.ensure(widget.spaceId);
      final rows = await db
          .from('space_holiday_sources')
          .select('country_code,enabled')
          .eq('space_id', widget.spaceId);
      if (mounted) {
        setState(() {
          enabled = {
            for (final row in rows)
              row['country_code'].toString(): row['enabled'] == true,
          };
          loading = false;
          error = null;
        });
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          error = 'Could not load holiday sources.';
          loading = false;
        });
      }
    }
  }

  Future<void> setCountry(String code, bool on) async {
    if (busy) return;
    setState(() {
      busy = true;
      error = null;
    });
    try {
      final exists = enabled.containsKey(code);
      if (exists) {
        await db
            .from('space_holiday_sources')
            .update({'enabled': on})
            .eq('space_id', widget.spaceId)
            .eq('country_code', code);
      } else {
        await db.from('space_holiday_sources').insert({
          'space_id': widget.spaceId,
          'country_code': code,
          'enabled': on,
        });
      }
      if (mounted) setState(() => enabled[code] = on);
      widget.onChanged();
    } on PostgrestException catch (e) {
      if (mounted) setState(() => error = e.message);
    } catch (_) {
      if (mounted) {
        setState(() => error = 'Could not update holiday selection.');
      }
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => PlanPanel(
    child: ExpansionTile(
      leading: const PlanSymbol(child: SpaceIcon(Icons.public_outlined)),
      title: Text(tr(context, 'holidaySourceTitle')),
      subtitle: Text(tr(context, 'holidaySourceHint')),
      childrenPadding: const EdgeInsetsDirectional.fromSTEB(12, 0, 12, 12),
      children: [
        if (loading)
          const LinearProgressIndicator()
        else
          for (final code in HolidayCatalog.countryNames.keys)
            CheckboxListTile(
              controlAffinity: ListTileControlAffinity.leading,
              checkboxShape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(7),
              ),
              contentPadding: EdgeInsets.zero,
              title: Text(tt(HolidayCatalog.label(code))),
              subtitle: Text(
                tt(
                  HolidayCatalog.builtIn.contains(code)
                      ? 'Built in: national days, Ramadan and the Eids (expected dates)'
                      : 'National public holidays · from Nager.Date',
                ),
              ),
              value: enabled[code] ?? false,
              onChanged: busy
                  ? null
                  : (value) => setCountry(code, value ?? false),
            ),
        Text(
          tt(
            'Islamic dates follow the Umm al-Qura calendar and can move by a day after the moon sighting. Your own birthdays and special dates are in Settings › Birthdays, anniversary & special dates.',
          ),
          style: TextStyle(fontSize: 12),
        ),
        if (error != null)
          Text(
            tt(error!),
            style: TextStyle(color: Theme.of(context).colorScheme.error),
          ),
      ],
    ),
  );
}
