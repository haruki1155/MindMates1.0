import assert from "node:assert/strict";
import test from "node:test";

import {
  buildEmotionalActivityReport,
  censorStudentName,
  MIN_EMOTIONAL_COHORT_SIZE,
} from "./emotional_activity_report";

type Rec = Record<string, unknown>;

function makeUsers(
  count: number,
  overrides: (index: number) => Rec = () => ({}),
): Array<{id: string; data: Rec}> {
  return Array.from({length: count}, (_, i) => ({
    id: `u-${i + 1}`,
    data: {
      accessRole: "appUser",
      populationRole: "student",
      fullName: `Student Name ${i + 1}`,
      schoolId: `2026${String(i + 1).padStart(4, "0")}`,
      email: `2026${String(i + 1).padStart(4, "0")}@students.mindmate.local`,
      department: "College of Computing",
      collegeId: "ccs",
      course: "BSIT",
      yearLevel: "2nd Year",
      ...overrides(i),
    },
  }));
}

function makeMoods(
  count: number,
  overrides: (index: number) => Rec = () => ({}),
): Rec[] {
  return Array.from({length: count}, (_, i) => ({
    userId: `u-${i + 1}`,
    level: i % 2 === 0 ? 5 : 2,
    label: i % 2 === 0 ? "Great" : "Stressed",
    note: `PRIVATE_JOURNAL_TEXT_${i + 1}`,
    expressionModelVersion: "justinshenk_fer_tflite_v1",
    photoUrl: `https://example.invalid/face-${i + 1}.jpg`,
    occurredAt: "2026-09-10T08:00:00+08:00", // Thu
    ...overrides(i),
  }));
}

test("MIN_EMOTIONAL_COHORT_SIZE remains exported as 10 (small-sample threshold)", () => {
  assert.equal(MIN_EMOTIONAL_COHORT_SIZE, 10);
});

test("returns no_data when no approved records match filters", () => {
  const report = buildEmotionalActivityReport({
    users: makeUsers(12),
    moodEntries: [],
    moods: [],
    assessments: [],
    range: {
      start: new Date("2026-06-01T00:00:00+08:00"),
      end: new Date("2027-06-01T00:00:00+08:00"),
      label: "Academic year 2026-2027",
    },
    schoolYear: "2026-2027",
  });

  assert.equal(report.status, "no_data");
  assert.equal(report.suppressed, false);
  assert.equal(report.participationRate, null);
  assert.equal(report.dataSummary.uniqueParticipants, 0);
  assert.equal(report.dataSummary.totalRecords, 0);
  assert.equal(report.dataSummary.isSmallSample, false);
  assert.deepEqual(report.valenceBreakdown, []);
  assert.deepEqual(report.moodBreakdown, []);
  assert.deepEqual(report.assessmentBreakdown, []);
  assert.deepEqual(report.periodTrends, []);
  assert.deepEqual(report.weeklyStudentLogs, []);
});

test("shows real unsuppressed counts and percentages for small cohorts (< 10 users) with small-sample flag and zero note leakage", () => {
  const moodEntries = [
    {
      userId: "u-1",
      level: 5,
      label: "Great",
      note: "SENSITIVE_NOTE_SHOULD_NEVER_LEAK",
      photoUrl: "https://example.invalid/face-1.jpg",
      occurredAt: "2026-09-07T09:00:00+08:00", // Mon
    },
    {
      userId: "u-2",
      level: 2,
      label: "Stressed",
      note: "PRIVATE_JOURNAL_U2",
      occurredAt: "2026-09-08T09:00:00+08:00", // Tue
    },
    {
      userId: "u-3",
      level: 1,
      label: "Sad",
      occurredAt: "2026-09-09T09:00:00+08:00", // Wed
    },
    {
      userId: "u-4",
      level: 3,
      label: "Tired",
      occurredAt: "2026-09-10T09:00:00+08:00", // Thu
    },
  ];

  const report = buildEmotionalActivityReport({
    users: makeUsers(15),
    moodEntries,
    moods: [],
    assessments: [],
    range: {
      start: new Date("2026-06-01T00:00:00+08:00"),
      end: new Date("2027-06-01T00:00:00+08:00"),
      label: "Academic year 2026-2027",
    },
    schoolYear: "2026-2027",
    configuredPopulation: 100,
    source: "mood",
  });

  assert.equal(report.status, "ready");
  assert.equal(report.suppressed, false);
  assert.equal(report.dataSummary.isSmallSample, true);
  assert.equal(report.dataSummary.uniqueParticipants, 4);
  assert.equal(report.dataSummary.totalRecords, 4);
  assert.equal(report.dataSummary.moodCheckInCount, 4);
  assert.equal(report.participationRate, 4);

  // Every bucket is unsuppressed and sums to 100%.
  assert.equal(report.moodBreakdown.length, 4);
  assert.ok(report.moodBreakdown.every((b) => !b.suppressed && b.percentage === 25 && b.eventCount === 1 && b.userCount === 1));
  const valencePctSum = report.valenceBreakdown.reduce((s, b) => s + (b.percentage ?? 0), 0);
  assert.equal(valencePctSum, 100);

  // Private notes, photo URLs, and synthetic emails never appear anywhere in output.
  const serialized = JSON.stringify(report);
  assert.ok(!serialized.includes("SENSITIVE_NOTE"));
  assert.ok(!serialized.includes("PRIVATE_JOURNAL"));
  assert.ok(!serialized.includes("face-1.jpg"));
  assert.ok(!serialized.includes("@students.mindmate.local"));
});

