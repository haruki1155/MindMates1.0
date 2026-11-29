enum ReportChartType { pie, bar }

enum AdminReportType { users, appointments, emotionalActivity }

enum EmotionalActivitySource {
  all('all', 'All sources'),
  mood('mood', 'Mood check-ins'),
  assessment('assessment', 'Assessments');

  const EmotionalActivitySource(this.wireKey, this.label);
  final String wireKey;
  final String label;
}

enum AppointmentReportDimension { department, course, yearLevel }

class WalkInAppointmentImportRow {
  const WalkInAppointmentImportRow({
    required this.fullName,
    required this.studentId,
    required this.department,
    required this.course,
    required this.yearLevel,
    this.loggedAt,
  });

  final String fullName;
  final String studentId;
  final String department;
  final String course;
  final String yearLevel;
  final DateTime? loggedAt;

  String get departmentCourse => course;

  Map<String, dynamic> toJson() => {
    'fullName': fullName,
    'studentId': studentId,
    'department': department,
    'course': course,
    'yearLevel': yearLevel,
    if (loggedAt != null) 'loggedAt': loggedAt!.toIso8601String(),
  };
}

class ImportedWalkInFile {
  const ImportedWalkInFile({
    required this.id,
    required this.fileName,
    required this.rowCount,
    required this.importedAt,
    required this.archived,
  });

  final String id;
  final String fileName;
  final int rowCount;
  final DateTime importedAt;
  final bool archived;

  factory ImportedWalkInFile.fromJson(Map<String, dynamic> json) =>
      ImportedWalkInFile(
        id: json['id']?.toString() ?? '',
        fileName: json['fileName']?.toString() ?? 'Imported walk-in entries',
        rowCount: (json['rowCount'] as num?)?.toInt() ?? 0,
        importedAt: DateTime.fromMillisecondsSinceEpoch(
          (json['importedAtMillis'] as num?)?.toInt() ?? 0,
        ).toLocal(),
        archived: json['archived'] == true,
      );
}

class ReportFilterOption {
  const ReportFilterOption({required this.key, required this.label});

  final String key;
  final String label;

  factory ReportFilterOption.fromJson(Map<String, dynamic> json) =>
      ReportFilterOption(
        key: json['key']?.toString() ?? '',
        label: json['label']?.toString() ?? 'Not specified',
      );
}

class ReportPercentageItem {
  const ReportPercentageItem({
    required this.key,
    required this.label,
    required this.percentage,
  });

  final String key;
  final String label;
  final double percentage;

  factory ReportPercentageItem.fromJson(Map<String, dynamic> json) =>
      ReportPercentageItem(
        key: json['key']?.toString() ?? '',
        label: json['label']?.toString() ?? 'Not specified',
        percentage: _number(json['percentage']),
      );
}

class UserCategoryReport {
  const UserCategoryReport({
    required this.key,
    required this.label,
    required this.populationPercentage,
    required this.activePercentage,
  });

  final String key;
  final String label;
  final double populationPercentage;
  final double activePercentage;

  factory UserCategoryReport.fromJson(Map<String, dynamic> json) =>
      UserCategoryReport(
        key: json['key']?.toString() ?? '',
        label: json['label']?.toString() ?? 'Category',
        populationPercentage: _number(json['populationPercentage']),
        activePercentage: _number(json['activePercentage']),
      );
}

class AdminReportAnalytics {
  const AdminReportAnalytics({
    required this.generatedAt,
    required this.activeWindowDays,
    required this.population,
    required this.userScopeKey,
    required this.userScopeLabel,
    required this.overallActivePercentage,
    required this.userCategoryOptions,
    required this.userCategories,
    required this.appointmentDepartmentScopeKey,
    required this.totalAppointments,
    required this.uniqueStudentsServed,
    required this.counselingReach,
    required this.appointmentRate,
    required this.completionRate,
    required this.statusCounts,
    required this.appointmentDepartmentScopeLabel,
    required this.appointmentDepartmentOptions,
    required this.appointmentsByDepartment,
    required this.appointmentsByCourse,
    required this.appointmentsByYearLevel,
    this.dateRange = const ReportDateRange(
      startDate: null,
      endDate: null,
      label: 'Selected period',
    ),
    this.comparison,
    this.trends = const [],
    this.waitingTimeDays,
    this.rescheduledAppointments = 0,
    this.filters = const ReportAppliedFilters.empty(),
    this.emotionalActivity = const EmotionalActivityReport.empty(),
  });

  final DateTime generatedAt;
  final int activeWindowDays;
  final CounselingPopulationConfig population;
  final String userScopeKey;
  final String userScopeLabel;
  final double overallActivePercentage;
  final List<ReportFilterOption> userCategoryOptions;
  final List<UserCategoryReport> userCategories;
  final String appointmentDepartmentScopeKey;
  final int totalAppointments;
  final int uniqueStudentsServed;
  final double counselingReach;
  final double appointmentRate;
  final double completionRate;
  final Map<String, int> statusCounts;
  final String appointmentDepartmentScopeLabel;
  final List<ReportFilterOption> appointmentDepartmentOptions;
  final List<ReportPercentageItem> appointmentsByDepartment;
  final List<ReportPercentageItem> appointmentsByCourse;
  final List<ReportPercentageItem> appointmentsByYearLevel;
  final ReportDateRange dateRange;
  final ReportComparison? comparison;
  final List<ReportTrendPoint> trends;
  final double? waitingTimeDays;
  final int rescheduledAppointments;
  final ReportAppliedFilters filters;
  final EmotionalActivityReport emotionalActivity;

  List<ReportPercentageItem> appointmentsFor(
    AppointmentReportDimension dimension,
  ) => switch (dimension) {
    AppointmentReportDimension.department => appointmentsByDepartment,
    AppointmentReportDimension.course => appointmentsByCourse,
    AppointmentReportDimension.yearLevel => appointmentsByYearLevel,
  };

