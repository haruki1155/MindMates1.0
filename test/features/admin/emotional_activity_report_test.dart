import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mind_mates/features/admin/domain/report_generation_models.dart';
import 'package:mind_mates/features/admin/screens/report_generation_page.dart';
import 'package:mind_mates/features/admin/theme/admin_theme.dart';
import 'package:mind_mates/features/admin/widgets/emotional_activity_report_view.dart';
import 'package:mind_mates/models/profile_roles.dart';
import 'package:mind_mates/repositories/admin_portal_repository.dart';
import 'package:mind_mates/services/admin_report_pdf_service.dart';

String _extractPdfText(Uint8List bytes) {
  final raw = latin1.decode(bytes);
  final matches = RegExp(r'stream\n([\s\S]*?)\nendstream').allMatches(raw);
  final streamText = StringBuffer();
  for (final m in matches) {
    final chunk = latin1.encode(m.group(1)!);
    try {
      streamText.writeln(latin1.decode(zlib.decode(chunk)));
    } catch (_) {
      streamText.writeln(m.group(1)!);
    }
  }
  final tokens = RegExp(r'\[\(((?:\\.|[^\\)])*)\)\]TJ')
      .allMatches(streamText.toString())
      .map(
        (m) => m
            .group(1)!
            .replaceAll(r'\(', '(')
            .replaceAll(r'\)', ')')
            .replaceAll(r'\\', r'\'),
      );
  return tokens.join(' ');
}

class _EmotionalReportFakeRepository extends AdminPortalRepository {
  _EmotionalReportFakeRepository({
    this.role = AccessRole.admin,
    this.status = 'ready',
    this.smallSample = false,
  });

  final AccessRole role;
  String status;
  bool smallSample;
  final calls = <Map<String, Object?>>[];
  final aiBriefCalls = <Map<String, Object?>>[];
  final savedCampusTags = <Map<String, Object?>>[];

  @override
  Future<EmotionalActivityAiBrief> generateEmotionalActivityAiBrief({
    String userCategory = 'all',
    String appointmentDepartment = 'all',
    String program = 'all',
    String? schoolYear,
    String? periodLabel,
    DateTime? startDate,
    DateTime? endDate,
    String emotionalSource = 'all',
    bool forceRefresh = false,
  }) async {
    aiBriefCalls.add({
      'schoolYear': schoolYear,
      'department': appointmentDepartment,
      'forceRefresh': forceRefresh,
    });
    return EmotionalActivityAiBrief.fromJson({
      'headline': 'Elevated stress logged during Nov 23-28 (Mon-Sat).',
      'executiveSummary':
          '1 student logged 4 negative days out of 6 active users in scope.',
      'keyPatterns': ['Stressed is the top negative mood (35% of check-ins).'],
      'memoryComparison':
          'Campus Memory shows negative check-ins rose compared to Nov 16-21.',
      'recommendedActions': [
        'Prioritize a supportive check-in for the 1 Elevated student.',
      ],
      'confidenceNote': 'Small group of 6 active users.',
      'disclaimer': 'Anonymized aggregate summary only (RA 10173).',
      'provider': 'gemini',
      'model': 'gemini-3.8-flash',
      'generatedAt': '2026-11-29T14:00:00Z',
      'cached': false,
      'scopeKey': 'institution_all',
      'scopeLabel': 'All colleges & departments',
      'memorySnapshotsUsed': 1,
      'memorySnapshots': [
        {
          'snapshotId': '2026_2027__institution_all__2026_11_23',
          'schoolYear': '2026-2027',
          'scopeKey': 'institution_all',
          'scopeLabel': 'All colleges & departments',
          'weekKey': '2026-11-23',
          'weekLabel': 'Nov 23-28, 2026 (Mon-Sat)',
          'totalRecords': 28,
          'uniqueParticipants': 6,
          'averageMoodLevel': 3.2,
          'negativeShare': 42.0,
          'dominantMoodLabel': 'Stressed',
          'elevatedStudentCount': 1,
          'watchStudentCount': 1,
          'singleDayNegativeCount': 1,
          'peakStrainDay': 'Mon',
          'contextTags': savedCampusTags.isEmpty
              ? const <String>[]
              : savedCampusTags.last['contextTags'],
          'contextNote': savedCampusTags.isEmpty
              ? ''
              : savedCampusTags.last['contextNote'],
          'updatedAt': '2026-11-29T14:00:00Z',
          'updatedByRole': 'admin',
        },
      ],
    });
  }

  @override
  Future<CampusEmotionalSnapshot> saveEmotionalCampusContext({
    required String schoolYear,
    required String weekKey,
    required String weekLabel,
    String appointmentDepartment = 'all',
    String collegeLabel = 'All colleges & departments',
    required List<String> contextTags,
    String contextNote = '',
  }) async {
    savedCampusTags.add({
      'weekKey': weekKey,
      'contextTags': contextTags,
      'contextNote': contextNote,
    });
    return CampusEmotionalSnapshot.fromJson({
      'snapshotId': '2026_2027__institution_all__2026_11_23',
      'schoolYear': schoolYear,
      'scopeKey': 'institution_all',
      'scopeLabel': collegeLabel,
      'weekKey': weekKey,
      'weekLabel': weekLabel,
      'totalRecords': 28,
      'uniqueParticipants': 6,
      'averageMoodLevel': 3.2,
      'negativeShare': 42.0,
      'dominantMoodLabel': 'Stressed',
      'elevatedStudentCount': 1,
      'watchStudentCount': 1,
      'singleDayNegativeCount': 1,
      'peakStrainDay': 'Mon',
      'contextTags': contextTags,
      'contextNote': contextNote,
      'updatedAt': '2026-11-29T14:05:00Z',
      'updatedByRole': 'admin',
    });
  }

  @override
  AccessRole get currentAccessRole => role;

  @override
  bool get isSuperAdmin => role == AccessRole.admin;

  @override
  Future<AdminReportAnalytics> fetchEmotionalReportAnalytics({
    String userCategory = 'all',
    String appointmentDepartment = 'all',
    String? schoolYear,
    DateTime? startDate,
    DateTime? endDate,
    String emotionalSource = 'all',
  }) async => _buildReport(
    userCategory: userCategory,
    appointmentDepartment: appointmentDepartment,
    schoolYear: schoolYear,
    startDate: startDate,
    endDate: endDate,
    emotionalSource: emotionalSource,
  );

  @override
  Future<AdminReportAnalytics> fetchReportAnalytics({
    String userCategory = 'all',
    String appointmentDepartment = 'all',
    String? schoolYear,
    DateTime? startDate,
    DateTime? endDate,
  }) async => _buildReport(
    userCategory: userCategory,
    appointmentDepartment: appointmentDepartment,
    schoolYear: schoolYear,
    startDate: startDate,
    endDate: endDate,
    emotionalSource: 'all',
  );

  AdminReportAnalytics _buildReport({
    required String userCategory,
    required String appointmentDepartment,
    String? schoolYear,
    DateTime? startDate,
    DateTime? endDate,
    required String emotionalSource,
  }) {
    calls.add({
      'userCategory': userCategory,
      'appointmentDepartment': appointmentDepartment,
      'schoolYear': schoolYear ?? '2026-2027',
      'startDate': startDate?.toIso8601String(),
      'endDate': endDate?.toIso8601String(),
      'emotionalSource': emotionalSource,
    });
    final isReady = status == 'ready';
    final participantCount = smallSample ? 6 : 14;
    return AdminReportAnalytics.fromJson({
      'generatedAt': '2026-11-28T00:00:00Z',
      'population': {
        'schoolYear': schoolYear ?? '2026-2027',
        'configured': true,
        'status': schoolYear == '2025-2026' ? 'closed' : 'current',
        'departments': ['College of Nursing', 'College of Engineering'],
        'populations': {
          'College of Nursing': 100,
          'College of Engineering': 100,
        },
        'totalPopulation': 200,
        'years': [
          {
            'schoolYear': '2026-2027',
            'startDate': '2026-06-01',
            'endDate': '2027-05-31',
            'status': 'current',
          },
          {
            'schoolYear': '2025-2026',
            'startDate': '2025-06-01',
            'endDate': '2026-05-31',
            'status': 'closed',
          },
        ],
      },
      'users': {
        'scopeKey': userCategory,
        'scopeLabel': userCategory == 'student'
            ? 'Students'
            : 'Whole app-user population',
        'overallActivePercentage': 55.0,
        'categoryOptions': [
          {'key': 'student', 'label': 'Students'},
          {'key': 'teaching', 'label': 'Teaching personnel'},
        ],
        'categories': [
          {
            'key': 'student',
            'label': 'Students',
            'populationPercentage': 80,
            'activePercentage': 60,
          },
        ],
      },
      'appointments': {
        'totalAppointments': 12,
        'uniqueStudentsServed': 10,
        'departmentOptions': [
          {'key': 'college of nursing', 'label': 'College of Nursing'},
        ],
      },
      'emotionalActivity': {
        'status': status,
        'suppressed': status == 'suppressed',
        'suppressionThreshold': 10,
        'suppressionReason': status == 'suppressed'
            ? 'Restricted by an active privacy rule.'
            : null,
        'sourceScopeKey': emotionalSource,
        'sourceScopeLabel': emotionalSource == 'mood'
            ? 'Mood check-ins only'
            : emotionalSource == 'assessment'
            ? 'Well-being assessments only'
            : 'Mood check-ins & assessments',
        'schoolYear': schoolYear ?? '2026-2027',
        'dateRangeLabel': 'Academic year ${schoolYear ?? '2026-2027'}',
        'participationRate': isReady ? 7.0 : null,
        'appUserCohortShare': isReady ? 30.0 : null,
        'dominantValenceLabel': isReady
            ? 'Positive (Great, Excited, Okay)'
            : null,
        'dominantMoodLabel': isReady ? 'Great' : null,
        'dominantMoodShare': isReady ? 45.0 : null,
        'hasMixedCategories': isReady,
        'moodCheckInShare': isReady && emotionalSource == 'all' ? 80.0 : null,
        'assessmentShare': isReady && emotionalSource == 'all' ? 20.0 : null,
        'dataSummary': isReady
            ? {
                'payloadVersion': 2,
                'lastRecordAt': '2026-11-29T06:30:00Z',
                'uniqueParticipants': participantCount,
                'scopedUsersCount': 40,
                'configuredPopulation': 200,
                'totalRecords': 50,
                'moodCheckInCount': 40,
                'moodParticipantCount': participantCount,
                'assessmentCount': 10,
                'assessmentParticipantCount': 5,
                'sundayExcludedCount': 3,
                'isSmallSample': smallSample,
                'smallSampleThreshold': 10,
                'dataSources': [
                  {
                    'key': 'mood',
                    'label': 'Mobile App Mood Check-ins',
                    'description': 'Daily Log your Mood entries.',
                    'recordCount': 40,
                    'userCount': participantCount,
                  },
                  {
                    'key': 'assessment',
                    'label': 'Well-being Assessments',
                    'description': 'Verified assessments.',
                    'recordCount': 10,
                    'userCount': 5,
                  },
                ],
              }
            : null,
        'elevatedUsersSummary': isReady
            ? {
                'activeWeekKey': '2026-11-23',
                'activeWeekLabel': 'Nov 23-28, 2026 (Mon-Sat)',
                'elevatedStudentCount': 1,
                'watchStudentCount': 1,
                'singleDayNegativeCount': 1,
                'totalNegativeLogStudents': 3,
                'periodUniqueElevatedStudents': 1,
                'periodUniqueNegativeStudents': 3,
              }
            : null,
        'defaultStudentLogWeekKey': isReady ? '2026-11-23' : null,
        'weeklyStudentLogs': isReady && emotionalSource != 'assessment'
            ? [
                {
                  'weekKey': '2026-11-23',
                  'weekLabel': 'Nov 23-28, 2026 (Mon-Sat)',
                  'elevatedCount': 1,
                  'watchCount': 1,
                  'loggedCount': 1,
                  'totalStudents': 3,
                  'students': [
                    {
                      'userId': 'stu-ana',
                      'displayName': 'Ana Reyes',
                      'studentNumber': '20260001',
                      'college': 'College of Nursing',
                      'program': 'BS Nursing',
                      'yearLevel': '2nd Year',
                      'populationRole': 'student',
                      'weekKey': '2026-11-23',
                      'weekLabel': 'Nov 23-28, 2026 (Mon-Sat)',
                      'elevationTier': 'elevated',
                      'negativeDaysCount': 4,
                      'loggedDaysCount': 5,
                      'negativeCheckInCount': 5,
                      'totalCheckInCount': 6,
                      'negativeShare': 83.3,
                      'dominantNegativeMoodKey': 'stressed',
                      'dominantNegativeMoodLabel': 'Stressed',
                      'negativeMoodCounts': {
                        'stressed': 3,
                        'sad': 1,
                        'angry': 1,
                      },
                      'averageMoodLevel': 2.0,
                      'hasStrainedAssessment': true,
                      'latestAssessmentBandLabel': 'Support May Help',
                      'lastNegativeAt': '2026-11-28T06:00:00Z',
                      'dailyStrip': [
                        {
                          'dayKey': 'mon',
                          'dayLabel': 'Mon',
                          'dateKey': '2026-11-23',
                          'hasLog': true,
                          'hasNegative': true,
                          'dominantMoodKey': 'stressed',
                          'dominantMoodLabel': 'Stressed',
                          'checkInCount': 2,
                          'negativeCount': 2,
                        },
                        {
                          'dayKey': 'tue',
                          'dayLabel': 'Tue',
                          'dateKey': '2026-11-24',
                          'hasLog': true,
                          'hasNegative': false,
                          'dominantMoodKey': 'tired',
                          'dominantMoodLabel': 'Tired',
                          'checkInCount': 1,
                          'negativeCount': 0,
                        },
                        {
                          'dayKey': 'wed',
                          'dayLabel': 'Wed',
                          'dateKey': '2026-11-25',
                          'hasLog': true,
                          'hasNegative': true,
                          'dominantMoodKey': 'sad',
                          'dominantMoodLabel': 'Sad',
                          'checkInCount': 1,
                          'negativeCount': 1,
                        },
                        {
                          'dayKey': 'thu',
                          'dayLabel': 'Thu',
                          'dateKey': '2026-11-26',
                          'hasLog': true,
                          'hasNegative': true,
                          'dominantMoodKey': 'stressed',
                          'dominantMoodLabel': 'Stressed',
                          'checkInCount': 1,
                          'negativeCount': 1,
                        },
                        {
                          'dayKey': 'fri',
                          'dayLabel': 'Fri',
                          'dateKey': '2026-11-27',
                          'hasLog': false,
                          'hasNegative': false,
                          'dominantMoodKey': null,
                          'dominantMoodLabel': null,
                          'checkInCount': 0,
                          'negativeCount': 0,
                        },
                        {
                          'dayKey': 'sat',
                          'dayLabel': 'Sat',
                          'dateKey': '2026-11-28',
                          'hasLog': true,
                          'hasNegative': true,
                          'dominantMoodKey': 'angry',
                          'dominantMoodLabel': 'Angry',
                          'checkInCount': 1,
                          'negativeCount': 1,
                        },
                      ],
                    },
                    {
                      'userId': 'stu-ben',
                      'displayName': 'Ben Cruz',
                      'studentNumber': '20260002',
                      'college': 'College of Engineering',
                      'program': 'BS Civil Engineering',
                      'yearLevel': '3rd Year',
                      'populationRole': 'student',
                      'weekKey': '2026-11-23',
                      'weekLabel': 'Nov 23-28, 2026 (Mon-Sat)',
                      'elevationTier': 'watch',
                      'negativeDaysCount': 2,
                      'loggedDaysCount': 3,
                      'negativeCheckInCount': 2,
                      'totalCheckInCount': 3,
                      'negativeShare': 66.7,
                      'dominantNegativeMoodKey': 'stressed',
                      'dominantNegativeMoodLabel': 'Stressed',
                      'negativeMoodCounts': {
                        'stressed': 2,
                        'sad': 0,
                        'angry': 0,
                      },
                      'averageMoodLevel': 2.7,
                      'hasStrainedAssessment': false,
                      'latestAssessmentBandLabel': null,
                      'lastNegativeAt': '2026-11-26T06:00:00Z',
                      'dailyStrip': [
                        {
                          'dayKey': 'mon',
                          'dayLabel': 'Mon',
                          'dateKey': '2026-11-23',
                          'hasLog': true,
                          'hasNegative': true,
                          'dominantMoodKey': 'stressed',
                          'dominantMoodLabel': 'Stressed',
                          'checkInCount': 1,
                          'negativeCount': 1,
                        },
                        {
                          'dayKey': 'tue',
                          'dayLabel': 'Tue',
                          'dateKey': '2026-11-24',
                          'hasLog': false,
                          'hasNegative': false,
                          'dominantMoodKey': null,
                          'dominantMoodLabel': null,
                          'checkInCount': 0,
                          'negativeCount': 0,
                        },
                        {
                          'dayKey': 'wed',
                          'dayLabel': 'Wed',
                          'dateKey': '2026-11-25',
                          'hasLog': true,
                          'hasNegative': false,
                          'dominantMoodKey': 'great',
                          'dominantMoodLabel': 'Great',
                          'checkInCount': 1,
                          'negativeCount': 0,
                        },
                        {
                          'dayKey': 'thu',
                          'dayLabel': 'Thu',
                          'dateKey': '2026-11-26',
                          'hasLog': true,
                          'hasNegative': true,
                          'dominantMoodKey': 'stressed',
                          'dominantMoodLabel': 'Stressed',
                          'checkInCount': 1,
                          'negativeCount': 1,
                        },
                        {
                          'dayKey': 'fri',
                          'dayLabel': 'Fri',
                          'dateKey': '2026-11-27',
                          'hasLog': false,
                          'hasNegative': false,
                          'dominantMoodKey': null,
                          'dominantMoodLabel': null,
                          'checkInCount': 0,
                          'negativeCount': 0,
                        },
                        {
                          'dayKey': 'sat',
                          'dayLabel': 'Sat',
                          'dateKey': '2026-11-28',
                          'hasLog': false,
                          'hasNegative': false,
                          'dominantMoodKey': null,
                          'dominantMoodLabel': null,
                          'checkInCount': 0,
                          'negativeCount': 0,
                        },
                      ],
                    },
                    {
                      'userId': 'stu-eva',
                      'displayName': 'Eva Tan',
                      'studentNumber': '20260003',
                      'college': 'College of Nursing',
                      'program': 'BS Nursing',
                      'yearLevel': '1st Year',
                      'populationRole': 'student',
                      'weekKey': '2026-11-23',
                      'weekLabel': 'Nov 23-28, 2026 (Mon-Sat)',
                      'elevationTier': 'logged',
                      'negativeDaysCount': 1,
                      'loggedDaysCount': 2,
                      'negativeCheckInCount': 1,
                      'totalCheckInCount': 2,
                      'negativeShare': 50.0,
                      'dominantNegativeMoodKey': 'sad',
                      'dominantNegativeMoodLabel': 'Sad',
                      'negativeMoodCounts': {
                        'stressed': 0,
                        'sad': 1,
                        'angry': 0,
                      },
                      'averageMoodLevel': 3.0,
                      'hasStrainedAssessment': false,
                      'latestAssessmentBandLabel': null,
                      'lastNegativeAt': '2026-11-27T06:00:00Z',
                      'dailyStrip': [
                        {
                          'dayKey': 'mon',
                          'dayLabel': 'Mon',
                          'dateKey': '2026-11-23',
                          'hasLog': false,
                          'hasNegative': false,
                          'dominantMoodKey': null,
                          'dominantMoodLabel': null,
                          'checkInCount': 0,
                          'negativeCount': 0,
                        },
                        {
                          'dayKey': 'tue',
                          'dayLabel': 'Tue',
                          'dateKey': '2026-11-24',
                          'hasLog': false,
                          'hasNegative': false,
                          'dominantMoodKey': null,
                          'dominantMoodLabel': null,
                          'checkInCount': 0,
                          'negativeCount': 0,
                        },
                        {
                          'dayKey': 'wed',
                          'dayLabel': 'Wed',
                          'dateKey': '2026-11-25',
                          'hasLog': false,
                          'hasNegative': false,
                          'dominantMoodKey': null,
                          'dominantMoodLabel': null,
                          'checkInCount': 0,
                          'negativeCount': 0,
                        },
                        {
                          'dayKey': 'thu',
                          'dayLabel': 'Thu',
                          'dateKey': '2026-11-26',
                          'hasLog': false,
                          'hasNegative': false,
                          'dominantMoodKey': null,
                          'dominantMoodLabel': null,
                          'checkInCount': 0,
                          'negativeCount': 0,
                        },
                        {
                          'dayKey': 'fri',
                          'dayLabel': 'Fri',
                          'dateKey': '2026-11-27',
                          'hasLog': true,
                          'hasNegative': true,
                          'dominantMoodKey': 'sad',
                          'dominantMoodLabel': 'Sad',
                          'checkInCount': 1,
                          'negativeCount': 1,
                        },
                        {
                          'dayKey': 'sat',
                          'dayLabel': 'Sat',
                          'dateKey': '2026-11-28',
                          'hasLog': false,
                          'hasNegative': false,
                          'dominantMoodKey': null,
                          'dominantMoodLabel': null,
                          'checkInCount': 0,
                          'negativeCount': 0,
                        },
                      ],
                    },
                  ],
                },
                {
                  'weekKey': '2026-11-16',
                  'weekLabel': 'Nov 16-21, 2026 (Mon-Sat)',
                  'elevatedCount': 0,
                  'watchCount': 1,
                  'loggedCount': 0,
                  'totalStudents': 1,
                  'students': [
                    {
                      'userId': 'stu-ben',
                      'displayName': 'Ben Cruz',
                      'studentNumber': '20260002',
                      'college': 'College of Engineering',
                      'program': 'BS Civil Engineering',
                      'yearLevel': '3rd Year',
                      'populationRole': 'student',
                      'weekKey': '2026-11-16',
                      'weekLabel': 'Nov 16-21, 2026 (Mon-Sat)',
                      'elevationTier': 'watch',
                      'negativeDaysCount': 2,
                      'loggedDaysCount': 2,
                      'negativeCheckInCount': 2,
                      'totalCheckInCount': 2,
                      'negativeShare': 100.0,
                      'dominantNegativeMoodKey': 'stressed',
                      'dominantNegativeMoodLabel': 'Stressed',
                      'negativeMoodCounts': {
                        'stressed': 2,
                        'sad': 0,
                        'angry': 0,
                      },
                      'averageMoodLevel': 2.0,
                      'hasStrainedAssessment': false,
                      'latestAssessmentBandLabel': null,
                      'lastNegativeAt': '2026-11-19T06:00:00Z',
                      'dailyStrip': [
                        {
                          'dayKey': 'mon',
                          'dayLabel': 'Mon',
                          'dateKey': '2026-11-16',
                          'hasLog': true,
                          'hasNegative': true,
                          'dominantMoodKey': 'stressed',
                          'dominantMoodLabel': 'Stressed',
                          'checkInCount': 1,
                          'negativeCount': 1,
                        },
                        {
                          'dayKey': 'tue',
                          'dayLabel': 'Tue',
                          'dateKey': '2026-11-17',
                          'hasLog': false,
                          'hasNegative': false,
                          'dominantMoodKey': null,
                          'dominantMoodLabel': null,
                          'checkInCount': 0,
                          'negativeCount': 0,
                        },
                        {
                          'dayKey': 'wed',
                          'dayLabel': 'Wed',
                          'dateKey': '2026-11-18',
                          'hasLog': false,
                          'hasNegative': false,
                          'dominantMoodKey': null,
                          'dominantMoodLabel': null,
                          'checkInCount': 0,
                          'negativeCount': 0,
                        },
                        {
                          'dayKey': 'thu',
                          'dayLabel': 'Thu',
                          'dateKey': '2026-11-19',
                          'hasLog': true,
                          'hasNegative': true,
                          'dominantMoodKey': 'stressed',
                          'dominantMoodLabel': 'Stressed',
                          'checkInCount': 1,
                          'negativeCount': 1,
                        },
                        {
                          'dayKey': 'fri',
                          'dayLabel': 'Fri',
                          'dateKey': '2026-11-20',
                          'hasLog': false,
                          'hasNegative': false,
                          'dominantMoodKey': null,
                          'dominantMoodLabel': null,
                          'checkInCount': 0,
                          'negativeCount': 0,
                        },
                        {
                          'dayKey': 'sat',
                          'dayLabel': 'Sat',
                          'dateKey': '2026-11-21',
                          'hasLog': false,
                          'hasNegative': false,
                          'dominantMoodKey': null,
                          'dominantMoodLabel': null,
                          'checkInCount': 0,
                          'negativeCount': 0,
                        },
                      ],
                    },
                  ],
                },
              ]
            : const [],
        'departmentOptions': [
          {'key': 'college of nursing', 'label': 'College of Nursing'},
          {'key': 'college of engineering', 'label': 'College of Engineering'},
        ],
        'valenceBreakdown': isReady
            ? [
                {
                  'key': 'positive',
                  'label': 'Positive (Great, Excited, Okay)',
                  'percentage': 56.0,
                  'suppressed': false,
                  'eventCount': 28,
                  'userCount': 10,
                },
                {
                  'key': 'neutral',
                  'label': 'Low Energy (Tired)',
                  'percentage': 14.0,
                  'suppressed': false,
                  'eventCount': 7,
                  'userCount': 4,
                },
                {
                  'key': 'strained',
                  'label': 'Negative / Strained (Stressed, Sad, Angry)',
                  'percentage': 30.0,
                  'suppressed': false,
                  'eventCount': 15,
                  'userCount': 5,
                },
              ]
            : const [],
        'moodBreakdown': isReady && emotionalSource != 'assessment'
            ? [
                {
                  'key': 'great',
                  'label': 'Great',
                  'percentage': 45.0,
                  'suppressed': false,
                  'eventCount': 18,
                  'userCount': 9,
                },
                {
                  'key': 'stressed',
                  'label': 'Stressed',
                  'percentage': 35.0,
                  'suppressed': false,
                  'eventCount': 14,
                  'userCount': 5,
                },
                {
                  'key': 'tired',
                  'label': 'Tired',
                  'percentage': 20.0,
                  'suppressed': false,
                  'eventCount': 8,
                  'userCount': 4,
                },
              ]
            : const [],
        'assessmentBreakdown': isReady && emotionalSource != 'mood'
            ? [
                {
                  'key': 'supported',
                  'label': 'Generally Supported',
                  'percentage': 70.0,
                  'suppressed': false,
                  'eventCount': 7,
                  'userCount': 4,
                },
                {
                  'key': 'support_may_help',
                  'label': 'Support May Help',
                  'percentage': 30.0,
                  'suppressed': false,
                  'eventCount': 3,
                  'userCount': 1,
                },
              ]
            : const [],
        'periodTrends': isReady
            ? [
                {
                  'key': '2026-11',
                  'label': 'Nov 2026',
                  'percentage': 100.0,
                  'suppressed': false,
                  'eventCount': 50,
                  'userCount': participantCount,
                },
              ]
            : const [],
        'weeklyTrends': isReady
            ? [
                {
                  'weekKey': '2026-11-16',
                  'label': 'Nov 16-21, 2026 (Mon-Sat)',
                  'suppressed': false,
                  'activityShare': 45.0,
                  'averageMoodLevel': 3.85,
                  'dominantMoodKey': 'great',
                  'dominantMoodLabel': 'Great',
                  'strainedShare': 24.0,
                  'eventCount': 22,
                  'userCount': 10,
                  'valenceBreakdown': [
                    {
                      'key': 'positive',
                      'label': 'Positive (Great, Excited, Okay)',
                      'percentage': 61.0,
                      'suppressed': false,
                      'eventCount': 14,
                      'userCount': 8,
                    },
                    {
                      'key': 'neutral',
                      'label': 'Low Energy (Tired)',
                      'percentage': 15.0,
                      'suppressed': false,
                      'eventCount': 3,
                      'userCount': 2,
                    },
                    {
                      'key': 'strained',
                      'label': 'Negative / Strained (Stressed, Sad, Angry)',
                      'percentage': 24.0,
                      'suppressed': false,
                      'eventCount': 5,
                      'userCount': 3,
                    },
                  ],
                  'moodBreakdown': const [],
                },
                {
                  'weekKey': '2026-11-23',
                  'label': 'Nov 23-28, 2026 (Mon-Sat)',
                  'suppressed': false,
                  'activityShare': 55.0,
                  'averageMoodLevel': 3.2,
                  'dominantMoodKey': 'stressed',
                  'dominantMoodLabel': 'Stressed',
                  'strainedShare': 42.0,
                  'eventCount': 28,
                  'userCount': 12,
                  'valenceBreakdown': [
                    {
                      'key': 'positive',
                      'label': 'Positive (Great, Excited, Okay)',
                      'percentage': 44.0,
                      'suppressed': false,
                      'eventCount': 12,
                      'userCount': 7,
                    },
                    {
                      'key': 'neutral',
                      'label': 'Low Energy (Tired)',
                      'percentage': 14.0,
                      'suppressed': false,
                      'eventCount': 4,
                      'userCount': 3,
                    },
                    {
                      'key': 'strained',
                      'label': 'Negative / Strained (Stressed, Sad, Angry)',
                      'percentage': 42.0,
                      'suppressed': false,
                      'eventCount': 12,
                      'userCount': 5,
                    },
                  ],
                  'moodBreakdown': const [],
                },
              ]
            : const [],
        'elevatedMoodSignals': isReady
            ? [
                {
                  'key': 'stressed',
                  'label': 'Stressed',
                  'severity': 'elevated',
                  'currentWeekLabel': 'Nov 23-28, 2026 (Mon-Sat)',
                  'baselineLabel': 'Prior week (Nov 16-21, 2026 (Mon-Sat))',
                  'currentPercentage': 42.0,
                  'baselinePercentage': 24.0,
                  'deltaPoints': 18.0,
                  'weekOverWeekDelta': 18.0,
                  'summary':
                      'Stressed rose to 42.0% in Nov 23-28, 2026 (Mon-Sat) (+18.0 pts compared with prior week of 24.0%).',
                },
              ]
            : const [],
        'weekdayBreakdown': isReady
            ? [
                {
                  'key': '1_mon',
                  'label': 'Mon',
                  'activityShare': 25.0,
                  'strainedShare': 40.0,
                  'dominantMoodLabel': 'Stressed',
                  'suppressed': false,
                  'eventCount': 10,
                  'userCount': 8,
                },
                {
                  'key': '2_tue',
                  'label': 'Tue',
                  'activityShare': 15.0,
                  'strainedShare': 10.0,
                  'dominantMoodLabel': 'Great',
                  'suppressed': false,
                  'eventCount': 6,
                  'userCount': 5,
                },
                {
                  'key': '3_wed',
                  'label': 'Wed',
                  'activityShare': 20.0,
                  'strainedShare': 20.0,
                  'dominantMoodLabel': 'Great',
                  'suppressed': false,
                  'eventCount': 8,
                  'userCount': 6,
                },
                {
                  'key': '4_thu',
                  'label': 'Thu',
                  'activityShare': 15.0,
                  'strainedShare': 30.0,
                  'dominantMoodLabel': 'Stressed',
                  'suppressed': false,
                  'eventCount': 6,
                  'userCount': 5,
                },
                {
                  'key': '5_fri',
                  'label': 'Fri',
                  'activityShare': 15.0,
                  'strainedShare': 25.0,
                  'dominantMoodLabel': 'Okay',
                  'suppressed': false,
                  'eventCount': 6,
                  'userCount': 5,
                },
                {
                  'key': '6_sat',
                  'label': 'Sat',
                  'activityShare': 10.0,
                  'strainedShare': 50.0,
                  'dominantMoodLabel': 'Angry',
                  'suppressed': false,
                  'eventCount': 4,
                  'userCount': 3,
                },
              ]
            : const [],
        'moodEngagement': isReady && emotionalSource != 'assessment'
            ? {
                'averageMoodLevel': 3.52,
                'avgCheckInsPerParticipant': 3.4,
                'repeatParticipantRate': 72.0,
                'entryMethodBreakdown': [
                  {
                    'key': 'manual',
                    'label': 'Manual mood selection',
                    'percentage': 75.0,
                    'suppressed': false,
                    'eventCount': 30,
                    'userCount': 10,
                  },
                  {
                    'key': 'expression_assisted',
                    'label': 'Camera expression assist',
                    'percentage': 25.0,
                    'suppressed': false,
                    'eventCount': 10,
                    'userCount': 4,
                  },
                ],
              }
            : null,
        'actionableInsights': isReady
            ? [
                'In Nov 23-28, 2026 (Mon-Sat), 1 user logged negative moods (Stressed, Sad, or Angry) on 3 or more days and 1 on Watch (2 days).',
                'Emotional Activity reflects self-reported app check-ins and verified assessments (Monday-Saturday weekly tracking, Sunday excluded).',
              ]
            : const [],
        'departmentCoverageNote':
            'Includes all app-user colleges and departments within your access scope.',
      },
    });
  }

  @override
  Future<List<ImportedWalkInFile>> listWalkInImports() async => [];
}

void main() {
  testWidgets(
    'Emotional activity tab shows How It Works guide, real counts, Mon-Sat negative mood log with tier/search/week controls, and plain-English charts',
    (tester) async {
      tester.view.physicalSize = const Size(1440, 1400);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final repo = _EmotionalReportFakeRepository(smallSample: true);

      await tester.pumpWidget(
        MaterialApp(
          theme: AdminTheme.data,
          home: Scaffold(body: ReportGenerationPage(repository: repo)),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.text('Emotional activity'));
      await tester.pumpAndSettle();

      // Plain-English header, guide, small-sample notice, and real KPI counts (no Suppressed walls).
      expect(
        find.text('Emotional Activity Report · 2026-2027'),
        findsOneWidget,
      );
      expect(find.byKey(const Key('emotional_how_it_works')), findsOneWidget);
      expect(
        find.byKey(const Key('emotional_small_sample_notice')),
        findsOneWidget,
      );
      expect(find.text('6 users'), findsOneWidget);
      expect(find.text('50 records'), findsOneWidget);
      expect(find.text('1 student'), findsOneWidget);
      expect(find.textContaining('Suppressed (n < 10)'), findsNothing);

      // Weekly Negative Mood Log (Mon-Sat, Sunday excluded) with censored names.
      expect(
        find.byKey(const Key('emotional_weekly_student_log')),
        findsOneWidget,
      );
      expect(find.text('A*** R***'), findsOneWidget);
      expect(find.text('B*** C***'), findsOneWidget);
      expect(find.text('E*** T***'), findsOneWidget);
      expect(find.text('Ana Reyes'), findsNothing);
      expect(find.text('Ben Cruz'), findsNothing);
      expect(find.text('Eva Tan'), findsNothing);
      expect(find.text('Elevated · 4 days'), findsOneWidget);
      expect(find.text('Watch · 2 days'), findsOneWidget);
      expect(find.text('Logged · 1 day'), findsOneWidget);
      expect(find.text('Case history'), findsNWidgets(3));
      // Verify Sunday does NOT appear in Mon-Sat weekday or daily strip labels.
      expect(find.text('Sun'), findsNothing);

      // Tier filter: Elevated only hides Ben & Eva.
      final elevatedChip = find.byKey(const Key('emotional_tier_elevated'));
      await tester.ensureVisible(elevatedChip);
      await tester.tap(elevatedChip);
      await tester.pumpAndSettle();
      expect(find.text('A*** R***'), findsOneWidget);
      expect(find.text('B*** C***'), findsNothing);
      expect(find.text('E*** T***'), findsNothing);

      // Reset to All and verify raw uncensored names are not searchable,
      // while student number search still works cleanly.
      await tester.tap(find.byKey(const Key('emotional_tier_all')));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const Key('emotional_student_search')),
        'Ana Reyes',
      );
      await tester.pumpAndSettle();
      expect(find.text('A*** R***'), findsNothing);
      await tester.enterText(
        find.byKey(const Key('emotional_student_search')),
        '20260002',
      );
      await tester.pumpAndSettle();
      expect(find.text('B*** C***'), findsOneWidget);
      expect(find.text('A*** R***'), findsNothing);
      await tester.enterText(
        find.byKey(const Key('emotional_student_search')),
        '',
      );
      await tester.pumpAndSettle();

      // Switch to previous Mon-Sat week -> only B*** C*** appears.
      await tester.tap(find.byKey(const Key('emotional_prev_week_btn')));
      await tester.pumpAndSettle();
      expect(find.text('B*** C***'), findsOneWidget);
      expect(find.text('A*** R***'), findsNothing);

      // Chart mode toggle uses plain-English labels (All 7 Moods / Mood Groups, no Valence).
      final groupsChip = find.widgetWithText(ChoiceChip, 'Mood Groups');
      await tester.ensureVisible(groupsChip);
      await tester.tap(groupsChip);
      await tester.pumpAndSettle();
      expect(find.text('Emotional Mood Groups'), findsWidgets);

      final allMoodsChip = find.widgetWithText(ChoiceChip, 'All 7 Moods');
      await tester.ensureVisible(allMoodsChip);
      await tester.tap(allMoodsChip);
      await tester.pumpAndSettle();
      expect(find.text('Mood Check-in Distribution'), findsOneWidget);

      // Filters still call repository cleanly.
      await tester.ensureVisible(find.text('Mood check-ins'));
      await tester.tap(find.text('Mood check-ins'));
      await tester.pumpAndSettle();
      expect(repo.calls.last['emotionalSource'], 'mood');

      // Refresh live data button triggers a fresh fetch & Latest log timestamp is shown.
      expect(find.textContaining('Latest log:'), findsOneWidget);
      final callsBeforeRefresh = repo.calls.length;
      final refreshBtn = find.byKey(const Key('emotional_refresh_btn'));
      await tester.ensureVisible(refreshBtn);
      await tester.tap(refreshBtn);
      await tester.pumpAndSettle();
      expect(repo.calls.length, greaterThan(callsBeforeRefresh));

      // Gemini AI Analytics Brief + Campus Snapshot Memory flow.
      final aiBtn = find.byKey(const Key('emotional_ai_generate_btn'));
      await tester.ensureVisible(aiBtn);
      await tester.tap(aiBtn);
      await tester.pumpAndSettle();
      expect(repo.aiBriefCalls.length, 1);
      expect(
        find.text('Elevated stress logged during Nov 23-28 (Mon-Sat).'),
        findsOneWidget,
      );
      expect(
        find.byKey(const Key('campus_snapshot_2026-11-23')),
        findsOneWidget,
      );

      // Tag week context in Campus Memory dialog and verify regeneration.
      final tagBtn = find.byKey(
        const Key('campus_snapshot_tag_btn_2026-11-23'),
      );
      await tester.ensureVisible(tagBtn);
      await tester.tap(tagBtn);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Midterm Exams'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Save to Campus Memory'));
      await tester.pumpAndSettle();
      expect(repo.savedCampusTags.length, 1);
      expect(repo.savedCampusTags.last['contextTags'], ['Midterm Exams']);
      expect(repo.aiBriefCalls.length, 2);
      expect(repo.aiBriefCalls.last['forceRefresh'], isTrue);
    },
  );

  testWidgets('renders no_data state cleanly with guidance', (tester) async {
    tester.view.physicalSize = const Size(1280, 1000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final emptyRepo = _EmotionalReportFakeRepository(status: 'no_data');
    await tester.pumpWidget(
      MaterialApp(
        theme: AdminTheme.data,
        home: Scaffold(body: ReportGenerationPage(repository: emptyRepo)),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Emotional activity'));
    await tester.pumpAndSettle();

    expect(
      find.textContaining('No emotional activity records found'),
      findsOneWidget,
    );
  });

  testWidgets('lays out redesigned Emotional activity cleanly at 360px and 1280px', (
    tester,
  ) async {
    for (final width in [360.0, 1280.0]) {
      tester.view.physicalSize = Size(width, 1200);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await tester.pumpWidget(
        MaterialApp(
          theme: AdminTheme.data,
          home: Scaffold(
            body: ReportGenerationPage(
              repository: _EmotionalReportFakeRepository(smallSample: true),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Emotional activity'));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    }
  });

  testWidgets('blocks non-clinical staff from viewing Reports', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: AdminTheme.data,
        home: Scaffold(
          body: ReportGenerationPage(
            repository: _EmotionalReportFakeRepository(
              role: AccessRole.portalStaff,
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(
      find.text('Counselor or administrator access is required.'),
      findsOneWidget,
    );
  });

  test(
    'AdminReportPdfService keeps Emotional Activity PDF strictly aggregate-only (RA 10173) with zero student names or numbers',
    () async {
      final repo = _EmotionalReportFakeRepository(smallSample: true);
      final readyReport = await repo.fetchEmotionalReportAnalytics(
        emotionalSource: 'all',
      );
      final readyBytes = await AdminReportPdfService.build(
        report: readyReport,
        reportType: AdminReportType.emotionalActivity,
        chartType: ReportChartType.bar,
      );
      expect(readyBytes.length, greaterThan(1000));
      final pdfText = _extractPdfText(readyBytes);
      expect(pdfText, contains('Weekly negative mood summary'));
      expect(pdfText, contains('RA 10173'));
      expect(pdfText, contains('Nov 23-28, 2026 (Mon-Sat)'));
      // Student identities from weeklyStudentLogs MUST NOT leak into PDF exports.
      expect(pdfText, isNot(contains('Ana Reyes')));
      expect(pdfText, isNot(contains('Ben Cruz')));
      expect(pdfText, isNot(contains('Eva Tan')));
      expect(pdfText, isNot(contains('20260001')));
      expect(pdfText, isNot(contains('20260002')));
    },
  );

  test('censorEmotionalStudentName masks names idempotently for privacy', () {
    expect(censorEmotionalStudentName('Maria Clara'), 'M*** C***');
    expect(
      censorEmotionalStudentName('Juan M. Dela Cruz'),
      'J*** M*** D*** C***',
    );
    expect(censorEmotionalStudentName("Anne-Marie O'Brien"), 'A***-M*** O***');
    expect(censorEmotionalStudentName('José Ñ. Rizal'), 'J*** Ñ*** R***');
    expect(censorEmotionalStudentName('M*** C***'), 'M*** C***');
    expect(censorEmotionalStudentName('Student'), 'Student');
    expect(censorEmotionalStudentName('   '), 'Student');
    expect(censorEmotionalStudentName('maria.clara@example.edu'), 'm***');
  });
}
