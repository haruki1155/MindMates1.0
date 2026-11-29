import {createHash} from "node:crypto";
import {GoogleGenAI, ThinkingLevel} from "@google/genai";
import {getApps, initializeApp} from "firebase-admin/app";
import {getFirestore} from "firebase-admin/firestore";
import * as logger from "firebase-functions/logger";
import {HttpsError, onCall} from "firebase-functions/v2/https";

import {assertNotFirstLogin, configuredSuperAdminUid, requireClinical} from "./access";
import {AUDIT_CATEGORIES, actorName, writeAuditBatch} from "./audit";
import {EmotionalActivityReport} from "./emotional_activity_report";
import {GEMINI_MINDAID_MODEL} from "./mind_aid_llm/mind_aid_llm_models";
import {computeAuthorizedReportAnalytics, ReportAnalytics} from "./report_generation";

if (!getApps().length) initializeApp();
const db = getFirestore();

export const CAMPUS_CONTEXT_TAGS = [
  "Midterm Exams",
  "Final Exams",
  "Enrollment / Start of Term",
  "Clinical / OJT Duty",
  "Thesis / Capstone Deadlines",
  "School Event / Foundation",
  "Weather / Class Suspension",
  "Holiday Break",
] as const;

const ALLOWED_CAMPUS_TAGS = new Set<string>(CAMPUS_CONTEXT_TAGS);

export interface CampusEmotionalSnapshot {
  snapshotId: string;
  schoolYear: string;
  scopeKey: string;
  scopeLabel: string;
  weekKey: string;
  weekLabel: string;
  totalRecords: number;
  uniqueParticipants: number;
  averageMoodLevel: number | null;
  negativeShare: number | null;
  dominantMoodLabel: string | null;
  elevatedStudentCount: number;
  watchStudentCount: number;
  singleDayNegativeCount: number;
  peakStrainDay: string | null;
  contextTags: string[];
  contextNote: string;
  updatedAt: string;
  updatedByRole: string;
}

export interface AnonymizedEmotionalDigest {
  schoolYear: string;
  periodLabel: string;
  collegeLabel: string;
  programLabel: string;
  userCategoryLabel: string;
  sourceScopeLabel: string;
  uniqueParticipants: number;
  totalRecords: number;
  moodCheckInCount: number;
  assessmentCount: number;
  sundayExcludedCount: number;
  isSmallSample: boolean;
  averageMoodLevel: number | null;
  avgCheckInsPerParticipant: number | null;
  repeatParticipantRate: number | null;
  dominantMoodLabel: string | null;
  dominantMoodShare: number | null;
  valenceBreakdown: Array<{label: string; eventCount: number; userCount: number; percentage: number | null}>;
  moodBreakdown: Array<{label: string; eventCount: number; userCount: number; percentage: number | null}>;
  assessmentBreakdown: Array<{label: string; eventCount: number; userCount: number; percentage: number | null}>;
  weekdayBreakdown: Array<{
    label: string;
    eventCount: number;
    activityShare: number | null;
    strainedShare: number | null;
    dominantMoodLabel: string | null;
  }>;
  weeklyTrends: Array<{
    weekKey: string;
    label: string;
    eventCount: number;
    userCount: number;
    averageMoodLevel: number | null;
    strainedShare: number | null;
    dominantMoodLabel: string | null;
  }>;
  elevatedCounts: {
    activeWeekKey: string | null;
    activeWeekLabel: string | null;
    elevatedStudentCount: number;
    watchStudentCount: number;
    singleDayNegativeCount: number;
    totalNegativeLogStudents: number;
    periodUniqueElevatedStudents: number;
  };
  cohortShifts: Array<{
    label: string;
    severity: string;
    currentPercentage: number;
    baselinePercentage: number;
    deltaPoints: number;
  }>;
}

export interface EmotionalActivityAiBrief {
  headline: string;
  executiveSummary: string;
  keyPatterns: string[];
  memoryComparison: string;
  recommendedActions: string[];
  confidenceNote: string;
  disclaimer: string;
  provider: "gemini" | "fallback";
  model: string;
  generatedAt: string;
  cached: boolean;
  scopeKey: string;
  scopeLabel: string;
  memorySnapshotsUsed: number;
  memorySnapshots: CampusEmotionalSnapshot[];
}

type AiRawNarrative = {
  headline: string;
  executiveSummary: string;
  keyPatterns: string[];
  memoryComparison: string;
  recommendedActions: string[];
  confidenceNote: string;
};

export type GeminiBriefGenerator = (input: {
  digest: AnonymizedEmotionalDigest;
  memorySnapshots: CampusEmotionalSnapshot[];
  projectId: string;
}) => Promise<{narrative: AiRawNarrative; model: string}>;

