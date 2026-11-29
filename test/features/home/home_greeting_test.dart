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

  test('question is stable within a time slot and changes at the next', () {
    // 08:00 and 10:00 PHT share a slot; 13:00 and 19:00 PHT start new ones.
    final morning = homeThoughtQuestionFor(DateTime.utc(2026, 11, 29, 0));
    expect(homeThoughtQuestionFor(DateTime.utc(2026, 11, 29, 2)), morning);
    final afternoon = homeThoughtQuestionFor(DateTime.utc(2026, 11, 29, 5));
    expect(afternoon, isNot(morning));
    expect(
      homeThoughtQuestionFor(DateTime.utc(2026, 11, 29, 11)),
      isNot(afternoon),
    );
  });

  test('next change is the next 05:00, 12:00, 18:00 or midnight PHT', () {
    expect(
      nextHomeGreetingChange(DateTime.utc(2026, 11, 29, 0)),
      DateTime.utc(2026, 11, 29, 4),
    );
    expect(
      nextHomeGreetingChange(DateTime.utc(2026, 11, 29, 4)),
      DateTime.utc(2026, 11, 29, 10),
    );
    expect(
      nextHomeGreetingChange(DateTime.utc(2026, 11, 29, 11)),
      DateTime.utc(2026, 11, 29, 16),
    );
    expect(
      nextHomeGreetingChange(DateTime.utc(2026, 11, 29, 20)),
      DateTime.utc(2026, 11, 29, 21),
    );
  });

  testWidgets('thought card shows only the question', (tester) async {
    final now = DateTime.utc(2026, 11, 29, 2);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(body: HomeThoughtCard(now: now)),
      ),
    );
    expect(find.text(homeThoughtQuestionFor(now)), findsOneWidget);
    expect(find.byType(ChoiceChip), findsNothing);
    expect(find.byKey(const Key('home-thought-next')), findsNothing);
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
