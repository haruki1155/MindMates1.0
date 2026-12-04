import 'student_personal_info.dart';

enum RosterPreviewKind {
  newRow,
  update,
  link,
  error;

  static RosterPreviewKind parse(Object? value) => switch (value) {
    'new' => RosterPreviewKind.newRow,
    'update' => RosterPreviewKind.update,
    'link' => RosterPreviewKind.link,
    _ => RosterPreviewKind.error,
  };
}

class RosterPreviewRow {
  const RosterPreviewRow({
    required this.index,
    required this.studentNo,
    required this.kind,
    this.changes = const {},
    this.errors = const [],
    this.warnings = const [],
  });

  final int index;
  final String studentNo;
  final RosterPreviewKind kind;
  final Map<String, ({String from, String to})> changes;
  final List<String> errors;

  /// Non-blocking notes about the row — today, a link whose existing account
  /// carries a different name or date of birth from the registrar row.
  final List<String> warnings;

  factory RosterPreviewRow.fromJson(Map<Object?, Object?> json) {
    final map = asStringMap(json);
    return RosterPreviewRow(
      index: (map['index'] as num?)?.toInt() ?? 0,
      studentNo: asText(map['studentNo']),
      kind: RosterPreviewKind.parse(map['kind']),
      changes: {
        for (final e in asStringMap(map['changes']).entries)
          e.key: (
            from: asText(asStringMap(e.value)['from']),
            to: asText(asStringMap(e.value)['to']),
          ),
      },
      errors: [for (final e in asList(map['errors'])) asText(e)],
      warnings: [for (final w in asList(map['warnings'])) asText(w)],
    );
  }
}

class IssuedActivationCode {
  const IssuedActivationCode({
    required this.studentNo,
    required this.name,
    required this.college,
    required this.course,
    required this.yearLevel,
    required this.code,
    required this.expiresAt,
  });

  final String studentNo;
  final String name;
  final String college;
  final String course;
  final String yearLevel;
  final String code;
  final DateTime expiresAt;

  factory IssuedActivationCode.fromJson(Map<Object?, Object?> json) {
    final map = asStringMap(json);
    return IssuedActivationCode(
      studentNo: asText(map['studentNo']),
      name: asText(map['name']),
      college: asText(map['college']),
      course: asText(map['course']),
      yearLevel: asText(map['yearLevel']),
      code: asText(map['code']),
      expiresAt: parseIso(map['expiresAt']),
    );
  }
}

class RosterRowView {
  const RosterRowView({
    required this.studentNo,
    required this.name,
    required this.college,
    required this.course,
    required this.yearLevel,
    required this.activated,
    required this.status,
    required this.personalInfoComplete,
    required this.userId,
  });

  final String studentNo;
  final String name;
  final String college;
  final String course;
  final String yearLevel;
  final bool activated;

  /// `active` or `deactivated`.
  final String status;
  final bool personalInfoComplete;
  final String? userId;

  factory RosterRowView.fromJson(Map<Object?, Object?> json) {
    final map = asStringMap(json);
    final userId = asText(map['userId']);
    return RosterRowView(
      studentNo: asText(map['studentNo']),
      name: asText(map['name']),
      college: asText(map['college']),
      course: asText(map['course']),
      yearLevel: asText(map['yearLevel']),
      activated: map['activated'] == true,
      status: asText(map['status']),
      personalInfoComplete: map['personalInfoComplete'] == true,
      userId: userId.isEmpty ? null : userId,
    );
  }
}

class LegacyStudent {
  const LegacyStudent({
    required this.userId,
    required this.schoolId,
    required this.name,
  });

  final String userId;
  final String schoolId;
  final String name;

  factory LegacyStudent.fromJson(Map<Object?, Object?> json) {
    final map = asStringMap(json);
    return LegacyStudent(
      userId: asText(map['userId']),
      schoolId: asText(map['schoolId']),
      name: asText(map['name']),
    );
  }
}

enum RosterImportHistoryStatus {
  complete,
  partial,
  pending,
  unknown;

  static RosterImportHistoryStatus parse(Object? value) => switch (value) {
    'complete' => RosterImportHistoryStatus.complete,
    'partial' => RosterImportHistoryStatus.partial,
    'pending' => RosterImportHistoryStatus.pending,
    _ => RosterImportHistoryStatus.unknown,
  };
}

int? _optionalNonNegativeInt(Object? value) {
  if (value is num && value.isFinite && value >= 0) {
    return value.toInt();
  }
  return null;
}

class RosterImportRecord {
  const RosterImportRecord({
    required this.id,
    required this.fileName,
    required this.counts,
    required this.importedByName,
    required this.importedAt,
    this.status = RosterImportHistoryStatus.unknown,
    this.failureCode,
    this.rowCount,
    this.failedRowCount,
    this.emails = const {},
  });

  final String id;
  final String fileName;

  /// Keys: `new`, `updated`, `linked`.
  final Map<String, int> counts;
  final String importedByName;
  final DateTime importedAt;
  final RosterImportHistoryStatus status;
  final String? failureCode;
  final int? rowCount;
  final int? failedRowCount;

  /// Login email outcomes of the students this import queued: `sent`,
  /// `failed`, `skipped`. Empty for imports that queued none.
  final Map<String, int> emails;

  bool get needsAttention =>
      status == RosterImportHistoryStatus.pending ||
      failureCode == 'finalization-failed';

