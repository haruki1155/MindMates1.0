import 'dart:math' as math;

import 'package:flutter/material.dart';

import 'home_dashboard_widgets.dart';

DateTime _manila(DateTime now) => now.toUtc().add(const Duration(hours: 8));

String homeGreeting(DateTime now, String displayName) {
  final hour = _manila(now).hour;
  final part = hour >= 5 && hour < 12
      ? 'Good morning'
      : hour >= 12 && hour < 18
      ? 'Good afternoon'
      : 'Good evening';
  final name = displayName.trim();
  return name.isEmpty ? '$part!' : '$part, $name!';
}

class HomeThoughtPrompt {
  const HomeThoughtPrompt(this.question, this.answers);

  final String question;
  final List<(String answer, String response)> answers;
}

const List<HomeThoughtPrompt> homeThoughtPrompts = [
  HomeThoughtPrompt('What gave you energy today?', [
    ('People', 'Connection matters. Who could you thank today?'),
    ('Rest', 'Rest counts. Protect a little of it tonight.'),
    ('Small wins', 'Nice momentum. Celebrate one of them.'),
  ]),
  HomeThoughtPrompt("What's on your mind most right now?", [
    ('School or work', "One step at a time. What's the next small task?"),
    ('Relationships', 'People matter. A kind message can go a long way.'),
    ('Myself', 'Checking in with yourself is a good habit.'),
  ]),
  HomeThoughtPrompt('How is your body feeling?', [
    ('Rested', 'Great. Use that energy on something you enjoy.'),
    ('Tense', 'Try three slow breaths. Mind Aid can guide you.'),
    ('Tired', 'Be gentle with yourself. A short break may help.'),
  ]),
  HomeThoughtPrompt('What would make today a little better?', [
    ('A break', 'You deserve one. Even five minutes helps.'),
    (
      'A talk',
      'Mind Aid is here anytime, and PACC counselors are a booking away.',
    ),
    ('A plan', 'Write down one thing to do next. Start there.'),
  ]),
  HomeThoughtPrompt('What are you grateful for right now?', [
    ('Someone', 'Maybe let them know today.'),
    ('Something', 'Small things add up.'),
    ('A moment', 'Hold onto it for a second longer.'),
  ]),
];

HomeThoughtPrompt homeThoughtPromptFor(DateTime now, int offset) {
  final m = _manila(now);
  final day = DateTime.utc(m.year, m.month, m.day);
  final index =
      (day.difference(DateTime.utc(2026)).inDays + offset) %
      homeThoughtPrompts.length;
  return homeThoughtPrompts[index];
}

/// Time-aware greeting; tapping it waves.
class HomeGreeting extends StatefulWidget {
  const HomeGreeting({super.key, required this.now, required this.displayName});

  final DateTime now;
  final String displayName;

  @override
  State<HomeGreeting> createState() => _HomeGreetingState();
}

class _HomeGreetingState extends State<HomeGreeting>
    with SingleTickerProviderStateMixin {
  late final AnimationController _wave = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 600),
  );

  @override
  void dispose() {
    _wave.dispose();
    super.dispose();
  }

  void _onTap() {
    if (MediaQuery.disableAnimationsOf(context)) return;
    _wave.forward(from: 0);
  }

  @override
  Widget build(BuildContext context) {
    final greeting = homeGreeting(widget.now, widget.displayName);
    return Semantics(
      button: true,
      label: greeting,
      excludeSemantics: true,
      child: GestureDetector(
        key: const Key('home-greeting'),
        behavior: HitTestBehavior.opaque,
        onTap: _onTap,
        child: Row(
          children: [
            Flexible(
              child: Text(
                greeting,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  color: HomePalette.orange,
                  fontSize: 21,
                  letterSpacing: -.35,
                  height: 1.15,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ),
            const SizedBox(width: 4),
            AnimatedBuilder(
              animation: _wave,
              builder: (context, child) => Transform.rotate(
                angle: math.sin(_wave.value * math.pi * 3) * .12 * 2 * math.pi,
                alignment: Alignment.bottomRight,
                child: child,
              ),
              child: const Text('👋', style: TextStyle(fontSize: 19)),
            ),
          ],
        ),
      ),
    );
  }
}

/// Daily thought question with answer chips; state is session-only.
class HomeThoughtCard extends StatefulWidget {
  const HomeThoughtCard({super.key, required this.now});

  final DateTime now;

  @override
  State<HomeThoughtCard> createState() => _HomeThoughtCardState();
}

class _HomeThoughtCardState extends State<HomeThoughtCard> {
  int _offset = 0;
  String? _selected;

  @override
  Widget build(BuildContext context) {
    final prompt = homeThoughtPromptFor(widget.now, _offset);
    String? response;
    for (final (answer, reply) in prompt.answers) {
      if (answer == _selected) response = reply;
    }
    final reduceMotion = MediaQuery.disableAnimationsOf(context);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          prompt.question,
          key: const Key('home-thought-question'),
          style: const TextStyle(
            color: HomePalette.mutedGold,
            fontSize: 14,
            fontWeight: FontWeight.w800,
          ),
        ),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          runSpacing: 6,
          children: [
            for (final (answer, _) in prompt.answers)
              ChoiceChip(
                label: Text(answer),
                selected: answer == _selected,
                onSelected: (_) => setState(() => _selected = answer),
                showCheckmark: false,
                selectedColor: HomePalette.softGold,
                backgroundColor: HomePalette.surfaceWarm,
                side: const BorderSide(color: HomePalette.outlineStrong),
                labelStyle: const TextStyle(
                  color: HomePalette.text,
                  fontSize: 13,
                  fontWeight: FontWeight.w700,
                ),
                visualDensity: VisualDensity.compact,
              ),
          ],
        ),
        AnimatedSwitcher(
          duration: reduceMotion
              ? Duration.zero
              : const Duration(milliseconds: 250),
          child: response == null
              ? const SizedBox.shrink()
              : Padding(
                  key: ValueKey(response),
                  padding: const EdgeInsets.only(top: 8),
                  child: Text(
                    response,
                    key: const Key('home-thought-response'),
                    style: HomeTextStyles.caption,
                  ),
                ),
        ),
        Align(
          alignment: Alignment.centerLeft,
          child: TextButton(
            key: const Key('home-thought-next'),
            onPressed: () => setState(() {
              _offset++;
              _selected = null;
            }),
            style: TextButton.styleFrom(
              foregroundColor: HomePalette.mutedGold,
              padding: EdgeInsets.zero,
              visualDensity: VisualDensity.compact,
            ),
            child: const Text('Ask me another'),
          ),
        ),
      ],
    );
  }
}