  factory AdminReportAnalytics.fromJson(Map<String, dynamic> json) {
    final users = _map(json['users']);
    final appointments = _map(json['appointments']);
    return AdminReportAnalytics(
      generatedAt:
          DateTime.tryParse(json['generatedAt']?.toString() ?? '') ??
          DateTime.now(),
      activeWindowDays: _integer(json['activeWindowDays'], 30),
      population: CounselingPopulationConfig.fromJson(_map(json['population'])),
      userScopeKey: users['scopeKey']?.toString() ?? 'all',
      userScopeLabel:
          users['scopeLabel']?.toString() ?? 'Whole app-user population',
      overallActivePercentage: _number(users['overallActivePercentage']),
      userCategoryOptions: _options(users['categoryOptions']),
      userCategories: _list(
        users['categories'],
      ).map(UserCategoryReport.fromJson).toList(growable: false),
      appointmentDepartmentScopeKey:
          appointments['departmentScopeKey']?.toString() ?? 'all',
      totalAppointments: _integer(appointments['totalAppointments'], 0),
      uniqueStudentsServed: _integer(appointments['uniqueStudentsServed'], 0),
      counselingReach: _number(appointments['counselingReach']),
      appointmentRate: _number(appointments['appointmentRate']),
      completionRate: _number(appointments['completionRate']),
      statusCounts: _integerMap(appointments['statusCounts']),
      appointmentDepartmentScopeLabel:
          appointments['departmentScopeLabel']?.toString() ?? 'All departments',
      appointmentDepartmentOptions: _options(appointments['departmentOptions']),
      appointmentsByDepartment: _percentageItems(appointments['department']),
      appointmentsByCourse: _percentageItems(appointments['course']),
      appointmentsByYearLevel: _percentageItems(appointments['yearLevel']),
      dateRange: ReportDateRange.fromJson(_map(json['dateRange'])),
      comparison: json['comparison'] is Map
          ? ReportComparison.fromJson(_map(json['comparison']))
          : null,
      trends: _list(
        json['trends'],
      ).map(ReportTrendPoint.fromJson).toList(growable: false),
      waitingTimeDays: _nullableNumber(appointments['waitingTimeDays']),
      rescheduledAppointments: _integer(
        appointments['rescheduledAppointments'],
        0,
      ),
      filters: json['filters'] is Map
          ? ReportAppliedFilters.fromJson(_map(json['filters']))
          : const ReportAppliedFilters.empty(),
      emotionalActivity: json['emotionalActivity'] is Map
          ? EmotionalActivityReport.fromJson(_map(json['emotionalActivity']))
          : const EmotionalActivityReport.empty(),
    );
  }
}

class ReportAppliedFilters {
  const ReportAppliedFilters({
    required this.schoolYear,
    required this.periodLabel,
    required this.startDate,
    required this.endDate,
    required this.userCategory,
    required this.userCategoryLabel,
    required this.collegeKey,
    required this.collegeLabel,
    required this.programKey,
    required this.programLabel,
    required this.emotionalSource,
    required this.emotionalSourceLabel,
    required this.collegeOptions,
    required this.programOptions,
    required this.programOptionsByCollege,
  });

  const ReportAppliedFilters.empty()
    : schoolYear = '',
      periodLabel = 'Whole academic year',
      startDate = null,
      endDate = null,
      userCategory = 'all',
      userCategoryLabel = 'All categories',
      collegeKey = 'all',
      collegeLabel = 'All colleges & departments',
      programKey = 'all',
      programLabel = 'All programs',
      emotionalSource = 'all',
      emotionalSourceLabel = 'All approved sources',
      collegeOptions = const [],
      programOptions = const [],
      programOptionsByCollege = const {};

  final String schoolYear;
  final String periodLabel;
  final DateTime? startDate;
  final DateTime? endDate;
  final String userCategory;
  final String userCategoryLabel;
  final String collegeKey;
  final String collegeLabel;
  final String programKey;
  final String programLabel;
  final String emotionalSource;
  final String emotionalSourceLabel;
  final List<ReportFilterOption> collegeOptions;
  final List<ReportFilterOption> programOptions;
  final Map<String, List<ReportFilterOption>> programOptionsByCollege;

  List<ReportFilterOption> programsForCollege(String college) {
    final normalized = college.trim().toLowerCase();
    if (normalized.isEmpty || normalized == 'all') {
      if (programOptions.isNotEmpty) return programOptions;
      final merged = <String, ReportFilterOption>{};
      for (final list in programOptionsByCollege.values) {
        for (final item in list) {
          merged[item.key] = item;
        }
      }
      final values = merged.values.toList()
        ..sort((a, b) => a.label.compareTo(b.label));
      return values;
    }
    return programOptionsByCollege[normalized] ?? const [];
  }

  factory ReportAppliedFilters.fromJson(Map<String, dynamic> json) {
    final rawByCollege = _map(json['programOptionsByCollege']);
    final byCollege = <String, List<ReportFilterOption>>{
      for (final entry in rawByCollege.entries)
        entry.key.toLowerCase(): _options(entry.value),
    };
    return ReportAppliedFilters(
      schoolYear: json['schoolYear']?.toString() ?? '',
      periodLabel: json['periodLabel']?.toString() ?? 'Whole academic year',
      startDate: DateTime.tryParse(json['startDate']?.toString() ?? ''),
      endDate: DateTime.tryParse(json['endDate']?.toString() ?? ''),
      userCategory: json['userCategory']?.toString() ?? 'all',
      userCategoryLabel:
          json['userCategoryLabel']?.toString() ?? 'All categories',
      collegeKey: json['collegeKey']?.toString() ?? 'all',
      collegeLabel:
          json['collegeLabel']?.toString() ?? 'All colleges & departments',
      programKey: json['programKey']?.toString() ?? 'all',
      programLabel: json['programLabel']?.toString() ?? 'All programs',
      emotionalSource: json['emotionalSource']?.toString() ?? 'all',
      emotionalSourceLabel:
          json['emotionalSourceLabel']?.toString() ?? 'All approved sources',
      collegeOptions: _options(json['collegeOptions']),
      programOptions: _options(json['programOptions']),
      programOptionsByCollege: byCollege,
    );
  }
}

class EmotionalActivityBucket {
  const EmotionalActivityBucket({
    required this.key,
    required this.label,
    required this.percentage,
    required this.suppressed,
    this.eventCount = 0,
    this.userCount = 0,
  });

  final String key;
  final String label;
  final double? percentage;
  final bool suppressed;
  final int eventCount;
  final int userCount;

  factory EmotionalActivityBucket.fromJson(Map<String, dynamic> json) =>
      EmotionalActivityBucket(
        key: json['key']?.toString() ?? '',
        label: json['label']?.toString() ?? 'Category',
        percentage: json['suppressed'] == true
            ? null
            : _nullableNumber(json['percentage']),
        suppressed: json['suppressed'] == true,
        eventCount: _integer(json['eventCount'], 0),
        userCount: _integer(json['userCount'], 0),
      );
}

class EmotionalActivityDataSourceInfo {
  const EmotionalActivityDataSourceInfo({
    required this.key,
    required this.label,
    required this.description,
    required this.recordCount,
    required this.userCount,
  });