const MANDATORY_DISCLAIMER =
  "AI summary generated solely from anonymized aggregate PACC metrics (zero student names, numbers, or journal notes leave Firebase). Use for proactive campus planning and counselor support — not clinical diagnosis (RA 10173 / RA 11036).";

function text(value: unknown): string {
  return typeof value === "string" ? value.trim() : "";
}

function slug(value: string): string {
  const cleaned = value
    .trim()
    .toLowerCase()
    .replace(/[^a-z0-9]+/g, "_")
    .replace(/^_+|_+$/g, "");
  return cleaned.slice(0, 64) || "all";
}

function currentProjectId(): string {
  return (process.env.GCLOUD_PROJECT ?? process.env.GOOGLE_CLOUD_PROJECT ?? "").trim();
}

export function resolveMemoryScope(input: {
  restrictByCollege: boolean;
  appointmentDepartment: string;
  collegeLabel: string;
  assignedCollegeIds?: string[];
}): {scopeKey: string; scopeLabel: string} {
  const dept = input.appointmentDepartment.trim().toLowerCase();
  if (dept && dept !== "all") {
    return {
      scopeKey: `college_${slug(dept)}`,
      scopeLabel: input.collegeLabel || input.appointmentDepartment,
    };
  }
  if (input.restrictByCollege) {
    const ids = [...(input.assignedCollegeIds ?? [])]
      .map((id) => id.trim().toLowerCase())
      .filter(Boolean)
      .sort();
    const digest = createHash("sha256").update(ids.join("|")).digest("hex").slice(0, 12);
    return {
      scopeKey: `counselor_${digest}`,
      scopeLabel: "Assigned colleges",
    };
  }
  return {
    scopeKey: "institution_all",
    scopeLabel: "All colleges & departments",
  };
}

/**
 * Extracts strictly anonymized institutional statistics from a computed report.
 * NEVER reads individual student logs (`weeklyStudentLogs[].students`), names,
 * student numbers, user IDs, emails, journal notes, or photos.
 */
export function buildAnonymizedAnalyticsDigest(report: ReportAnalytics): AnonymizedEmotionalDigest {
  const emotional: EmotionalActivityReport = report.emotionalActivity;
  const summary = emotional.dataSummary;
  const elevated = emotional.elevatedUsersSummary;

  return {
    schoolYear: emotional.schoolYear || report.population.schoolYear,
    periodLabel: emotional.dateRangeLabel || report.filters.periodLabel,
    collegeLabel: report.filters.collegeLabel || report.appointments.departmentScopeLabel,
    programLabel: report.filters.programLabel || "All programs",
    userCategoryLabel: report.filters.userCategoryLabel || report.users.scopeLabel,
    sourceScopeLabel: emotional.sourceScopeLabel,
    uniqueParticipants: summary.uniqueParticipants,
    totalRecords: summary.totalRecords,
    moodCheckInCount: summary.moodCheckInCount,
    assessmentCount: summary.assessmentCount,
    sundayExcludedCount: summary.sundayExcludedCount,
    isSmallSample: summary.isSmallSample,
    averageMoodLevel: emotional.moodEngagement?.averageMoodLevel ?? null,
    avgCheckInsPerParticipant: emotional.moodEngagement?.avgCheckInsPerParticipant ?? null,
    repeatParticipantRate: emotional.moodEngagement?.repeatParticipantRate ?? null,
    dominantMoodLabel: emotional.dominantMoodLabel,
    dominantMoodShare: emotional.dominantMoodShare,
    valenceBreakdown: emotional.valenceBreakdown.map((b) => ({
      label: b.label,
      eventCount: b.eventCount,
      userCount: b.userCount,
      percentage: b.percentage,
    })),
    moodBreakdown: emotional.moodBreakdown.map((b) => ({
      label: b.label,
      eventCount: b.eventCount,
      userCount: b.userCount,
      percentage: b.percentage,
    })),
    assessmentBreakdown: emotional.assessmentBreakdown.map((b) => ({
      label: b.label,
      eventCount: b.eventCount,
      userCount: b.userCount,
      percentage: b.percentage,
    })),
    weekdayBreakdown: emotional.weekdayBreakdown.map((d) => ({
      label: d.label,
      eventCount: d.eventCount,
      activityShare: d.activityShare,
      strainedShare: d.strainedShare,
      dominantMoodLabel: d.dominantMoodLabel,
    })),
    weeklyTrends: emotional.weeklyTrends.slice(-8).map((w) => ({
      weekKey: w.weekKey,
      label: w.label,
      eventCount: w.eventCount,
      userCount: w.userCount,
      averageMoodLevel: w.averageMoodLevel,
      strainedShare: w.strainedShare,
      dominantMoodLabel: w.dominantMoodLabel,
    })),
    elevatedCounts: {
      activeWeekKey: elevated.activeWeekKey,
      activeWeekLabel: elevated.activeWeekLabel,
      elevatedStudentCount: elevated.elevatedStudentCount,
      watchStudentCount: elevated.watchStudentCount,
      singleDayNegativeCount: elevated.singleDayNegativeCount,
      totalNegativeLogStudents: elevated.totalNegativeLogStudents,
      periodUniqueElevatedStudents: elevated.periodUniqueElevatedStudents,
    },
    cohortShifts: emotional.elevatedMoodSignals.slice(0, 5).map((s) => ({
      label: s.label,
      severity: s.severity,
      currentPercentage: s.currentPercentage,
      baselinePercentage: s.baselinePercentage,
      deltaPoints: s.deltaPoints,
    })),
  };
}

