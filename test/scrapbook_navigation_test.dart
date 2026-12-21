import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';
import 'package:onespace/core/form_kit.dart' show ChoiceRow;
import 'package:onespace/features/memories/scrapbook_design_picker.dart';
import 'package:onespace/features/memories/scrapbook_page_canvas.dart';
import 'package:onespace/features/memories/scrapbook_studio_screen.dart';
import 'package:onespace/l10n/phrases.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final creations = <Map<String, dynamic>>[];
  final updates = <Map<String, dynamic>>[];
  var failRead = false;
  setUpAll(() async {
    SharedPreferences.setMockInitialValues({});
    await Supabase.initialize(
      url: 'https://scrapbook.invalid',
      publishableKey: 'widget-tests',
      authOptions: const FlutterAuthClientOptions(
        autoRefreshToken: false,
        persistSession: false,
        detectSessionInUri: false,
      ),
      realtimeClientOptions: RealtimeClientOptions(
        transport: (_, _) => throw StateError('Offline in widget tests'),
        disconnectOnEmptyChannelsAfter: Duration.zero,
      ),
      httpClient: MockClient((request) async {
        http.Response reply(Object data, [int status = 200]) => http.Response(
          jsonEncode(data),
          status,
          headers: {'Content-Type': 'application/json'},
          request: request,
        );
        final path = request.url.path;
        if (path.endsWith('/create_scrapbook')) {
          creations.add(jsonDecode(request.body) as Map<String, dynamic>);
          return reply('book');
        }
        if (path.endsWith('/memories')) {
          if (failRead) {
            return reply({'message': 'Offline', 'code': 'offline'}, 503);
          }
          return reply({
            'id': 'book',
            'title': 'Our trip',
            'memory_type': 'scrapbook',
            'visibility': 'shared',
            'created_by': 'owner',
          });
        }
        if (path.endsWith('/scrapbook_pages')) {
          if (request.method == 'PATCH') {
            updates.add(jsonDecode(request.body) as Map<String, dynamic>);
          }
          return reply([
            {
              'id': 'page',
              'memory_id': 'book',
              'page_order': 0,
              'template_key': 'our_adventures',
              'title': 'Our trip',
              'updated_at': '2026-12-01T00:00:00Z',
              if (updates.isNotEmpty) ...updates.last,
            },
          ]);
        }
        return reply([]);
      }),
    );
  });
  tearDownAll(() => Supabase.instance.dispose());
  setUp(() {
    creations.clear();
    updates.clear();
    failRead = false;
  });
  tearDown(() => OneSpacePhrases.lang = 'en');

  Future<void> open(
    WidgetTester tester, {
    bool direct = false,
    bool ar = false,
    bool private = false,
  }) async {
    OneSpacePhrases.lang = ar ? 'ar' : 'en';
    await tester.binding.setSurfaceSize(const Size(390, 820));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(
      MaterialApp(
        locale: Locale(OneSpacePhrases.lang),
        supportedLocales: const [Locale('en'), Locale('ar')],
        localizationsDelegates: GlobalMaterialLocalizations.delegates,
        home: Builder(
          builder: (context) => Scaffold(
            body: TextButton(
              onPressed: () => Navigator.of(context).push<void>(
                MaterialPageRoute<void>(
                  builder: (_) => ScrapbookStudioScreen(
                    spaceId: 'space',
                    memoryId: direct ? 'book' : null,
                  ),
                ),
              ),
              child: const Text('Connect'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Connect'));
    await tester.pumpAndSettle();
    if (!direct) {
      if (private) {
        await tester.tap(find.text(tt('Only me')));
        await tester.pumpAndSettle();
      }
      await tester.tap(find.text(tt('Travel & life')));
      await tester.pumpAndSettle();
      await tester.tap(find.text(tt('Our Adventures')));
      await tester.pumpAndSettle();
    }
  }

  Future<void> back(WidgetTester tester) async {
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
  }

  testWidgets(
    'A cancelled back swipe keeps the editor and a completed swipe restores the gallery',
    (tester) async {
      await open(tester);
      Future<void> gesture(String method, [double? progress]) async {
        final message = MethodCall(
          method,
          progress == null
              ? null
              : {
                  'touchOffset': [4.0 + 300 * progress, 250.0],
                  'progress': progress,
                  'swipeEdge': 0,
                },
        );
        await tester.binding.defaultBinaryMessenger.handlePlatformMessage(
          'flutter/backgesture',
          const StandardMethodCodec().encodeMethodCall(message),
          (_) {},
        );
        await tester.pump();
      }

      await gesture('startBackGesture', 0);
      await gesture('updateBackGestureProgress', .25);
      await gesture('cancelBackGesture');
      await tester.pumpAndSettle();
      expect(find.byType(ScrapbookPageCanvas), findsOneWidget);
      await gesture('startBackGesture', 0);
      await gesture('updateBackGestureProgress', .7);
      await gesture('commitBackGesture');
      await tester.pumpAndSettle();
      expect(find.byType(ScrapbookDesignPicker), findsOneWidget);
      expect(find.text('Our Adventures'), findsOneWidget);
      expect(creations, hasLength(1));
    },
  );

  for (final ar in [false, true]) {
    testWidgets(
      'New scrapbook returns to its selected gallery before Connect, Arabic=$ar',
      (tester) async {
        await open(tester, ar: ar, private: ar);
        expect(find.byType(ScrapbookPageCanvas), findsOneWidget);
        expect(creations.single['p_template_key'], 'our_adventures');
        expect(creations.single['p_visibility'], ar ? 'private' : 'shared');
        expect(creations.single['p_space_id'], ar ? null : 'space');
        if (ar) {
          await tester.tap(find.byType(BackButton));
          await tester.pumpAndSettle();
        } else {
          await back(tester);
        }
        expect(find.byType(ScrapbookDesignPicker), findsOneWidget);
        expect(find.text(tt('Our Adventures')), findsOneWidget);
        expect(find.text(tt('Love Letters')), findsNothing);
        expect(
          tester.widget<ChoiceRow<bool>>(find.byType(ChoiceRow<bool>)).selected,
          !ar,
        );
        expect(creations, hasLength(1));
        await back(tester);
        expect(find.text('Connect'), findsOneWidget);
        expect(tester.takeException(), isNull);
      },
    );
  }
  testWidgets(
    'Back still prompts for edits and only leaves the editor after confirmation',
    (tester) async {
      await open(tester);
      final subtitle = find.text('Tap to add a subtitle');
      await tester.ensureVisible(subtitle);
      await tester.pumpAndSettle();
      await tester.tap(subtitle);
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextFormField), 'By the sea');
      await tester.tap(find.text('Done'));
      await tester.pumpAndSettle();
      await back(tester);
      expect(find.text('Save your changes?'), findsOneWidget);
      await back(tester);
      expect(find.text('By the sea'), findsOneWidget);
      expect(updates, isEmpty);
      await back(tester);
      await tester.tap(
        find.descendant(
          of: find.byType(AlertDialog),
          matching: find.text('Save'),
        ),
      );
      await tester.pumpAndSettle();
      expect(updates.single['subtitle'], 'By the sea');
      expect(find.byType(ScrapbookDesignPicker), findsOneWidget);
      expect(creations, hasLength(1));
    },
  );
  testWidgets('Retry reads the newly created book without creating another', (
    tester,
  ) async {
    failRead = true;
    await open(tester);
    expect(find.byType(ScrapbookDesignPicker), findsNothing);
    failRead = false;
    await tester.tap(find.text('Retry'));
    await tester.pumpAndSettle();
    expect(find.byType(ScrapbookPageCanvas), findsOneWidget);
    await back(tester);
    expect(find.byType(ScrapbookDesignPicker), findsOneWidget);
    expect(creations, hasLength(1));
  });
  testWidgets('Opening an existing scrapbook bypasses the gallery', (
    tester,
  ) async {
    await open(tester, direct: true);
    expect(find.byType(ScrapbookPageCanvas), findsOneWidget);
    await back(tester);
    expect(find.text('Connect'), findsOneWidget);
    expect(creations, isEmpty);
  });
}
