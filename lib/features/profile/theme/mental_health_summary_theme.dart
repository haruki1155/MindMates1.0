import 'package:flutter/material.dart';

import '../models/mental_health_summary_presentation.dart';

/// Semantic colors and icon token for a [SummaryUrgencyLevel] badge/indicator.
@immutable
class SummaryStatusToken {
  const SummaryStatusToken({
    required this.foreground,
    required this.background,
    required this.border,
    required this.icon,
  });

  final Color foreground;
  final Color background;
  final Color border;
  final IconData icon;
}

/// Design tokens for the Mental Health Summary screen, supporting light & dark.
@immutable
class MentalHealthSummaryTheme {
  const MentalHealthSummaryTheme({
    required this.isDark,
    required this.scaffoldBackground,
    required this.appBarBackground,
    required this.appBarForeground,
    required this.surface,
    required this.surfaceElevated,
    required this.surfaceTinted,
    required this.border,
    required this.divider,
    required this.shadow,
    required this.accent,
    required this.accentSoft,
    required this.textPrimary,
    required this.textSecondary,
    required this.textMuted,
  });

  factory MentalHealthSummaryTheme.of(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    if (isDark) {
      return const MentalHealthSummaryTheme(
        isDark: true,
        scaffoldBackground: Color(0xFF15120D),
        appBarBackground: Color(0xFFE0A500),
        appBarForeground: Color(0xFF1E1705),
        surface: Color(0xFF221D15),
        surfaceElevated: Color(0xFF2C251B),
        surfaceTinted: Color(0xFF2E2616),
        border: Color(0xFF3E3526),
        divider: Color(0xFF3A3123),
        shadow: Color(0x33000000),
        accent: Color(0xFFFFC42E),
        accentSoft: Color(0x33FFC42E),
        textPrimary: Color(0xFFFFF7E3),
        textSecondary: Color(0xFFE2D7BE),
        textMuted: Color(0xFFB7AA8E),
      );
    }
    return const MentalHealthSummaryTheme(
      isDark: false,
      scaffoldBackground: Color(0xFFFAF4E1),
      appBarBackground: Color(0xFFFFCA24),
      appBarForeground: Color(0xFF1A1508),
      surface: Color(0xFFFFFFFF),
      surfaceElevated: Color(0xFFFFF9EB),
      surfaceTinted: Color(0xFFFFF3CC),
      border: Color(0x1F2B210B),
      divider: Color(0x1A2B210B),
      shadow: Color(0x12000000),
      accent: Color(0xFFB98200),
      accentSoft: Color(0x26FFCA24),
      textPrimary: Color(0xFF1A150B),
      textSecondary: Color(0xFF473F33),
      textMuted: Color(0xFF665E51),
    );
  }

  static const double cardRadius = 18;
  static const double innerRadius = 14;
  static const double sectionGap = 14;

  final bool isDark;
  final Color scaffoldBackground;
  final Color appBarBackground;
  final Color appBarForeground;
  final Color surface;
  final Color surfaceElevated;
  final Color surfaceTinted;
  final Color border;
  final Color divider;
  final Color shadow;
  final Color accent;
  final Color accentSoft;
  final Color textPrimary;
  final Color textSecondary;
  final Color textMuted;

  TextStyle get heading => TextStyle(
    color: textPrimary,
    fontSize: 18,
    height: 1.25,
    fontWeight: FontWeight.w900,
    letterSpacing: -0.2,
  );

  TextStyle get section => TextStyle(
    color: textPrimary,
    fontSize: 14.5,
    height: 1.3,
    fontWeight: FontWeight.w800,
  );

  TextStyle get bodyStrong => TextStyle(
    color: textPrimary,
    fontSize: 14,
    height: 1.35,
    fontWeight: FontWeight.w700,
  );

  TextStyle get body => TextStyle(
    color: textSecondary,
    fontSize: 13.5,
    height: 1.45,
    fontWeight: FontWeight.w500,
  );

  TextStyle get muted => TextStyle(
    color: textMuted,
    fontSize: 13,
    height: 1.4,
    fontWeight: FontWeight.w500,
  );

  TextStyle get caption => TextStyle(
    color: textMuted,
    fontSize: 11.5,
    height: 1.3,
    fontWeight: FontWeight.w700,
  );

  SummaryStatusToken statusToken(SummaryUrgencyLevel level) {
    if (isDark) {
      return switch (level) {
        SummaryUrgencyLevel.urgent => const SummaryStatusToken(
          foreground: Color(0xFFFF8A80),
          background: Color(0x33B3261E),
          border: Color(0x66FF8A80),
          icon: Icons.priority_high_rounded,
        ),
        SummaryUrgencyLevel.attention => const SummaryStatusToken(
          foreground: Color(0xFFFFCA64),
          background: Color(0x33D98200),
          border: Color(0x66FFCA64),
          icon: Icons.lightbulb_outline_rounded,
        ),
        SummaryUrgencyLevel.steady => const SummaryStatusToken(
          foreground: Color(0xFF8CC5EC),
          background: Color(0x334D8AB5),
          border: Color(0x668CC5EC),
          icon: Icons.trending_flat_rounded,
        ),
        SummaryUrgencyLevel.supported => const SummaryStatusToken(
          foreground: Color(0xFF7AD3B8),
          background: Color(0x332F7D6D),
          border: Color(0x667AD3B8),
          icon: Icons.check_circle_outline_rounded,
        ),
        SummaryUrgencyLevel.neutral => const SummaryStatusToken(
          foreground: Color(0xFFC4BDB0),
          background: Color(0x336C665B),
          border: Color(0x66C4BDB0),
          icon: Icons.info_outline_rounded,
        ),
      };
    }

    return switch (level) {
      SummaryUrgencyLevel.urgent => const SummaryStatusToken(
        foreground: Color(0xFFB3261E),
        background: Color(0xFFFDECEC),
        border: Color(0x4DB3261E),
        icon: Icons.priority_high_rounded,
      ),
      SummaryUrgencyLevel.attention => const SummaryStatusToken(
        foreground: Color(0xFF9A5B00),
        background: Color(0xFFFFF4DE),
        border: Color(0x4DD98200),
        icon: Icons.lightbulb_outline_rounded,
      ),
      SummaryUrgencyLevel.steady => const SummaryStatusToken(
        foreground: Color(0xFF2B6791),
        background: Color(0xFFEAF4FB),
        border: Color(0x4D4D8AB5),
        icon: Icons.trending_flat_rounded,
      ),
      SummaryUrgencyLevel.supported => const SummaryStatusToken(
        foreground: Color(0xFF1F6E56),
        background: Color(0xFFE8F6F1),
        border: Color(0x4D2F7D6D),
        icon: Icons.check_circle_outline_rounded,
      ),
      SummaryUrgencyLevel.neutral => const SummaryStatusToken(
        foreground: Color(0xFF5D574D),
        background: Color(0xFFF2EFE8),
        border: Color(0x4D6C665B),
        icon: Icons.info_outline_rounded,
      ),
    };
  }
}
