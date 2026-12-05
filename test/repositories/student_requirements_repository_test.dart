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
        {'id': 'form', 'label': 'Form', 'requiresFile': true, 'active': true},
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
        },
      ],
      'nextPageToken': 'S1',
    };
    final page = await build().list(search: ' 2021-1 ', pageToken: 'S0');
    expect(sent.single.$1, 'listStudentRequirements');
    expect(sent.single.$2, {'search': '2021-1', 'pageToken': 'S0'});
    expect(page.items.single.requiresFile, isTrue);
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

  test('saveItems omits the id of a new item', () async {
    respond = (_) => {'items': <Object?>[]};
    await build().saveItems(const [
      RequirementItem(id: '', label: 'Photo', requiresFile: true, active: true),
    ]);
    expect(sent.single.$2['items'], [
      {'label': 'Photo', 'requiresFile': true, 'active': true},
    ]);
  });
}