export function buildSnapshotsFromReport(input: {
  report: ReportAnalytics;
  scopeKey: string;
  scopeLabel: string;
  actorRole: string;
  nowIso: string;
}): CampusEmotionalSnapshot[] {
  const emotional = input.report.emotionalActivity;
  const schoolYear = emotional.schoolYear || input.report.population.schoolYear;
  const studentCountsByWeek = new Map(
    emotional.weeklyStudentLogs.map((g) => [
      g.weekKey,
      {
        elevated: g.elevatedCount,
        watch: g.watchCount,
        logged: g.loggedCount,
      },
    ]),
  );

  const activeDays = emotional.weekdayBreakdown.filter((d) => d.eventCount > 0);
  const peakDay = activeDays.length > 0
    ? [...activeDays].sort(
        (a, b) => (b.strainedShare ?? -1) - (a.strainedShare ?? -1) || b.eventCount - a.eventCount,
      )[0]?.label ?? null
    : null;

  const recentWeeks = emotional.weeklyTrends.slice(-8);
  return recentWeeks.map((week) => {
    const counts = studentCountsByWeek.get(week.weekKey);
    const snapshotId = `${slug(schoolYear)}__${slug(input.scopeKey)}__${slug(week.weekKey)}`;
    return {
      snapshotId,
      schoolYear,
      scopeKey: input.scopeKey,
      scopeLabel: input.scopeLabel,
      weekKey: week.weekKey,
      weekLabel: week.label,
      totalRecords: week.eventCount,
      uniqueParticipants: week.userCount,
      averageMoodLevel: week.averageMoodLevel,
      negativeShare: week.strainedShare,
      dominantMoodLabel: week.dominantMoodLabel,
      elevatedStudentCount: counts?.elevated ?? 0,
      watchStudentCount: counts?.watch ?? 0,
      singleDayNegativeCount: counts?.logged ?? 0,
      peakStrainDay: peakDay,
      contextTags: [],
      contextNote: "",
      updatedAt: input.nowIso,
      updatedByRole: input.actorRole,
    };
  });
}

function normalizeSnapshotDoc(id: string, data: Record<string, unknown>): CampusEmotionalSnapshot {
  const tags = Array.isArray(data.contextTags)
    ? data.contextTags
        .map((t) => text(t))
        .filter((t) => ALLOWED_CAMPUS_TAGS.has(t))
    : [];
  return {
    snapshotId: id,
    schoolYear: text(data.schoolYear),
    scopeKey: text(data.scopeKey),
    scopeLabel: text(data.scopeLabel) || "Selected scope",
    weekKey: text(data.weekKey),
    weekLabel: text(data.weekLabel) || text(data.weekKey),
    totalRecords: typeof data.totalRecords === "number" ? data.totalRecords : 0,
    uniqueParticipants: typeof data.uniqueParticipants === "number" ? data.uniqueParticipants : 0,
    averageMoodLevel: typeof data.averageMoodLevel === "number" ? data.averageMoodLevel : null,
    negativeShare: typeof data.negativeShare === "number" ? data.negativeShare : null,
    dominantMoodLabel: text(data.dominantMoodLabel) || null,
    elevatedStudentCount: typeof data.elevatedStudentCount === "number" ? data.elevatedStudentCount : 0,
    watchStudentCount: typeof data.watchStudentCount === "number" ? data.watchStudentCount : 0,
    singleDayNegativeCount: typeof data.singleDayNegativeCount === "number" ? data.singleDayNegativeCount : 0,
    peakStrainDay: text(data.peakStrainDay) || null,
    contextTags: tags,
    contextNote: text(data.contextNote),
    updatedAt: text(data.updatedAt),
    updatedByRole: text(data.updatedByRole) || "system",
  };
}

export function buildAnalyticsPrompt(
  digest: AnonymizedEmotionalDigest,
  memorySnapshots: CampusEmotionalSnapshot[],
): string {
  const memoryPayload = memorySnapshots.slice(0, 8).map((s) => ({
    schoolYear: s.schoolYear,
    weekKey: s.weekKey,
    weekLabel: s.weekLabel,
    totalRecords: s.totalRecords,
    uniqueParticipants: s.uniqueParticipants,
    averageMoodLevel: s.averageMoodLevel,
    negativeShare: s.negativeShare,
    dominantMoodLabel: s.dominantMoodLabel,
    elevatedStudentCount: s.elevatedStudentCount,
    watchStudentCount: s.watchStudentCount,
    contextTags: s.contextTags,
    contextNote: s.contextNote,
  }));

  return JSON.stringify({
    currentPeriodAnalytics: digest,
    campusMemoryHistory: memoryPayload,
  });
}

