import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';
import 'package:onespace/core/account_content_scope.dart';
import 'package:onespace/features/coordinate/activity_card_art.dart';
import 'package:onespace/features/coordinate/new_activity_screen.dart';
import 'package:onespace/l10n/phrases.dart';
import 'package:onespace/theme/space_design.dart';
import 'package:onespace/theme/space_icon.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

void main() {
  const templates = {
    'buy': ActivityPurpose.buy,
    'find_service': ActivityPurpose.findService,
    'plan_event': ActivityPurpose.planEvent,
    'decide': ActivityPurpose.decide,
  };
  const scope = AccountContentScope(
    accountOwned: true,
    sharedSpaceId: 'pair',
    privateSpaceId: 'me',
  );
  tearDown(() => OneSpacePhrases.lang = 'en');

  test(
    'A template survives a custom title, language and private/shared scope',
    () {
      for (final entry in templates.entries) {
        for (final shared in [true, false]) {
          final row = NewActivityDraft(
            title: 'My own title',
            purpose: entry.value,
            shared: shared,
          ).toScopedInsert(scope);
          expect(row['template_key'], entry.key);
          expect(row['title'], 'My own title');
          expect(row['body'], isEmpty);
          expect(row['private_space_id'], shared ? null : 'me');
          expect(row['space_id'], shared ? 'pair' : null);
          expect(ActivityPurpose.fromKey(row['template_key']), entry.value);
        }
      }
      for (final purpose in [null, ActivityPurpose.note]) {
        expect(
          NewActivityDraft(
            title: 'Buy something',
            purpose: purpose,
          ).toScopedInsert(scope),
          isNot(contains('template_key')),
        );
      }
      expect(ActivityPurpose.fromKey('Buy something'), isNull);
      expect(ActivityPurpose.fromKey(null), isNull);
    },
  );

  test('Old cards match distinct English or Arabic starter steps only', () {
    for (final p in templates.values) {
      for (final lang in ['en', 'ar']) {
        OneSpacePhrases.lang = lang;
        final steps = p
            .sectionsFor('a')
            .map((s) => s['label'] as String)
            .toList();
        OneSpacePhrases.lang = lang == 'ar' ? 'en' : 'ar';
        expect(
          ActivityPurpose.fromLegacySteps({...steps.take(2), 'Edited step'}),
          p,
        );
        expect(
          ActivityPurpose.fromLegacySteps({steps.first, 'Something custom'}),
          isNull,
        );
        expect(
          ActivityPurpose.fromLegacySteps({steps.first, tt(p.steps.first)}),
          isNull,
        );
      }
    }
    expect(
      ActivityPurpose.fromLegacySteps({
        ...ActivityPurpose.buy.steps,
        ...ActivityPurpose.decide.steps,
      }),
      isNull,
    );
    expect(
      ActivityPurpose.fromLegacySteps({'Laptop', 'Book a flight'}),
      isNull,
    );
  });

  test('Only a missing template column permits a second insert', () async {
    const draft = NewActivityDraft(
      title: 'New',
      purpose: ActivityPurpose.buy,
      shared: false,
    );
    for (final code in ['PGRST204', '42703', '42501']) {
      final requests = <Map<String, dynamic>>[];
      final db = SupabaseClient(
        'https://test.invalid',
        'mock',
        httpClient: MockClient((request) async {
          requests.add(jsonDecode(request.body) as Map<String, dynamic>);
          final first = requests.length == 1;
          return http.Response(
            jsonEncode(
              first
                  ? {
                      'code': code,
                      'message': "Column 'template_key' in 'activities'",
                    }
                  : {'id': 'abc'},
            ),
            first ? 400 : 201,
            request: request,
            headers: {'content-type': 'application/json'},
          );
        }),
      );
      addTearDown(db.dispose);
      if (code == '42501') {
        await expectLater(
          draft.create(scope, db),
          throwsA(isA<PostgrestException>()),
        );
        expect(requests, hasLength(1));
      } else {
        expect((await draft.create(scope, db))['id'], 'abc');
        expect(requests, hasLength(2));
        expect(requests.first['template_key'], 'buy');
        expect(requests.last, {...requests.first}..remove('template_key'));
      }
    }
  });

  for (final lang in ['en', 'ar']) {
    for (final dark in [false, true]) {
      testWidgets('Template artwork and stage marks, $lang, dark=$dark', (
        tester,
      ) async {
        OneSpacePhrases.lang = lang;
        await tester.pumpWidget(
          MaterialApp(
            theme: dark ? ThemeData.dark() : ThemeData.light(),
            home: Directionality(
              textDirection: lang == 'ar'
                  ? TextDirection.rtl
                  : TextDirection.ltr,
              child: Scaffold(
                body: Wrap(
                  children: [
                    for (final p in templates.values)
                      ActivityCardArt(
                        purpose: p,
                        stage: 'comparing',
                        archived: false,
                      ),
                    const ActivityCardArt(
                      purpose: ActivityPurpose.buy,
                      stage: 'completed',
                      archived: false,
                    ),
                    const ActivityCardArt(
                      purpose: ActivityPurpose.planEvent,
                      stage: 'cancelled',
                      archived: false,
                    ),
                    const ActivityCardArt(
                      purpose: ActivityPurpose.decide,
                      stage: 'exploring',
                      archived: true,
                    ),
                    const ActivityCardArt(
                      purpose: null,
                      stage: 'comparing',
                      archived: false,
                    ),
                    const ActivityCardArt(
                      purpose: null,
                      stage: 'decided',
                      archived: false,
                    ),
                    const ActivityCardArt(
                      purpose: null,
                      stage: 'exploring',
                      archived: false,
                    ),
                  ],
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        for (final p in templates.values) {
          expect(find.bySemanticsLabel(tt(p.label)), findsAtLeastNWidgets(1));
        }
        expect(
          tester
              .widgetList<SpaceArt>(find.byType(SpaceArt))
              .map((art) => art.name),
          ['event', 'event', 'folder', 'compare', 'decision', 'activities'],
        );
        expect(
          tester
              .widgetList<SpaceIcon>(find.byType(SpaceIcon))
              .map((i) => i.icon),
          [Icons.check_circle, Icons.cancel],
        );
        expect(tester.takeException(), isNull);
      });
    }
  }
}