  final String key;
  final String label;
  final String description;
  final int recordCount;
  final int userCount;

  factory EmotionalActivityDataSourceInfo.fromJson(Map<String, dynamic> json) =>
      EmotionalActivityDataSourceInfo(
        key: json['key']?.toString() ?? '',
        label: json['label']?.toString() ?? 'Data source',
        description: json['description']?.toString() ?? '',
        recordCount: _integer(json['recordCount'], 0),
        userCount: _integer(json['userCount'], 0),
      );
}

class EmotionalActivityDataSummary {
  const EmotionalActivityDataSummary({
    required this.uniqueParticipants,
    required this.scopedUsersCount,
    required this.configuredPopulation,
    required this.totalRecords,
    required this.moodCheckInCount,
    required this.moodParticipantCount,
    required this.assessmentCount,
    required this.assessmentParticipantCount,
    required this.sundayExcludedCount,
    required this.isSmallSample,
    required this.smallSampleThreshold,
    required this.dataSources,
    this.payloadVersion = 1,
    this.lastRecordAt,
  });

  const EmotionalActivityDataSummary.empty()
    : payloadVersion = 1,
      lastRecordAt = null,
      uniqueParticipants = 0,
      scopedUsersCount = 0,
      configuredPopulation = null,
      totalRecords = 0,
      moodCheckInCount = 0,
      moodParticipantCount = 0,
      assessmentCount = 0,
      assessmentParticipantCount = 0,
      sundayExcludedCount = 0,
      isSmallSample = false,
      smallSampleThreshold = 10,
      dataSources = const [];

  final int payloadVersion;
  final DateTime? lastRecordAt;
  final int uniqueParticipants;
  final int scopedUsersCount;
  final int? configuredPopulation;
  final int totalRecords;
  final int moodCheckInCount;
  final int moodParticipantCount;
  final int assessmentCount;
  final int assessmentParticipantCount;
  final int sundayExcludedCount;
  final bool isSmallSample;
  final int smallSampleThreshold;
  final List<EmotionalActivityDataSourceInfo> dataSources;

  bool get isLegacyBackendPayload => payloadVersion < 2;

  factory EmotionalActivityDataSummary.fromJson(Map<String, dynamic> json) {
    final rawPop = json['configuredPopulation'];
    final configuredPop = rawPop is num
        ? rawPop.toInt()
        : int.tryParse(rawPop?.toString() ?? '');
    return EmotionalActivityDataSummary(
      payloadVersion: _integer(json['payloadVersion'], 1),
      lastRecordAt: DateTime.tryParse(json['lastRecordAt']?.toString() ?? ''),
      uniqueParticipants: _integer(json['uniqueParticipants'], 0),
      scopedUsersCount: _integer(json['scopedUsersCount'], 0),
      configuredPopulation: configuredPop,
      totalRecords: _integer(json['totalRecords'], 0),
      moodCheckInCount: _integer(json['moodCheckInCount'], 0),
      moodParticipantCount: _integer(json['moodParticipantCount'], 0),
      assessmentCount: _integer(json['assessmentCount'], 0),
      assessmentParticipantCount: _integer(
        json['assessmentParticipantCount'],
        0,
      ),
      sundayExcludedCount: _integer(json['sundayExcludedCount'], 0),
      isSmallSample: json['isSmallSample'] == true,
      smallSampleThreshold: _integer(json['smallSampleThreshold'], 10),
      dataSources: _list(
        json['dataSources'],
      ).map(EmotionalActivityDataSourceInfo.fromJson).toList(growable: false),
    );
  }
}

const List<String> kCampusContextTags = <String>[
  'Midterm Exams',
  'Final Exams',
  'Enrollment / Start of Term',
  'Clinical / OJT Duty',
  'Thesis / Capstone Deadlines',
  'School Event / Foundation',
  'Weather / Class Suspension',
  'Holiday Break',
];

class CampusEmotionalSnapshot {
  const CampusEmotionalSnapshot({
    required this.snapshotId,
    required this.schoolYear,
    required this.scopeKey,
    required this.scopeLabel,
    required this.weekKey,
    required this.weekLabel,
    required this.totalRecords,
    required this.uniqueParticipants,
    required this.averageMoodLevel,
    required this.negativeShare,
    required this.dominantMoodLabel,
    required this.elevatedStudentCount,
    required this.watchStudentCount,
    required this.singleDayNegativeCount,
    required this.peakStrainDay,
    required this.contextTags,
    required this.contextNote,
    required this.updatedAt,
    required this.updatedByRole,
  });

  final String snapshotId;
  final String schoolYear;
  final String scopeKey;
  final String scopeLabel;
  final String weekKey;
  final String weekLabel;
  final int totalRecords;
  final int uniqueParticipants;
  final double? averageMoodLevel;
  final double? negativeShare;
  final String? dominantMoodLabel;
  final int elevatedStudentCount;
  final int watchStudentCount;
  final int singleDayNegativeCount;
  final String? peakStrainDay;
  final List<String> contextTags;
  final String contextNote;
  final DateTime? updatedAt;
  final String updatedByRole;

  factory CampusEmotionalSnapshot.fromJson(Map<String, dynamic> json) =>
      CampusEmotionalSnapshot(
        snapshotId: json['snapshotId']?.toString() ?? '',
        schoolYear: json['schoolYear']?.toString() ?? '',
        scopeKey: json['scopeKey']?.toString() ?? '',
        scopeLabel: json['scopeLabel']?.toString() ?? 'Selected scope',
        weekKey: json['weekKey']?.toString() ?? '',
        weekLabel: json['weekLabel']?.toString() ?? '',
        totalRecords: _integer(json['totalRecords'], 0),
        uniqueParticipants: _integer(json['uniqueParticipants'], 0),
        averageMoodLevel: _nullableNumber(json['averageMoodLevel']),
        negativeShare: _nullableNumber(json['negativeShare']),
        dominantMoodLabel: json['dominantMoodLabel']?.toString(),
        elevatedStudentCount: _integer(json['elevatedStudentCount'], 0),
        watchStudentCount: _integer(json['watchStudentCount'], 0),
        singleDayNegativeCount: _integer(json['singleDayNegativeCount'], 0),
        peakStrainDay: json['peakStrainDay']?.toString(),
        contextTags: (json['contextTags'] as List<dynamic>? ?? [])
            .map((item) => item?.toString().trim() ?? '')
            .where((item) => item.isNotEmpty)
            .toList(growable: false),
        contextNote: json['contextNote']?.toString() ?? '',
        updatedAt: DateTime.tryParse(json['updatedAt']?.toString() ?? ''),
        updatedByRole: json['updatedByRole']?.toString() ?? 'system',
      );
}

