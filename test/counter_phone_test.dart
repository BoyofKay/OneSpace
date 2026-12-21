import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';
import 'package:onespace/core/account_content_scope.dart';
import 'package:onespace/core/form_kit.dart';
import 'package:onespace/features/counters/counters_screen.dart';
import 'package:onespace/l10n/phrases.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

void main() {
  final requests = <http.Request>[];
  const solo = AccountContentScope(
    accountOwned: true,
    sharedSpaceId: null,
    privateSpaceId: 'self',
  );

  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() async {
    SharedPreferences.setMockInitialValues({});
    await Supabase.initialize(
      url: 'https://counters.invalid',
      publishableKey: 'widget-tests',
      authOptions: const FlutterAuthClientOptions(
        autoRefreshToken: false,
        persistSession: false,
        detectSessionInUri: false,
      ),
      httpClient: MockClient((request) async {
        requests.add(request);
        if (request.method != 'GET') {
          return http.Response('', 201, request: request);
        }
        return http.Response(
          jsonEncode([
            if (request.url.path.endsWith('/space_events'))
              {
                'id': 'event',
                'title': 'Summer party',
                'event_date': '2022-07-20',
                'visibility': 'private',
              },
          ]),
          200,
          headers: {'Content-Type': 'application/json'},
          request: request,
        );
      }),
    );
  });
  setUp(requests.clear);
  tearDownAll(() => Supabase.instance.dispose());
  tearDown(() => OneSpacePhrases.lang = 'en');

  Future<void> phone(
    WidgetTester tester,
    Widget home, {
    bool arabic = false,
    double width = 390,
    double scale = 1,
  }) async {
    OneSpacePhrases.lang = arabic ? 'ar' : 'en';
    await tester.binding.setSurfaceSize(Size(width, 800));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(
      MaterialApp(
        locale: Locale(OneSpacePhrases.lang),
        localizationsDelegates: GlobalMaterialLocalizations.delegates,
        supportedLocales: const [Locale('en'), Locale('ar')],
        theme: arabic ? ThemeData.dark() : ThemeData.light(),
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context).copyWith(
            size: Size(width, 800),
            textScaler: TextScaler.linear(scale),
          ),
          child: child!,
        ),
        home: home,
      ),
    );
    await tester.pumpAndSettle();
  }

  Future<void> tap(WidgetTester tester, Finder target) async {
    await tester.ensureVisible(target);
    await tester.pumpAndSettle();
    await tester.tap(target);
    await tester.pumpAndSettle();
  }

  testWidgets('Saved timelines and display mode are separate controls', (
    tester,
  ) async {
    var opened = 0;
    var switched = 0;
    for (final small in [false, true]) {
      await phone(
        tester,
        Scaffold(
          appBar: AppBar(
            title: Text(tt('Counters')),
            actions: [
              CounterViewActions(
                timeline: small,
                onOpenTimelines: () => opened++,
                onSwitch: () => switched++,
              ),
            ],
          ),
        ),
        width: small ? 320 : 390,
        arabic: small,
        scale: small ? 1.8 : 1,
      );
      expect(find.byIcon(Icons.auto_stories_outlined), findsOneWidget);
      expect(find.byIcon(Icons.linear_scale), findsNothing);
      await tester.tap(
        small ? find.byTooltip(tt('Timelines')) : find.text('Timelines'),
      );
      expect(opened, switched + 1);
      await tester.tap(
        find.byTooltip(tt(small ? 'Show as cards' : 'Show as a timeline')),
      );
      await tester.pumpAndSettle();
      expect(opened, switched);
      expect(tester.takeException(), isNull);
    }
  });

  testWidgets(
    'New solo counter uses a private saved date, offers an anniversary preview and retains optional details',
    (tester) async {
      await phone(tester, const CounterEditor(spaceId: '', scope: solo));
      expect(find.text('Only me'), findsOneWidget);
      expect(find.text('Choose a date *'), findsOneWidget);
      expect(
        tester.widget<FilledButton>(find.byType(FilledButton)).onPressed,
        isNull,
      );
      await tester.enterText(find.byType(TextField).first, 'Draft');
      await tap(tester, find.text('Use a saved date'));
      await tap(tester, find.text('Summer party'));
      expect(tester.testTextInput.isVisible, isFalse);
      expect(
        tester.widget<FilledButton>(find.byType(FilledButton)).onPressed,
        isNotNull,
      );
      final lookup = requests.firstWhere(
        (r) => r.url.path.endsWith('/space_events'),
      );
      expect(lookup.url.queryParameters['private_space_id'], 'eq.self');
      expect(lookup.url.queryParameters.containsKey('space_id'), isFalse);
      await tap(tester, find.text('Every year'));
      expect(find.textContaining('Next time:'), findsOneWidget);
      await tap(tester, find.byTooltip('Choose counter icon'));
      await tap(tester, find.text('🎓'));
      expect(find.text('🎓'), findsOneWidget);
      await tap(tester, find.text('More details'));
      await tester.enterText(find.byType(TextField).at(1), 'A little story');
      await tap(tester, find.text('More details'));
      await tap(tester, find.text('More details'));
      expect(find.text('A little story'), findsOneWidget);
      expect(requests.every((r) => r.method == 'GET'), isTrue);
      await tap(tester, find.text('Save'));
      final save = requests.singleWhere((r) => r.method == 'POST');
      expect(save.url.path, endsWith('/space_counters'));
      final draft = jsonDecode(save.body) as Map<String, dynamic>;
      expect(draft['on_date'], '2022-07-20');
      expect(draft['yearly'], true);
      expect(draft['description'], 'A little story');
      expect(draft['emoji'], '🎓');
      expect(draft['visibility'], 'private');
      expect(draft['private_space_id'], 'self');
      expect(draft.containsKey('space_id'), isFalse);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'Existing counter respects its chosen emoji and can return to automatic category artwork',
    (tester) async {
      await phone(
        tester,
        const CounterEditor(
          spaceId: '',
          scope: solo,
          existing: {
            'id': 'saved',
            'title': 'Graduation',
            'on_date': '2026-06-07',
            'visibility': 'private',
            'category': 'study',
            'emoji': '🎓',
          },
        ),
      );
      expect(find.text('🎓'), findsOneWidget);
      await tap(tester, find.text('Study'));
      await tap(tester, find.text('Work'));
      expect(find.text('🎓'), findsOneWidget);
      await tap(tester, find.byTooltip('Choose counter icon'));
      await tap(tester, find.text('Use category artwork'));
      expect(find.text('🎓'), findsNothing);
      await tap(tester, find.text('Work'));
      await tap(tester, find.text('Health'));
      final preview = tester.widget<CounterDatePreview>(
        find.byType(CounterDatePreview),
      );
      expect(preview.category, 'health');
      expect(preview.emoji, isEmpty);
      await tap(tester, find.text('Save'));
      final edit = requests.singleWhere((r) => r.method == 'PATCH');
      final values = jsonDecode(edit.body) as Map<String, dynamic>;
      expect(values['category'], 'health');
      expect(values['emoji'], isEmpty);
      expect(edit.url.queryParameters['id'], 'eq.saved');
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'Arabic narrow screen supports enlarged text, theme and scoped edit',
    (tester) async {
      await phone(
        tester,
        const CounterEditor(
          spaceId: '',
          scope: solo,
          existing: {
            'id': 'draft',
            'title': 'عيد الميلاد',
            'description': 'ذكرى',
            'on_date': '2020-06-30',
            'yearly': true,
            'at_time': '14:00',
            'visibility': 'private',
            'people': ['ليلى'],
          },
        ),
        arabic: true,
        width: 320,
        scale: 1.7,
      );
      expect(tester.widget<MetaStrip>(find.byType(MetaStrip)).enabled, isFalse);
      expect(find.text('ذكرى'), findsOneWidget);
      expect(find.text('ليلى'), findsOneWidget);
      expect(find.textContaining('المرة القادمة'), findsOneWidget);
      await tap(tester, find.byTooltip('اختر رمز العدّاد'));
      await tap(tester, find.text('💍'));
      expect(find.text('💍'), findsOneWidget);
      await tap(tester, find.byTooltip(tt('Clear')));
      expect(find.text('أضف وقتًا'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );
}
