import 'dart:async';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mind_mates/features/admin/screens/student_requirements_page.dart';
import 'package:mind_mates/features/admin/services/admin_import_file_picker.dart';
import 'package:mind_mates/repositories/student_requirements_repository.dart';

const _items = [
  RequirementItem(id: 'form-138', label: 'Form 138/137', transferee: false),
  RequirementItem(id: 'otr', label: 'Transcript', regular: false),
  RequirementItem(id: 'good-moral', label: 'Good Moral'),
];

class _Repo extends StudentRequirementsRepository {
  _Repo() : super(invoker: (_, _) async => null);

  final marks = <String, RequirementMark>{};
  var transferee = false;
  final calls = <String>[];

  RequirementRow get row => RequirementRow(
    studentKey: 'S1',
    studentNo: '2021-001',
    name: 'Alpha, Ana',
    college: 'College One',
    marks: Map.of(marks),
    complete: false,
    transferee: transferee,
  );

  @override
  Future<RequirementPage> list({
    String search = '',
    String? pageToken,
    String? userId,
    String? collegeId,
    String? yearLevel,
    bool sortByName = false,
  }) async {
    calls.add(
      userId != null
          ? 'list $userId'
          : 'list $collegeId $yearLevel ${sortByName ? 'name' : 'no'}',
    );
    return RequirementPage(
      items: _items,
      rows: [row],
      nextPageToken: null,
      colleges: const {'C1': 'College One', 'C2': 'College Two'},
    );
  }

  Completer<void>? gate;
  var failMark = false;

  @override
  Future<bool> setMark(String studentKey, String itemId, bool done) async {
    calls.add('setMark $studentKey $itemId $done');
    await gate?.future;
    if (failMark) throw Exception('offline');
    marks[itemId] = RequirementMark(done: done);
    return false;
  }

  var failTrack = false;

  @override
  Future<bool> setTransferee(String studentKey, bool value) async {
    calls.add('setTransferee $studentKey $value');
    await gate?.future;
    if (failTrack) throw Exception('offline');
    transferee = value;
    return false;
  }

  @override
  Future<bool> removeFile(String studentKey, String itemId) async {
    calls.add('removeFile $studentKey $itemId');
    marks[itemId] = RequirementMark(done: marks[itemId]?.done ?? false);
    return false;
  }

  @override
  Future<String> upload(
    String studentKey,
    String itemId,
    AdminImportFile file,
  ) async {
    calls.add('upload $studentKey $itemId ${file.name}');
    return file.name;
  }

  @override
  Future<RequirementSummary> summary() async => const RequirementSummary(
    activeStudents: 10,
    completeStudents: 4,
    colleges: [
      RequirementCollegeCount(college: 'College One', total: 6, complete: 3),
      RequirementCollegeCount(college: 'College Two', total: 4, complete: 1),
    ],
  );
}

