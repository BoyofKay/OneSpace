import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:onespace/core/onespace_brand.dart';
import 'package:onespace/features/memories/memory_export.dart';
import 'package:onespace/l10n/phrases.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  test('story and scrapbook PDFs are built with OneSpace branding', () async {
    final story = await MemoryExport.storyPdf(
      title: 'Our day',
      dateLabel: '21 Nov 2026',
      body: 'Hello',
    );
    expect(story.length, greaterThan(1000));
    final png = File('assets/branding/mark.png').readAsBytesSync();
    final book = await MemoryExport.pagesPdf([png], title: 'Book');
    expect(book.length, greaterThan(1000));
    expect(String.fromCharCodes(story), contains('onespace.live'));
  });
  test('email text and html carry the identity and link', () {
    expect(
      MemoryExport.emailText('Our day'),
      contains('https://onespace.live'),
    );
    final html = MemoryExport.emailHtml('<b>x</b>');
    expect(html, contains(OneSpaceBrand.tagline));
    expect(html, contains('icon-512.png'));
    expect(html, contains('&lt;b&gt;'));
  });
  test('Arabic memories use the localized PDF and email header', () async {
    final original = OneSpacePhrases.lang;
    addTearDown(() => OneSpacePhrases.lang = original);
    OneSpacePhrases.lang = 'ar';
    expect(MemoryExport.tagline, OneSpaceBrand.taglineAr);
    expect(MemoryExport.emailText('رحلة'), contains(OneSpaceBrand.taglineAr));
    final html = MemoryExport.emailHtml('رحلة');
    expect(html, contains('lang="ar" dir="rtl"'));
    expect(html, contains(OneSpaceBrand.taglineAr));
    final pdf = await MemoryExport.storyPdf(title: 'رحلة', dateLabel: 'السبت');
    expect(pdf.length, greaterThan(1000));
  });
}