  factory RosterImportRecord.fromJson(Map<Object?, Object?> json) {
    final map = asStringMap(json);
    final rawCode = map['failureCode'];
    final code = rawCode is String ? rawCode.trim() : '';
    return RosterImportRecord(
      id: asText(map['id']),
      fileName: asText(map['fileName']),
      counts: intMap(map['counts']),
      importedByName: asText(map['importedByName']),
      importedAt: parseIso(map['importedAt']),
      status: RosterImportHistoryStatus.parse(map['status']),
      failureCode: code.isEmpty ? null : code,
      rowCount: _optionalNonNegativeInt(map['rowCount']),
      failedRowCount: _optionalNonNegativeInt(map['failedRowCount']),
      emails: intMap(map['emails']),
    );
  }
}

Map<String, int> intMap(Object? value) => {
  for (final e in asStringMap(value).entries)
    e.key: (e.value as num?)?.toInt() ?? 0,
};

enum RosterImportStatus { complete, partial }

class RosterFailedRow {
  const RosterFailedRow({required this.index, required this.studentNo});

  final int index;
  final String studentNo;
}

class RosterImportResult {
  const RosterImportResult({
    required this.status,
    required this.importId,
    required this.counts,
    required this.codes,
    this.failedRows = const [],
    this.message,
  });

  final RosterImportStatus status;
  final String importId;
  final Map<String, int> counts;
  final List<IssuedActivationCode> codes;
  final List<RosterFailedRow> failedRows;
  final String? message;

  bool get isPartial => status == RosterImportStatus.partial;
}

class SkippedActivation {
  const SkippedActivation({required this.studentNo, required this.reason});

  final String studentNo;
  final String reason;
}

class BackfillResult {
  const BackfillResult({required this.flagged, required this.notInRoster});

  final int flagged;
  final int notInRoster;
}

enum StudentActivationFailure {
  mismatch,
  emailInUse,
  invalidInput,
  inProgress,

  /// The record has no email on file at PACC, so the student must supply one.
  emailRequired,
  unknown;

  /// Maps the callable error code of the no-code account setup.
  static StudentActivationFailure fromCode(String code) => switch (code) {
    'not-found' => StudentActivationFailure.mismatch,
    'already-exists' => StudentActivationFailure.emailInUse,
    'resource-exhausted' => StudentActivationFailure.inProgress,
    'invalid-argument' => StudentActivationFailure.invalidInput,
    _ => StudentActivationFailure.unknown,
  };
}

class StudentActivationException implements Exception {
  const StudentActivationException(this.reason, {this.message});

  final StudentActivationFailure reason;

  /// Server-provided, user-displayable message.
  final String? message;

  @override
  String toString() => message ?? 'StudentActivationException($reason)';
}

/// A student's verified account setup waiting for PACC approval.
class StudentAccountClaim {
  const StudentAccountClaim({
    required this.uid,
    required this.studentNo,
    required this.name,
    required this.college,
    required this.course,
    required this.yearLevel,
    required this.email,
    required this.submittedAt,
    required this.rosterAlreadyClaimed,
  });

  factory StudentAccountClaim.fromJson(Map<String, Object?> json) =>
      StudentAccountClaim(
        uid: asText(json['uid']),
        studentNo: asText(json['studentNo']),
        name: asText(json['name']),
        college: asText(json['college']),
        course: asText(json['course']),
        yearLevel: asText(json['yearLevel']),
        email: asText(json['email']),
        submittedAt: DateTime.tryParse(asText(json['submittedAt'])),
        rosterAlreadyClaimed: json['rosterAlreadyClaimed'] == true,
      );

  final String uid;
  final String studentNo;
  final String name;
  final String college;
  final String course;
  final String yearLevel;
  final String email;
  final DateTime? submittedAt;
  final bool rosterAlreadyClaimed;
}

/// View-only entry tracking a student's mobile app login credential request.
class StudentCredentialRequestLog {
  const StudentCredentialRequestLog({
    required this.studentKey,
    required this.studentNo,
    required this.name,
    required this.college,
    required this.course,
    required this.yearLevel,
    required this.email,
    required this.state,
    required this.issuedCount,
    this.requestedAt,
    this.completedAt,
    this.expiresAt,
  });

  factory StudentCredentialRequestLog.fromJson(Map<String, Object?> json) =>
      StudentCredentialRequestLog(
        studentKey: asText(json['studentKey']),
        studentNo: asText(json['studentNo']),
        name: asText(json['name']),
        college: asText(json['college']),
        course: asText(json['course']),
        yearLevel: asText(json['yearLevel']),
        email: asText(json['email']),
        state: asText(json['state']).isEmpty ? 'issued' : asText(json['state']),
        issuedCount: json['issuedCount'] is num
            ? (json['issuedCount'] as num).toInt()
            : 1,
        requestedAt: DateTime.tryParse(asText(json['requestedAt'])),
        completedAt: DateTime.tryParse(asText(json['completedAt'])),
        expiresAt: DateTime.tryParse(asText(json['expiresAt'])),
      );

  final String studentKey;
  final String studentNo;
  final String name;
  final String college;
  final String course;
  final String yearLevel;
  final String email;
  final String state;
  final int issuedCount;
  final DateTime? requestedAt;
  final DateTime? completedAt;
  final DateTime? expiresAt;
}