class EmotionalActivityAiBrief {
  const EmotionalActivityAiBrief({
    required this.headline,
    required this.executiveSummary,
    required this.keyPatterns,
    required this.memoryComparison,
    required this.recommendedActions,
    required this.confidenceNote,
    required this.disclaimer,
    required this.provider,
    required this.model,
    required this.generatedAt,
    required this.cached,
    required this.scopeKey,
    required this.scopeLabel,
    required this.memorySnapshotsUsed,
    required this.memorySnapshots,
  });

  final String headline;
  final String executiveSummary;
  final List<String> keyPatterns;
  final String memoryComparison;
  final List<String> recommendedActions;
  final String confidenceNote;
  final String disclaimer;
  final String provider;
  final String model;
  final DateTime? generatedAt;
  final bool cached;
  final String scopeKey;
  final String scopeLabel;
  final int memorySnapshotsUsed;
  final List<CampusEmotionalSnapshot> memorySnapshots;

  bool get isGemini => provider == 'gemini';

  factory EmotionalActivityAiBrief.fromJson(Map<String, dynamic> json) =>
      EmotionalActivityAiBrief(
        headline: json['headline']?.toString() ?? '',
        executiveSummary: json['executiveSummary']?.toString() ?? '',
        keyPatterns: (json['keyPatterns'] as List<dynamic>? ?? [])
            .map((item) => item?.toString().trim() ?? '')
            .where((item) => item.isNotEmpty)
            .toList(growable: false),
        memoryComparison: json['memoryComparison']?.toString() ?? '',
        recommendedActions: (json['recommendedActions'] as List<dynamic>? ?? [])
            .map((item) => item?.toString().trim() ?? '')
            .where((item) => item.isNotEmpty)
            .toList(growable: false),
        confidenceNote: json['confidenceNote']?.toString() ?? '',
        disclaimer: json['disclaimer']?.toString() ?? '',
        provider: json['provider']?.toString() ?? 'fallback',
        model: json['model']?.toString() ?? '',
        generatedAt: DateTime.tryParse(json['generatedAt']?.toString() ?? ''),
        cached: json['cached'] == true,
        scopeKey: json['scopeKey']?.toString() ?? '',
        scopeLabel: json['scopeLabel']?.toString() ?? '',
        memorySnapshotsUsed: _integer(json['memorySnapshotsUsed'], 0),
        memorySnapshots: _list(
          json['memorySnapshots'],
        ).map(CampusEmotionalSnapshot.fromJson).toList(growable: false),
      );
}

class EmotionalActivityDayCell {
  const EmotionalActivityDayCell({
    required this.dayKey,
    required this.dayLabel,
    required this.dateKey,
    required this.hasLog,
    required this.hasNegative,
    required this.dominantMoodKey,
    required this.dominantMoodLabel,
    required this.checkInCount,
    required this.negativeCount,
  });

  final String dayKey;
  final String dayLabel;
  final String dateKey;
  final bool hasLog;
  final bool hasNegative;
  final String? dominantMoodKey;
  final String? dominantMoodLabel;
  final int checkInCount;
  final int negativeCount;

  factory EmotionalActivityDayCell.fromJson(Map<String, dynamic> json) =>
      EmotionalActivityDayCell(
        dayKey: json['dayKey']?.toString() ?? '',
        dayLabel: json['dayLabel']?.toString() ?? '',
        dateKey: json['dateKey']?.toString() ?? '',
        hasLog: json['hasLog'] == true,
        hasNegative: json['hasNegative'] == true,
        dominantMoodKey: json['dominantMoodKey']?.toString(),
        dominantMoodLabel: json['dominantMoodLabel']?.toString(),
        checkInCount: _integer(json['checkInCount'], 0),
        negativeCount: _integer(json['negativeCount'], 0),
      );
}

class EmotionalActivityStudentWeeklyLog {
  const EmotionalActivityStudentWeeklyLog({
    required this.userId,
    required this.displayName,
    required this.studentNumber,
    required this.college,
    required this.program,
    required this.yearLevel,
    required this.populationRole,
    required this.weekKey,
    required this.weekLabel,
    required this.elevationTier,
    required this.negativeDaysCount,
    required this.loggedDaysCount,
    required this.negativeCheckInCount,
    required this.totalCheckInCount,
    required this.negativeShare,
    required this.dominantNegativeMoodKey,
    required this.dominantNegativeMoodLabel,
    required this.stressedCount,
    required this.sadCount,
    required this.angryCount,
    required this.averageMoodLevel,
    required this.hasStrainedAssessment,
    required this.latestAssessmentBandLabel,
    required this.lastNegativeAt,
    required this.dailyStrip,
  });

  final String userId;
  final String displayName;
  final String? studentNumber;
  final String college;
  final String program;
  final String yearLevel;
  final String populationRole;
  final String weekKey;
  final String weekLabel;
  final String elevationTier;
  final int negativeDaysCount;
  final int loggedDaysCount;
  final int negativeCheckInCount;
  final int totalCheckInCount;
  final double negativeShare;
  final String dominantNegativeMoodKey;
  final String dominantNegativeMoodLabel;
  final int stressedCount;
  final int sadCount;
  final int angryCount;
  final double averageMoodLevel;
  final bool hasStrainedAssessment;
  final String? latestAssessmentBandLabel;
  final DateTime? lastNegativeAt;
  final List<EmotionalActivityDayCell> dailyStrip;

  bool get isElevated => elevationTier == 'elevated';
  bool get isWatch => elevationTier == 'watch';