test("builds Monday-Saturday weekly negative mood log, strictly excludes Sunday, separates Tired, and classifies Elevated/Watch/Logged tiers", () => {
  const users = makeUsers(5, (i) => ({
    fullName: ["Ana Reyes", "Ben Cruz", "Cara Lim", "Dan Uy", "Eva Tan"][i],
    schoolId: i === 4 ? "" : `2026000${i + 1}`,
    email: i === 4 ? "20260099@students.mindmate.local" : `2026000${i + 1}@students.mindmate.local`,
  }));

  // Week of Nov 16-21, 2026 (Mon Nov 16 .. Sat Nov 21; Sun Nov 22 MUST be excluded!)
  const moodEntries: Rec[] = [
    // Ana (u-1): 3 distinct negative days Mon, Wed, Sat -> ELEVATED!
    // Also logs Okay earlier on Mon -> negative mood must win the Mon day pill!
    {userId: "u-1", label: "Okay", level: 4, occurredAt: "2026-11-16T08:00:00+08:00"}, // Mon
    {userId: "u-1", label: "Stressed", level: 2, note: "SECRET_ANA", occurredAt: "2026-11-16T14:00:00+08:00"}, // Mon
    {userId: "u-1", label: "Sad", level: 1, occurredAt: "2026-11-18T10:00:00+08:00"}, // Wed
    {userId: "u-1", label: "Angry", level: 1, occurredAt: "2026-11-21T15:00:00+08:00"}, // Sat

    // Ben (u-2): 2 distinct negative days Tue, Thu + Tired on Fri -> WATCH (Tired not counted as negative)
    {userId: "u-2", label: "Stressed", level: 2, occurredAt: "2026-11-17T09:00:00+08:00"}, // Tue
    {userId: "u-2", label: "Stressed", level: 2, occurredAt: "2026-11-19T09:00:00+08:00"}, // Thu
    {userId: "u-2", label: "Tired", level: 3, occurredAt: "2026-11-20T09:00:00+08:00"}, // Fri

    // Cara (u-3): ONLY Sunday negative moods (Sun Nov 22) -> MUST NOT appear in Mon-Sat negative log!
    {userId: "u-3", label: "Sad", level: 1, occurredAt: "2026-11-22T10:00:00+08:00"}, // Sun (excluded!)
    {userId: "u-3", label: "Angry", level: 1, occurredAt: "2026-11-22T16:00:00+08:00"}, // Sun (excluded!)

    // Dan (u-4): ONLY Tired across Mon-Thu -> Low Energy, NOT negative -> MUST NOT appear in negative log!
    {userId: "u-4", label: "Tired", level: 3, occurredAt: "2026-11-16T09:00:00+08:00"},
    {userId: "u-4", label: "Tired", level: 3, occurredAt: "2026-11-17T09:00:00+08:00"},
    {userId: "u-4", label: "Tired", level: 3, occurredAt: "2026-11-18T09:00:00+08:00"},

    // Eva (u-5): 1 negative day on Fri (with student number extracted from synthetic email) -> LOGGED
    {userId: "u-5", label: "Sad", level: 1, occurredAt: "2026-11-20T11:00:00+08:00"}, // Fri
  ];

  const assessments: Rec[] = [
    {
      userId: "u-1",
      verificationStatus: "verified",
      result: {profileStatus: "supportMayHelp", domainResults: []},
      createdAt: "2026-11-18T12:00:00+08:00",
    },
  ];

  const report = buildEmotionalActivityReport({
    users,
    moodEntries,
    moods: [],
    assessments,
    range: {
      start: new Date("2026-11-01T00:00:00+08:00"),
      end: new Date("2026-11-30T00:00:00+08:00"),
      label: "November 2026",
    },
    schoolYear: "2026-2027",
    source: "all",
  });

  // Sunday exclusion checks
  assert.equal(report.dataSummary.sundayExcludedCount, 2);
  assert.equal(report.weekdayBreakdown.length, 6);
  assert.deepEqual(
    report.weekdayBreakdown.map((d) => d.label),
    ["Mon", "Tue", "Wed", "Thu", "Fri", "Sat"],
  );

  // Weekly negative mood log checks
  assert.equal(report.weeklyStudentLogs.length, 1);
  const weekGroup = report.weeklyStudentLogs[0];
  assert.equal(weekGroup.weekKey, "2026-11-16");
  assert.equal(weekGroup.weekLabel, "Nov 16-21, 2026 (Mon-Sat)");
  assert.equal(weekGroup.elevatedCount, 1);
  assert.equal(weekGroup.watchCount, 1);
  assert.equal(weekGroup.loggedCount, 1);
  assert.equal(weekGroup.totalStudents, 3);
  assert.deepEqual(
    weekGroup.students.map((s) => [s.displayName, s.elevationTier, s.negativeDaysCount]),
    [
      ["A*** R***", "elevated", 3],
      ["B*** C***", "watch", 2],
      ["E*** T***", "logged", 1],
    ],
  );
  // Raw full student names must never leak in the Emotional Activity payload.
  const serializedReport = JSON.stringify(report);
  for (const rawName of ["Ana Reyes", "Ben Cruz", "Eva Tan"]) {
    assert.ok(!serializedReport.includes(rawName), `Uncensored name leaked: ${rawName}`);
  }

  // Ana details: Mon pill prioritizes Stressed over Okay; dailyStrip has exactly 6 days Mon-Sat; assessment attached.
  const ana = weekGroup.students[0];
  assert.equal(ana.dailyStrip.length, 6);
  assert.deepEqual(
    ana.dailyStrip.map((d) => d.dayLabel),
    ["Mon", "Tue", "Wed", "Thu", "Fri", "Sat"],
  );
  assert.equal(ana.dailyStrip[0].dominantMoodKey, "stressed");
  assert.equal(ana.dailyStrip[0].hasNegative, true);
  assert.equal(ana.dailyStrip[0].checkInCount, 2);
  assert.equal(ana.dailyStrip[5].dominantMoodKey, "angry");
  assert.equal(ana.hasStrainedAssessment, true);
  assert.equal(ana.latestAssessmentBandLabel, "Support May Help");

  // Ben details: Fri shows Tired (hasLog=true, hasNegative=false).
  const ben = weekGroup.students[1];
  assert.equal(ben.dailyStrip[4].dominantMoodKey, "tired");
  assert.equal(ben.dailyStrip[4].hasLog, true);
  assert.equal(ben.dailyStrip[4].hasNegative, false);

  // Eva details: studentNumber extracted cleanly from synthetic email without leaking synthetic domain.
  const eva = weekGroup.students[2];
  assert.equal(eva.studentNumber, "20260099");
  assert.ok(!JSON.stringify(report).includes("@students.mindmate.local"));
  assert.ok(!JSON.stringify(report).includes("SECRET_ANA"));

  // Elevated summary matches active week.
  assert.equal(report.elevatedUsersSummary.elevatedStudentCount, 1);
  assert.equal(report.elevatedUsersSummary.watchStudentCount, 1);
  assert.equal(report.elevatedUsersSummary.singleDayNegativeCount, 1);
  assert.equal(report.defaultStudentLogWeekKey, "2026-11-16");
});

