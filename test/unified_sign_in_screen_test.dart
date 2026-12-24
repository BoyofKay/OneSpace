import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:onespace/features/auth/auth_gate.dart';

void main() {
  testWidgets('Signing in asks for email and password only', (tester) async {
    await tester.pumpWidget(const MaterialApp(home: SignInScreen()));
    await tester.pump();
    expect(find.byKey(const Key('loginEmail')), findsOneWidget);
    expect(find.byKey(const Key('loginPassword')), findsOneWidget);
    expect(find.byKey(const Key('loginFingerprint')), findsNothing);
    expect(tester.takeException(), isNull);
  });
  testWidgets('A saved session uses the same page with fixed email', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        home: SignInScreen(
          activeSessionEmail: 'saved@example.com',
          onSessionUnlocked: () {},
        ),
      ),
    );
    await tester.pump();
    expect(find.byKey(const Key('loginFingerprint')), findsOneWidget);
    expect(find.byKey(const Key('loginPassword')), findsNothing);
    expect(find.text('saved@example.com'), findsOneWidget);
    expect(find.textContaining('You are still signed in'), findsOneWidget);
    await tester.ensureVisible(find.byKey(const Key('lockedUsePassword')));
    await tester.tap(find.byKey(const Key('lockedUsePassword')));
    await tester.pump();
    final field = find.descendant(
      of: find.byKey(const Key('loginEmail')),
      matching: find.byType(TextField),
    );
    expect(tester.widget<TextField>(field).readOnly, isTrue);
    expect(find.byKey(const Key('loginFingerprint')), findsOneWidget);
    expect(find.textContaining('Session locked.'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