Future<void> _pump(
  WidgetTester tester,
  _Repo repo, {
  bool superAdmin = false,
}) async {
  tester.view.physicalSize = const Size(1600, 2400);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    MaterialApp(
      home: Scaffold(
        body: StudentRequirementsPage(
          isSuperAdmin: superAdmin,
          repository: repo,
          pickFile: () async => AdminImportFile(
            name: 'form.pdf',
            bytes: Uint8List.fromList([1, 2, 3]),
          ),
          download: (_, _, _) {},
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

Future<void> _expand(WidgetTester tester) async {
  await tester.tap(find.text('Alpha, Ana'));
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('counselor sees both lists and the student, no completion', (
    tester,
  ) async {
    await _pump(tester, _Repo());
    expect(find.text('Regular students'), findsOneWidget);
    expect(find.text('Transferees'), findsOneWidget);
    expect(find.text('1. Form 138/137'), findsOneWidget);
    expect(find.text('1. Transcript'), findsOneWidget);
    expect(find.text('Alpha, Ana'), findsOneWidget);
    expect(find.text('Regular · 0/2'), findsOneWidget);
    expect(find.text('Completion'), findsNothing);
  });

  testWidgets('a regular student gets only the regular documents', (
    tester,
  ) async {
    final repo = _Repo();
    await _pump(tester, repo);
    await _expand(tester);
    expect(find.byKey(const Key('mark-S1-form-138')), findsOneWidget);
    expect(find.byKey(const Key('mark-S1-otr')), findsNothing);
    await tester.tap(find.byKey(const Key('mark-S1-good-moral')));
    await tester.pumpAndSettle();
    expect(repo.calls, contains('setMark S1 good-moral true'));
    expect(
      tester
          .widget<Checkbox>(find.byKey(const Key('mark-S1-good-moral')))
          .value,
      isTrue,
    );
    expect(find.text('Regular · 1/2'), findsOneWidget);
  });

  testWidgets('switching to Transferee swaps the list', (tester) async {
    final repo = _Repo();
    await _pump(tester, repo);
    await _expand(tester);
    await tester.tap(find.text('Transferee').last);
    await tester.pumpAndSettle();
    expect(repo.calls, contains('setTransferee S1 true'));
    expect(find.byKey(const Key('mark-S1-otr')), findsOneWidget);
    expect(find.byKey(const Key('mark-S1-form-138')), findsNothing);
  });

  testWidgets('the new list shows at once and reverts if the save fails', (
    tester,
  ) async {
    final repo = _Repo()
      ..gate = Completer<void>()
      ..failTrack = true;
    await _pump(tester, repo);
    await _expand(tester);
    await tester.tap(find.text('Transferee').last);
    await tester.pump();
    // Still saving, but the Transferee list is already showing.
    expect(find.byKey(const Key('mark-S1-otr')), findsOneWidget);
    expect(find.byKey(const Key('mark-S1-form-138')), findsNothing);
    repo.gate!.complete();
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('mark-S1-form-138')), findsOneWidget);
    expect(find.byKey(const Key('mark-S1-otr')), findsNothing);
  });

  testWidgets('the X removes an uploaded file after confirming', (
    tester,
  ) async {
    final repo = _Repo()
      ..marks['form-138'] = const RequirementMark(
        done: true,
        fileName: 'old.pdf',
      );
    await _pump(tester, repo);
    await _expand(tester);
    expect(find.text('old.pdf'), findsOneWidget);
    await tester.tap(find.byKey(const Key('remove-S1-form-138')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Remove'));
    await tester.pumpAndSettle();
    expect(repo.calls, contains('removeFile S1 form-138'));
    expect(find.text('old.pdf'), findsNothing);
    expect(find.byKey(const Key('remove-S1-form-138')), findsNothing);
    // The tick stays: removing a wrong file is not un-submitting.
    expect(
      tester.widget<Checkbox>(find.byKey(const Key('mark-S1-form-138'))).value,
      isTrue,
    );
  });

  testWidgets('upload marks the document done and shows the file name', (
    tester,
  ) async {
    final repo = _Repo();
    await _pump(tester, repo);
    await _expand(tester);
    await tester.tap(find.byKey(const Key('upload-S1-form-138')));
    await tester.pumpAndSettle();
    expect(repo.calls, contains('upload S1 form-138 form.pdf'));
    expect(find.text('form.pdf'), findsOneWidget);
  });

  testWidgets('super admin sees completion per college', (tester) async {
    await _pump(tester, _Repo(), superAdmin: true);
    expect(find.text('4 of 10 students completed (40%)'), findsOneWidget);
    expect(find.text('3/6'), findsOneWidget);
    expect(find.text('1/4'), findsOneWidget);
  });

  testWidgets('the appointment dialog is read-only', (tester) async {
    final repo = _Repo()..marks['form-138'] = const RequirementMark(done: true);
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => TextButton(
            onPressed: () => showStudentRequirementsDialog(
              context,
              userId: 'u1',
              studentName: 'Ana',
              repository: repo,
            ),
            child: const Text('open'),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    expect(repo.calls, contains('list u1'));
    expect(find.byKey(const Key('status-S1-form-138')), findsOneWidget);
    expect(find.byType(Checkbox), findsNothing);
    expect(find.byIcon(Icons.upload_file), findsNothing);
  });

  testWidgets('a tick shows at once and reverts if the save fails', (
    tester,
  ) async {
    final repo = _Repo()
      ..gate = Completer<void>()
      ..failMark = true;
    await _pump(tester, repo);
    await _expand(tester);
    Checkbox box() =>
        tester.widget<Checkbox>(find.byKey(const Key('mark-S1-good-moral')));
    await tester.tap(find.byKey(const Key('mark-S1-good-moral')));
    await tester.pump();
    expect(box().value, isTrue, reason: 'ticked before the server answers');
    expect(box().onChanged, isNotNull, reason: 'not greyed out while saving');
    repo.gate!.complete();
    await tester.pumpAndSettle();
    expect(box().value, isFalse);
    expect(
      find.text('Something went wrong. Please try again.'),
      findsOneWidget,
    );
  });

  testWidgets('college, year and A-Z filters reload the list', (tester) async {
    final repo = _Repo();
    await _pump(tester, repo);
    expect(repo.calls.last, 'list null null no');

    Future<void> pick(String key, String option) async {
      await tester.tap(find.byKey(Key(key)));
      await tester.pumpAndSettle();
      await tester.tap(find.text(option).last);
      await tester.pumpAndSettle();
    }

    await pick('filter-college', 'College Two');
    expect(repo.calls.last, 'list C2 null no');
    await pick('filter-year', '3rd Year');
    expect(repo.calls.last, 'list C2 3rd Year no');
    await pick('filter-sort', 'Name (A–Z)');
    expect(repo.calls.last, 'list C2 3rd Year name');
  });
}
