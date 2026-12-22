import 'package:onespace/theme/space_wordmark.dart';
import 'package:onespace/core/onespace_brand.dart';
import 'package:onespace/theme/space_icon.dart';
import 'package:onespace/features/profile/account_surfaces.dart';
import 'package:onespace/features/notifications/notification_art.dart';
import 'package:onespace/theme/scene.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:onespace/core/partner_clock_strip.dart';
import 'package:onespace/features/auth/auth_gate.dart';
import 'package:onespace/features/connect/connect_surfaces.dart';
import 'package:onespace/theme/appearance_settings_screen.dart';
import 'package:onespace/theme/onespace_appearance.dart';
import 'package:onespace/theme/space_design.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  testWidgets(
    'Brand and notification states fit compact Arabic and English headers',
    (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(320, 640);
      addTearDown(tester.view.reset);
      for (final rtl in [false, true]) {
        await tester.pumpWidget(
          MaterialApp(
            home: MediaQuery(
              data: const MediaQueryData(
                size: Size(320, 640),
                textScaler: TextScaler.linear(1.6),
              ),
              child: Directionality(
                textDirection: rtl ? TextDirection.rtl : TextDirection.ltr,
                child: Scaffold(
                  appBar: AppBar(
                    title: const SpaceWordmark(),
                    actions: [
                      for (final icon in const [
                        Icons.notifications_none_outlined,
                        Icons.search_rounded,
                        Icons.person_outline_rounded,
                      ])
                        IconButton(onPressed: () {}, icon: SpaceIcon(icon)),
                    ],
                  ),
                  body: ListView(
                    children: [
                      AccountCover(
                        title: 'OneSpace',
                        brand: true,
                        detail: rtl
                            ? OneSpaceBrand.taglineAr
                            : OneSpaceBrand.tagline,
                      ),
                      for (final unread in [true, false])
                        SceneHeader(
                          title: 'Notifications',
                          icon: Icons.notifications_none_outlined,
                          illustration: NotificationArt(unread: unread),
                        ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        );
        final toolbar = find.byType(AppBar);
        final headerIcons = find.descendant(
          of: toolbar,
          matching: find.byType(SpaceIcon),
        );
        expect(headerIcons, findsNWidgets(3));
        for (final icon in headerIcons.evaluate()) {
          final painted = find.descendant(
            of: find.byWidget(icon.widget),
            matching: find.byType(CustomPaint),
          );
          expect(painted, findsOneWidget);
          expect(tester.getSize(painted), const Size.square(24));
        }
        expect(find.text('OneSpace'), findsNWidgets(2));
        expect(find.byType(NotificationArt), findsNWidgets(2));
        expect(find.byType(SpaceArt), findsNothing);
        expect(tester.takeException(), isNull);
      }
    },
  );

  testWidgets('All tabs respond to the saved drawing choice and high contrast', (
    tester,
  ) async {
    for (final brightness in Brightness.values) {
      for (final art in [true, false]) {
        for (final tab in ['today', 'plan', 'connect', 'library']) {
          await tester.pumpWidget(
            MaterialApp(
              theme: OneSpaceTheme.app(brightness),
              home: PaperPreference(
                illustrated: art,
                child: SpacePaper(tab, child: const SizedBox.expand()),
              ),
            ),
          );
          await tester.pumpAndSettle();
          final image = tester.widget<Image>(find.byType(Image));
          final name = (image.image as AssetImage).assetName;
          expect(image.fit, art ? BoxFit.fitWidth : BoxFit.cover);
          expect(
            name,
            'assets/space/${art ? 'illustrated' : 'paper'}-$tab${brightness == Brightness.dark ? '-dark' : ''}.png',
          );
          expect(tester.takeException(), isNull);
        }
      }
    }
    await tester.pumpWidget(
      const MaterialApp(
        home: MediaQuery(
          data: MediaQueryData(highContrast: true),
          child: SpacePaper('plan', child: SizedBox.expand()),
        ),
      ),
    );
    expect(find.byType(Image), findsNothing);
  });

  testWidgets(
    'Preview is local until Apply. Pattern choice survives reload and brightness changes',
    (tester) async {
      SharedPreferences.setMockInitialValues({});
      final store = OneSpaceAppearance.instance;
      await store.load();
      expect(store.illustrated, isTrue);
      await tester.pumpWidget(
        MaterialApp(
          home: Builder(
            builder: (context) => Scaffold(
              body: TextButton(
                onPressed: () => Navigator.push(
                  context,
                  MaterialPageRoute<void>(
                    builder: (_) => const AppearanceSettingsScreen(),
                  ),
                ),
                child: const Text('Open'),
              ),
            ),
          ),
        ),
      );
      Future<void> tap(Finder finder) async {
        await tester.ensureVisible(finder);
        await tester.pumpAndSettle();
        await tester.tap(finder);
        await tester.pumpAndSettle();
      }

      await tap(find.text('Open'));
      await tap(find.byKey(const Key('art-patterned')));
      expect(store.illustrated, isTrue);
      expect(
        tester
            .widget<SpacePaper>(find.byKey(const Key('appearance-preview')))
            .illustrated,
        isFalse,
      );
      await tap(find.byKey(const Key('cancelLook')));
      expect(store.illustrated, isTrue);
      await tap(find.text('Open'));
      await tap(find.byKey(const Key('art-patterned')));
      expect(
        tester
            .widget<FilledButton>(find.byKey(const Key('applyLook')))
            .onPressed,
        isNotNull,
      );
      await tap(find.byKey(const Key('mode-dark')));
      await tap(find.byKey(const Key('applyLook')));
      await store.load();
      expect(store.illustrated, isFalse);
      expect(store.mode, ThemeMode.dark);
    },
  );

  testWidgets(
    'Primary sign in action stays with the form and help links open directly',
    (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(390, 844);
      addTearDown(tester.view.reset);
      SharedPreferences.setMockInitialValues({});
      await tester.pumpWidget(
        MaterialApp(
          theme: OneSpaceTheme.app(Brightness.light),
          home: const SignInScreen(),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byType(SpaceWordmark), findsOneWidget);
      expect(find.text(OneSpaceBrand.tagline), findsOneWidget);
      expect(
        tester.getCenter(find.byType(SpaceWordmark)).dx,
        closeTo(tester.getCenter(find.byKey(const Key('loginSubmit'))).dx, 1),
      );
      final primary = find.byKey(const Key('loginSubmit'));
      expect(find.byType(SpaceArt), findsNothing);
      expect(find.byIcon(Icons.chevron_right_rounded), findsNothing);
      expect(
        tester.getTopLeft(primary).dy,
        greaterThan(
          tester.getBottomLeft(find.byKey(const Key('loginPassword'))).dy,
        ),
      );
      expect(
        tester.getBottomLeft(primary).dy,
        lessThan(tester.getTopLeft(find.byKey(const Key('authSwitch'))).dy),
      );
      for (final text in ['Help', 'Contact us', 'Report a problem']) {
        expect(find.text(text).hitTestable(), findsOneWidget);
      }
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'Paired clock labels always sit below time and respect unshared cities',
    (tester) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            body: SizedBox(
              width: 300,
              child: PartnerClockStrip(
                members: [
                  {
                    'name': 'Me',
                    'is_me': true,
                    'city_name': 'Conshohocken, PA',
                    'city_weather_shared': true,
                    'time_zone': 'America/New_York',
                  },
                  {
                    'name': 'Alex',
                    'city_name': 'Hidden',
                    'is_me': false,
                    'time_zone': 'Europe/London',
                  },
                ],
                relationshipMode: 'apart_different_tz',
              ),
            ),
          ),
        ),
      );
      for (final id in ['my', 'partner']) {
        final clock = find.byKey(Key('$id-clock'));
        final place = find.byKey(Key('$id-clock-place'));
        expect(
          tester.getBottomLeft(clock).dy,
          lessThan(tester.getTopLeft(place).dy),
        );
      }
      expect(find.text('Hidden'), findsNothing);
      expect(find.text('Alex'), findsOneWidget);
      expect(FeelingScale.tones.last, SpaceDesign.jade);
      await tester.pumpWidget(const SizedBox());
    },
  );
}
