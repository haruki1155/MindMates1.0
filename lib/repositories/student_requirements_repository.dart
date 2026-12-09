// ignore_for_file: prefer_initializing_formals
import 'dart:convert';
import 'dart:typed_data';

import 'package:cloud_functions/cloud_functions.dart';

import '../features/admin/services/admin_import_file_picker.dart';
import '../models/student_personal_info.dart';
import '../services/firebase/firebase_callable_router.dart';
import 'student_roster_repository.dart' show StudentRosterCallableInvoker;

/// One document of the fixed lists; [regular] and [transferee] say which
/// list it is on.
class RequirementItem {
  const RequirementItem({
    required this.id,
    required this.label,
    this.regular = true,
    this.transferee = true,
  });

  factory RequirementItem.fromJson(Map<String, Object?> json) =>
      RequirementItem(
        id: asText(json['id']),
        label: asText(json['label']),
        regular: json['regular'] == true,
        transferee: json['transferee'] == true,
      );

  final String id;
  final String label;
  final bool regular;
  final bool transferee;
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
    this.transferee = false,
  });

  final String studentKey;
  final String studentNo;
  final String name;
  final String college;
  final Map<String, RequirementMark> marks;
  final bool complete;
  final bool transferee;

  /// The documents of this student's list, in display order.
  List<RequirementItem> itemsOf(List<RequirementItem> all) => [
    for (final i in all)
      if (transferee ? i.transferee : i.regular) i,
  ];
}

class RequirementPage {
  const RequirementPage({
    required this.items,
    required this.rows,
    required this.nextPageToken,
    this.colleges,
  });

  final List<RequirementItem> items;
  final List<RequirementRow> rows;
  final String? nextPageToken;

  /// College filter choices (collegeId -> name); sent with the first page only.
  final Map<String, String>? colleges;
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

  /// [userId] finds the roster row linked to an app account.
  Future<RequirementPage> list({
    String search = '',
    String? pageToken,
    String? userId,
    String? collegeId,
    String? yearLevel,
    bool sortByName = false,
  }) async {
    final result = await _call('listStudentRequirements', {
      if (search.trim().isNotEmpty) 'search': search.trim(),
      'userId': ?userId,
      'pageToken': ?pageToken,
      'collegeId': ?collegeId,
      'yearLevel': ?yearLevel,
      if (sortByName) 'sort': 'name',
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
              transferee: r['transferee'] == true,
            );
          }(),
      ],
      nextPageToken: result['nextPageToken'] as String?,
      colleges: result['colleges'] == null
          ? null
          : {
              for (final raw in asList(result['colleges']))
                asText(asStringMap(raw)['collegeId']): asText(
                  asStringMap(raw)['college'],
                ),
            },
    );
  }

  /// Returns whether the student now has every document of their list.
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

  /// Clears the item's file reference; the stored file is kept for audit.
  /// Returns whether the student has every document of their list.
  Future<bool> removeFile(String studentKey, String itemId) async {
    final result = await _call('removeStudentRequirementFile', {
      'studentKey': studentKey,
      'itemId': itemId,
    });
    return result['complete'] == true;
  }

  /// Returns whether the student now has every document of the new list.
  Future<bool> setTransferee(String studentKey, bool transferee) async {
    final result = await _call('setStudentRequirementTrack', {
      'studentKey': studentKey,
      'transferee': transferee,
    });
    return result['complete'] == true;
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