test("aggregates approved sources accurately without exposing raw notes, responses, or synthetic emails", () => {
  const users = makeUsers(24, (i) => ({
    populationRole: i < 20 ? "student" : i < 22 ? "teaching" : "",
    department: i < 22 ? "College of Computing" : "",
  }));
  const moodEntries = makeMoods(20, (i) => ({
    level: i < 10 ? 5 : 2,
    label: i < 10 ? "Great" : "Custom Unsanitized Text PII",
  }));
  const legacyMoods = [
    {userId: "u-21", level: 4, label: "Okay", occurredAt: "2026-09-12T08:00:00+08:00"},
    {userId: "u-22", level: 4, label: "Okay", dateKey: "2026-09-15"},
    {userId: "u-23", level: 1, label: "Sad", archivedAt: "2026-09-15T00:00:00Z", createdAt: "2026-09-14T00:00:00Z"},
    {userId: "counselor-1", level: 1, label: "Angry", createdAt: "2026-09-14T00:00:00Z"},
  ];
  const assessments = Array.from({length: 20}, (_, i) => ({
    userId: `u-${i + 1}`,
    schemaVersion: "assessment_record_v4",
    verificationStatus: "verified",
    result: {
      profileStatus: i < 10 ? "generallySupported" : "supportMayHelp",
      domainResults: [
        {
          domainId: "emotionalWellbeing",
          status: i < 10 ? "supported" : "supportMayHelp",
          isScorable: true,
        },
      ],
    },
    responses: [{itemId: "q1", secretAnswer: "NEVER_LEAK"}],
    counselorSummary: "CLINICAL_TEXT_NEVER_LEAK",
    createdAt: "2026-09-18T09:00:00+08:00",
  }));
  assessments.push(
    {
      userId: "u-24",
      schemaVersion: "assessment_record_v4",
      verificationStatus: "verified",
      privacyOptOut: true,
      result: {profileStatus: "supportMayHelp", domainResults: []},
      responses: [],
      counselorSummary: "OPT_OUT_SECRET",
      createdAt: "2026-09-18T09:00:00+08:00",
    } as unknown as (typeof assessments)[number],
  );

  const report = buildEmotionalActivityReport({
    users,
    moodEntries,
    moods: legacyMoods,
    assessments,
    range: {
      start: new Date("2026-06-01T00:00:00+08:00"),
      end: new Date("2027-06-01T00:00:00+08:00"),
      label: "Academic year 2026-2027",
    },
    schoolYear: "2026-2027",
    configuredPopulation: 44,
    source: "all",
  });

  assert.equal(report.status, "ready");
  assert.equal(report.suppressed, false);
  assert.equal(report.hasMixedCategories, true);
  assert.equal(report.participationRate, 50);
  assert.equal(report.dataSummary.uniqueParticipants, 22);
  assert.equal(report.dataSummary.moodCheckInCount, 22);
  assert.equal(report.dataSummary.assessmentCount, 20);
  assert.ok(report.valenceBreakdown.some((b) => b.key === "positive" && b.percentage !== null));
  const serialized = JSON.stringify(report);
  for (const forbidden of [
    "Custom Unsanitized Text PII",
    "NEVER_LEAK",
    "CLINICAL_TEXT_NEVER_LEAK",
    "OPT_OUT_SECRET",
    "PRIVATE_JOURNAL_TEXT",
    "counselor-1",
    "@students.mindmate.local",
  ]) {
    assert.ok(!serialized.includes(forbidden), `Leaked forbidden string: ${forbidden}`);
  }
});

