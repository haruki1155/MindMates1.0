import 'package:flutter/material.dart';

/// Colors shared by the sleep diary and the main calendar.
class SleepPalette {
  const SleepPalette._();

  static const background = Color(0xFFF7F3E8);
  static const sun = Color(0xFFFFC414);
  static const ink = Color(0xFF2E2820);
  static const muted = Color(0xFF6F675A);
  static const teal = Color(0xFF2F6B5F);
  static const night = Color(0xFF3C4C8C);
}

/// 1 (very poor) to 5 (very good), from warm to calm.
Color sleepQualityColor(int quality) => switch (quality) {
  <= 1 => const Color(0xFFE57373),
  2 => const Color(0xFFFFA45C),
  3 => const Color(0xFFF4C542),
  4 => const Color(0xFF8BC34A),
  _ => const Color(0xFF2F9E6F),
};

/// The five faces of the quick log, with readable labels.
const sleepQualityFaces = <(IconData, String)>[
  (Icons.sentiment_very_dissatisfied_rounded, 'Awful'),
  (Icons.sentiment_dissatisfied_rounded, 'Poor'),
  (Icons.sentiment_neutral_rounded, 'Okay'),
  (Icons.sentiment_satisfied_rounded, 'Good'),
  (Icons.sentiment_very_satisfied_rounded, 'Great'),
];

class SleepText {
  const SleepText._();
  static const section = TextStyle(
    fontSize: 18,
    fontWeight: FontWeight.w800,
    color: SleepPalette.ink,
  );
}

class SleepCard extends StatelessWidget {
  const SleepCard({super.key, required this.child, this.color = Colors.white});
  final Widget child;
  final Color color;
  @override
  Widget build(BuildContext context) => Container(
    width: double.infinity,
    padding: const EdgeInsets.all(14),
    decoration: BoxDecoration(
      color: color,
      borderRadius: BorderRadius.circular(14),
      border: Border.all(color: const Color(0x225F5035)),
      boxShadow: const [
        BoxShadow(
          color: Color(0x10000000),
          blurRadius: 8,
          offset: Offset(0, 3),
        ),
      ],
    ),
    child: child,
  );
}

class SleepMessageCard extends StatelessWidget {
  const SleepMessageCard({
    super.key,
    required this.message,
    this.error = false,
  });
  final String message;
  final bool error;
  @override
  Widget build(BuildContext context) => SleepCard(
    color: error ? const Color(0xFFFFE9E5) : const Color(0xFFEAF5F1),
    child: Text(message),
  );
}

String sleepDateLabel(DateTime date) {
  const months = [
    'Jan',
    'Feb',
    'Mar',
    'Apr',
    'May',
    'Jun',
    'Jul',
    'Aug',
    'Sep',
    'Oct',
    'Nov',
    'Dec',
  ];
  return '${months[date.month - 1]} ${date.day}, ${date.year}';
}