  factory EmotionalActivityStudentWeeklyLog.fromJson(
    Map<String, dynamic> json,
  ) {
    final counts = _map(json['negativeMoodCounts']);
    final rawNum = json['studentNumber']?.toString().trim();
    return EmotionalActivityStudentWeeklyLog(
      userId: json['userId']?.toString() ?? '',
      displayName: json['displayName']?.toString() ?? 'Student',
      studentNumber: (rawNum != null && rawNum.isNotEmpty) ? rawNum : null,
      college: json['college']?.toString() ?? 'Not specified',
      program: json['program']?.toString() ?? 'Not specified',
      yearLevel: json['yearLevel']?.toString() ?? 'Not specified',
      populationRole: json['populationRole']?.toString() ?? 'unspecified',
      weekKey: json['weekKey']?.toString() ?? '',
      weekLabel: json['weekLabel']?.toString() ?? '',
      elevationTier: json['elevationTier']?.toString() ?? 'logged',
      negativeDaysCount: _integer(json['negativeDaysCount'], 0),
      loggedDaysCount: _integer(json['loggedDaysCount'], 0),
      negativeCheckInCount: _integer(json['negativeCheckInCount'], 0),
      totalCheckInCount: _integer(json['totalCheckInCount'], 0),
      negativeShare: _number(json['negativeShare']),
      dominantNegativeMoodKey:
          json['dominantNegativeMoodKey']?.toString() ?? 'stressed',
      dominantNegativeMoodLabel:
          json['dominantNegativeMoodLabel']?.toString() ?? 'Stressed',
      stressedCount: _integer(counts['stressed'], 0),
      sadCount: _integer(counts['sad'], 0),
      angryCount: _integer(counts['angry'], 0),
      averageMoodLevel: _number(json['averageMoodLevel']),
      hasStrainedAssessment: json['hasStrainedAssessment'] == true,
      latestAssessmentBandLabel: json['latestAssessmentBandLabel']?.toString(),
      lastNegativeAt: DateTime.tryParse(
        json['lastNegativeAt']?.toString() ?? '',
      ),
      dailyStrip: _list(
        json['dailyStrip'],
      ).map(EmotionalActivityDayCell.fromJson).toList(growable: false),
    );
  }
}

class EmotionalActivityWeeklyStudentGroup {
  const EmotionalActivityWeeklyStudentGroup({
    required this.weekKey,
    required this.weekLabel,
    required this.elevatedCount,
    required this.watchCount,
    required this.loggedCount,
    required this.totalStudents,
    required this.students,
  });

  final String weekKey;
  final String weekLabel;
  final int elevatedCount;
  final int watchCount;
  final int loggedCount;
  final int totalStudents;
  final List<EmotionalActivityStudentWeeklyLog> students;

  factory EmotionalActivityWeeklyStudentGroup.fromJson(
    Map<String, dynamic> json,
  ) => EmotionalActivityWeeklyStudentGroup(
    weekKey: json['weekKey']?.toString() ?? '',
    weekLabel: json['weekLabel']?.toString() ?? 'Week',
    elevatedCount: _integer(json['elevatedCount'], 0),
    watchCount: _integer(json['watchCount'], 0),
    loggedCount: _integer(json['loggedCount'], 0),
    totalStudents: _integer(json['totalStudents'], 0),
    students: _list(
      json['students'],
    ).map(EmotionalActivityStudentWeeklyLog.fromJson).toList(growable: false),
  );
}

class EmotionalActivityElevatedSummary {
  const EmotionalActivityElevatedSummary({
    required this.activeWeekKey,
    required this.activeWeekLabel,
    required this.elevatedStudentCount,
    required this.watchStudentCount,
    required this.singleDayNegativeCount,
    required this.totalNegativeLogStudents,
    required this.periodUniqueElevatedStudents,
    required this.periodUniqueNegativeStudents,
  });

  const EmotionalActivityElevatedSummary.empty()
    : activeWeekKey = null,
      activeWeekLabel = null,
      elevatedStudentCount = 0,
      watchStudentCount = 0,
      singleDayNegativeCount = 0,
      totalNegativeLogStudents = 0,
      periodUniqueElevatedStudents = 0,
      periodUniqueNegativeStudents = 0;

  final String? activeWeekKey;
  final String? activeWeekLabel;
  final int elevatedStudentCount;
  final int watchStudentCount;
  final int singleDayNegativeCount;
  final int totalNegativeLogStudents;
  final int periodUniqueElevatedStudents;
  final int periodUniqueNegativeStudents;

  factory EmotionalActivityElevatedSummary.fromJson(
    Map<String, dynamic> json,
  ) => EmotionalActivityElevatedSummary(
    activeWeekKey: json['activeWeekKey']?.toString(),
    activeWeekLabel: json['activeWeekLabel']?.toString(),
    elevatedStudentCount: _integer(json['elevatedStudentCount'], 0),
    watchStudentCount: _integer(json['watchStudentCount'], 0),
    singleDayNegativeCount: _integer(json['singleDayNegativeCount'], 0),
    totalNegativeLogStudents: _integer(json['totalNegativeLogStudents'], 0),
    periodUniqueElevatedStudents: _integer(
      json['periodUniqueElevatedStudents'],
      0,
    ),
    periodUniqueNegativeStudents: _integer(
      json['periodUniqueNegativeStudents'],
      0,
    ),
  );
}

class EmotionalActivityWeeklyTrend {
  const EmotionalActivityWeeklyTrend({
    required this.weekKey,
    required this.label,
    required this.suppressed,
    required this.activityShare,
    required this.averageMoodLevel,
    required this.dominantMoodKey,
    required this.dominantMoodLabel,
    required this.strainedShare,
    required this.valenceBreakdown,
    required this.moodBreakdown,
    this.eventCount = 0,
    this.userCount = 0,
  });

  final String weekKey;
  final String label;
  final bool suppressed;
  final double? activityShare;
  final double? averageMoodLevel;
  final String? dominantMoodKey;
  final String? dominantMoodLabel;
  final double? strainedShare;
  final int eventCount;
  final int userCount;
  final List<EmotionalActivityBucket> valenceBreakdown;
  final List<EmotionalActivityBucket> moodBreakdown;

  factory EmotionalActivityWeeklyTrend.fromJson(Map<String, dynamic> json) {
    final isSuppressed = json['suppressed'] == true;
    return EmotionalActivityWeeklyTrend(
      weekKey: json['weekKey']?.toString() ?? '',
      label: json['label']?.toString() ?? 'Week',
      suppressed: isSuppressed,
      activityShare: isSuppressed
          ? null
          : _nullableNumber(json['activityShare']),
      averageMoodLevel: isSuppressed
          ? null
          : _nullableNumber(json['averageMoodLevel']),
      dominantMoodKey: isSuppressed
          ? null
          : json['dominantMoodKey']?.toString(),
      dominantMoodLabel: isSuppressed
          ? null
          : json['dominantMoodLabel']?.toString(),
      strainedShare: isSuppressed
          ? null
          : _nullableNumber(json['strainedShare']),
      eventCount: _integer(json['eventCount'], 0),
      userCount: _integer(json['userCount'], 0),
      valenceBreakdown: isSuppressed
          ? const []
          : _list(
              json['valenceBreakdown'],
            ).map(EmotionalActivityBucket.fromJson).toList(growable: false),
      moodBreakdown: isSuppressed
          ? const []
          : _list(
              json['moodBreakdown'],
            ).map(EmotionalActivityBucket.fromJson).toList(growable: false),
    );
  }
}