test("filters strictly by college/department, source, userCategory, and academic year without leakage", () => {
  const users = [
    ...Array.from({length: 5}, (_, i) => ({
      id: `n-${i + 1}`,
      data: {
        accessRole: "appUser",
        populationRole: "student",
        fullName: `Nursing Student ${i + 1}`,
        department: "College of Nursing",
        collegeId: "con",
      },
    })),
    ...Array.from({length: 5}, (_, i) => ({
      id: `e-${i + 1}`,
      data: {
        accessRole: "appUser",
        populationRole: "teaching",
        fullName: `Engineering Faculty ${i + 1}`,
        department: "College of Engineering",
        collegeId: "coe",
      },
    })),
  ];
  const moodEntries = [
    ...Array.from({length: 5}, (_, i) => ({
      userId: `n-${i + 1}`,
      level: 5,
      label: "Great",
      occurredAt: "2025-09-10T08:00:00+08:00",
    })),
    ...Array.from({length: 5}, (_, i) => ({
      userId: `e-${i + 1}`,
      level: 1,
      label: "Sad",
      occurredAt: "2026-09-10T08:00:00+08:00",
    })),
  ];

  const historicalNursing = buildEmotionalActivityReport({
    users,
    moodEntries,
    moods: [],
    assessments: [],
    range: {
      start: new Date("2025-06-01T00:00:00+08:00"),
      end: new Date("2026-06-01T00:00:00+08:00"),
      label: "Academic year 2025-2026",
    },
    schoolYear: "2025-2026",
    department: "college of nursing",
    userCategory: "student",
    source: "mood",
    configuredPopulation: 50,
  });

  assert.equal(historicalNursing.status, "ready");
  assert.equal(historicalNursing.participationRate, 10);
  assert.deepEqual(
    historicalNursing.valenceBreakdown.map((b) => [b.key, b.percentage, b.eventCount]),
    [["positive", 100, 5]],
  );
  assert.ok(!historicalNursing.moodBreakdown.some((b) => b.key === "sad"));
  assert.ok(!JSON.stringify(historicalNursing).includes("Engineering Faculty"));
});

