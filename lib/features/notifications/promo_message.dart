import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import 'package:onespace/core/app_env.dart';
import 'package:onespace/core/stored_photo.dart';
import 'package:onespace/l10n/phrases.dart';
import 'package:onespace/theme/space_design.dart';
import 'package:onespace/theme/space_icon.dart';

import '../calendar/calendar_screen.dart';
import '../checkins/checkins_screen.dart';
import '../connect/couple_letters_screen.dart';
import '../connect/partner_gestures_screen.dart';
import '../connect/shared_experiences_screen.dart';
import '../coordinate/coordinate_screen.dart';
import '../counters/counters_screen.dart';
import '../memories/memories_screen.dart';
import '../occasions/occasions_screen.dart';
import '../places/places_screen.dart';
import '../plans/plans_screen.dart';
import '../reminders/reminders_screen.dart';
import '../share_in/items_to_sort_screen.dart';
import '../spaces/my_space_screen.dart';
import '../subscriptions/subscription_screen.dart';
import '../trips/trips_screen.dart';

/// D219: the extra part of an automatic come-back, idea or holiday message.
/// Its words arrive ready in the person's language and are never translated.
class PromoMessage {
  const PromoMessage._({
    required this.title,
    required this.body,
    required this.art,
    required this.target,
    required this.button,
    required this.popupUntil,
  });

  final String title, body, art, target, button;
  final DateTime? popupUntil;

  static PromoMessage? of(Map<String, dynamic> item) {
    final promo = item['promo'];
    if (item['kind'] != 'announcement' || promo is! Map) return null;
    String text(Object? v) => v?.toString().trim() ?? '';
    return PromoMessage._(
      title: text(item['push_title'] ?? item['headline']),
      body: text(item['push_body'] ?? item['detail']),
      art: text(promo['art']),
      target: text(promo['target']),
      button: text(promo['cta']),
      popupUntil: DateTime.tryParse(text(promo['popup_until'])),
    );
  }

  /// A pop-up is only for a recent message. A holiday one ends with the day.
  bool popsUpAt(DateTime now) => popupUntil?.isAfter(now) ?? false;

  /// Null means Today, or a target that only a newer app version knows.
  static Widget? screen(String target) => switch (target) {
    'todo' => const PlansScreen(),
    'calendar' => const CalendarScreen(),
    'reminders' => const RemindersScreen(),
    'trips' => const TripsScreen(),
    'occasions' => const OccasionsScreen(),
    'activities' => const CoordinateScreen(),
    'memories' => const MemoriesScreen(),
    'places' => const PlacesScreen(),
    'counters' => const CountersScreen(),
    'letters' => const CoupleLettersScreen(),
    'experiences' => const SharedExperiencesScreen(),
    'love' => const PartnerGesturesScreen(),
    'space' => const MySpaceScreen(),
    'sort' => const ItemsToSortScreen(),
    'feelings' => const CheckinsScreen(),
    'subscription' => const SubscriptionScreen(),
    _ => null,
  };

  Future<void> open(BuildContext context) async {
    final navigator = Navigator.of(context);
    final next = screen(target);
    if (next == null) {
      navigator.popUntil((route) => route.isFirst);
      return;
    }
    await navigator.push(MaterialPageRoute<void>(builder: (_) => next));
  }
}

/// A holiday photo, one of the app's drawings, or a photo added in the Command
/// Center. The server names it, so an unknown name shows the bell, not an error.
class PromoArt extends StatelessWidget {
  const PromoArt(this.name, {super.key, this.width = 46, this.large = false});
  final String name;
  final double width;
  final bool large;

  static final _photo = RegExp(r'^photo:([a-z_]{1,40})$');
  static final _upload = RegExp(r'^upload:([0-9a-f-]{36})$');
  static final _drawing = RegExp(r'^[a-z][a-z-]{0,40}$');

