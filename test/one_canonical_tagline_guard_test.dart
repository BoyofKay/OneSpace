import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:onespace/core/onespace_brand.dart';
import 'package:onespace/l10n/onespace_strings.dart';
import 'package:onespace/l10n/phrases.dart';

void main() {
  test('OneSpace uses the founder-approved tagline in both app languages', () {
    expect(OneSpaceBrand.tagline, 'All You Need. OneSpace.');
    expect(OneSpaceBrand.taglineAr, 'كل ما تحتاجه. في مكان واحد.');
    final original = OneSpacePhrases.lang;
    addTearDown(() => OneSpacePhrases.lang = original);
    for (final language in ['en', 'ar']) {
      OneSpacePhrases.lang = language;
      final expected = language == 'ar'
          ? OneSpaceBrand.taglineAr
          : OneSpaceBrand.tagline;
      expect(OneSpaceStrings.forLanguage(language, 'tagline'), expected);
      expect(OneSpaceStrings.forLanguage(language, 'spaceSubtitle'), expected);
      expect(tt(OneSpaceBrand.tagline), expected);
    }
  });
  test('Theme previews and sign-in share the localized brand key', () {
    const paths = [
      'lib/theme/theme_concept_card.dart',
      'lib/theme/appearance_settings_screen.dart',
      'lib/features/auth/access_page.dart',
    ];
    for (final path in paths) {
      expect(
        File(path).readAsStringSync(),
        contains("tr(context, 'tagline')"),
        reason: path,
      );
    }
  });
  test('No abandoned slogans in app, email or documentation sources', () {
    final rejected = RegExp(
      r'one life[.,]?\s*two places',
      caseSensitive: false,
    );
    final retired = RegExp(
      r'two of us[.,]?\s*one space|نحن الاثنان[.،]?\s*مساحة واحدة',
      caseSensitive: false,
    );
    for (final folder in [
      Directory('lib'),
      Directory('docs'),
      Directory('supabase/email-templates'),
      Directory('supabase/functions'),
      Directory('supabase/founders/functions'),
    ]) {
      for (final entity in folder.listSync(
        recursive: true,
        followLinks: false,
      )) {
        if (entity is! File) continue;
        final path = entity.path;
        if (!RegExp(r'\.(dart|md|html|ts|mjs|py)$').hasMatch(path)) continue;
        final content = entity.readAsStringSync();
        expect(rejected.hasMatch(content), false, reason: path);
        // The project book retains superseded decisions verbatim.
        if (!path.endsWith('PROJECT_BOOK.md')) {
          expect(retired.hasMatch(content), false, reason: path);
        }
      }
    }
  });
  test(
    'Active email and UI sources do not contain unapproved alternatives',
    () {
      final wrong = ['One Life.', 'Two Places.', 'One Space.'].join(' ');
      final obsolete = ['Two of us,', 'One Space'].join(' ');
      const paths = [
        'lib/main.dart',
        'lib/l10n/onespace_strings.dart',
        'lib/l10n/phrases_ar.dart',
        'supabase/email-templates/confirmation.html',
        'supabase/email-templates/password_recovery.html',
        'supabase/functions/onespace-send-invitation/index.ts',
      ];
      for (final path in paths) {
        final content = File(path).readAsStringSync();
        expect(content.contains(wrong), false, reason: path);
        expect(content.contains(obsolete), false, reason: path);
      }
    },
  );
}