class EmotionalActivityElevationSignal {
  const EmotionalActivityElevationSignal({
    required this.key,
    required this.label,
    required this.severity,
    required this.currentWeekLabel,
    required this.baselineLabel,
    required this.currentPercentage,
    required this.baselinePercentage,
    required this.deltaPoints,
    required this.weekOverWeekDelta,
    required this.summary,
  });

  final String key;
  final String label;
  final String severity;
  final String currentWeekLabel;
  final String baselineLabel;
  final double currentPercentage;
  final double baselinePercentage;
  final double deltaPoints;
  final double? weekOverWeekDelta;
  final String summary;

  bool get isElevated => severity == 'elevated';
  bool get isWatch => severity == 'watch';
  bool get isImproving => severity == 'improving';

  factory EmotionalActivityElevationSignal.fromJson(
    Map<String, dynamic> json,
  ) => EmotionalActivityElevationSignal(
    key: json['key']?.toString() ?? '',
    label: json['label']?.toString() ?? 'Mood',
    severity: json['severity']?.toString() ?? 'stable',
    currentWeekLabel: json['currentWeekLabel']?.toString() ?? '',
    baselineLabel: json['baselineLabel']?.toString() ?? 'Prior baseline',
    currentPercentage: _number(json['currentPercentage']),
    baselinePercentage: _number(json['baselinePercentage']),
    deltaPoints: _number(json['deltaPoints']),
    weekOverWeekDelta: _nullableNumber(json['weekOverWeekDelta']),
    summary: json['summary']?.toString() ?? '',
  );
}

class EmotionalActivityWeekdayBucket {
  const EmotionalActivityWeekdayBucket({
    required this.key,
    required this.label,
    required this.activityShare,
    required this.strainedShare,
    required this.dominantMoodLabel,
    required this.suppressed,
    this.eventCount = 0,
    this.userCount = 0,
  });

  final String key;
  final String label;
  final double? activityShare;
  final double? strainedShare;
  final String? dominantMoodLabel;
  final bool suppressed;
  final int eventCount;
  final int userCount;

  factory EmotionalActivityWeekdayBucket.fromJson(Map<String, dynamic> json) {
    final isSuppressed = json['suppressed'] == true;
    return EmotionalActivityWeekdayBucket(
      key: json['key']?.toString() ?? '',
      label: json['label']?.toString() ?? '',
      activityShare: isSuppressed
          ? null
          : _nullableNumber(json['activityShare']),
      strainedShare: isSuppressed
          ? null
          : _nullableNumber(json['strainedShare']),
      dominantMoodLabel: isSuppressed
          ? null
          : json['dominantMoodLabel']?.toString(),
      suppressed: isSuppressed,
      eventCount: _integer(json['eventCount'], 0),
      userCount: _integer(json['userCount'], 0),
    );
  }
}

class EmotionalActivityMoodEngagement {
  const EmotionalActivityMoodEngagement({
    required this.averageMoodLevel,
    required this.avgCheckInsPerParticipant,
    required this.repeatParticipantRate,
    required this.entryMethodBreakdown,
  });

  final double? averageMoodLevel;
  final double? avgCheckInsPerParticipant;
  final double? repeatParticipantRate;
  final List<EmotionalActivityBucket> entryMethodBreakdown;

  factory EmotionalActivityMoodEngagement.fromJson(Map<String, dynamic> json) =>
      EmotionalActivityMoodEngagement(
        averageMoodLevel: _nullableNumber(json['averageMoodLevel']),
        avgCheckInsPerParticipant: _nullableNumber(
          json['avgCheckInsPerParticipant'],
        ),
        repeatParticipantRate: _nullableNumber(json['repeatParticipantRate']),
        entryMethodBreakdown: _list(
          json['entryMethodBreakdown'],
        ).map(EmotionalActivityBucket.fromJson).toList(growable: false),
      );
}

class EmotionalActivityReport {
  const EmotionalActivityReport({
    required this.status,
    required this.suppressed,
    required this.suppressionThreshold,
    required this.suppressionReason,
    required this.sourceScopeKey,
    required this.sourceScopeLabel,
    required this.schoolYear,
    required this.dateRangeLabel,
    required this.participationRate,
    required this.appUserCohortShare,
    required this.dominantValenceLabel,
    required this.hasMixedCategories,
    required this.moodCheckInShare,
    required this.assessmentShare,
    required this.departmentOptions,
    required this.valenceBreakdown,
    required this.moodBreakdown,
    required this.assessmentBreakdown,
    required this.periodTrends,
    required this.departmentCoverageNote,
    this.dominantMoodLabel,
    this.dominantMoodShare,
    this.dataSummary = const EmotionalActivityDataSummary.empty(),
    this.elevatedUsersSummary = const EmotionalActivityElevatedSummary.empty(),
    this.weeklyStudentLogs = const [],
    this.defaultStudentLogWeekKey,
    this.weeklyTrends = const [],
    this.elevatedMoodSignals = const [],
    this.weekdayBreakdown = const [],
    this.moodEngagement,
    this.actionableInsights = const [],
  });

  const EmotionalActivityReport.empty()
    : status = 'no_data',
      suppressed = false,
      suppressionThreshold = 10,
      suppressionReason = null,
      sourceScopeKey = 'all',
      sourceScopeLabel = 'Mood check-ins & assessments',
      schoolYear = '',
      dateRangeLabel = 'Selected period',
      participationRate = null,
      appUserCohortShare = null,
      dominantValenceLabel = null,
      dominantMoodLabel = null,
      dominantMoodShare = null,
      hasMixedCategories = false,
      moodCheckInShare = null,
      assessmentShare = null,
      dataSummary = const EmotionalActivityDataSummary.empty(),
      elevatedUsersSummary = const EmotionalActivityElevatedSummary.empty(),
      weeklyStudentLogs = const [],
      defaultStudentLogWeekKey = null,
      departmentOptions = const [],
      valenceBreakdown = const [],
      moodBreakdown = const [],
      assessmentBreakdown = const [],
      periodTrends = const [],
      weeklyTrends = const [],
      elevatedMoodSignals = const [],
      weekdayBreakdown = const [],
      moodEngagement = null,
      actionableInsights = const [],
      departmentCoverageNote = '';

