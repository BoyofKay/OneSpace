import 'package:material_ui/material_ui.dart';

import 'motion.dart';
import 'space_design.dart';

/// The editor and its entry point share one illustration. Keep the original
/// symbols as stable identifiers for existing editor and quick-add callers.
class EditorArt extends StatelessWidget {
  const EditorArt({super.key, required this.symbol});

  final IconData symbol;

  static String drawing(IconData symbol) => switch (symbol) {
    Icons.compare_arrows_rounded => 'compare',
    Icons.fact_check_outlined => 'decision',
    Icons.explore_outlined || Icons.lightbulb_outline => 'activities',
    Icons.hourglass_bottom_outlined => 'counters',
    Icons.alarm_rounded || Icons.notifications_active_outlined => 'reminders',
    Icons.edit_calendar_outlined || Icons.event_outlined => 'event',
    Icons.checklist_rounded => 'tasks',
    Icons.mail_outline_rounded => 'letters',
    Icons.mail_outline => 'support',
    Icons.confirmation_number_outlined => 'experiences',
    Icons.payments_outlined ||
    Icons.sell_outlined ||
    Icons.shopping_bag_outlined => 'budget',
    Icons.card_giftcard_outlined ||
    Icons.celebration_outlined ||
    Icons.auto_awesome_rounded => 'occasions',
    Icons.map_outlined || Icons.place_outlined => 'places',
    Icons.route_outlined => 'itinerary',
    Icons.flight_takeoff_rounded => 'trips',
    Icons.flight_rounded => 'flight',
    Icons.description_outlined => 'documents',
    Icons.photo_camera_front_outlined => 'selfie',
    Icons.photo_album_outlined || Icons.photo_outlined => 'memories',
    Icons.auto_stories_outlined => 'scrapbook',
    Icons.chat_bubble_outline => 'reply',
    Icons.volunteer_activism_outlined ||
    Icons.favorite_border_rounded => 'gestures',
    Icons.mood_outlined => 'feelings',
    Icons.forum_outlined => 'checkin',
    Icons.wb_sunny_outlined => 'dayoff',
    Icons.shield_outlined => 'privacy',
    Icons.lock_outline_rounded => 'lock',
    Icons.inbox_outlined || Icons.inventory_2_outlined => 'inbox',
    Icons.contacts_outlined => 'contacts',
    Icons.mark_email_read_outlined => 'airmail',
    Icons.person_outline => 'profile',
    Icons.people_outline => 'together',
    Icons.person_add_alt_1_outlined => 'invite',
    Icons.favorite_outline_rounded => 'heart',
    Icons.translate_rounded => 'settings',
    Icons.bedtime_outlined => 'timeline',
    Icons.cloud_outlined => 'dayoff',
    Icons.favorite_border => 'love',
    _ => 'notes',
  };

  static String section(IconData symbol) => switch (drawing(symbol)) {
    'letters' ||
    'experiences' ||
    'scrapbook' ||
    'reply' ||
    'gestures' ||
    'checkin' ||
    'feelings' => 'connect',
    'counters' ||
    'places' ||
    'memories' ||
    'contacts' ||
    'notes' ||
    'inbox' ||
    'selfie' => 'library',
    'privacy' ||
    'lock' ||
    'profile' ||
    'support' ||
    'airmail' ||
    'together' ||
    'invite' ||
    'settings' ||
    'heart' ||
    'timeline' => 'today',
    _ => 'plan',
  };

  @override
  Widget build(BuildContext context) {
    final still =
        SpaceMotion.still(context) || !TickerMode.valuesOf(context).enabled;
    final name = drawing(symbol);
    final child = SpaceArt(name, width: 101);
    return RepaintBoundary(
      child: FittedBox(
        alignment: AlignmentDirectional.centerEnd,
        fit: BoxFit.scaleDown,
        child: still
            ? child
            : TweenAnimationBuilder<double>(
                key: ValueKey(symbol),
                duration: SpaceMotion.illustrate,
                tween: Tween(begin: 0, end: 1),
                curve: SpaceMotion.settle,
                child: child,
                builder: (context, t, child) => Transform.translate(
                  offset: Offset(0, (1 - t) * 6),
                  child: Transform.scale(scale: .92 + .08 * t, child: child),
                ),
              ),
      ),
    );
  }
}
