import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mind_mates/features/home/widgets/home_greeting.dart';

void main() {
  test('greeting follows Manila time', () {
    // 08:00, 13:00, 19:00 and 04:00 PHT.
    expect(
      homeGreeting(DateTime.utc(2026, 11, 29, 0), 'MJ'),
      'Good morning, MJ!',
    );
    expect(
      homeGreeting(DateTime.utc(2026, 11, 29, 5), 'MJ'),
      'Good afternoon, MJ!',
    );
    expect(
      homeGreeting(DateTime.utc(2026, 11, 29, 11), 'MJ'),
      'Good evening, MJ!',
    );
    expect(
      homeGreeting(DateTime.utc(2026, 11, 29, 20), 'MJ'),
      'Good evening, MJ!',
    );
    expect(homeGreeting(DateTime.utc(2026, 11, 29, 0), '  '), 'Good morning!');
  });

  test('thought prompt is stable per day and rotates with offset and day', () {
    final d = DateTime.utc(2026, 11, 29, 2);
    expect(
      homeThoughtPromptFor(d, 0),
      same(homeThoughtPromptFor(d.add(const Duration(hours: 3)), 0)),
    );
    expect(
      homeThoughtPromptFor(d, 1).question,
      isNot(homeThoughtPromptFor(d, 0).question),
    );
    expect(
      homeThoughtPromptFor(d.add(const Duration(days: 1)), 0),
      same(homeThoughtPromptFor(d, 1)),
    );
  });

  testWidgets('answering shows a response and Ask me another changes it', (
    tester,
  ) async {
    final now = DateTime.utc(2026, 11, 29, 2);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(body: HomeThoughtCard(now: now)),
      ),
    );
    final prompt = homeThoughtPromptFor(now, 0);
    expect(find.text(prompt.question), findsOneWidget);
    expect(find.byKey(const Key('home-thought-response')), findsNothing);

    await tester.tap(find.text(prompt.answers.first.$1));
    await tester.pumpAndSettle();
    expect(find.text(prompt.answers.first.$2), findsOneWidget);

    await tester.tap(find.byKey(const Key('home-thought-next')));
    await tester.pumpAndSettle();
    expect(find.text(homeThoughtPromptFor(now, 1).question), findsOneWidget);
    expect(find.byKey(const Key('home-thought-response')), findsNothing);
  });

  testWidgets('greeting wave respects reduced motion', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: MediaQuery(
          data: const MediaQueryData(disableAnimations: true),
          child: Scaffold(
            body: HomeGreeting(
              now: DateTime.utc(2026, 11, 29, 0),
              displayName: 'MJ',
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.byKey(const Key('home-greeting')));
    await tester.pump();
    expect(tester.hasRunningAnimations, isFalse);
    expect(find.text('Good morning, MJ!'), findsOneWidget);
  });

  testWidgets('long greetings wrap to a second line instead of an ellipsis', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Center(
            child: SizedBox(
              width: 360 - 2 * 18,
              child: HomeGreeting(
                now: DateTime.utc(2026, 11, 29, 0),
                // The test font draws every glyph as a 22 px square, so this
                // needs two lines here, like a long name does on a phone.
                displayName: 'Ana',
              ),
            ),
          ),
        ),
      ),
    );
    final paragraph = tester.renderObject<RenderParagraph>(
      find.text('Good morning, Ana!'),
    );
    expect(paragraph.didExceedMaxLines, isFalse);
  });
}
