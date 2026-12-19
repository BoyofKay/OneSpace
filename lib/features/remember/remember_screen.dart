import 'package:material_ui/material_ui.dart';
import 'package:onespace/l10n/phrases.dart';

import '../../l10n/onespace_strings.dart';
import '../contacts/contact_cards_screen.dart';
import '../counters/counters_screen.dart';
import '../hubs/experience.dart';
import '../hubs/illustrated_hub.dart';
import '../hubs/overview.dart';
import '../memories/memories_screen.dart';
import '../notes/notes_screen.dart';
import '../places/places_screen.dart';
import '../quick_add/quick_add_sheet.dart';
import '../share_in/items_to_sort_screen.dart';

/// Library keeps the Remember route slot. The summary exposes title, ID and
/// update time only. Scope and edit permission come from the note itself.
class RememberScreen extends StatelessWidget {
  const RememberScreen({
    super.key,
    required this.active,
    required this.refreshToken,
    required this.onOpen,
    required this.onAdd,
  });
  final bool active;
  final int refreshToken;
  final ValueChanged<Widget> onOpen;
  final ValueChanged<QuickAddKind> onAdd;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return HomeOverview(
      active: active,
      refreshToken: refreshToken,
      title: tt('Library'),
      cover: HubCover(
        kind: CoverKind.memories,
        title: OneSpacePhrases.lang == 'ar'
            ? 'لحظات تستحق أن تبقى'
            : 'Moments worth keeping',
        action: OneSpacePhrases.lang == 'ar' ? 'أضف قصة' : 'Add a story',
        onTap: () => onAdd(QuickAddKind.memory),
      ),
      preview: (data) {
        final recent = data['recent_notes'];
        final notes = recent is List
            ? recent
                  .whereType<Map>()
                  .where(
                    (note) =>
                        note['id'] is String &&
                        (note['id'] as String).isNotEmpty,
                  )
                  .take(3)
            : const <Map>[];
        return HomeSection(
          heading: tr(context, 'rememberRecentNotes'),
          emphasis: colors.secondary,
          children: [
            if (notes.isEmpty)
              HomeCallToAction(
                icon: Icons.note_add_outlined,
                title: tr(context, 'rememberNoNotes'),
                action: 'New note',
                color: colors.secondary,
                onPressed: () => onAdd(QuickAddKind.note),
              )
            else
              for (final note in notes)
                HomeAction(
                  icon: Icons.description_outlined,
                  color: colors.secondary,
                  title: note['title']?.toString().trim().isNotEmpty == true
                      ? note['title'].toString()
                      : tt('Untitled'),
                  detail: _updated(context, note['updated_at']),
                  onTap: () =>
                      onOpen(NotesScreen(initialNoteId: note['id'] as String)),
                ),
            const Divider(indent: 16, endIndent: 16),
            HomeAction(
              icon: Icons.inbox_outlined,
              title: tt('Items to sort'),
              detail: tt('Saved from other apps'),
              onTap: () => onOpen(const ItemsToSortScreen()),
            ),
          ],
        );
      },
      tools: (data) => DestinationGrid(
        heading: tt('Collections'),
        children: [
          HomeAction(
            icon: Icons.sticky_note_2_outlined,
            title: tt('Notes'),
            count: (data?['notes_count'] as num?)?.toInt(),
            onTap: () => onOpen(const NotesScreen()),
          ),
          HomeAction(
            icon: Icons.photo_library_outlined,
            title: tt('Memories'),
            detail: tt('Stories, scrapbooks and daily selfies'),
            color: colors.tertiary,
            onTap: () => onOpen(const MemoriesScreen()),
          ),
          HomeAction(
            icon: Icons.contacts_outlined,
            title: tt('Contact cards'),
            onTap: () => onOpen(const ContactCardsScreen()),
          ),
          HomeAction(
            icon: Icons.place_outlined,
            title: tt('Our places'),
            detail: tt('Where we have been together, and our bucket list'),
            color: colors.secondary,
            onTap: () => onOpen(const PlacesScreen()),
          ),
          HomeAction(
            icon: Icons.hourglass_bottom_rounded,
            title: tt('Counters'),
            detail: tt('Days since and days until the moments that matter'),
            onTap: () => onOpen(const CountersScreen()),
          ),
        ],
      ),
    );
  }

  String? _updated(BuildContext context, Object? raw) {
    final date = DateTime.tryParse(raw?.toString() ?? '')?.toLocal();
    if (date == null) return null;
    return MaterialLocalizations.of(context).formatShortDate(date);
  }
}
