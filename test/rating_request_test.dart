import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:onespace/features/support/rating_request.dart';

void main() {
  final start = DateTime(2027, 1, 1, 9);
  DateTime day(int n) => start.add(Duration(days: n));

  RatingHistory used(List<int> days) => days.fold(
    const RatingHistory(),
    (history, n) => history.finishedOn(day(n)),
  );

  test('Waits for a week, three days and five finished things', () {
    expect(const RatingHistory().due(start), isFalse);
    expect(used([0, 0, 0, 0, 0, 0]).due(day(30)), isFalse, reason: 'one day');
    expect(used([0, 1, 2, 3]).due(day(30)), isFalse, reason: 'four things');
    expect(used([0, 1, 2, 2, 2]).due(day(6)), isFalse, reason: 'six days');
    expect(used([0, 1, 2, 2, 2]).due(day(8)), isTrue);
  });

  test('Never more than three requests in any 365 days', () {
    var history = used([0, 1, 2, 3, 4]);
    final asked = <int>[];
    for (var n = 0; n < 1500; n++) {
      if (!history.due(day(n))) continue;
      asked.add(n);
      history = history.asked(day(n));
    }
    expect(asked.length, greaterThan(3));
    for (var i = 3; i < asked.length; i++) {
      expect(asked[i] - asked[i - 3], greaterThan(365));
    }
  });

  test('Survives saving and a damaged copy', () {
    final history = used([0, 1, 2, 2, 2]).asked(day(3));
    final again = RatingHistory.decode(history.encode());
    expect(again.encode(), history.encode());
    expect(again.due(day(20)), isFalse);
    expect(RatingHistory.decode('{oops').finished, 0);
    expect(RatingHistory.decode(null).finished, 0);
  });

  group('On screen', () {
    late DateTime clock;
    late int requests;
    late String? stored;
    late RatingRequest rating;
    late BuildContext home;

    Future<void> open(WidgetTester tester, {bool qa = false}) async {
      clock = day(10);
      requests = 0;
      stored = used([0, 1, 2, 2]).encode();
      rating = RatingRequest(
        read: () async => stored,
        write: (value) async => stored = value,
        request: () async => requests++,
        qa: qa,
        now: () => clock,
      );
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Builder(
              builder: (context) {
                home = context;
                return const SizedBox();
              },
            ),
          ),
        ),
      );
    }

    Future<void> ask(WidgetTester tester) async {
      final done = rating.maybeAsk(home);
      await tester.pump(const Duration(seconds: 2));
      await done;
      await tester.pump();
    }

    testWidgets('asks once, after something was finished', (tester) async {
      await open(tester);
      await ask(tester);
      expect(requests, 0, reason: 'nothing finished');
      rating.finished();
      await ask(tester);
      expect(requests, 1);
      expect(find.byType(SnackBar), findsNothing);
      rating.finished();
      await ask(tester);
      expect(requests, 1, reason: 'asked a moment ago');
    });

    testWidgets('not long after, and not over another page', (tester) async {
      await open(tester);
      rating.finished();
      clock = clock.add(const Duration(minutes: 4));
      await ask(tester);
      expect(requests, 0);

      rating.finished();
      Navigator.of(home).push<void>(
        MaterialPageRoute<void>(builder: (_) => const Text('Editor')),
      );
      await tester.pump(const Duration(seconds: 1));
      await ask(tester);
      expect(requests, 0);
      expect(RatingHistory.decode(stored).askedAt, isNull);
    });

    testWidgets('QA shows a note and never calls the store', (tester) async {
      await open(tester, qa: true);
      rating.finished();
      await ask(tester);
      expect(requests, 0);
      expect(find.byType(SnackBar), findsOneWidget);
    });
  });

  test('The row opens the live app in the right store', () {
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
    expect(StorePage.uri.toString(), endsWith('id=live.onespace.app'));
    debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
    expect(StorePage.uri.toString(), contains('id6848156579'));
    debugDefaultTargetPlatformOverride = null;
  });
}