test("excludes draft, rejected, and unscorable assessments cleanly while reporting exact source split", () => {
  const users = makeUsers(12, (i) => ({
    populationRole: i < 10 ? "student" : "",
    department: i < 10 ? "College of Nursing" : "",
  }));
  const moodEntries = makeMoods(12, () => ({level: 5, label: "Great"}));
  const assessments = [
    {
      userId: "u-1",
      schemaVersion: "assessment_record_v4",
      verificationStatus: "verified",
      result: {
        profileStatus: "generallySupported",
        domainResults: [{domainId: "emotionalWellbeing", status: "supportMayHelp", isScorable: false}],
      },
      createdAt: "2026-09-10T08:00:00+08:00",
    },
    {
      userId: "u-2",
      schemaVersion: "assessment_record_v4",
      status: "draft",
      result: {profileStatus: "supportMayHelp"},
      createdAt: "2026-09-10T08:00:00+08:00",
    },
    {
      userId: "u-3",
      schemaVersion: "assessment_record_v4",
      verificationStatus: "rejected",
      result: {profileStatus: "supportMayHelp"},
      createdAt: "2026-09-10T08:00:00+08:00",
    },
  ];

  const report = buildEmotionalActivityReport({
    users,
    moodEntries,
    moods: [],
    assessments,
    range: {
      start: new Date("2026-06-01T00:00:00+08:00"),
      end: new Date("2027-06-01T00:00:00+08:00"),
      label: "Academic year 2026-2027",
    },
    schoolYear: "2026-2027",
    source: "all",
  });

  assert.equal(report.status, "ready");
  // 12 mood check-ins + 1 valid verified assessment (draft & rejected excluded).
  assert.equal(report.dataSummary.moodCheckInCount, 12);
  assert.equal(report.dataSummary.assessmentCount, 1);
  assert.equal(report.moodCheckInShare, 92.3);
  assert.equal(report.assessmentShare, 7.7);
  assert.deepEqual(
    report.assessmentBreakdown.map((b) => [b.key, b.eventCount, b.percentage]),
    [["supported", 1, 100]],
  );
  assert.ok(report.departmentCoverageNote.includes("unspecified role or college"));
});

test("excludes staff and admin role token variants from emotional activity aggregation", () => {
  const users = [
    ...makeUsers(5),
    {id: "staff-space", data: {role: "portal staff", populationRole: "student"}},
    {id: "staff-hyphen", data: {role: "portal-staff", populationRole: "student"}},
    {id: "super-admin", data: {role: "super_admin", populationRole: "student"}},
    {id: "conflict-admin", data: {accessRole: "appUser", role: "admin", populationRole: "student"}},
  ];
  const moodEntries = [
    ...makeMoods(5, () => ({level: 5, label: "Great"})),
    {userId: "staff-space", level: 1, label: "Sad", occurredAt: "2026-09-10T08:00:00+08:00"},
    {userId: "staff-hyphen", level: 1, label: "Sad", occurredAt: "2026-09-10T08:00:00+08:00"},
    {userId: "super-admin", level: 1, label: "Sad", occurredAt: "2026-09-10T08:00:00+08:00"},
    {userId: "conflict-admin", level: 1, label: "Sad", occurredAt: "2026-09-10T08:00:00+08:00"},
  ];

  const report = buildEmotionalActivityReport({
    users,
    moodEntries,
    moods: [],
    assessments: [],
    range: {
      start: new Date("2026-06-01T00:00:00+08:00"),
      end: new Date("2027-06-01T00:00:00+08:00"),
      label: "Academic year 2026-2027",
    },
    schoolYear: "2026-2027",
    source: "mood",
  });

  assert.equal(report.status, "ready");
  assert.deepEqual(
    report.valenceBreakdown.map((b) => [b.key, b.percentage, b.eventCount]),
    [["positive", 100, 5]],
  );
  assert.deepEqual(report.weeklyStudentLogs, []);
});