const AI_SYSTEM_INSTRUCTION = `You are a concise, practical institutional wellness analytics advisor for a Philippine university's Guidance and Counseling Office (PACC).
You read ONLY anonymized aggregate emotional activity data (Monday-Saturday school weeks, Sunday excluded) and historical Campus Snapshot Memory (including any campus context tags like Midterm Exams, Clinical Duty, or Weather Suspension).

Rules:
1. Write in clear, everyday English that university Admins and Guidance Counselors understand immediately — zero statistical jargon (never write "valence", "pp", "canonical", or "n >= 10").
2. Ground every statement strictly in the numbers provided. Never invent counts, trends, or causes not present in the data.
3. Explicitly compare the current period against campusMemoryHistory when prior snapshots or campus context tags exist, noting any recurring seasonal patterns.
4. If isSmallSample is true (fewer than 10 active participants), remind staff calmly that percentages reflect a small group and cite exact record/user counts.
5. Never diagnose mental health conditions or speculate about individual students. Frame actions around supportive outreach, wellness guides, and PACC scheduling.

Respond ONLY with valid JSON matching this exact schema:
{
  "headline": "One clear sentence summarizing the main takeaway (max 140 chars)",
  "executiveSummary": "2-3 clear plain-English sentences explaining what the live data shows.",
  "keyPatterns": ["2 to 4 concise bullet findings referencing exact counts and percentages"],
  "memoryComparison": "1-2 sentences comparing against remembered prior Mon-Sat campus snapshots and any tagged campus events (or noting this is the first saved baseline week).",
  "recommendedActions": ["2 to 4 practical preventive PACC steps for counselors and administrators"],
  "confidenceNote": "One concise sentence about sample size, data coverage, and Mon-Sat (Sunday excluded) tracking."
}`;

function parseAiNarrative(rawText: string): AiRawNarrative | null {
  const cleaned = rawText
    .trim()
    .replace(/^```(?:json)?\s*/i, "")
    .replace(/\s*```$/i, "")
    .trim();
  let parsed: unknown;
  try {
    parsed = JSON.parse(cleaned);
  } catch {
    return null;
  }
  if (!parsed || typeof parsed !== "object" || Array.isArray(parsed)) return null;
  const obj = parsed as Record<string, unknown>;
  const headline = text(obj.headline);
  const executiveSummary = text(obj.executiveSummary);
  const memoryComparison = text(obj.memoryComparison);
  const confidenceNote = text(obj.confidenceNote);
  const toList = (val: unknown): string[] =>
    Array.isArray(val)
      ? val.map((item) => text(item)).filter(Boolean).slice(0, 5)
      : [];
  const keyPatterns = toList(obj.keyPatterns);
  const recommendedActions = toList(obj.recommendedActions);
  if (!headline || !executiveSummary || keyPatterns.length === 0 || recommendedActions.length === 0) {
    return null;
  }
  return {
    headline,
    executiveSummary,
    keyPatterns,
    memoryComparison: memoryComparison || "This snapshot has been saved to Campus Memory as a baseline for future weekly comparisons.",
    recommendedActions,
    confidenceNote: confidenceNote || "Based on live self-reported check-ins and verified assessments within your access scope.",
  };
}

export async function defaultGeminiBriefGenerator(input: {
  digest: AnonymizedEmotionalDigest;
  memorySnapshots: CampusEmotionalSnapshot[];
  projectId: string;
}): Promise<{narrative: AiRawNarrative; model: string}> {
  if (!input.projectId || process.env.FIRESTORE_EMULATOR_HOST) {
    throw new Error("gemini_unavailable_in_local_env");
  }
  const client = new GoogleGenAI({
    vertexai: true,
    project: input.projectId,
    location: "global",
  });
  const prompt = buildAnalyticsPrompt(input.digest, input.memorySnapshots);
  const response = await Promise.race([
    client.models.generateContent({
      model: GEMINI_MINDAID_MODEL,
      contents: [{role: "user", parts: [{text: prompt}]}],
      config: {
        systemInstruction: AI_SYSTEM_INSTRUCTION,
        responseMimeType: "application/json",
        thinkingConfig: {thinkingLevel: ThinkingLevel.LOW},
      },
    }),
    new Promise<never>((_, reject) =>
      setTimeout(() => reject(new Error("gemini_brief_timeout")), 12000),
    ),
  ]);
  const raw = String(response.text ?? "").trim();
  const narrative = parseAiNarrative(raw);
  if (!narrative) throw new Error("gemini_invalid_json_response");
  return {narrative, model: GEMINI_MINDAID_MODEL};
}