  static String? photo(String name) {
    final key = _photo.firstMatch(name)?.group(1);
    return key == null ? null : 'assets/promo/$key.webp';
  }

  /// D221. Only a name arrives, so a picture can come from nowhere else.
  static String? uploaded(String name) {
    final key = _upload.firstMatch(name)?.group(1);
    return key == null
        ? null
        : '${OneSpaceEnv.supabaseUrl}/storage/v1/object/public/onespace-promo/$key.jpg';
  }

  @override
  Widget build(BuildContext context) {
    final design = SpaceDesign.of(context);
    Widget bell(BuildContext context, Object error, StackTrace? stack) =>
        Center(
          child: SpaceIcon(
            Icons.notifications_active_outlined,
            color: design.link,
            size: large ? 72 : 22,
          ),
        );
    final link = uploaded(name);
    final picture = photo(name);
    if (link != null || picture != null) {
      final image = link != null
          ? StoredPhoto(
              bucket: 'onespace-promo',
              path: link,
              signedUrl: () async => link,
              width: large ? double.infinity : width,
              height: large ? null : width,
              excludeFromSemantics: true,
              waiting: const SizedBox.shrink(),
              onError: (_) => bell(context, link, null),
            )
          : Image.asset(
              picture!,
              fit: BoxFit.cover,
              width: large ? double.infinity : width,
              height: large ? null : width,
              excludeFromSemantics: true,
              errorBuilder: bell,
            );
      return large
          ? AspectRatio(aspectRatio: 16 / 9, child: image)
          : ClipRRect(borderRadius: BorderRadius.circular(14), child: image);
    }
    final drawing = Image.asset(
      SpaceArt.path(_drawing.hasMatch(name) ? name : 'inbox', design.dark),
      fit: BoxFit.contain,
      width: large ? 180 : width,
      height: large ? 146 : width * 104 / 128,
      excludeFromSemantics: true,
      errorBuilder: bell,
    );
    if (!large) return drawing;
    return Container(
      height: 190,
      color: design.tint('blue'),
      alignment: Alignment.center,
      child: drawing,
    );
  }
}

/// The pop-up from the approved design: picture, words, one clear button and
/// one quiet way out. Returns true for the button, false for the quiet choice
/// and null when it was closed without an answer.
class PromoDialog extends StatelessWidget {
  const PromoDialog({
    super.key,
    required this.art,
    required this.title,
    required this.body,
    required this.button,
    required this.quiet,
    this.note,
  });

  final String art, title, body, button, quiet;
  final String? note;

  static Future<bool?> show(BuildContext context, PromoDialog dialog) =>
      showDialog<bool>(context: context, builder: (_) => dialog);