test("computes weekly Manila Mon-Sat trends, flags elevated Stressed mood vs rolling baseline, deduplicates, and supports pre-range lookback", () => {
  const users = makeUsers(25);
  const moodEntries: Array<Record<string, unknown>> = [];

  // Lookback Week 0 (Oct 26-31, 2026 Mon-Sat): 15 Great (60%), 10 Stressed (40%)
  for (let i = 0; i < 25; i++) {
    moodEntries.push({
      userId: `u-${i + 1}`,
      clientRequestId: `w0-u-${i + 1}`,
      label: i < 15 ? "Great" : "Stressed",
      level: i < 15 ? 5 : 2,
      occurredAt: "2026-10-28T09:00:00+08:00", // Wed
    });
  }

  // Week 1 (Nov 2-7, 2026 Mon-Sat): 15 Great (60%), 10 Stressed (40%)
  for (let i = 0; i < 25; i++) {
    moodEntries.push({
      userId: `u-${i + 1}`,
      clientRequestId: `w1-u-${i + 1}`,
      label: i < 15 ? "Great" : "Stressed",
      level: i < 15 ? 5 : 2,
      entryMethod: i < 15 ? "manual" : "expression_assisted",
      expressionAssistUsed: i >= 15,
      note: "Private sensitive journal note must never leak",
      occurredAt: "2026-11-04T09:00:00+08:00", // Wed
    });
  }

  // Week 2 (Nov 9-14, 2026 Mon-Sat): 10 Great (40%), 15 Stressed (60% -> +20.0 pts vs 40% baseline => elevated!)
  for (let i = 0; i < 25; i++) {
    moodEntries.push({
      userId: `u-${i + 1}`,
      clientRequestId: `w2-u-${i + 1}`,
      label: i < 10 ? "Great" : "Stressed",
      level: i < 10 ? 5 : 2,
      entryMethod: "manual",
      occurredAt: "2026-11-11T09:00:00+08:00", // Wed
    });
  }

  // Duplicate entry in legacy moods with same clientRequestId must be deduplicated.
  const duplicateLegacy = [
    {
      userId: "u-1",
      clientRequestId: "w2-u-1",
      label: "Great",
      level: 5,
      occurredAt: "2026-11-11T09:00:00+08:00",
    },
  ];

  const report = buildEmotionalActivityReport({
    users,
    moodEntries,
    moods: duplicateLegacy,
    assessments: [],
    range: {
      start: new Date("2026-11-01T00:00:00+08:00"),
      end: new Date("2026-11-30T00:00:00+08:00"),
      label: "November 2026",
    },
    schoolYear: "2026-2027",
    source: "mood",
  });

  assert.equal(report.status, "ready");
  assert.equal(report.weeklyTrends.length, 2);
  assert.deepEqual(
    report.weeklyTrends.map((w) => [w.weekKey, w.label, w.eventCount, w.userCount]),
    [
      ["2026-11-02", "Nov 2-7, 2026 (Mon-Sat)", 25, 25],
      ["2026-11-09", "Nov 9-14, 2026 (Mon-Sat)", 25, 25],
    ],
  );
  assert.equal(report.weeklyTrends[0].dominantMoodLabel, "Great");
  assert.equal(report.weeklyTrends[1].dominantMoodLabel, "Stressed");
  assert.equal(report.weeklyTrends[1].strainedShare, 60);

  const stressedSignal = report.elevatedMoodSignals.find((s) => s.key === "stressed");
  assert.ok(stressedSignal);
  assert.equal(stressedSignal.severity, "elevated");
  assert.equal(stressedSignal.currentPercentage, 60);
  assert.equal(stressedSignal.baselinePercentage, 40);
  assert.equal(stressedSignal.deltaPoints, 20);
  assert.equal(stressedSignal.weekOverWeekDelta, 20);

  // Deduplication kept exact 2.0 check-ins per participant (50 / 25), not 51 / 25.
  assert.ok(report.moodEngagement);
  assert.equal(report.moodEngagement.avgCheckInsPerParticipant, 2);
  assert.equal(report.moodEngagement.repeatParticipantRate, 100);
  assert.equal(report.moodEngagement.entryMethodBreakdown.length, 2);

  // Weekday breakdown has 6 Mon-Sat buckets with Wed at 100%.
  assert.equal(report.weekdayBreakdown.length, 6);
  const wed = report.weekdayBreakdown.find((d) => d.key === "3_wed");
  assert.ok(wed);
  assert.equal(wed.eventCount, 50);
  assert.equal(wed.activityShare, 100);

  // Actionable insights populated and raw journal note never appears anywhere in report JSON.
  assert.ok(report.actionableInsights.length >= 2);
  assert.ok(!JSON.stringify(report).includes("Private sensitive journal note"));
});