export function buildDeterministicAnalyticsBrief(
  digest: AnonymizedEmotionalDigest,
  memorySnapshots: CampusEmotionalSnapshot[],
): AiRawNarrative {
  const {elevatedCounts} = digest;
  const strainedValence = digest.valenceBreakdown.find((v) =>
    v.label.toLowerCase().includes("negative"),
  );
  const negativeShareText =
    strainedValence?.percentage != null ? `${strainedValence.percentage.toFixed(1)}%` : "0%";
  const topMoodText = digest.dominantMoodLabel
    ? `${digest.dominantMoodLabel}${digest.dominantMoodShare != null ? ` (${digest.dominantMoodShare.toFixed(1)}%)` : ""}`
    : "no dominant mood yet";

  const headline = elevatedCounts.elevatedStudentCount > 0
    ? `${elevatedCounts.elevatedStudentCount} student${elevatedCounts.elevatedStudentCount === 1 ? "" : "s"} hit 3+ negative mood days (${elevatedCounts.activeWeekLabel ?? "latest Mon-Sat week"}); top logged mood is ${digest.dominantMoodLabel ?? "positive"}.`
    : `Overall emotional activity is ${topMoodText} across ${digest.totalRecords} live records from ${digest.uniqueParticipants} active users.`;

  const executiveSummary =
    `Across ${digest.periodLabel} (${digest.collegeLabel}), MindMate fetched ${digest.totalRecords} live records (${digest.moodCheckInCount} mood check-ins and ${digest.assessmentCount} verified assessments) from ${digest.uniqueParticipants} active users. ` +
    `Negative / strained entries (Stressed, Sad, Angry) account for ${negativeShareText} of activity` +
    (digest.averageMoodLevel != null
      ? `, with an average mood score of ${digest.averageMoodLevel.toFixed(2)} out of 5.00.`
      : ".");

  const keyPatterns: string[] = [
    `Most frequently logged mood: ${topMoodText} across ${digest.moodCheckInCount} check-ins.`,
  ];

  if (elevatedCounts.activeWeekLabel) {
    keyPatterns.push(
      `During ${elevatedCounts.activeWeekLabel}, ${elevatedCounts.elevatedStudentCount} student(s) reached Elevated (3+ negative days Mon-Sat), ${elevatedCounts.watchStudentCount} reached Watch (2 days), and ${elevatedCounts.singleDayNegativeCount} logged a single negative day.`,
    );
  }

  const activeDays = digest.weekdayBreakdown.filter((d) => d.eventCount > 0);
  if (activeDays.length > 0) {
    const peakDay = [...activeDays].sort(
      (a, b) => (b.strainedShare ?? -1) - (a.strainedShare ?? -1) || b.eventCount - a.eventCount,
    )[0];
    keyPatterns.push(
      `Monday-Saturday peak strain day is ${peakDay.label} (${(peakDay.strainedShare ?? 0).toFixed(1)}% negative across ${peakDay.eventCount} logs).`,
    );
  }

  if (digest.cohortShifts.length > 0) {
    const shift = digest.cohortShifts[0];
    keyPatterns.push(
      `Week-over-week cohort shift: ${shift.label} moved from ${shift.baselinePercentage.toFixed(1)}% to ${shift.currentPercentage.toFixed(1)}% (${shift.deltaPoints > 0 ? "+" : ""}${shift.deltaPoints.toFixed(1)} points).`,
    );
  }

  // Campus Snapshot Memory comparison
  const taggedPrior = memorySnapshots.filter((s) => s.contextTags.length > 0 || s.contextNote);
  let memoryComparison: string;
  if (memorySnapshots.length >= 2) {
    const latest = memorySnapshots[0];
    const prior = memorySnapshots.slice(1);
    const priorNegVals = prior
      .map((s) => s.negativeShare)
      .filter((v): v is number => v != null);
    const priorAvgNeg = priorNegVals.length > 0
      ? priorNegVals.reduce((sum, v) => sum + v, 0) / priorNegVals.length
      : null;
    const tagSummary = taggedPrior.length > 0
      ? ` Tagged campus context in memory: ${taggedPrior.slice(0, 2).map((s) => `${s.weekLabel} [${s.contextTags.join(", ") || s.contextNote}]`).join("; ")}.`
      : " Tag weeks with campus events (such as Midterms or Clinical Duty) so future AI briefs recognize recurring stress periods.";
    memoryComparison = priorAvgNeg != null && latest.negativeShare != null
      ? `Campus Memory holds ${memorySnapshots.length} Mon-Sat snapshots for this scope: latest negative share (${latest.negativeShare.toFixed(1)}%) vs. prior memory average (${priorAvgNeg.toFixed(1)}%).${tagSummary}`
      : `Campus Memory now tracks ${memorySnapshots.length} Mon-Sat snapshots for this scope.${tagSummary}`;
  } else {
    memoryComparison =
      "This week's anonymized snapshot is now saved in Campus Memory as your baseline. Tag campus events (such as Midterm Exams or Clinical Duty) so future briefs can spot recurring stress patterns.";
  }

  const recommendedActions: string[] = [];
  if (elevatedCounts.elevatedStudentCount > 0) {
    recommendedActions.push(
      `Review the ${elevatedCounts.elevatedStudentCount} Elevated student(s) in the Weekly Negative Mood Log (Mon-Sat) and consider initiating a supportive counselor check-in.`,
    );
  }
  if (activeDays.length > 0) {
    const peakDay = [...activeDays].sort((a, b) => (b.strainedShare ?? -1) - (a.strainedShare ?? -1))[0];
    recommendedActions.push(
      `Schedule proactive PACC wellness reminders or highlight stress-coping guides in Insights Content ahead of ${peakDay.label}.`,
    );
  }
  recommendedActions.push(
    "Add campus event tags to Campus Snapshot Memory (e.g., Midterms, Clinical Duty, Finals) so future AI briefs learn which academic calendar weeks drive higher student stress.",
  );

  const confidenceNote = digest.isSmallSample
    ? `Small group notice: based on ${digest.uniqueParticipants} active users (< 10), so percentages can shift quickly. Weekly negative tracking covers Mon-Sat (${digest.sundayExcludedCount} Sunday check-ins excluded).`
    : `Based on ${digest.totalRecords} live records from ${digest.uniqueParticipants} active users. Weekly negative tracking covers Mon-Sat (${digest.sundayExcludedCount} Sunday check-ins excluded).`;

  return {
    headline,
    executiveSummary,
    keyPatterns,
    memoryComparison,
    recommendedActions,
    confidenceNote,
  };
}