  @override
  Widget build(BuildContext context) {
    final design = SpaceDesign.of(context);
    final text = Theme.of(context).textTheme;
    return Dialog(
      clipBehavior: Clip.antiAlias,
      insetPadding: const EdgeInsets.all(24),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(28)),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 420),
        child: Stack(
          children: [
            SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  PromoArt(art, large: true),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(22, 22, 22, 14),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Semantics(
                          header: true,
                          child: Text(
                            title,
                            textAlign: TextAlign.center,
                            style: design.title(26),
                          ),
                        ),
                        const SizedBox(height: 10),
                        Text(
                          body,
                          textAlign: TextAlign.center,
                          style: text.bodyLarge?.copyWith(height: 1.5),
                        ),
                        const SizedBox(height: 20),
                        FilledButton(
                          onPressed: () => Navigator.pop(context, true),
                          child: Text(button, textAlign: TextAlign.center),
                        ),
                        const SizedBox(height: 4),
                        TextButton(
                          onPressed: () => Navigator.pop(context, false),
                          child: Text(quiet),
                        ),
                        if (note != null)
                          Padding(
                            padding: const EdgeInsets.symmetric(vertical: 6),
                            child: Text(
                              note!,
                              textAlign: TextAlign.center,
                              style: text.bodySmall,
                            ),
                          ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            PositionedDirectional(
              top: 10,
              end: 10,
              child: IconButton.filled(
                tooltip: tt('Close'),
                style: IconButton.styleFrom(
                  backgroundColor: Theme.of(context).colorScheme.surface,
                  foregroundColor: design.ink,
                ),
                onPressed: () => Navigator.pop(context),
                icon: const SpaceIcon(Icons.close_rounded, size: 20),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Shows one message as a pop-up, however the person reached it: by opening the
/// app, by tapping the notification or from the list. Never twice at once.
class PromoPopup {
  PromoPopup._();

  static const _native = MethodChannel('onespace/push');
  static ModalRoute<Object?>? _route;
  static String? _showing, _tapped;
  static bool _removed = false;

  /// A tapped notification is on its way to its own pop-up or page, so the
  /// opening of the app must not show the same message as well.
  static void tapped(String id) => _tapped = id;
  static void tapDone(String id) {
    if (_tapped == id) _tapped = null;
  }

  static bool isTapped(String id) => _tapped == id;

  /// Another message or a page takes its place. That is not an answer.
  static void close() {
    final route = _route;
    if (route == null || !route.isActive) return;
    _removed = true;
    route.navigator?.removeRoute(route);
  }

  /// The message counts as read once it was closed or answered, so leaving the
  /// app before looking at it does not lose it.
  static Future<void> show(
    BuildContext context,
    Map<String, dynamic> item,
    PromoMessage message, {
    required Future<void> Function() markRead,
  }) async {
    final id = item['id'].toString();
    if (_showing == id) return;
    close();
    _showing = id;
    ModalRoute<Object?>? mine;
    bool? open;
    var removed = false;
    try {
      open = await showDialog<bool>(
        context: context,
        builder: (dialog) {
          mine = _route = ModalRoute.of(dialog);
          return PromoDialog(
            art: message.art,
            title: message.title,
            body: message.body,
            button: message.button,
            quiet: tt('Not now'),
          );
        },
      );
    } finally {
      removed = _removed && identical(_route, mine);
      if (removed) _removed = false;
      if (_showing == id) _showing = null;
      if (identical(_route, mine)) _route = null;
    }
    if (removed) return;
    unawaited(clearFromPhone(item));
    final read = markRead().catchError((_) {});
    if (open == true && context.mounted) await message.open(context);
    // The page behind it may reload now, and must see this one as read.
    await read;
  }

  /// Removes the answered message from the phone's notification bar.
  static Future<void> clearFromPhone(Map<String, dynamic> item) async {
    final object = item['object_id'];
    if (object == null || promoPlatform != 'android') return;
    try {
      await _native.invokeMethod<void>('clear', 'announcement:$object');
    } catch (_) {}
  }
}

/// The one-time question. Android starts on and iPhone starts off (owner
/// decision), so each one says honestly what is true before the answer.
PromoDialog promoQuestion({required bool startsOn}) => PromoDialog(
  art: 'activities',
  title: tt(
    startsOn ? 'Ideas and holiday wishes' : 'Ideas and holiday wishes?',
  ),
  body: tt(
    startsOn
        ? 'You will get an idea, a holiday wish or a tip now and then, no more than one a week. Is that all right?'
        : 'We can send you an idea, a holiday wish or a tip now and then, no more than one a week.',
  ),
  button: tt(startsOn ? 'Keep them on' : 'Yes, please'),
  quiet: tt(startsOn ? 'Turn them off' : 'No, thanks'),
  note: tt(
    'Includes OneSpace news and offers. You can change this any time in Me → Your data and account.',
  ),
);

/// Only phones receive these messages.
String? get promoPlatform => kIsWeb
    ? null
    : switch (defaultTargetPlatform) {
        TargetPlatform.android => 'android',
        TargetPlatform.iOS => 'ios',
        _ => null,
      };
