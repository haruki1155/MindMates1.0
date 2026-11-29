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

const List<String> homeThoughtQuestions = [
  'What gave you energy today?',
  "What's on your mind most right now?",
  'How is your body feeling?',
  'What would make today a little better?',
  'What are you grateful for right now?',
  "What's one thing you're looking forward to?",
  'Who made you smile recently?',
];

// Manila hours where the greeting or question changes; 0 is midnight.
const _changeHours = [0, 5, 12, 18];

/// The question for the current Manila time slot (midnight, 05:00, 12:00,
/// 18:00), so it changes on its own through the day, like the greeting.
String homeThoughtQuestionFor(DateTime now) {
  final m = _manila(now);
  final slot = _changeHours.lastIndexWhere((h) => m.hour >= h);
  final days = DateTime.utc(
    m.year,
    m.month,
    m.day,
  ).difference(DateTime.utc(2026)).inDays;
  return homeThoughtQuestions[(days * _changeHours.length + slot) %
      homeThoughtQuestions.length];
}

/// The next instant (UTC) at which [homeGreeting] or [homeThoughtQuestionFor]
/// can change.
DateTime nextHomeGreetingChange(DateTime now) {
  final m = _manila(now);
  final next = _changeHours.firstWhere((h) => h > m.hour, orElse: () => 24);
  return DateTime.utc(
    m.year,
    m.month,
    m.day,
    next,
  ).subtract(const Duration(hours: 8));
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

/// The current thought question in a soft panel.
class HomeThoughtCard extends StatelessWidget {
  const HomeThoughtCard({super.key, required this.now});

  final DateTime now;

  @override
  Widget build(BuildContext context) {
    final question = homeThoughtQuestionFor(now);
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(
        color: HomePalette.surfaceWarm,
        borderRadius: BorderRadius.circular(HomeMetrics.radius),
        border: Border.all(color: HomePalette.outline),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Padding(
            padding: EdgeInsets.only(top: 1),
            child: Icon(
              Icons.auto_awesome_rounded,
              size: 18,
              color: HomePalette.mutedGold,
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: AnimatedSwitcher(
              key: const Key('home-thought-question'),
              duration: MediaQuery.disableAnimationsOf(context)
                  ? Duration.zero
                  : const Duration(milliseconds: 300),
              layoutBuilder: (current, previous) => Stack(
                alignment: Alignment.topLeft,
                children: [...previous, ?current],
              ),
              child: Text(
                question,
                key: ValueKey(question),
                style: const TextStyle(
                  color: HomePalette.text,
                  fontSize: 14,
                  height: 1.3,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