export async function generateEmotionalActivityAiBriefCore(input: {
  report: ReportAnalytics;
  scopeKey: string;
  scopeLabel: string;
  actorRole: string;
  forceRefresh: boolean;
  existingSnapshots: CampusEmotionalSnapshot[];
  persistSnapshots: (snapshots: CampusEmotionalSnapshot[]) => Promise<void>;
  readCache: (cacheId: string) => Promise<EmotionalActivityAiBrief | null>;
  writeCache: (cacheId: string, brief: EmotionalActivityAiBrief) => Promise<void>;
  generator?: GeminiBriefGenerator;
  projectId?: string;
  now?: Date;
}): Promise<EmotionalActivityAiBrief> {
  const nowIso = (input.now ?? new Date()).toISOString();
  const digest = buildAnonymizedAnalyticsDigest(input.report);

  // Merge fresh anonymized weekly metrics with existing campus context tags/notes.
  const existingById = new Map(input.existingSnapshots.map((s) => [s.snapshotId, s]));
  const freshSnapshots = buildSnapshotsFromReport({
    report: input.report,
    scopeKey: input.scopeKey,
    scopeLabel: input.scopeLabel,
    actorRole: input.actorRole,
    nowIso,
  }).map((fresh) => {
    const prev = existingById.get(fresh.snapshotId);
    if (!prev) return fresh;
    return {
      ...fresh,
      contextTags: prev.contextTags,
      contextNote: prev.contextNote,
    };
  });

  if (freshSnapshots.length > 0) {
    await input.persistSnapshots(freshSnapshots);
  }

  // Combine updated snapshots with historical ones for longitudinal memory (newest first, max 8).
  const mergedMap = new Map<string, CampusEmotionalSnapshot>();
  for (const s of input.existingSnapshots) mergedMap.set(s.snapshotId, s);
  for (const s of freshSnapshots) mergedMap.set(s.snapshotId, s);
  const memorySnapshots = [...mergedMap.values()]
    .sort((a, b) => b.weekKey.localeCompare(a.weekKey))
    .slice(0, 8);

  const hashPayload = JSON.stringify({
    scopeKey: input.scopeKey,
    digest,
    memory: memorySnapshots.map((s) => ({
      id: s.snapshotId,
      neg: s.negativeShare,
      rec: s.totalRecords,
      tags: s.contextTags,
      note: s.contextNote,
    })),
  });
  const cacheId = createHash("sha256").update(hashPayload).digest("hex").slice(0, 32);

  if (!input.forceRefresh) {
    const cached = await input.readCache(cacheId);
    if (cached) {
      return {
        ...cached,
        cached: true,
        memorySnapshotsUsed: memorySnapshots.length,
        memorySnapshots,
      };
    }
  }

  const runGenerator = input.generator ?? defaultGeminiBriefGenerator;
  const projectId = input.projectId ?? currentProjectId();

  let narrative: AiRawNarrative;
  let provider: "gemini" | "fallback" = "fallback";
  let model = "structured-analytics-fallback";

  try {
    const generated = await runGenerator({digest, memorySnapshots, projectId});
    narrative = generated.narrative;
    provider = "gemini";
    model = generated.model;
  } catch (err) {
    logger.info("emotional_activity_ai_brief_fallback", {
      reason: err instanceof Error ? err.message : String(err),
      scopeKey: input.scopeKey,
    });
    narrative = buildDeterministicAnalyticsBrief(digest, memorySnapshots);
  }

  const brief: EmotionalActivityAiBrief = {
    ...narrative,
    disclaimer: MANDATORY_DISCLAIMER,
    provider,
    model,
    generatedAt: nowIso,
    cached: false,
    scopeKey: input.scopeKey,
    scopeLabel: input.scopeLabel,
    memorySnapshotsUsed: memorySnapshots.length,
    memorySnapshots,
  };

  await input.writeCache(cacheId, brief);
  return brief;
}

