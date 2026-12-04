// ignore_for_file: prefer_initializing_formals
import 'dart:convert';
import 'dart:typed_data';

import 'package:cloud_functions/cloud_functions.dart';

import '../features/admin/services/admin_import_file_picker.dart';
import '../models/student_personal_info.dart';
import '../services/firebase/firebase_callable_router.dart';
import 'student_roster_repository.dart' show StudentRosterCallableInvoker;

class RequirementItem {
  const RequirementItem({
    required this.id,
    required this.label,
    required this.requiresFile,
    required this.active,
  });

  factory RequirementItem.fromJson(Map<String, Object?> json) =>
      RequirementItem(
        id: asText(json['id']),
        label: asText(json['label']),
        requiresFile: json['requiresFile'] == true,
        active: json['active'] != false,
      );

  /// An empty [id] asks the server to create the item.
  final String id;
  final String label;
  final bool requiresFile;
  final bool active;

  RequirementItem copyWith({bool? requiresFile, bool? active}) =>
      RequirementItem(
        id: id,
        label: label,
        requiresFile: requiresFile ?? this.requiresFile,
        active: active ?? this.active,
      );

  Map<String, Object?> toJson() => {
    if (id.isNotEmpty) 'id': id,
    'label': label,
    'requiresFile': requiresFile,
    'active': active,
  };
}

class RequirementMark {
  const RequirementMark({required this.done, this.fileName});

  final bool done;
  final String? fileName;
}

class RequirementRow {
  const RequirementRow({
    required this.studentKey,
    required this.studentNo,
    required this.name,
    required this.college,
    required this.marks,
    required this.complete,
  });

  final String studentKey;
  final String studentNo;
  final String name;
  final String college;
  final Map<String, RequirementMark> marks;
  final bool complete;
}

class RequirementPage {
  const RequirementPage({
    required this.items,
    required this.rows,
    required this.nextPageToken,
  });

  final List<RequirementItem> items;
  final List<RequirementRow> rows;
  final String? nextPageToken;
}

class RequirementCollegeCount {
  const RequirementCollegeCount({
    required this.college,
    required this.total,
    required this.complete,
  });

  final String college;
  final int total;
  final int complete;
}

class RequirementSummary {
  const RequirementSummary({
    required this.activeStudents,
    required this.completeStudents,
    required this.colleges,
  });

  final int activeStudents;
  final int completeStudents;
  final List<RequirementCollegeCount> colleges;
}

const _mimeByExtension = {
  'pdf': 'application/pdf',
  'jpg': 'image/jpeg',
  'jpeg': 'image/jpeg',
  'png': 'image/png',
};

/// Callables of functions/src/student_requirements.ts. The server enforces
/// roles and college scope.
class StudentRequirementsRepository {
  StudentRequirementsRepository({
    FirebaseFunctions? functions,
    StudentRosterCallableInvoker? invoker,
  }) : _functions = functions,
       _invoker = invoker;

  final FirebaseFunctions? _functions;
  final StudentRosterCallableInvoker? _invoker;

  Future<Map<String, Object?>> _call(
    String name, [
    Map<String, Object?> data = const {},
    HttpsCallableOptions? options,
  ]) async {
    final invoker = _invoker;
    if (invoker != null) return asStringMap(await invoker(name, data));
    final functions =
        _functions ?? FirebaseFunctions.instanceFor(region: 'us-central1');
    final result = await functions
        .routedCallable(name, options: options)
        .call<Object?>(data);
    return asStringMap(result.data);
  }

  static int _int(Object? value) => (value as num?)?.toInt() ?? 0;

  Future<RequirementPage> list({String search = '', String? pageToken}) async {
    final result = await _call('listStudentRequirements', {
      if (search.trim().isNotEmpty) 'search': search.trim(),
      'pageToken': ?pageToken,
    });
    return RequirementPage(
      items: [
        for (final i in asList(result['items']))
          RequirementItem.fromJson(asStringMap(i)),
      ],
      rows: [
        for (final raw in asList(result['rows']))
          () {
            final r = asStringMap(raw);
            return RequirementRow(
              studentKey: asText(r['studentKey']),
              studentNo: asText(r['studentNo']),
              name: asText(r['name']),
              college: asText(r['college']),
              marks: {
                for (final e in asStringMap(r['marks']).entries)
                  e.key: RequirementMark(
                    done: asStringMap(e.value)['done'] == true,
                    fileName: asStringMap(e.value)['fileName'] as String?,
                  ),
              },
              complete: r['complete'] == true,
            );
          }(),
      ],
      nextPageToken: result['nextPageToken'] as String?,
    );
  }

  /// Returns whether the student now has every active item done.
  Future<bool> setMark(String studentKey, String itemId, bool done) async {
    final result = await _call('setStudentRequirementMark', {
      'studentKey': studentKey,
      'itemId': itemId,
      'done': done,
    });
    return result['complete'] == true;
  }

  Future<String> upload(
    String studentKey,
    String itemId,
    AdminImportFile file,
  ) async {
    final result = await _call('uploadStudentRequirementFile', {
      'studentKey': studentKey,
      'itemId': itemId,
      'name': file.name,
      'contentType': _mimeByExtension[file.extension] ?? '',
      'dataBase64': base64Encode(file.bytes),
    });
    return asText(result['fileName']);
  }

  Future<({String fileName, String contentType, Uint8List bytes})> download(
    String studentKey,
    String itemId,
  ) async {
    final result = await _call('downloadStudentRequirementFile', {
      'studentKey': studentKey,
      'itemId': itemId,
    });
    return (
      fileName: asText(result['fileName']),
      contentType: asText(result['contentType']),
      bytes: base64Decode(asText(result['dataBase64'])),
    );
  }

  Future<List<RequirementItem>> saveItems(List<RequirementItem> items) async {
    // Saving recomputes every student's completion on the server.
    final result = await _call(
      'saveStudentRequirementItems',
      {
        'items': [for (final i in items) i.toJson()],
      },
      HttpsCallableOptions(timeout: const Duration(minutes: 9)),
    );
    return [
      for (final i in asList(result['items']))
        RequirementItem.fromJson(asStringMap(i)),
    ];
  }

  Future<RequirementSummary> summary() async {
    final result = await _call('getStudentRequirementSummary');
    return RequirementSummary(
      activeStudents: _int(result['activeStudents']),
      completeStudents: _int(result['completeStudents']),
      colleges: [
        for (final raw in asList(result['colleges']))
          RequirementCollegeCount(
            college: asText(asStringMap(raw)['college']),
            total: _int(asStringMap(raw)['total']),
            complete: _int(asStringMap(raw)['complete']),
          ),
      ],
    );
  }
}