  final String status;
  final bool suppressed;
  final int suppressionThreshold;
  final String? suppressionReason;
  final String sourceScopeKey;
  final String sourceScopeLabel;
  final String schoolYear;
  final String dateRangeLabel;
  final double? participationRate;
  final double? appUserCohortShare;
  final String? dominantValenceLabel;
  final String? dominantMoodLabel;
  final double? dominantMoodShare;
  final bool hasMixedCategories;
  final double? moodCheckInShare;
  final double? assessmentShare;
  final EmotionalActivityDataSummary dataSummary;
  final EmotionalActivityElevatedSummary elevatedUsersSummary;
  final List<EmotionalActivityWeeklyStudentGroup> weeklyStudentLogs;
  final String? defaultStudentLogWeekKey;
  final List<ReportFilterOption> departmentOptions;
  final List<EmotionalActivityBucket> valenceBreakdown;
  final List<EmotionalActivityBucket> moodBreakdown;
  final List<EmotionalActivityBucket> assessmentBreakdown;
  final List<EmotionalActivityBucket> periodTrends;
  final List<EmotionalActivityWeeklyTrend> weeklyTrends;
  final List<EmotionalActivityElevationSignal> elevatedMoodSignals;
  final List<EmotionalActivityWeekdayBucket> weekdayBreakdown;
  final EmotionalActivityMoodEngagement? moodEngagement;
  final List<String> actionableInsights;
  final String departmentCoverageNote;

  bool get isReady => status == 'ready' && !suppressed;
  bool get isEmpty => status == 'no_data';

  factory EmotionalActivityReport.fromJson(Map<String, dynamic> json) =>
      EmotionalActivityReport(
        status: json['status']?.toString() ?? 'no_data',
        suppressed: json['suppressed'] == true,
        suppressionThreshold: _integer(json['suppressionThreshold'], 10),
        suppressionReason: json['suppressionReason']?.toString(),
        sourceScopeKey: json['sourceScopeKey']?.toString() ?? 'all',
        sourceScopeLabel:
            json['sourceScopeLabel']?.toString() ??
            'Mood check-ins & assessments',
        schoolYear: json['schoolYear']?.toString() ?? '',
        dateRangeLabel: json['dateRangeLabel']?.toString() ?? 'Selected period',
        participationRate: _nullableNumber(json['participationRate']),
        appUserCohortShare: _nullableNumber(json['appUserCohortShare']),
        dominantValenceLabel: json['dominantValenceLabel']?.toString(),
        dominantMoodLabel: json['dominantMoodLabel']?.toString(),
        dominantMoodShare: _nullableNumber(json['dominantMoodShare']),
        hasMixedCategories: json['hasMixedCategories'] == true,
        moodCheckInShare: _nullableNumber(json['moodCheckInShare']),
        assessmentShare: _nullableNumber(json['assessmentShare']),
        dataSummary: json['dataSummary'] is Map
            ? EmotionalActivityDataSummary.fromJson(_map(json['dataSummary']))
            : const EmotionalActivityDataSummary.empty(),
        elevatedUsersSummary: json['elevatedUsersSummary'] is Map
            ? EmotionalActivityElevatedSummary.fromJson(
                _map(json['elevatedUsersSummary']),
              )
            : const EmotionalActivityElevatedSummary.empty(),
        weeklyStudentLogs: _list(json['weeklyStudentLogs'])
            .map(EmotionalActivityWeeklyStudentGroup.fromJson)
            .toList(growable: false),
        defaultStudentLogWeekKey: json['defaultStudentLogWeekKey']?.toString(),
        departmentOptions: _options(json['departmentOptions']),
        valenceBreakdown: _list(
          json['valenceBreakdown'],
        ).map(EmotionalActivityBucket.fromJson).toList(growable: false),
        moodBreakdown: _list(
          json['moodBreakdown'],
        ).map(EmotionalActivityBucket.fromJson).toList(growable: false),
        assessmentBreakdown: _list(
          json['assessmentBreakdown'],
        ).map(EmotionalActivityBucket.fromJson).toList(growable: false),
        periodTrends: _list(
          json['periodTrends'],
        ).map(EmotionalActivityBucket.fromJson).toList(growable: false),
        weeklyTrends: _list(
          json['weeklyTrends'],
        ).map(EmotionalActivityWeeklyTrend.fromJson).toList(growable: false),
        elevatedMoodSignals: _list(json['elevatedMoodSignals'])
            .map(EmotionalActivityElevationSignal.fromJson)
            .toList(growable: false),
        weekdayBreakdown: _list(
          json['weekdayBreakdown'],
        ).map(EmotionalActivityWeekdayBucket.fromJson).toList(growable: false),
        moodEngagement: json['moodEngagement'] is Map
            ? EmotionalActivityMoodEngagement.fromJson(
                _map(json['moodEngagement']),
              )
            : null,
        actionableInsights: (json['actionableInsights'] as List<dynamic>? ?? [])
            .map((item) => item?.toString().trim() ?? '')
            .where((item) => item.isNotEmpty)
            .toList(growable: false),
        departmentCoverageNote:
            json['departmentCoverageNote']?.toString() ?? '',
      );
}

double? _nullableNumber(Object? value) => value == null ? null : _number(value);

class ReportDateRange {
  const ReportDateRange({
    required this.startDate,
    required this.endDate,
    required this.label,
  });
  final DateTime? startDate;
  final DateTime? endDate;
  final String label;
  factory ReportDateRange.fromJson(Map<String, dynamic> json) =>
      ReportDateRange(
        startDate: DateTime.tryParse(json['startDate']?.toString() ?? ''),
        endDate: DateTime.tryParse(json['endDate']?.toString() ?? ''),
        label: json['label']?.toString() ?? 'Selected period',
      );
}

class ReportComparison {
  const ReportComparison({
    required this.schoolYear,
    required this.totalAppointments,
    required this.uniqueStudentsServed,
    required this.counselingReach,
    required this.completionRate,
  });
  final String schoolYear;
  final int totalAppointments;
  final int uniqueStudentsServed;
  final double counselingReach;
  final double completionRate;
  factory ReportComparison.fromJson(Map<String, dynamic> json) =>
      ReportComparison(
        schoolYear: json['schoolYear']?.toString() ?? '',
        totalAppointments: _integer(json['totalAppointments'], 0),
        uniqueStudentsServed: _integer(json['uniqueStudentsServed'], 0),
        counselingReach: _number(json['counselingReach']),
        completionRate: _number(json['completionRate']),
      );
}