export const generateEmotionalActivityAiBrief = onCall(async (request) => {
  const ctx = await computeAuthorizedReportAnalytics(request);
  const forceRefresh = request.data?.forceRefresh === true;
  const assignedCollegeIds = Array.isArray(ctx.actor.assignedCollegeIds)
    ? ctx.actor.assignedCollegeIds.filter((id): id is string => typeof id === "string" && id.trim().length > 0)
    : [];

  const {scopeKey, scopeLabel} = resolveMemoryScope({
    restrictByCollege: ctx.restrictByCollege,
    appointmentDepartment: ctx.appointmentDepartment,
    collegeLabel: ctx.report.filters.collegeLabel,
    assignedCollegeIds,
  });

  const snapshotCol = db.collection("emotional_activity_snapshots");
  const cacheCol = db.collection("emotional_activity_ai_briefs");

  const existingSnapDocs = await snapshotCol.where("scopeKey", "==", scopeKey).get();
  const existingSnapshots = existingSnapDocs.docs
    .map((doc) => normalizeSnapshotDoc(doc.id, doc.data() as Record<string, unknown>))
    .sort((a, b) => b.weekKey.localeCompare(a.weekKey))
    .slice(0, 12);

  const brief = await generateEmotionalActivityAiBriefCore({
    report: ctx.report,
    scopeKey,
    scopeLabel,
    actorRole: String(ctx.actor.accessRole ?? "admin"),
    forceRefresh,
    existingSnapshots,
    persistSnapshots: async (snapshots) => {
      const batch = db.batch();
      for (const snap of snapshots) {
        batch.set(snapshotCol.doc(snap.snapshotId), snap, {merge: true});
      }
      await batch.commit();
    },
    readCache: async (cacheId) => {
      const doc = await cacheCol.doc(cacheId).get();
      if (!doc.exists) return null;
      const data = doc.data() as Record<string, unknown> | undefined;
      if (!data || !text(data.headline) || !text(data.executiveSummary)) return null;
      return {
        headline: text(data.headline),
        executiveSummary: text(data.executiveSummary),
        keyPatterns: Array.isArray(data.keyPatterns) ? data.keyPatterns.map(text).filter(Boolean) : [],
        memoryComparison: text(data.memoryComparison),
        recommendedActions: Array.isArray(data.recommendedActions) ? data.recommendedActions.map(text).filter(Boolean) : [],
        confidenceNote: text(data.confidenceNote),
        disclaimer: text(data.disclaimer) || MANDATORY_DISCLAIMER,
        provider: data.provider === "gemini" ? "gemini" : "fallback",
        model: text(data.model) || "structured-analytics-fallback",
        generatedAt: text(data.generatedAt),
        cached: true,
        scopeKey,
        scopeLabel,
        memorySnapshotsUsed: existingSnapshots.length,
        memorySnapshots: existingSnapshots,
      };
    },
    writeCache: async (cacheId, item) => {
      const {memorySnapshots: _omitted, ...cacheRecord} = item;
      void _omitted;
      await cacheCol.doc(cacheId).set(cacheRecord, {merge: true});
    },
  });

  const auditBatch = db.batch();
  writeAuditBatch(auditBatch, db, {
    actorId: ctx.uid,
    actorNameSnapshot: actorName(ctx.actor),
    actorRoleSnapshot: String(ctx.actor.accessRole ?? "admin"),
    action: "EMOTIONAL_AI_BRIEF_GENERATED",
    category: AUDIT_CATEGORIES.security,
    targetType: "report",
    targetId: `${ctx.schoolYear}:${scopeKey}`,
    metadata: {
      provider: brief.provider,
      cached: brief.cached,
      memorySnapshotsUsed: brief.memorySnapshotsUsed,
    },
  });
  await auditBatch.commit();

  return {brief};
});

