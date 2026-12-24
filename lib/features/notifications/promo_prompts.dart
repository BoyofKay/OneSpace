import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'package:onespace/core/app_env.dart';
import 'package:onespace/l10n/phrases.dart';

import 'package:onespace/features/auth/app_lock.dart';

import 'announcement_settings.dart';
import 'promo_message.dart';
import 'push_registration_gate.dart';

/// D219: what Today may show when the app opens. Either the one-time question
/// or one unread message, never both and never on top of something else.
class PromoPrompts {
  PromoPrompts({
    required this.currentUser,
    required this.choice,
    required this.answer,
    required this.unread,
    required this.markRead,
    required this.asked,
    required this.setAsked,
    required this.opened,
    this.settle = const Duration(milliseconds: 700),
    this.now = DateTime.now,
  });

  factory PromoPrompts.live() {
    final db = Supabase.instance.client;
    final prefs = SharedPreferencesAsync();
    String key(String user) => 'onespace_promo_asked_v1_$user';
    return PromoPrompts(
      currentUser: () => db.auth.currentUser?.id,
      choice: AnnouncementChoice.read,
      answer: AnnouncementChoice.write,
      unread: (user, only) {
        final mine = db
            .from('space_notifications')
            .select(
              'id,kind,object_id,headline,detail,push_title,push_body,promo',
            )
            .eq('recipient_id', user)
            .eq('kind', 'announcement')
            .isFilter('read_at', null)
            .not('promo', 'is', null);
        return (only == null ? mine : mine.eq('id', only))
            .order('created_at', ascending: false)
            .limit(1)
            .maybeSingle();
      },
      markRead: (user, id) => db
          .from('space_notifications')
          .update({'read_at': DateTime.now().toUtc().toIso8601String()})
          .eq('id', id)
          .eq('recipient_id', user),
      asked: (user) async => await prefs.getBool(key(user)) ?? false,
      setAsked: (user) => prefs.setBool(key(user), true),
      opened: () => PushRegistrationGate.openingChecked,
    );
  }

  final String? Function() currentUser;
  final Future<AnnouncementChoice> Function() choice;
  final Future<bool> Function(bool) answer;
  final Future<Map<String, dynamic>?> Function(String user, String? only)
  unread;
  final Future<void> Function(String user, String id) markRead;
  final Future<bool> Function(String user) asked;
  final Future<void> Function(String user) setAsked;

  /// Completes once the app knows whether a notification tap opened it.
  final Future<void> Function() opened;

  /// Time for a tapped notification or a shared link to open its own screen.
  final Duration settle;
  final DateTime Function() now;

  /// QA has no pause, so test messages can be looked at one after another.
  static const _gap = OneSpaceEnv.isProduction
      ? Duration(minutes: 10)
      : Duration.zero;
  DateTime? _last;
  bool _busy = false;

  /// Another page was open. Today asks again when the person comes back to it.
  bool get waiting => _waiting;
  bool _waiting = false;

  Future<void> maybeShow(BuildContext context) async {
    final started = now();
    if (_busy || (_last != null && started.difference(_last!) < _gap)) return;
    _busy = true;
    _waiting = false;
    try {
      await opened().timeout(const Duration(seconds: 20), onTimeout: () {});
      final user = currentUser();
      if (user == null) return;
      final current =
          (await Future.wait<Object?>([choice(), Future<void>.delayed(settle)]))
                  .first!
              as AnnouncementChoice;
      bool clear() =>
          context.mounted &&
          currentUser() == user &&
          !AppLock.instance.locked &&
          !AppLock.instance.covered &&
          (ModalRoute.of(context)?.isCurrent ?? false);
      // Blocked by App lock or an open page: tried again after unlocking, on
      // returning to Today and at the next opening.
      if (!clear()) {
        _waiting = true;
        return;
      }
      _last = started;

      if (current.ask && !await asked(user)) {
        if (!clear() || !context.mounted) return;
        await setAsked(user);
        if (!context.mounted) return;
        final reply = await PromoDialog.show(
          context,
          promoQuestion(startsOn: current.enabled),
        );
        // Closing it changes nothing: on stays on and off stays off.
        if (reply != null && currentUser() == user && context.mounted) {
          await _save(reply, user, context);
        }
        return;
      }
      if (!current.popup) return;

      final row = await unread(user, current.popupId);
      final message = row == null ? null : PromoMessage.of(row);
      if (message == null || !message.popsUpAt(now()) || !clear()) return;
      final id = row!['id'].toString();
      if (PromoPopup.isTapped(id) || !context.mounted) return;
      await PromoPopup.show(
        context,
        row,
        message,
        markRead: () => markRead(user, id),
      );
    } catch (_) {
      // Offline, or a backend without 0356. Never block the app on this.
    } finally {
      _busy = false;
    }
  }

  Future<void> _save(bool on, String user, BuildContext context) async {
    var saved = false;
    try {
      saved = await answer(on).timeout(const Duration(seconds: 10)) == on;
    } catch (_) {}
    if (saved || !context.mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          tt(
            'Your choice was not saved. Set it in Me → Your data and account.',
          ),
        ),
      ),
    );
  }
}
