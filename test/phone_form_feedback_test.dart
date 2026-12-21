import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:onespace/core/account_content_scope.dart';
import 'package:onespace/core/editor_scaffold.dart';
import 'package:onespace/core/form_kit.dart';
import 'package:onespace/features/coordinate/new_activity_screen.dart';
import 'package:onespace/features/plans/task_editor_sheet.dart';
import 'package:onespace/features/reminders/reminders_screen.dart';
import 'package:onespace/features/spaces/today_attention_rules.dart';
import 'package:onespace/features/spaces/today_attention_section.dart';
import 'package:onespace/theme/editor_art.dart';
import 'package:onespace/theme/space_design.dart';

Widget _app(Widget home) => MaterialApp(
  builder: (_, child) => EditorFocusPolicy(child: child!),
  home: home,
);

void main() {
  testWidgets('Touch dismisses the field before a popup menu can restore it', (
    tester,
  ) async {
    final node = FocusNode();
    addTearDown(node.dispose);
    await tester.pumpWidget(
      _app(
        Scaffold(
          body: Column(
            children: [
              TextField(focusNode: node),
              TextFieldTapRegion(
                child: TextButton(
                  onPressed: () {},
                  child: const Text('Format'),
                ),
              ),
              PopupMenuButton<int>(
                itemBuilder: (_) => const [
                  PopupMenuItem(value: 1, child: Text('First')),
                ],
                child: const Text('Options'),
              ),
            ],
          ),
        ),
      ),
    );
    for (final choose in [false, true]) {
      await tester.enterText(find.byType(TextField), 'Keep the draft');
      await tester.pumpAndSettle();
      await tester.tap(find.text('Format'));
      await tester.pumpAndSettle();
      expect(node.hasFocus, isTrue);
      await tester.tap(find.text('Options'));
      await tester.pumpAndSettle();
      if (choose) {
        await tester.tap(find.text('First'));
      } else {
        await tester.binding.handlePopRoute();
      }
      await tester.pumpAndSettle();
      expect(find.text('Keep the draft'), findsOneWidget);
      expect(node.hasFocus, isFalse);
      expect(tester.testTextInput.isVisible, isFalse);
    }
  });

  testWidgets(
    'A searchable picker can use the keyboard without reopening the previous field',
    (tester) async {
      final node = FocusNode();
      addTearDown(node.dispose);
      await tester.pumpWidget(
        _app(
          Scaffold(
            body: Column(
              children: [
                TextField(focusNode: node),
                ChoicePickerField<int>(
                  label: 'Pick one',
                  selected: null,
                  options: {for (var n = 0; n < 12; n++) n: 'Choice $n'},
                  onSelected: (_) {},
                ),
              ],
            ),
          ),
        ),
      );
      await tester.enterText(find.byType(TextField), 'Title');
      await tester.tap(find.text('Choose'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField).last, 'Choice 6');
      await tester.pumpAndSettle();
      await tester.tap(find.text('Choice 6').last);
      await tester.pumpAndSettle();
      expect(find.byType(TextField), findsOneWidget);
      expect(find.text('Title'), findsOneWidget);
      expect(node.hasFocus, isFalse);
      expect(tester.testTextInput.isVisible, isFalse);
    },
  );

  testWidgets(
    'The app bar illustration does not move the title or first field in RTL',
    (tester) async {
      Widget page(bool highContrast) => _app(
        Directionality(
          textDirection: TextDirection.rtl,
          child: MediaQuery(
            data: MediaQueryData(
              highContrast: highContrast,
              textScaler: const TextScaler.linear(1.6),
            ),
            child: EditorScaffold(
              title: 'قائمة جديدة',
              illustration: Icons.checklist_rounded,
              isChanged: () => true,
              isComplete: () => true,
              onSave: () {},
              body: ListView(children: const [TextField()]),
            ),
          ),
        ),
      );
      await tester.pumpWidget(page(false));
      await tester.pumpAndSettle();
      final before = tester.getRect(find.byType(TextField));
      final title = tester.getRect(find.text('قائمة جديدة'));
      final drawing = find.descendant(
        of: find.byType(AppBar),
        matching: find.byWidgetPredicate(
          (w) => w is EditorArt && EditorArt.drawing(w.symbol) == 'tasks',
        ),
      );
      expect(
        find.descendant(of: drawing, matching: find.byType(SpaceArt)),
        findsOneWidget,
      );
      expect(tester.getCenter(drawing).dx, lessThan(title.center.dx));
      await tester.enterText(find.byType(TextField), 'رحلة');
      await tester.pumpWidget(page(true));
      await tester.pumpAndSettle();
      expect(drawing, findsNothing);
      expect(tester.getRect(find.byType(TextField)), before);
      expect(tester.getRect(find.text('قائمة جديدة')), title);
      expect(find.text('رحلة'), findsOneWidget);
    },
  );

  for (final list in [true, false]) {
    testWidgets(
      'The ${list ? 'list' : 'activity'} deadline is editable outside the pinned controls',
      (tester) async {
        tester.view.devicePixelRatio = 1;
        tester.view.physicalSize = const Size(375, 812);
        addTearDown(tester.view.reset);
        await tester.pumpWidget(
          _app(
            list
                ? TaskEditorSheet(
                    members: const {'user': 'Me'},
                    currentUserId: 'user',
                    allowShared: false,
                    onSave: (_) async {},
                  )
                : const NewActivityScreen(
                    scope: AccountContentScope(
                      accountOwned: true,
                      privateSpaceId: 'user',
                      sharedSpaceId: null,
                    ),
                  ),
          ),
        );
        await tester.pumpAndSettle();
        expect(
          tester.widget<MetaStrip>(find.byType(MetaStrip)).showDate,
          isFalse,
        );
        final field = find.ancestor(
          of: find.text('Due date'),
          matching: find.byType(DateField),
        );
        expect(
          find.ancestor(of: field, matching: find.byType(ListView)),
          findsOneWidget,
        );
        await tester.ensureVisible(field);
        await tester.pumpAndSettle();
        await tester.tap(field);
        await tester.pumpAndSettle();
        expect(find.byType(DatePickerDialog), findsOneWidget);
        await tester.tap(find.text('OK'));
        await tester.pumpAndSettle();
        expect(tester.widget<DateField>(field).value, isNotNull);
        expect(tester.testTextInput.isVisible, isFalse);
        await tester.tap(
          find.descendant(of: field, matching: find.byTooltip('Clear')),
        );
        await tester.pumpAndSettle();
        expect(tester.widget<DateField>(field).value, isNull);
      },
    );
  }

  test(
    'Overdue highlighting respects closed items, occurrences and snoozes',
    () {
      final now = DateTime(2026, 12, 20, 13);
      final past = now.subtract(const Duration(hours: 1));
      final later = now.add(const Duration(hours: 1)).toIso8601String();
      ReminderAlert status({
        bool active = true,
        bool repeating = false,
        Map<String, dynamic>? state,
      }) => ReminderAlert.resolve(
        now: now,
        due: past,
        active: active,
        repeating: repeating,
        recipient: state,
      );
      expect(status(), ReminderAlert.overdue);
      expect(status(active: false), ReminderAlert.none);
      expect(status(repeating: true), ReminderAlert.none);
      expect(
        status(
          repeating: true,
          state: {'open_occurrence_at': past.toIso8601String()},
        ),
        ReminderAlert.dueNow,
      );
      expect(status(state: {'snoozed_until': later}), ReminderAlert.none);
      expect(
        status(state: {'state': 'follow_up', 'next_alert_at': later}),
        ReminderAlert.none,
      );
    },
  );

  testWidgets(
    'An overdue Today reminder has explicit text and an error color',
    (tester) async {
      await tester.pumpWidget(
        _app(
          Scaffold(
            body: TodayAttentionSection(
              items: [
                TodayAttentionItem(
                  id: '1',
                  activityId: '',
                  title: 'Book tickets',
                  kind: 'reminder',
                  priority: 'normal',
                  source: 'reminder',
                  dueOn: DateTime.now().subtract(const Duration(days: 1)),
                ),
              ],
              onOpen: (_) {},
              onSnooze: (_, _) async {},
            ),
          ),
        ),
      );
      final label = find.text('Overdue by 1 day');
      final colors = Theme.of(tester.element(label)).colorScheme;
      expect(tester.widget<Text>(label).style?.color, colors.error);
    },
  );
}
