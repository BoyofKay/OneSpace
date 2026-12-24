import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:in_app_review/in_app_review.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:url_launcher/url_launcher.dart';

import 'package:onespace/core/app_env.dart';
import 'package:onespace/core/usage_events.dart';
import 'package:onespace/features/auth/app_lock.dart';
import 'package:onespace/l10n/phrases.dart';

/// When a store rating may be asked for. Counts only, nothing about content.
@immutable
class RatingHistory {
  const RatingHistory({
    this.firstDay,
    this.lastDay,
    this.days = 0,
    this.finished = 0,
    this.askedAt,
  });

  factory RatingHistory.decode(String? raw) {
    try {
      final map = jsonDecode(raw!) as Map<String, dynamic>;
      DateTime? date(String key) =>
          DateTime.tryParse(map[key]?.toString() ?? '');
      return RatingHistory(
        firstDay: date('first'),
        lastDay: date('last'),
        days: map['days'] as int? ?? 0,
        finished: map['finished'] as int? ?? 0,
        askedAt: date('asked'),
      );
    } catch (_) {
      return const RatingHistory();
    }
  }

  final DateTime? firstDay, lastDay, askedAt;
  final int days, finished;

  String encode() => jsonEncode({
    'first': firstDay?.toIso8601String(),
    'last': lastDay?.toIso8601String(),
    'days': days,
    'finished': finished,
    'asked': askedAt?.toIso8601String(),
  });

  RatingHistory finishedOn(DateTime now) {
    final today = DateTime(now.year, now.month, now.day);
    return RatingHistory(
      firstDay: firstDay ?? today,
      lastDay: today,
      days: lastDay == today ? days : days + 1,
      finished: finished + 1,
      askedAt: askedAt,
    );
  }

  RatingHistory asked(DateTime now) => RatingHistory(
    firstDay: firstDay,
    lastDay: lastDay,
    days: days,
    finished: finished,
    askedAt: now,
  );

  /// Everybody who has used OneSpace enough is treated the same. Nothing here
  /// may depend on an opinion: Google and Apple forbid asking for one first.
  /// Four months between requests keeps within Apple's three a year.
  bool due(DateTime now) =>
      firstDay != null &&
      now.difference(firstDay!) >= const Duration(days: 7) &&
      days >= 3 &&
      finished >= 5 &&
      (askedAt == null ||
          now.difference(askedAt!) >= const Duration(days: 125));

  /// QA: soon enough to try on a phone.
  bool dueInQa(DateTime now) =>
      finished >= 3 &&
      (askedAt == null ||
          now.difference(askedAt!) >= const Duration(minutes: 10));
}

/// Asks for a store rating with the store's own card, after something was
/// finished and the person is back on a main page. The store decides whether
/// the card appears and never tells the app, so nothing may depend on it.
class RatingRequest {
  RatingRequest({
    required this.read,
    required this.write,
    required this.request,
    this.qa = !OneSpaceEnv.isProduction,
    this.settle = const Duration(milliseconds: 900),
    this.now = DateTime.now,
  });

  static final RatingRequest instance = RatingRequest(
    read: () => SharedPreferencesAsync().getString(_key),
    write: (value) => SharedPreferencesAsync().setString(_key, value),
    request: () async {
      final review = InAppReview.instance;
      if (await review.isAvailable()) await review.requestReview();
    },
  );
  static const _key = 'onespace_rating_v1';

  final Future<String?> Function() read;
  final Future<void> Function(String) write;
  final Future<void> Function() request;
  final bool qa;
  final Duration settle;
  final DateTime Function() now;

  DateTime? _finishedAt;
  bool _busy = false;
  Future<void> _writing = Future<void>.value();

  /// Call after a save or a completion has succeeded.
  void finished() {
    final at = now();
    _finishedAt = at;
    _writing = _writing.then((_) async {
      try {
        await write(RatingHistory.decode(await read()).finishedOn(at).encode());
      } catch (_) {}
    });
  }

  /// Call when a main page is in front again.
  Future<void> maybeAsk(BuildContext context) async {
    final done = _finishedAt;
    if (_busy || done == null) return;
    _finishedAt = null;
    // Only right after finishing something, never on a later opening.
    if (now().difference(done) > const Duration(minutes: 3)) return;
    _busy = true;
    try {
      await _writing;
      final history = RatingHistory.decode(await read());
      if (!(qa ? history.dueInQa(now()) : history.due(now()))) return;
      await Future<void>.delayed(settle);
      if (!context.mounted ||
          !(ModalRoute.of(context)?.isCurrent ?? false) ||
          AppLock.instance.locked ||
          AppLock.instance.covered) {
        return;
      }
      await write(history.asked(now()).encode());
      if (qa) {
        // The QA app is not in a store, so the real card can never appear.
        if (context.mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(
                tt('QA only: the store may show its rating card here.'),
              ),
            ),
          );
        }
        return;
      }
      UsageEvents.instance.log('rating_request');
      await request();
    } catch (_) {
      // No store on this phone, or storage failed. Never disturb the person.
    } finally {
      _busy = false;
    }
  }
}

/// The store page of the live app, for the "Rate OneSpace" row. The card above
/// must not be opened from a button, because the store may refuse to show it.
class StorePage {
  const StorePage._();

  static Uri? get uri => switch (defaultTargetPlatform) {
    TargetPlatform.android => Uri.parse(
      'https://play.google.com/store/apps/details?id=live.onespace.app',
    ),
    TargetPlatform.iOS => Uri.parse(
      'https://apps.apple.com/app/id6848156579?action=write-review',
    ),
    _ => null,
  };

  static Future<void> open(BuildContext context) async {
    final page = uri;
    var opened = false;
    try {
      opened =
          page != null &&
          await launchUrl(page, mode: LaunchMode.externalApplication);
    } catch (_) {}
    if (opened || !context.mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(tt('Could not open the store. Try again.'))),
    );
  }
}
