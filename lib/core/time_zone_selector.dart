import 'package:onespace/theme/space_icon.dart';
import 'package:material_ui/material_ui.dart';
import 'package:onespace/l10n/phrases.dart';
import 'package:onespace/theme/scene.dart';

import 'partner_time_zones.dart';

/// Search the IANA zone catalogue. This requires no GPS/location permissions.
class TimeZoneSelector extends StatelessWidget {
  const TimeZoneSelector({
    super.key,
    required this.selected,
    required this.onChanged,
  });

  final String? selected;
  final ValueChanged<String?> onChanged;

  Future<void> choose(BuildContext context) async {
    final zones = PartnerTimeZones.all();
    final selectedZone = await showModalBottomSheet<String>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (sheetContext) => _ZoneSheet(zones: zones, selected: selected),
    );
    if (selectedZone != null) onChanged(selectedZone);
  }

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    child: InkWell(
      onTap: () => choose(context),
      borderRadius: BorderRadius.circular(18),
      child: InputDecorator(
        decoration: InputDecoration(
          labelText: tt('Your time zone'),
          prefixIcon: const SpaceIcon(Icons.travel_explore_outlined),
          suffixIcon: const SpaceIcon(Icons.unfold_more_rounded),
        ),
        child: Text(
          tt(
            selected == null
                ? 'Not set — tap to choose'
                : selected!.replaceAll('_', ' '),
          ),
        ),
      ),
    ),
  );
}

class _ZoneSheet extends StatefulWidget {
  const _ZoneSheet({required this.zones, required this.selected});
  final List<String> zones;
  final String? selected;
  @override
  State<_ZoneSheet> createState() => _ZoneSheetState();
}

class _ZoneSheetState extends State<_ZoneSheet> {
  final search = TextEditingController();
  @override
  void dispose() {
    search.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final zones = widget.zones;
    final text = search.text.trim().toLowerCase();
    final filtered = text.isEmpty
        ? zones
              .where(
                (z) => const [
                  'Asia/Riyadh',
                  'America/New_York',
                  'America/Los_Angeles',
                  'Europe/London',
                  'Africa/Cairo',
                  'Asia/Dubai',
                  'Etc/UTC',
                ].contains(z),
              )
              .toList()
        : zones.where((z) => z.toLowerCase().contains(text)).toList();
    final keyboard = MediaQuery.viewInsetsOf(context).bottom;
    final now = DateTime.now();
    return SafeArea(
      top: false,
      child: Padding(
        padding: EdgeInsets.only(bottom: keyboard),
        child: FractionallySizedBox(
          heightFactor: keyboard > 0 ? .98 : .83,
          child: CustomScrollView(
            keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
            slivers: [
              SliverPadding(
                padding: const EdgeInsets.fromLTRB(17, 0, 17, 8),
                sliver: SliverToBoxAdapter(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      if (keyboard == 0)
                        SceneHeader(
                          title: tt('Choose your time zone'),
                          mode: SceneMode.travel,
                          icon: Icons.public_rounded,
                          detail: tt(
                            'Search by region or city. No location access needed.',
                          ),
                        )
                      else
                        Row(
                          children: [
                            Expanded(
                              child: Text(
                                tt('Choose your time zone'),
                                style: theme.textTheme.titleLarge,
                              ),
                            ),
                            IconButton(
                              tooltip: tt('Close'),
                              onPressed: () => Navigator.of(context).pop(),
                              icon: const SpaceIcon(Icons.close_rounded),
                            ),
                          ],
                        ),
                      const SizedBox(height: 11),
                      TextField(
                        controller: search,
                        autofocus: true,
                        textInputAction: TextInputAction.search,
                        decoration: InputDecoration(
                          prefixIcon: const SpaceIcon(Icons.search_rounded),
                          labelText: tt('Search time zones'),
                          suffixIcon: search.text.isEmpty
                              ? null
                              : IconButton(
                                  tooltip: MaterialLocalizations.of(context)
                                      .clearButtonTooltip,
                                  onPressed: () => setState(search.clear),
                                  icon: const SpaceIcon(Icons.close_rounded),
                                ),
                        ),
                        onChanged: (_) => setState(() {}),
                      ),
                      const SizedBox(height: 9),
                      if (text.isEmpty)
                        Text(
                          '${tt('Type to search all')} ${zones.length} ${tt('regions.')}',
                          style: theme.textTheme.bodySmall,
                        ),
                      if (filtered.isEmpty)
                        Padding(
                          padding: const EdgeInsets.symmetric(vertical: 22),
                          child: Text(
                            OneSpacePhrases.arabic
                                ? 'لم نجد منطقة زمنية مطابقة. جرّب اسم مدينة أو منطقة أخرى.'
                                : 'No matching time zones. Try another city or region.',
                            textAlign: TextAlign.center,
                          ),
                        ),
                    ],
                  ),
                ),
              ),
              SliverPadding(
                padding: const EdgeInsets.fromLTRB(17, 0, 17, 18),
                sliver: SliverList.builder(
                  itemCount: filtered.length,
                  itemBuilder: (context, index) {
                    final zone = filtered[index];
                    final selected = zone == widget.selected;
                    final local = PartnerTimeZones.inZone(zone, now);
                    final c = theme.colorScheme;
                    return Padding(
                      padding: const EdgeInsets.only(bottom: 7),
                      child: Material(
                        color: selected
                            ? c.primaryContainer
                            : Colors.transparent,
                        borderRadius: BorderRadius.circular(19),
                        clipBehavior: Clip.antiAlias,
                        child: ListTile(
                          selected: selected,
                          selectedColor: c.onPrimaryContainer,
                          selectedTileColor: c.primaryContainer,
                          leading: SpaceIcon(
                            Icons.schedule_outlined,
                            color: selected ? c.onPrimaryContainer : c.primary,
                          ),
                          title: Text(tt(zone.replaceAll('_', ' '))),
                          subtitle: local == null
                              ? null
                              : Text(
                                  PartnerTimeZones.offsetLabel(
                                    local.timeZoneOffset,
                                  ),
                                  textDirection: TextDirection.ltr,
                                ),
                          trailing: selected
                              ? const SpaceIcon(Icons.check_circle_rounded)
                              : null,
                          onTap: () => Navigator.of(context).pop(zone),
                        ),
                      ),
                    );
                  },
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
