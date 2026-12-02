import 'dart:async';
import 'dart:typed_data';

import 'package:cloud_functions/cloud_functions.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mind_mates/features/admin/domain/session_evidence.dart';
import 'package:mind_mates/features/admin/screens/student_case_history_page.dart';
import 'package:mind_mates/models/case_remarks_model.dart';
import 'package:mind_mates/models/student_case_history_model.dart';
import 'package:mind_mates/repositories/admin_portal_repository.dart';

StudentCaseHistoryEntry _entry(
  String id, {
  String? at,
  String status = 'completed',
  bool archived = false,
  String counselor = '',
  String concern = '',
}) => StudentCaseHistoryEntry.fromJson({
  'id': id,
  'status': status,
  'scheduledAt': at,
  'scheduledTime': at == null ? '' : '9:00 AM',
  'archived': archived,
  'counselorName': counselor,
  'concern': concern,
  'location': 'PACC',
  'hasSchedule': at != null,
});

StudentCaseHistoryResult _page(
  List<StudentCaseHistoryEntry> items, {
  String? next,
}) => StudentCaseHistoryResult(
  studentId: 's1',
  displayName: 'Ana Cruz',
  collegeId: 'cite',
  items: items,
  nextCursor: next,
  truncated: false,
);

Future<void> _pump(
  WidgetTester tester,
  StudentCaseHistoryLoader loader, {
  Size size = const Size(1200, 900),
}) async {
  await tester.binding.setSurfaceSize(size);
  addTearDown(() => tester.binding.setSurfaceSize(null));
  await tester.pumpWidget(
    MaterialApp(
      home: Builder(
        builder: (context) => Scaffold(
          body: Center(
            child: TextButton(
              onPressed: () => Navigator.of(context).push(
                MaterialPageRoute<void>(
                  builder: (_) => StudentCaseHistoryPage(
                    studentId: 's1',
                    studentName: 'Ana Cruz',
                    loader: loader,
                  ),
                ),
              ),
              child: const Text('open'),
            ),
          ),
        ),
      ),
    ),
  );
  await tester.tap(find.text('open'));
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('shows cases newest first, grouped by year, with status, '
      'archived marker and counselor', (tester) async {
    await _pump(
      tester,
      ({cursor}) async => _page([
        _entry(
          'a3',
          at: '2026-04-02T01:00:00.000Z',
          status: 'requested',
          concern: 'Sleep',
        ),
        _entry(
          'a2',
          at: '2026-03-02T01:00:00.000Z',
          status: 'confirmed',
          counselor: 'Coach Cite',
        ),
        _entry(
          'a1',
          at: '2025-09-10T01:00:00.000Z',
          archived: true,
          counselor: 'Coach Old',
        ),
        _entry('legacy'),
      ]),
    );

    expect(find.text('Ana Cruz'), findsWidgets);
    final y2026 = tester.getTopLeft(find.text('2026')).dy;
    final y2025 = tester.getTopLeft(find.text('2025')).dy;
    final undated = tester.getTopLeft(find.text('Date not recorded')).dy;
    expect(y2026 < y2025 && y2025 < undated, isTrue);
    expect(
      tester.getTopLeft(find.text('Requested')).dy <
          tester.getTopLeft(find.text('Confirmed')).dy,
      isTrue,
    );
    expect(find.text('Archived'), findsOneWidget);
    expect(find.textContaining('Coach Cite'), findsOneWidget);
    expect(find.textContaining('Sleep'), findsOneWidget);
    expect(find.text('Load more'), findsNothing);
  });

  testWidgets('load more appends the next page using the cursor', (
    tester,
  ) async {
    final cursors = <String?>[];
    await _pump(tester, ({cursor}) async {
      cursors.add(cursor);
      return cursor == null
          ? _page([_entry('a2', at: '2026-03-02T01:00:00.000Z')], next: 'c1')
          : _page([
              _entry('a1', at: '2025-09-10T01:00:00.000Z', status: 'no_show'),
            ]);
    });
    expect(find.text('No-show'), findsNothing);
    await tester.tap(find.text('Load more'));
    await tester.pumpAndSettle();
    expect(cursors, [null, 'c1']);
    expect(find.text('No-show'), findsOneWidget);
    // Appended, not replaced: the first page's case is still shown.
    expect(find.text('Completed'), findsOneWidget);
    expect(find.text('Load more'), findsNothing);
  });

  testWidgets('empty history explains there are no cases', (tester) async {
    await _pump(tester, ({cursor}) async => _page(const []));
    expect(find.text('No cases recorded'), findsOneWidget);
  });

  testWidgets('a load failure offers retry', (tester) async {
    var calls = 0;
    await _pump(tester, ({cursor}) async {
      calls++;
      if (calls == 1) throw StateError('offline');
      return _page([_entry('a1', at: '2026-03-02T01:00:00.000Z')]);
    });
    expect(find.text('We could not load this case history.'), findsOneWidget);
    await tester.tap(find.text('Retry'));
    await tester.pumpAndSettle();
    expect(find.text('Completed'), findsOneWidget);
  });

  testWidgets('an unauthorized counselor sees a not-authorized message', (
    tester,
  ) async {
    await _pump(
      tester,
      ({cursor}) async => throw FirebaseFunctionsException(
        code: 'permission-denied',
        message: 'not allowed',
      ),
    );
    expect(
      find.text("You are not authorized to view this student's case history."),
      findsOneWidget,
    );
    expect(find.text('Retry'), findsNothing);
  });

  for (final (code, message) in [
    ('not-found', 'This student account was not found.'),
    ('failed-precondition', 'This account is not a student account.'),
    ('invalid-argument', 'This case history link is not valid.'),
  ]) {
    testWidgets('$code shows a final message without retry', (tester) async {
      await _pump(
        tester,
        ({cursor}) async =>
            throw FirebaseFunctionsException(code: code, message: 'x'),
      );
      expect(find.text(message), findsOneWidget);
      expect(find.text('Retry'), findsNothing);
    });
  }

  testWidgets('a load-more failure keeps loaded cases and explains', (
    tester,
  ) async {
    await _pump(tester, ({cursor}) async {
      if (cursor != null) throw StateError('offline');
      return _page([_entry('a2', at: '2026-03-02T01:00:00.000Z')], next: 'c1');
    });
    await tester.tap(find.text('Load more'));
    await tester.pumpAndSettle();
    expect(find.text('We could not load more cases.'), findsOneWidget);
    expect(find.text('Completed'), findsOneWidget);
    expect(find.text('Load more'), findsOneWidget);
  });

  testWidgets('a truncated history says some records may be missing', (
    tester,
  ) async {
    await _pump(
      tester,
      ({cursor}) async => StudentCaseHistoryResult(
        studentId: 's1',
        displayName: 'Ana Cruz',
        collegeId: 'cite',
        items: [_entry('a1', at: '2026-03-02T01:00:00.000Z')],
        nextCursor: null,
        truncated: true,
      ),
    );
    expect(
      find.textContaining('Some records may not be shown'),
      findsOneWidget,
    );
    expect(find.textContaining('most recent'), findsNothing);
  });

  testWidgets('back navigation returns to the previous screen', (tester) async {
    await _pump(tester, ({cursor}) async => _page(const []));
    await tester.tap(find.byType(BackButton));
    await tester.pumpAndSettle();
    expect(find.text('open'), findsOneWidget);
  });

  testWidgets('renders without overflow on a phone-width screen', (
    tester,
  ) async {
    await _pump(
      tester,
      ({cursor}) async => _page([
        _entry(
          'a1',
          at: '2026-03-02T01:00:00.000Z',
          archived: true,
          status: 'reschedule_proposed',
          counselor: 'A counselor with a rather long display name',
          concern: 'A long concern ' * 20,
        ),
      ], next: 'c1'),
      size: const Size(360, 740),
    );
    expect(tester.takeException(), isNull);
    expect(find.text('Reschedule proposed'), findsOneWidget);
  });

  testWidgets('shows a loading indicator while the first page loads', (
    tester,
  ) async {
    final pending = Completer<StudentCaseHistoryResult>();
    await tester.pumpWidget(
      MaterialApp(
        home: StudentCaseHistoryPage(
          studentId: 's1',
          studentName: 'Ana Cruz',
          loader: ({cursor}) => pending.future,
        ),
      ),
    );
    expect(find.byType(CircularProgressIndicator), findsOneWidget);
    pending.complete(_page(const []));
    await tester.pumpAndSettle();
    expect(find.text('No cases recorded'), findsOneWidget);
  });

  testWidgets('counselors can open Transcript / Remarks lazily per case', (
    tester,
  ) async {
    final loaded = <String>[];
    await tester.pumpWidget(
      MaterialApp(
        home: StudentCaseHistoryPage(
          studentId: 's1',
          studentName: 'Ana Cruz',
          loader: ({cursor}) async => _page([_entry('a1')]),
          canEditRemarks: true,
          remarksLoader: (id) async {
            loaded.add(id);
            return CaseRemarks(
              appointmentId: id,
              text: 'Loaded note',
              revision: 1,
              updatedAt: DateTime.utc(2026, 11, 16, 1),
              authorName: 'Coach Cite',
              versions: const [],
            );
          },
          remarksSaver: (id, text, rev) async => CaseRemarks(
            appointmentId: id,
            text: text,
            revision: rev + 1,
            updatedAt: DateTime.utc(2026, 11, 16, 1),
            authorName: 'Coach Cite',
            versions: const [],
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(loaded, isEmpty);
    await tester.tap(find.text('Transcript / Remarks'));
    await tester.pumpAndSettle();
    expect(loaded, ['a1']);
    expect(find.text('Loaded note'), findsOneWidget);
  });

  testWidgets(
    'completed and archived cases in Case History show uploaded attachments with preview and download',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(1200, 900));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      // Valid 1x1 PNG bytes for image preview test.
      final pngBytes = Uint8List.fromList(const <int>[
        0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A, 0x00, 0x00, 0x00, 0x0D,
        0x49, 0x48, 0x44, 0x52, 0x00, 0x00, 0x00, 0x01, 0x00, 0x00, 0x00, 0x01,
        0x08, 0x06, 0x00, 0x00, 0x00, 0x1F, 0x15, 0xC4, 0x89, 0x00, 0x00, 0x00,
        0x0A, 0x49, 0x44, 0x41, 0x54, 0x78, 0x9C, 0x63, 0x00, 0x01, 0x00, 0x00,
        0x05, 0x00, 0x01, 0x0D, 0x0A, 0x2D, 0xB4, 0x00, 0x00, 0x00, 0x00, 0x49,
        0x45, 0x4E, 0x44, 0xAE, 0x42, 0x60, 0x82,
      ]);
      final evidenceRepo = _FakeClinicalEvidenceRepository(
        recordsByAppointment: {
          'a-completed-archived': const SessionEvidenceRecord(
            summary: 'Student practiced breathing coping strategy.',
            attachments: [
              SessionEvidenceAttachment(
                path:
                    'counseling_session_files/a-completed-archived/c1/0123456789abcdef0123456789abcdef.png',
                name: 'Session photo.png',
                contentType: 'image/png',
                size: 2048,
              ),
              SessionEvidenceAttachment(
                path:
                    'counseling_session_files/a-completed-archived/c1/fedcba9876543210fedcba9876543210.pdf',
                name: 'Action plan.pdf',
                contentType: 'application/pdf',
                size: 4096,
              ),
            ],
          ),
        },
        bytesByPath: {
          'counseling_session_files/a-completed-archived/c1/0123456789abcdef0123456789abcdef.png':
              pngBytes,
          'counseling_session_files/a-completed-archived/c1/fedcba9876543210fedcba9876543210.pdf':
              Uint8List.fromList([37, 80, 68, 70]),
        },
      );
      String? downloadedName;
      String? downloadedMime;
      Uint8List? downloadedBytes;

      await tester.pumpWidget(
        MaterialApp(
          home: StudentCaseHistoryPage(
            studentId: 's1',
            studentName: 'Morris Guntang',
            loader: ({cursor}) async => _page([
              _entry(
                'a-completed-archived',
                at: '2026-12-03T00:00:00.000Z',
                status: 'completed',
                archived: true,
                counselor: 'Counselor Molar',
                concern: 'Academic Stress',
              ),
              _entry(
                'a-cancelled-archived',
                at: '2026-12-01T05:00:00.000Z',
                status: 'cancelled',
                archived: true,
                counselor: 'Counselor Molar',
              ),
            ]),
            clinicalRepository: evidenceRepo,
            canViewSessionDocumentation: true,
            saveClinicalFile: (bytes, name, contentType) async {
              downloadedBytes = bytes;
              downloadedName = name;
              downloadedMime = contentType;
            },
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Only the completed case shows Session Files & Summary; lazy read hasn't fired yet.
      expect(
        find.byKey(const ValueKey('toggle-session-files-a-completed-archived')),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey('toggle-session-files-a-cancelled-archived')),
        findsNothing,
      );
      expect(evidenceRepo.loadedAppointmentIds, isEmpty);

      // Expand Session Files & Summary -> immediately loads summary & attachments.
      await tester.tap(
        find.byKey(const ValueKey('toggle-session-files-a-completed-archived')),
      );
      await tester.pumpAndSettle();

      expect(evidenceRepo.loadedAppointmentIds, ['a-completed-archived']);
      expect(
        find.text('Student practiced breathing coping strategy.'),
        findsOneWidget,
      );
      expect(find.text('Session photo.png'), findsOneWidget);
      expect(find.text('Action plan.pdf'), findsOneWidget);
      expect(find.byTooltip('Preview Session photo.png'), findsOneWidget);
      expect(find.byTooltip('Preview Action plan.pdf'), findsNothing);
      expect(find.byTooltip('Download Action plan.pdf'), findsOneWidget);

      // Preview image attachment cleanly.
      await tester.tap(find.byTooltip('Preview Session photo.png'));
      await tester.pumpAndSettle();
      expect(find.byTooltip('Close preview'), findsOneWidget);
      await tester.tap(find.byTooltip('Close preview'));
      await tester.pumpAndSettle();

      // Download PDF attachment cleanly.
      await tester.ensureVisible(find.byTooltip('Download Action plan.pdf'));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Download Action plan.pdf'));
      await tester.pumpAndSettle();
      expect(downloadedName, 'Action plan.pdf');
      expect(downloadedMime, 'application/pdf');
      expect(downloadedBytes, Uint8List.fromList([37, 80, 68, 70]));
    },
  );
}

class _FakeClinicalEvidenceRepository extends AdminPortalRepository {
  _FakeClinicalEvidenceRepository({
    required this.recordsByAppointment,
    required this.bytesByPath,
  });

  final Map<String, SessionEvidenceRecord?> recordsByAppointment;
  final Map<String, Uint8List> bytesByPath;
  final List<String> loadedAppointmentIds = [];

  @override
  Future<SessionEvidenceRecord?> getClinicalSessionEvidence(
    String appointmentId,
  ) async {
    loadedAppointmentIds.add(appointmentId);
    return recordsByAppointment[appointmentId];
  }

  @override
  Future<Uint8List> getClinicalEvidenceBytes(
    String path, {
    String? appointmentId,
  }) async => bytesByPath[path] ?? Uint8List(0);
}
