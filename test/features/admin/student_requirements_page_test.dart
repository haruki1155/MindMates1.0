import 'dart:typed_data';

import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mind_mates/features/admin/screens/student_requirements_page.dart';
import 'package:mind_mates/features/admin/services/admin_import_file_picker.dart';
import 'package:mind_mates/repositories/student_requirements_repository.dart';

class _Repo extends StudentRequirementsRepository {
  _Repo() : super(invoker: (_, _) async => null);

  List<RequirementItem> items = const [
    RequirementItem(
      id: 'form',
      label: 'Inventory Form',
      requiresFile: true,
      active: true,
    ),
    RequirementItem(
      id: 'consent',
      label: 'Consent Form',
      requiresFile: false,
      active: true,
    ),
  ];
  final marks = <String, Map<String, RequirementMark>>{'S1': {}};
  final calls = <String>[];
  List<RequirementItem>? savedItems;

  @override
  Future<RequirementPage> list({String search = '', String? pageToken}) async {
    calls.add('list');
    return RequirementPage(
      items: items.where((i) => i.active).toList(),
      rows: [
        RequirementRow(
          studentKey: 'S1',
          studentNo: '2021-001',
          name: 'Alpha, Ana',
          college: 'College One',
          marks: Map.of(marks['S1']!),
          complete: false,
        ),
      ],
      nextPageToken: null,
    );
  }

  @override
  Future<bool> setMark(String studentKey, String itemId, bool done) async {
    calls.add('setMark $studentKey $itemId $done');
    marks[studentKey]![itemId] = RequirementMark(done: done);
    return false;
  }

  @override
  Future<String> upload(
    String studentKey,
    String itemId,
    AdminImportFile file,
  ) async {
    calls.add('upload $studentKey $itemId ${file.name}');
    marks[studentKey]![itemId] = RequirementMark(
      done: true,
      fileName: file.name,
    );
    return file.name;
  }

  @override
  Future<List<RequirementItem>> saveItems(List<RequirementItem> next) async {
    savedItems = next;
    items = next;
    return next;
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

void main() {
  testWidgets('counselor sees the checklist but no item editor or graph', (
    tester,
  ) async {
    await _pump(tester, _Repo());
    expect(find.text('Alpha, Ana'), findsOneWidget);
    expect(find.text('Inventory Form'), findsOneWidget);
    expect(find.text('Consent Form'), findsOneWidget);
    expect(find.text('Requirement items'), findsNothing);
    expect(find.byType(BarChart), findsNothing);
  });

  testWidgets('ticking a checkbox calls setMark and updates the row', (
    tester,
  ) async {
    final repo = _Repo();
    await _pump(tester, repo);
    await tester.tap(find.byKey(const Key('mark-S1-consent')));
    await tester.pumpAndSettle();
    expect(repo.calls, contains('setMark S1 consent true'));
    final box = tester.widget<Checkbox>(
      find.byKey(const Key('mark-S1-consent')),
    );
    expect(box.value, isTrue);
  });

  testWidgets('a file item cannot be ticked until a file is uploaded', (
    tester,
  ) async {
    await _pump(tester, _Repo());
    Checkbox box() =>
        tester.widget<Checkbox>(find.byKey(const Key('mark-S1-form')));
    expect(box().onChanged, isNull);
    await tester.tap(find.byKey(const Key('upload-S1-form')));
    await tester.pumpAndSettle();
    expect(box().onChanged, isNotNull);
  });

  testWidgets('a file item uploads and then shows the file name', (
    tester,
  ) async {
    final repo = _Repo();
    await _pump(tester, repo);
    expect(find.byKey(const Key('upload-S1-consent')), findsNothing);
    await tester.tap(find.byKey(const Key('upload-S1-form')));
    await tester.pumpAndSettle();
    expect(repo.calls, contains('upload S1 form form.pdf'));
    expect(find.text('form.pdf'), findsOneWidget);
  });

  testWidgets('super admin sees the item editor and a per-college bar chart', (
    tester,
  ) async {
    await _pump(tester, _Repo(), superAdmin: true);
    expect(find.text('Requirement items'), findsOneWidget);
    expect(find.text('4 of 10 students completed (40%)'), findsOneWidget);
    final chart = tester.widget<BarChart>(find.byType(BarChart));
    expect(chart.data.barGroups.length, 2);
  });

  testWidgets('archiving an item asks first and saves it as inactive', (
    tester,
  ) async {
    final repo = _Repo();
    await _pump(tester, repo, superAdmin: true);
    await tester.tap(find.byKey(const Key('archive-consent')));
    await tester.pumpAndSettle();
    expect(repo.savedItems, isNull, reason: 'nothing saved before confirming');
    await tester.tap(find.widgetWithText(FilledButton, 'Archive'));
    await tester.pumpAndSettle();
    expect(
      repo.savedItems!.firstWhere((i) => i.id == 'consent').active,
      isFalse,
    );
    expect(find.byKey(const Key('mark-S1-consent')), findsNothing);
  });

  testWidgets('adding an item saves it with an empty id', (tester) async {
    final repo = _Repo();
    await _pump(tester, repo, superAdmin: true);
    await tester.enterText(find.byKey(const Key('new-item-label')), 'Photo');
    await tester.tap(find.widgetWithText(FilledButton, 'Add item'));
    await tester.pumpAndSettle();
    final added = repo.savedItems!.last;
    expect(added.label, 'Photo');
    expect(added.id, isEmpty);
    expect(added.active, isTrue);
  });
}
