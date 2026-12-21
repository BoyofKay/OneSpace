import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:onespace/theme/destination_mark.dart';
import 'package:onespace/theme/editor_art.dart';
import 'package:onespace/theme/onespace_appearance.dart';
import 'package:onespace/theme/space_design.dart';
import 'package:onespace/features/search/global_search_screen.dart';

void main() {
  for (final brightness in Brightness.values) {
    final dark = brightness == Brightness.dark;
    final d = SpaceDesign(dark);
    test('Outlined actions support Latin and Arabic in ${brightness.name}', () {
      final style = OneSpaceTheme.app(brightness).outlinedButtonTheme.style!;
      for (final states in <Set<WidgetState>>[
        {},
        {WidgetState.pressed},
        {WidgetState.disabled},
      ]) {
        final label = style.textStyle!.resolve(states)!;
        expect(label.fontFamily, 'Inter');
        expect(label.fontFamilyFallback, contains('OneSpaceArabic'));
      }
    });

    test('Readable approved text and action colors in ${brightness.name}', () {
      final theme = OneSpaceTheme.app(brightness);
      expect(theme.brightness, brightness);
      expect(theme.colorScheme.onSurface, d.ink);
      expect(theme.textTheme.titleLarge!.fontFamily, 'Editorial');
      expect(theme.textTheme.bodyMedium!.fontFamily, 'Inter');
      for (final pair in [
        (d.ink, d.paper),
        (d.sub, d.paper),
        (d.link, d.paper),
        (d.danger, d.paper),
        (Colors.white, SpaceDesign.blue),
      ]) {
        final values = [pair.$1.computeLuminance(), pair.$2.computeLuminance()]
          ..sort();
        expect(
          (values.last + .05) / (values.first + .05),
          greaterThanOrEqualTo(4.5),
        );
      }
    });

    testWidgets(
      'Activity identity matches on all entry points in ${brightness.name}',
      (tester) async {
        final name = EditorArt.drawing(Icons.explore_outlined);
        expect(name, 'activities');
        expect(SearchCategories.drawing('Activity'), name);
        await tester.pumpWidget(
          MaterialApp(
            theme: OneSpaceTheme.app(brightness),
            home: const SpacePaper(
              'plan',
              child: Scaffold(body: DestinationMark(DestinationArt.activities)),
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(tester.widget<SpaceArt>(find.byType(SpaceArt)).name, name);
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets(
      'All feature and background files are bundled in ${brightness.name}',
      (tester) async {
        final assets = (await AssetManifest.loadFromAssetBundle(rootBundle))
            .listAssets()
            .toSet();
        for (final key in [
          'paper-today',
          'paper-plan',
          'paper-connect',
          'paper-library',
          'display',
          'gestures',
          'checkin',
          'feelings',
          'counters',
          'scrapbook',
          'places',
          'invite',
          'profile',
          'settings',
          'privacy',
          'airmail',
          'selfie',
          'checklist',
          'budget',
          'compare',
          'message',
          'hug',
          'kiss',
          'game',
          'night',
          'morning',
          'medal',
          'support',
          'flight',
          'plane',
          for (final category in SearchCategories.kinds)
            SearchCategories.drawing(category),
        ]) {
          expect(assets, contains(SpaceArt.path(key, dark)), reason: key);
        }
      },
    );
  }
}
