import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:onespace/features/connect/couple_letters_screen.dart';
import 'package:onespace/l10n/phrases.dart';

void main() {
  Future<void> openDraft(WidgetTester tester) async {
    final previous = OneSpacePhrases.lang;
    addTearDown(() => OneSpacePhrases.lang = previous);
    OneSpacePhrases.lang = 'en';
    await tester.binding.setSurfaceSize(const Size(390, 1200));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => Scaffold(
            body: TextButton(
              onPressed: () => Navigator.push<void>(
                context,
                MaterialPageRoute<void>(
                  builder: (_) => const CoupleLetterEditor(
                    spaceId: 'shared',
                    existing: {
                      'title': 'A letter',
                      'body': 'Dear friend',
                      'open_on': '2030-10-14',
                    },
                  ),
                ),
              ),
              child: const Text('Open draft'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Open draft'));
    await tester.pumpAndSettle();
  }

  testWidgets('Leaving a pristine or reverted draft needs no confirmation', (
    tester,
  ) async {
    await openDraft(tester);
    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(find.text('Open draft'), findsOneWidget);
    await tester.tap(find.text('Open draft'));
    await tester.pumpAndSettle();
    final title = find.byType(TextField).first;
    await tester.enterText(title, 'New title');
    await tester.pump();
    await tester.enterText(title, 'A letter');
    await tester.pump();
    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(find.text('Open draft'), findsOneWidget);
  });

  testWidgets('Back lets a writer keep or discard a changed letter', (
    tester,
  ) async {
    await openDraft(tester);
    await tester.enterText(find.byType(TextField).last, 'Unfinished letter');
    await tester.pump();
    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(find.text('Discard changes?'), findsOneWidget);
    await tester.tap(find.text('Keep editing'));
    await tester.pumpAndSettle();
    expect(find.text('Unfinished letter'), findsOneWidget);
    await tester.pageBack();
    await tester.pumpAndSettle();
    await tester.tap(find.text('Discard'));
    await tester.pumpAndSettle();
    expect(find.text('Open draft'), findsOneWidget);
  });

  testWidgets('Changing only the opening date is an unsaved edit', (
    tester,
  ) async {
    await openDraft(tester);
    await tester.tap(find.byTooltip('Clear'));
    await tester.pumpAndSettle();
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.text('Discard changes?'), findsOneWidget);
  });

  for (final arabic in [false, true]) {
    testWidgets('Private draft precedes delivery in ${arabic ? "ar" : "en"}', (
      tester,
    ) async {
      final previous = OneSpacePhrases.lang;
      addTearDown(() => OneSpacePhrases.lang = previous);
      OneSpacePhrases.lang = arabic ? 'ar' : 'en';
      await tester.binding.setSurfaceSize(const Size(390, 1200));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      Future<void> compose(String spaceId) async {
        await tester.pumpWidget(
          MaterialApp(
            home: Directionality(
              textDirection: arabic ? TextDirection.rtl : TextDirection.ltr,
              child: CoupleLetterEditor(spaceId: spaceId),
            ),
          ),
        );
        await tester.pumpAndSettle();
      }

      await compose('shared');
      final draft = find.text(
        arabic ? 'حفظ كمسودة خاصة' : 'Save privately as draft',
      );
      final send = find.text(arabic ? 'إرسال إلى شريكي' : 'Send to my partner');
      final primary = find.ancestor(
        of: draft,
        matching: find.bySubtype<FilledButton>(),
      );
      final secondary = find.bySubtype<OutlinedButton>();
      expect(tester.getCenter(draft).dy, lessThan(tester.getCenter(send).dy));
      expect(tester.widget<FilledButton>(primary).onPressed, isNotNull);
      expect(tester.widget<OutlinedButton>(secondary).onPressed, isNotNull);

      await compose('');
      expect(tester.widget<FilledButton>(primary).onPressed, isNotNull);
      expect(tester.widget<OutlinedButton>(secondary).onPressed, isNull);
      expect(find.text(tt('Connect with a partner to send')), findsOneWidget);
    });
  }
}