export const saveEmotionalCampusContext = onCall(async (request) => {
  assertNotFirstLogin(request);
  const uid = request.auth?.uid;
  if (!uid) throw new HttpsError("unauthenticated", "Sign in is required.");
  const actor = await requireClinical(uid);
  const restrictByCollege = actor.accessRole === "counselor";
  if (!restrictByCollege) {
    let expectedSuperAdmin = "";
    try {
      expectedSuperAdmin = configuredSuperAdminUid();
    } catch {
      expectedSuperAdmin = "";
    }
    if (actor.accessRole !== "admin" || !expectedSuperAdmin || uid !== expectedSuperAdmin) {
      throw new HttpsError("permission-denied", "Super-administrator access is required.");
    }
  }

  const schoolYear = text(request.data?.schoolYear);
  if (!/^\d{4}-\d{4}$/.test(schoolYear)) {
    throw new HttpsError("invalid-argument", "A valid school year (e.g. 2026-2027) is required.");
  }
  const weekKey = text(request.data?.weekKey);
  if (!/^\d{4}-\d{2}-\d{2}$/.test(weekKey)) {
    throw new HttpsError("invalid-argument", "A valid Mon-Sat week key (YYYY-MM-DD) is required.");
  }
  const weekLabel = text(request.data?.weekLabel).slice(0, 80) || weekKey;
  const appointmentDepartment = (text(request.data?.appointmentDepartment) || "all").toLocaleLowerCase("en-US");
  const collegeLabel = text(request.data?.collegeLabel).slice(0, 120) || "All colleges & departments";

  const assignedCollegeIds = Array.isArray(actor.assignedCollegeIds)
    ? actor.assignedCollegeIds.filter((id): id is string => typeof id === "string" && id.trim().length > 0)
    : [];
  if (restrictByCollege && assignedCollegeIds.length === 0) {
    throw new HttpsError("permission-denied", "Your counselor account does not have any assigned colleges.");
  }
  if (restrictByCollege && appointmentDepartment !== "all") {
    const collegesSnap = await db.collection("colleges").get();
    const allowedKeys = new Set<string>();
    for (const id of assignedCollegeIds) {
      allowedKeys.add(id.toLocaleLowerCase("en-US"));
      const doc = collegesSnap.docs.find((d) => d.id === id);
      const cname = text(doc?.data().name);
      const ccode = text(doc?.data().code);
      if (cname) allowedKeys.add(cname.toLocaleLowerCase("en-US"));
      if (ccode) allowedKeys.add(ccode.toLocaleLowerCase("en-US"));
    }
    if (!allowedKeys.has(appointmentDepartment)) {
      throw new HttpsError(
        "permission-denied",
        "You can only save campus context for your assigned colleges.",
      );
    }
  }

  const rawTags = Array.isArray(request.data?.contextTags) ? request.data.contextTags : [];
  const contextTags = [
    ...new Set(
      rawTags
        .map((t: unknown) => text(t))
        .filter((t: string) => ALLOWED_CAMPUS_TAGS.has(t)),
    ),
  ].slice(0, 5);
  const rawNote = text(request.data?.contextNote).slice(0, 200);
  if (/@[a-z0-9.-]+\.[a-z]{2,}/i.test(rawNote)) {
    throw new HttpsError(
      "invalid-argument",
      "Campus context notes must describe institutional events only (no personal emails or student identifiers).",
    );
  }

  const {scopeKey, scopeLabel} = resolveMemoryScope({
    restrictByCollege,
    appointmentDepartment,
    collegeLabel,
    assignedCollegeIds,
  });
  const snapshotId = `${slug(schoolYear)}__${slug(scopeKey)}__${slug(weekKey)}`;
  const nowIso = new Date().toISOString();

  const ref = db.collection("emotional_activity_snapshots").doc(snapshotId);
  await ref.set(
    {
      snapshotId,
      schoolYear,
      scopeKey,
      scopeLabel,
      weekKey,
      weekLabel,
      contextTags,
      contextNote: rawNote,
      updatedAt: nowIso,
      updatedByRole: String(actor.accessRole ?? "admin"),
    },
    {merge: true},
  );

  const saved = await ref.get();
  const snapshot = normalizeSnapshotDoc(saved.id, (saved.data() ?? {}) as Record<string, unknown>);

  const auditBatch = db.batch();
  writeAuditBatch(auditBatch, db, {
    actorId: uid,
    actorNameSnapshot: actorName(actor),
    actorRoleSnapshot: String(actor.accessRole ?? "admin"),
    action: "EMOTIONAL_CAMPUS_CONTEXT_SAVED",
    category: AUDIT_CATEGORIES.security,
    targetType: "report",
    targetId: snapshotId,
    metadata: {
      schoolYear,
      weekKey,
      tagCount: contextTags.length,
    },
  });
  await auditBatch.commit();

  return {snapshot};
});
