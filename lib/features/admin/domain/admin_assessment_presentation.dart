import 'package:flutter/material.dart';

import '../../../repositories/admin_portal_repository.dart';
import 'admin_status_presentation.dart';

enum AssessmentView { quick, full }

/// This is presentation logic only; it never calculates a mental-health score.
class AssessmentStatusStyle {
  const AssessmentStatusStyle(this.label, this.foreground, this.background);

  final String label;
  final Color foreground;
  final Color background;

  static AssessmentStatusStyle fromStored(String? raw) {
    final presentation = resolveAdminStatus(AdminStatusDomain.assessment, raw);
    return AssessmentStatusStyle(
      presentation.label,
      presentation.foregroundColor,
      presentation.backgroundColor,
    );
  }
}

class AssessmentParticipantInfo {
  const AssessmentParticipantInfo({
    required this.userId,
    required this.name,
    required this.role,
    required this.college,
  });

  final String userId;
  final String name;
  final String role;
  final String college;

  factory AssessmentParticipantInfo.fromJson(Map<String, dynamic> raw) =>
      AssessmentParticipantInfo(
        userId: (raw['userId'] ?? '').toString(),
        name: _nonempty(raw['name'], 'Name unavailable'),
        role: _nonempty(raw['role'], 'Unknown'),
        college: _nonempty(raw['college'], 'Unassigned'),
      );

  static String _nonempty(Object? value, String fallback) {
    final text = value?.toString().trim() ?? '';
    return text.isEmpty ? fallback : text;
  }
}

class AssessmentParticipantCounts {
  const AssessmentParticipantCounts(
    this.studentsByCollege,
    this.personnelByRole,
  );

  final Map<String, int> studentsByCollege;
  final Map<String, int> personnelByRole;

  /// Counts *participants*, not submissions; each user is counted once.
  static AssessmentParticipantCounts fromRecords(
    Iterable<AdminAssessmentRecord> records,
    Map<String, AssessmentParticipantInfo> participants,
  ) {
    final users = <String>{};
    final students = <String, int>{};
    final personnel = <String, int>{};
    for (final record in records) {
      final uid = record.userId.trim();
      if (uid.isEmpty || !users.add(uid)) continue;
      final person = participants[uid];
      if (person == null) continue; // Missing profiles never get guessed roles.
      final role = person.role.toLowerCase().replaceAll(RegExp(r'[\s_-]'), '');
      if (role == 'student') {
        final college = person.college.trim().isEmpty
            ? 'Unassigned'
            : person.college;
        students[college] = (students[college] ?? 0) + 1;
      } else {
        final label = switch (assessmentRoleLabel(role)) {
          'Teaching' => 'Teaching',
          'Non-Teaching' => 'Non-Teaching',
          _ => 'Other / Unknown',
        };
        personnel[label] = (personnel[label] ?? 0) + 1;
      }
    }
    return AssessmentParticipantCounts(students, personnel);
  }
}

/// Display label for a stored role value such as `nonTeaching` or `staff`.
String assessmentRoleLabel(String? role) {
  final key = (role ?? '').toLowerCase().replaceAll(RegExp(r'[\s_-]'), '');
  return switch (key) {
    '' => 'Unknown',
    'student' => 'Student',
    'teaching' || 'faculty' || 'teachingpersonnel' => 'Teaching',
    'nonteaching' || 'staff' || 'nonteachingpersonnel' => 'Non-Teaching',
    _ => role!.trim(),
  };
}

bool matchesAssessmentView(AdminAssessmentRecord record, AssessmentView view) =>
    view == AssessmentView.quick
    ? record.isQuickAssessment
    : record.isMainAssessment;