class ReportTrendPoint {
  const ReportTrendPoint({
    required this.schoolYear,
    required this.totalAppointments,
    required this.uniqueStudentsServed,
    required this.counselingReach,
    required this.completedAppointments,
  });
  final String schoolYear;
  final int totalAppointments;
  final int uniqueStudentsServed;
  final double counselingReach;
  final int completedAppointments;
  factory ReportTrendPoint.fromJson(Map<String, dynamic> json) =>
      ReportTrendPoint(
        schoolYear: json['schoolYear']?.toString() ?? '',
        totalAppointments: _integer(json['totalAppointments'], 0),
        uniqueStudentsServed: _integer(json['uniqueStudentsServed'], 0),
        counselingReach: _number(json['counselingReach']),
        completedAppointments: _integer(json['completedAppointments'], 0),
      );
}

class CounselingPopulationConfig {
  const CounselingPopulationConfig({
    required this.schoolYear,
    required this.departments,
    required this.populations,
    required this.configured,
    required this.totalPopulation,
    required this.years,
    required this.status,
  });

  final String schoolYear;
  final List<String> departments;
  final Map<String, int> populations;
  final bool configured;
  final int totalPopulation;
  final List<AcademicYearRecord> years;
  final String status;

  bool get isReportable => status == 'current' || status == 'closed';

  AcademicYearRecord? get preferredReportableYear {
    final currentByPeriod = years
        .where((y) => y.periodState() == AcademicYearPeriodState.current)
        .firstOrNull;
    if (currentByPeriod != null) return currentByPeriod;
    final currentByStatus = years.where((y) => y.isCurrent).firstOrNull;
    if (currentByStatus != null) return currentByStatus;
    final closed = years.where((y) => y.isClosed).toList()
      ..sort((a, b) => b.schoolYear.compareTo(a.schoolYear));
    return closed.firstOrNull;
  }

  factory CounselingPopulationConfig.fromJson(Map<String, dynamic> json) {
    final rawPopulations = json['populations'];
    final populations = <String, int>{};
    if (rawPopulations is Map) {
      for (final entry in rawPopulations.entries) {
        final value = entry.value;
        if (value is num && value > 0) {
          populations[entry.key.toString()] = value.toInt();
        }
      }
    }
    return CounselingPopulationConfig(
      schoolYear: json['schoolYear']?.toString() ?? '',
      departments: json['departments'] is List
          ? (json['departments'] as List)
                .map((item) => item.toString())
                .where((item) => item.isNotEmpty)
                .toList(growable: false)
          : const [],
      populations: populations,
      configured: json['configured'] == true,
      totalPopulation: _integer(json['totalPopulation'], 0),
      status: normalizeAcademicYearStatus(json['status']),
      years: json['years'] is List
          ? (json['years'] as List)
                .whereType<Map>()
                .map(
                  (item) => AcademicYearRecord.fromJson(
                    Map<String, dynamic>.from(item),
                  ),
                )
                .toList(growable: false)
          : const [],
    );
  }
}

const Set<String> _validAcademicYearStatuses = <String>{
  'current',
  'planned',
  'closed',
  'voided',
};

String normalizeAcademicYearStatus(Object? raw) {
  final value = raw?.toString().trim().toLowerCase() ?? '';
  if (_validAcademicYearStatuses.contains(value)) {
    return value;
  }
  return 'unknown';
}

DateTime manilaDateTime([DateTime? now]) =>
    (now ?? DateTime.now()).toUtc().add(const Duration(hours: 8));

String manilaTodayDateKey([DateTime? now]) {
  final manila = manilaDateTime(now);
  return '${manila.year.toString().padLeft(4, '0')}-'
      '${manila.month.toString().padLeft(2, '0')}-'
      '${manila.day.toString().padLeft(2, '0')}';
}

int manilaCurrentSchoolStartYear([DateTime? now]) {
  final manila = manilaDateTime(now);
  return manila.month >= 6 ? manila.year : manila.year - 1;
}

enum AcademicYearPeriodState {
  current,
  planned,
  upcoming,
  closed,
  voided,
  unknown,
}

class AcademicYearRecord {
  const AcademicYearRecord({
    required this.schoolYear,
    required this.startDate,
    required this.endDate,
    required this.status,
    this.revision = 0,
    this.voidReason = '',
  });

  final String schoolYear;
  final String startDate;
  final String endDate;
  final String status;
  final int revision;
  final String voidReason;

  bool get isCurrent => status == 'current';
  bool get isPlanned => status == 'planned';
  bool get isClosed => status == 'closed';
  bool get isVoided => status == 'voided';
  bool get isUnknown => !isCurrent && !isPlanned && !isClosed && !isVoided;

  AcademicYearPeriodState periodState({DateTime? now}) {
    if (isVoided) return AcademicYearPeriodState.voided;
    if (isClosed) return AcademicYearPeriodState.closed;
    if (isPlanned) return AcademicYearPeriodState.planned;
    if (isUnknown) return AcademicYearPeriodState.unknown;
    final todayKey = manilaTodayDateKey(now);
    if (startDate.isNotEmpty && todayKey.compareTo(startDate) < 0) {
      return AcademicYearPeriodState.upcoming;
    }
    return AcademicYearPeriodState.current;
  }

  factory AcademicYearRecord.fromJson(Map<String, dynamic> json) =>
      AcademicYearRecord(
        schoolYear: json['schoolYear']?.toString() ?? '',
        startDate: json['startDate']?.toString() ?? '',
        endDate: json['endDate']?.toString() ?? '',
        status: normalizeAcademicYearStatus(json['status']),
        revision: _integer(json['revision'], 0),
        voidReason: json['voidReason']?.toString() ?? '',
      );
}

List<ReportPercentageItem> _percentageItems(Object? value) =>
    _list(value).map(ReportPercentageItem.fromJson).toList(growable: false);

List<ReportFilterOption> _options(Object? value) =>
    _list(value).map(ReportFilterOption.fromJson).toList(growable: false);

List<Map<String, dynamic>> _list(Object? value) {
  if (value is! List) return const [];
  return value
      .whereType<Map>()
      .map((item) => Map<String, dynamic>.from(item))
      .toList();
}

Map<String, dynamic> _map(Object? value) =>
    value is Map ? Map<String, dynamic>.from(value) : const {};

double _number(Object? value) {
  final parsed = value is num
      ? value.toDouble()
      : double.tryParse(value?.toString() ?? '') ?? 0;
  if (!parsed.isFinite) return 0;
  return parsed.clamp(0, double.infinity).toDouble();
}

int _integer(Object? value, int fallback) => value is num
    ? value.toInt()
    : int.tryParse(value?.toString() ?? '') ?? fallback;

Map<String, int> _integerMap(Object? value) {
  if (value is! Map) return const {};
  return {
    for (final entry in value.entries)
      if (entry.value is num)
        entry.key.toString(): (entry.value as num).toInt(),
  };
}
