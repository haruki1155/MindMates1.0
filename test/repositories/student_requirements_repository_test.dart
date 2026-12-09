import 'package:flutter_test/flutter_test.dart';
import 'package:mind_mates/features/admin/services/admin_import_file_picker.dart';
import 'package:mind_mates/repositories/student_requirements_repository.dart';
import 'dart:typed_data';

void main() {
  late List<(String, Map<String, Object?>)> sent;
  late Object? Function(String name) respond;
  StudentRequirementsRepository build() => StudentRequirementsRepository(
    invoker: (name, data) async {
      sent.add((name, data));
      return respond(name);
    },
  );
  setUp(() => sent = []);

  test('list maps items, rows and marks', () async {
    respond = (_) => {
      'items': [
        {'id': 'form', 'label': 'Form', 'regular': true, 'transferee': false},
      ],
      'rows': [
        {
          'studentKey': 'S1',
          'studentNo': '2021-1',
          'name': 'Alpha, Ana',
          'college': 'C1',
          'marks': {
            'form': {'done': true, 'fileName': 'f.pdf'},
          },
          'complete': true,
          'transferee': true,
        },
      ],
      'nextPageToken': 'S1',
      'colleges': [
        {'collegeId': 'C1', 'college': 'College One'},
      ],
    };
    final page = await build().list(
      search: ' 2021-1 ',
      pageToken: 'S0',
      collegeId: 'C1',
      yearLevel: '2nd Year',
      sortByName: true,
    );
    expect(sent.single.$1, 'listStudentRequirements');
    expect(sent.single.$2, {
      'search': '2021-1',
      'pageToken': 'S0',
      'collegeId': 'C1',
      'yearLevel': '2nd Year',
      'sort': 'name',
    });
    expect(page.colleges, {'C1': 'College One'});
    expect(page.items.single.regular, isTrue);
    expect(page.items.single.transferee, isFalse);
    expect(page.rows.single.transferee, isTrue);
    expect(page.rows.single.itemsOf(page.items), isEmpty);
    expect(page.rows.single.marks['form']!.fileName, 'f.pdf');
    expect(page.rows.single.complete, isTrue);
    expect(page.nextPageToken, 'S1');
  });

  test('upload sends the mime type of the file extension as base64', () async {
    respond = (_) => {'fileName': 'scan.png'};
    final name = await build().upload(
      'S1',
      'form',
      AdminImportFile(name: 'scan.png', bytes: Uint8List.fromList([1, 2, 3])),
    );
    expect(name, 'scan.png');
    expect(sent.single.$2['contentType'], 'image/png');
    expect(sent.single.$2['dataBase64'], 'AQID');
  });

  test('list by userId and setTransferee send the right callables', () async {
    respond = (name) =>
        name == 'setStudentRequirementTrack' ? {'complete': true} : {};
    await build().list(userId: 'u1');
    expect(await build().setTransferee('S1', true), isTrue);
    expect(sent[0].$2, {'userId': 'u1'});
    expect(sent[1].$1, 'setStudentRequirementTrack');
    expect(sent[1].$2, {'studentKey': 'S1', 'transferee': true});
  });

  test('removeFile sends the student and item', () async {
    respond = (name) => {'complete': false};
    expect(await build().removeFile('S1', 'form-138'), isFalse);
    expect(sent.single.$1, 'removeStudentRequirementFile');
    expect(sent.single.$2, {'studentKey': 'S1', 'itemId': 'form-138'});
  });
}
