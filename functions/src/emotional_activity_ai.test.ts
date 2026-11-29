import assert from "node:assert/strict";
import test from "node:test";

import {
  buildAnalyticsPrompt,
  buildAnonymizedAnalyticsDigest,
  CampusEmotionalSnapshot,
  EmotionalActivityAiBrief,
  generateEmotionalActivityAiBriefCore,
  resolveMemoryScope,
} from "./emotional_activity_ai";
import {buildReportAnalytics} from "./report_generation";

function sampleReport() {
  const users = [
    {
      id: "stu-secret-uid-1",
      data: {
        accessRole: "appUser",
        populationRole: "student",
        fullName: "Maria Clara Confidential",
        schoolId: "20268888",
        email: "20268888@students.mindmate.local",
        department: "College of Nursing",
        collegeId: "con",
        course: "BS Nursing",
        yearLevel: "3rd Year",
      },
    },
    {
      id: "stu-secret-uid-2",
      data: {
        accessRole: "appUser",
        populationRole: "student",
        fullName: "Juan Dela Cruz Private",
        schoolId: "20267777",
        email: "20267777@students.mindmate.local",
        department: "College of Nursing",
        collegeId: "con",
        course: "BS Nursing",
        yearLevel: "2nd Year",
      },
    },
  ];
  const moodEntries = [
    {
      id: "m1",
      userId: "stu-secret-uid-1",
      label: "Stressed",
      level: 2,
      note: "SUPER_PRIVATE_JOURNAL_ENTRY_NEVER_SEND_TO_GEMINI",
      occurredAt: "2026-11-23T09:00:00+08:00",
    },
    {
      id: "m2",
      userId: "stu-secret-uid-1",
      label: "Sad",
      level: 1,
      occurredAt: "2026-11-25T09:00:00+08:00",
    },
    {
      id: "m3",
      userId: "stu-secret-uid-1",
      label: "Angry",
      level: 1,
      occurredAt: "2026-11-27T09:00:00+08:00",
    },
    {
      id: "m4",
      userId: "stu-secret-uid-2",
      label: "Great",
      level: 5,
      occurredAt: "2026-11-24T09:00:00+08:00",
    },
  ];

  return buildReportAnalytics(
    users,
    [],
    new Date("2026-11-29T12:00:00+08:00"),
    {emotionalSource: "all"},
    {
      schoolYear: "2026-2027",
      startDate: "2026-06-01",
      endDate: "2027-05-31",
      departments: ["College of Nursing"],
      populations: {"College of Nursing": 100},
      configured: true,
      totalPopulation: 100,
      years: [],
    },
    {moodEntries},
  );
}

test("buildAnonymizedAnalyticsDigest and Gemini prompt contain zero student PII (RA 10173)", () => {
  const report = sampleReport();
  // Confirm the underlying portal log censors Maria Clara's name...
  assert.equal(report.emotionalActivity.weeklyStudentLogs.length, 1);
  assert.equal(
    report.emotionalActivity.weeklyStudentLogs[0].students[0].displayName,
    "M*** C*** C***",
  );
  assert.ok(!JSON.stringify(report.emotionalActivity).includes("Maria Clara"));

  // ...and the AI digest and prompt MUST NEVER contain any names (even censored) or journal notes!
  const digest = buildAnonymizedAnalyticsDigest(report);
  const prompt = buildAnalyticsPrompt(digest, []);
  const combined = `${JSON.stringify(digest)}\n${prompt}`;

  for (const forbidden of [
    "Maria Clara",
    "M*** C*** C***",
    "Juan Dela Cruz",
    "J*** D*** C*** P***",
    "20268888",
    "20267777",
    "stu-secret-uid-1",
    "stu-secret-uid-2",
    "@students.mindmate.local",
    "SUPER_PRIVATE_JOURNAL",
  ]) {
    assert.ok(!combined.includes(forbidden), `Leaked PII into AI prompt: ${forbidden}`);
  }
  assert.equal(digest.elevatedCounts.elevatedStudentCount, 1);
  assert.equal(digest.totalRecords, 4);
  assert.equal(digest.uniqueParticipants, 2);
});

test("resolveMemoryScope isolates Counselor scopes from institutional and college scopes", () => {
  const inst = resolveMemoryScope({
    restrictByCollege: false,
    appointmentDepartment: "all",
    collegeLabel: "All colleges & departments",
  });
  const col = resolveMemoryScope({
    restrictByCollege: true,
    appointmentDepartment: "college of nursing",
    collegeLabel: "College of Nursing",
    assignedCollegeIds: ["con"],
  });
  const counselorAll = resolveMemoryScope({
    restrictByCollege: true,
    appointmentDepartment: "all",
    collegeLabel: "All colleges & departments",
    assignedCollegeIds: ["con", "cas"],
  });
  assert.equal(inst.scopeKey, "institution_all");
  assert.equal(col.scopeKey, "college_college_of_nursing");
  assert.ok(counselorAll.scopeKey.startsWith("counselor_"));
  assert.notEqual(counselorAll.scopeKey, inst.scopeKey);
});