test("accurately ingests legacy moods with missing userId, duck-typed timestamps, mood aliases, empty staffAccountStatus, and tracks lastRecordAt", () => {
  const users = [
    {
      id: "legacy-u-1",
      data: {
        accessRole: "student",
        populationRole: "student",
        staffAccountStatus: "",
        fullName: "Legacy Student One",
        department: "College of Nursing",
      },
    },
    {
      id: "legacy-u-2",
      data: {
        accessRole: "appUser",
        populationRole: "student",
        fullName: "Legacy Student Two",
        department: "College of Nursing",
      },
    },
  ];
  const legacyMoods: Rec[] = [
    {
      // Missing userId -> extracted from daily_{uid}_{YYYYMMDD}; alias "Anxious" -> "Stressed"; duck-typed Timestamp.
      id: "daily_legacy-u-1_20261125",
      label: "Anxious",
      level: 2,
      createdAt: {toDate: () => new Date("2026-11-25T10:30:00+08:00")},
    },
    {
      // Uses uid + serialized {_seconds} + alias "Happy" -> "Great".
      id: "daily_legacy-u-2_20261129",
      uid: "legacy-u-2",
      label: "Happy",
      level: 5,
      timestamp: {_seconds: Math.floor(new Date("2026-11-29T14:00:00+08:00").getTime() / 1000)},
    },
  ];

  const report = buildEmotionalActivityReport({
    users,
    moodEntries: [],
    moods: legacyMoods,
    assessments: [],
    range: {
      start: new Date("2026-06-01T00:00:00+08:00"),
      end: new Date("2027-06-01T00:00:00+08:00"),
      label: "Academic year 2026-2027",
    },
    schoolYear: "2026-2027",
    source: "mood",
  });

  assert.equal(report.status, "ready");
  assert.equal(report.dataSummary.payloadVersion, 2);
  assert.equal(report.dataSummary.uniqueParticipants, 2);
  assert.equal(report.dataSummary.moodCheckInCount, 2);
  // Sunday Nov 29 is counted in overall moodBreakdown and sundayExcludedCount=1.
  assert.equal(report.dataSummary.sundayExcludedCount, 1);
  assert.equal(report.dataSummary.lastRecordAt, new Date("2026-11-29T14:00:00+08:00").toISOString());
  assert.deepEqual(
    report.moodBreakdown.map((b) => [b.key, b.eventCount]),
    [
      ["great", 1],
      ["stressed", 1],
    ],
  );
  // Only Mon-Sat negative entry (Wed Nov 25) enters weeklyStudentLogs with censored name.
  assert.equal(report.weeklyStudentLogs.length, 1);
  assert.equal(report.weeklyStudentLogs[0].students[0].displayName, "L*** S*** O***");
  assert.ok(!JSON.stringify(report).includes("Legacy Student One"));
});

test("censorStudentName masks each name word idempotently without leaking length or emails", () => {
  assert.equal(censorStudentName("Maria Clara"), "M*** C***");
  assert.equal(censorStudentName("Juan M. Dela Cruz"), "J*** M*** D*** C***");
  assert.equal(censorStudentName("Anne-Marie O'Brien"), "A***-M*** O***");
  assert.equal(censorStudentName("José Ñ. Rizal"), "J*** Ñ*** R***");
  assert.equal(censorStudentName("Santos, Ana Marie"), "S***, A*** M***");
  // Idempotent on already-censored names
  assert.equal(censorStudentName("M*** C***"), "M*** C***");
  // Generic fallback & blank strings
  assert.equal(censorStudentName("Student"), "Student");
  assert.equal(censorStudentName("   "), "Student");
  // Email domain stripped
  assert.equal(censorStudentName("maria.clara@example.edu"), "m***");
});
