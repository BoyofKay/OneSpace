import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:onespace/features/support/faq_content.dart';

/// Founding 500 (Amr, 22 Nov 2026) and the in-app FAQ, Privacy and Terms
/// rewrite: no Founder numbers anywhere, email-only sign-in, solo use, and
/// separation / account deletion as decided in ADR-2026-11-20.
void main() {
  test('Founder badge shows no number', () {
    final me = File('lib/features/profile/me_screen.dart').readAsStringSync();
    expect(me, contains("rpc('my_founder_status')"));
    expect(me, contains("tt('Founder Member')"));
    expect(me.toLowerCase(), isNot(contains('founder_number')));
    final sql = File('supabase/schema/0318_qa_founder_badge.sql')
        .readAsStringSync();
    expect(sql, contains('founder_people_count() < 500'));
    expect(sql, contains('before insert on auth.users'));
    expect(sql, contains('update of email_confirmed_at on auth.users'));
    expect(sql, isNot(contains('founder_number')));
  });

  test(
    'Founder eligibility is server-controlled in both database environments',
    () {
      final qaPatch = File(
        'supabase/schema/0319_qa_founder_server_authority.sql',
      ).readAsStringSync();
      final prodRollout = File(
        'supabase/production/founder_badge_rollout_20261122.sql',
      ).readAsStringSync();
      for (final sql in [qaPatch, prodRollout]) {
        expect(
          sql,
          contains(
            "new.raw_app_meta_data || jsonb_build_object('onespace_founder_offer', true)",
          ),
        );
        expect(
          sql,
          contains(
            "(new.raw_app_meta_data ->> 'onespace_founder_offer')::boolean",
          ),
        );
        expect(
          sql,
          contains(
            "new.raw_user_meta_data := coalesce(new.raw_user_meta_data, '{}'::jsonb) - 'founder'",
          ),
        );
        expect(sql, contains('pg_advisory_xact_lock(1500500)'));
        expect(
          sql,
          contains('revoke all on function private.founder_grant_on_confirm()'),
        );
      }
      expect(
        prodRollout,
        contains('create or replace function public.my_founder_status()'),
      );
      expect(
        prodRollout,
        contains('create table if not exists private.app_founders'),
      );
    },
  );

  test('FAQ matches how the app works today', () {
    final all = faqEntries.map((e) => '${e.qEn} ${e.aEn}').join('\n');
    expect(all, contains('Can I use OneSpace without a partner?'));
    expect(all, contains('while enrollment is open and places remain'));
    expect(all, isNot(contains('The first 500 people')));
    expect(all, contains('48 hours'));
    expect(all, contains('What happens if we separate?'));
    expect(all, isNot(contains('If you signed up with Google or Apple')));
    // 27 Nov 2026: Google/Apple sign-in was dropped; the FAQ must not mention it.
    expect(all, isNot(contains('Google or Apple')));
    expect(all, isNot(contains('Items you shared stay for your partner')));
    for (final e in faqEntries) {
      expect(e.qAr.trim(), isNotEmpty);
      expect(e.aAr.trim(), isNotEmpty);
    }
  });

  test('Terms and privacy describe separation and the 7-day grace', () {
    final terms = File('lib/features/auth/terms.dart').readAsStringSync();
    // The new subscription terms require fresh acceptance without a purchase.
    expect(terms, contains("termsVersion = '2026-12-22'"));
    expect(terms, contains('can be restored for 30 days'));
    expect(terms, contains('You can use OneSpace on your own'));
    expect(terms, contains('permanently deleted for both of you'));
    expect(terms, isNot(contains('shared items stay with the other person')));
    final privacy = File('lib/features/support/support_screens.dart')
        .readAsStringSync();
    expect(privacy, contains('If you separate'));
    // dart format puts each entry's title on its own line (30 Nov 2026).
    expect(privacy, matches(RegExp(r"\(\s*'Removed items',")));
    // 19 Dec 2026: backups are Supabase's daily backups, kept 7 days (QA-only weekly export retired).
    expect(
      privacy,
      contains(
        'daily database backups can still hold a deleted item for up to 7 days',
      ),
    );
    expect(privacy, contains('لمدة تصل إلى 7 أيام'));
    expect(privacy, isNot(contains('up to 14 days')));
    expect(privacy, contains('العناصر المحذوفة'));
    expect(privacy, isNot(contains('Shared items stay for your partner')));
  });

  test(
    'Subscription answers agree with both legal screens in both languages',
    () {
      final access = faqEntries
          .where((e) => e.topicEn == 'Subscriptions and free access')
          .toList();
      expect(access, hasLength(7));
      final terms = File('lib/features/auth/terms.dart').readAsStringSync();
      final privacy = File('lib/features/support/support_screens.dart')
          .readAsStringSync();
      final deletion = File('lib/features/settings/account_data_screen.dart')
          .readAsStringSync();
      for (final ar in [false, true]) {
        final text = access.map((e) => e.a(ar)).join('\n');
        for (final phrase
            in ar
                ? [
                    '30 يومًا',
                    'عام كامل',
                    '3.99',
                    '29.99',
                    'حذفها وفق صلاحياتك',
                    'استعادة المشتريات',
                    'لا يلغي اشتراك المتجر',
                  ]
                : [
                    '30 days',
                    'one full year',
                    '3.99',
                    '29.99',
                    'edit, complete and delete existing items',
                    'Restore purchases',
                    'does not cancel a store subscription',
                  ]) {
          expect(text, contains(phrase));
          expect(terms, contains(phrase));
        }
        final data = ar ? 'معرّفات الشراء' : 'purchase identifiers';
        expect(text, contains(data));
        expect(privacy, contains(data));
        expect(
          deletion,
          contains(
            ar
                ? 'لا يلغي اشتراك المتجر'
                : 'does not cancel a store subscription',
          ),
        );
      }
      final copy = [
        terms,
        privacy,
        for (final e in faqEntries) ...[e.aEn, e.aAr],
      ].join('\n');
      for (final outdated in [
        'If we ever introduce paid features',
        'announce the launch date',
        'planned US price',
        'When subscriptions launch',
        'If you already had an account',
        'when subscriptions began',
        'when subscriptions became available',
        'قبل بدء الاشتراكات',
        'قبل إتاحة الاشتراكات',
        'سنعلن',
        'عند إطلاق الاشتراكات',
      ]) {
        expect(copy, isNot(contains(outdated)));
      }
      expect(privacy, contains('180 days'));
      expect(privacy, contains('180 يومًا'));
      expect(privacy, contains('start on for Android and off for iPhone'));
      expect(privacy, contains('مفعّلة على Android ومتوقفة على iPhone'));
    },
  );
}
