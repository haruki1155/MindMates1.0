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
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  color: HomePalette.orange,
                  fontSize: 22,
                  letterSpacing: -.4,
                  height: 1.2,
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

    return Container(
      padding: const EdgeInsets.fromLTRB(14, 6, 4, 12),
      decoration: BoxDecoration(
        color: HomePalette.surfaceWarm,
        borderRadius: BorderRadius.circular(HomeMetrics.radius),
        border: Border.all(color: HomePalette.outline),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  prompt.question,
                  key: const Key('home-thought-question'),
                  style: const TextStyle(
                    color: HomePalette.text,
                    fontSize: 14,
                    height: 1.3,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
              IconButton(
                key: const Key('home-thought-next'),
                tooltip: 'Ask me another',
                onPressed: () => setState(() {
                  _offset++;
                  _selected = null;
                }),
                icon: const Icon(Icons.refresh_rounded, size: 20),
                color: HomePalette.mutedGold,
              ),
            ],
          ),
          AnimatedSwitcher(
            duration: reduceMotion
                ? Duration.zero
                : const Duration(milliseconds: 220),
            layoutBuilder: (current, previous) => Stack(
              alignment: Alignment.topLeft,
              children: [...previous, ?current],
            ),
            // Answering swaps the chips for the reply, so the card never grows.
            child: response == null
                ? Wrap(
                    key: ValueKey('answers-$_offset'),
                    spacing: 6,
                    runSpacing: 6,
                    children: [
                      for (final (answer, _) in prompt.answers)
                        ChoiceChip(
                          label: Text(answer),
                          selected: false,
                          onSelected: (_) => setState(() => _selected = answer),
                          showCheckmark: false,
                          backgroundColor: HomePalette.surface,
                          side: const BorderSide(
                            color: HomePalette.outlineStrong,
                          ),
                          shape: const StadiumBorder(),
                          labelStyle: const TextStyle(
                            color: HomePalette.text,
                            fontSize: 12.5,
                            fontWeight: FontWeight.w700,
                          ),
                          labelPadding: const EdgeInsets.symmetric(
                            horizontal: 4,
                          ),
                          visualDensity: const VisualDensity(
                            horizontal: -2,
                            vertical: -3,
                          ),
                        ),
                    ],
                  )
                : Semantics(
                    key: ValueKey(response),
                    liveRegion: true,
                    child: Padding(
                      padding: const EdgeInsets.only(right: 10),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Padding(
                            padding: EdgeInsets.only(top: 1),
                            child: Icon(
                              Icons.favorite_rounded,
                              size: 16,
                              color: HomePalette.orange,
                            ),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              response,
                              key: const Key('home-thought-response'),
                              style: const TextStyle(
                                color: HomePalette.muted,
                                fontSize: 13,
                                height: 1.35,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
          ),
        ],
      ),
    );
  }
}