test("generateEmotionalActivityAiBriefCore runs Gemini, preserves Campus Memory tags, caches, and falls back gracefully", async () => {
  const report = sampleReport();
  const savedSnapshots = new Map<string, CampusEmotionalSnapshot>([
    [
      "2026_2027__institution_all__2026_11_23",
      {
        snapshotId: "2026_2027__institution_all__2026_11_23",
        schoolYear: "2026-2027",
        scopeKey: "institution_all",
        scopeLabel: "All colleges & departments",
        weekKey: "2026-11-23",
        weekLabel: "Nov 23-28, 2026 (Mon-Sat)",
        totalRecords: 2,
        uniqueParticipants: 1,
        averageMoodLevel: 2.5,
        negativeShare: 50,
        dominantMoodLabel: "Stressed",
        elevatedStudentCount: 0,
        watchStudentCount: 1,
        singleDayNegativeCount: 0,
        peakStrainDay: "Mon",
        contextTags: ["Midterm Exams"],
        contextNote: "Midterm exam week",
        updatedAt: "2026-11-24T00:00:00.000Z",
        updatedByRole: "counselor",
      },
    ],
  ]);
  const cache = new Map<string, EmotionalActivityAiBrief>();

  let geminiCalls = 0;
  const fakeGemini = async () => {
    geminiCalls += 1;
    return {
      model: "gemini-3.8-flash",
      narrative: {
        headline: "Stress rose during Midterm Exams week with 1 elevated student.",
        executiveSummary: "Across 4 live check-ins from 2 active users, 75% were negative.",
        keyPatterns: ["1 student hit 3+ negative days Mon-Sat during Midterm Exams."],
        memoryComparison: "Matches prior Midterm Exams snapshot saved in Campus Memory.",
        recommendedActions: ["Check in with the elevated student via PACC counseling."],
        confidenceNote: "Small group of 2 active users.",
      },
    };
  };

  // First call invokes Gemini and preserves existing Midterm Exams tag on the merged snapshot.
  const first = await generateEmotionalActivityAiBriefCore({
    report,
    scopeKey: "institution_all",
    scopeLabel: "All colleges & departments",
    actorRole: "admin",
    forceRefresh: false,
    existingSnapshots: [...savedSnapshots.values()],
    persistSnapshots: async (snaps) => {
      for (const s of snaps) savedSnapshots.set(s.snapshotId, s);
    },
    readCache: async (id) => cache.get(id) ?? null,
    writeCache: async (id, b) => {
      cache.set(id, b);
    },
    generator: fakeGemini,
    projectId: "mindmate-staging",
  });

  assert.equal(first.provider, "gemini");
  assert.equal(first.cached, false);
  assert.equal(geminiCalls, 1);
  assert.deepEqual(first.memorySnapshots[0].contextTags, ["Midterm Exams"]);
  assert.equal(first.memorySnapshots[0].contextNote, "Midterm exam week");
  assert.equal(first.memorySnapshots[0].totalRecords, 4);

  // Second call without forceRefresh hits cache (zero extra Gemini calls).
  const second = await generateEmotionalActivityAiBriefCore({
    report,
    scopeKey: "institution_all",
    scopeLabel: "All colleges & departments",
    actorRole: "admin",
    forceRefresh: false,
    existingSnapshots: [...savedSnapshots.values()],
    persistSnapshots: async (snaps) => {
      for (const s of snaps) savedSnapshots.set(s.snapshotId, s);
    },
    readCache: async (id) => cache.get(id) ?? null,
    writeCache: async (id, b) => {
      cache.set(id, b);
    },
    generator: fakeGemini,
    projectId: "mindmate-staging",
  });
  assert.equal(second.cached, true);
  assert.equal(geminiCalls, 1);

  // When Gemini fails, falls back gracefully to deterministic structured brief.
  const fallback = await generateEmotionalActivityAiBriefCore({
    report,
    scopeKey: "institution_all",
    scopeLabel: "All colleges & departments",
    actorRole: "admin",
    forceRefresh: true,
    existingSnapshots: [...savedSnapshots.values()],
    persistSnapshots: async (snaps) => {
      for (const s of snaps) savedSnapshots.set(s.snapshotId, s);
    },
    readCache: async (id) => cache.get(id) ?? null,
    writeCache: async (id, b) => {
      cache.set(id, b);
    },
    generator: async () => {
      throw new Error("vertex_timeout");
    },
    projectId: "mindmate-staging",
  });
  assert.equal(fallback.provider, "fallback");
  assert.ok(fallback.headline.includes("1 student"));
  assert.ok(fallback.recommendedActions.length >= 2);
});
