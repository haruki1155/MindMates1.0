import {Timestamp} from "firebase-admin/firestore";

/**
 * Legacy constant retained for backward compatibility. Within the authenticated
 * PACC clinical portal (`requireClinical`), cohorts with fewer than 10 users
 * are no longer hidden behind `Suppressed (n < 10)`; instead, exact counts and
 * percentages are shown alongside a plain-English small-sample notice.
 */
export const MIN_EMOTIONAL_COHORT_SIZE = 10;
export const SMALL_SAMPLE_THRESHOLD = MIN_EMOTIONAL_COHORT_SIZE;
export const ELEVATED_NEGATIVE_DAYS_THRESHOLD = 3;
export const WATCH_NEGATIVE_DAYS_THRESHOLD = 2;
export const EMOTIONAL_ACTIVITY_PAYLOAD_VERSION = 2;

export type EmotionalActivitySourceScope = "all" | "mood" | "assessment";
export type EmotionalActivityStatus = "ready" | "suppressed" | "no_data";
export type ElevationSeverity = "elevated" | "watch" | "improving" | "stable";
export type StudentElevationTier = "elevated" | "watch" | "logged";
export type SchoolDayKey = "mon" | "tue" | "wed" | "thu" | "fri" | "sat";

export interface EmotionalActivityBucket {
  key: string;
  label: string;
  percentage: number | null;
  suppressed: boolean;
  eventCount: number;
  userCount: number;
}

export interface EmotionalActivityDataSourceInfo {
  key: "mood" | "assessment";
  label: string;
  description: string;
  recordCount: number;
  userCount: number;
}

export interface EmotionalActivityDataSummary {
  payloadVersion: number;
  lastRecordAt: string | null;
  uniqueParticipants: number;
  scopedUsersCount: number;
  configuredPopulation: number | null;
  totalRecords: number;
  moodCheckInCount: number;
  moodParticipantCount: number;
  assessmentCount: number;
  assessmentParticipantCount: number;
  sundayExcludedCount: number;
  isSmallSample: boolean;
  smallSampleThreshold: number;
  dataSources: EmotionalActivityDataSourceInfo[];
}

export interface EmotionalActivityDayCell {
  dayKey: SchoolDayKey;
  dayLabel: "Mon" | "Tue" | "Wed" | "Thu" | "Fri" | "Sat";
  dateKey: string;
  hasLog: boolean;
  hasNegative: boolean;
  dominantMoodKey: string | null;
  dominantMoodLabel: string | null;
  checkInCount: number;
  negativeCount: number;
}

export interface EmotionalActivityStudentWeeklyLog {
  userId: string;
  displayName: string;
  studentNumber: string | null;
  college: string;
  program: string;
  yearLevel: string;
  populationRole: string;
  weekKey: string;
  weekLabel: string;
  elevationTier: StudentElevationTier;
  negativeDaysCount: number;
  loggedDaysCount: number;
  negativeCheckInCount: number;
  totalCheckInCount: number;
  negativeShare: number;
  dominantNegativeMoodKey: "stressed" | "sad" | "angry";
  dominantNegativeMoodLabel: string;
  negativeMoodCounts: {stressed: number; sad: number; angry: number};
  averageMoodLevel: number;
  hasStrainedAssessment: boolean;
  latestAssessmentBandLabel: string | null;
  lastNegativeAt: string;
  dailyStrip: EmotionalActivityDayCell[];
}

export interface EmotionalActivityWeeklyStudentGroup {
  weekKey: string;
  weekLabel: string;
  elevatedCount: number;
  watchCount: number;
  loggedCount: number;
  totalStudents: number;
  students: EmotionalActivityStudentWeeklyLog[];
}

export interface EmotionalActivityElevatedSummary {
  activeWeekKey: string | null;
  activeWeekLabel: string | null;
  elevatedStudentCount: number;
  watchStudentCount: number;
  singleDayNegativeCount: number;
  totalNegativeLogStudents: number;
  periodUniqueElevatedStudents: number;
  periodUniqueNegativeStudents: number;
}

export interface EmotionalActivityWeeklyTrend {
  weekKey: string;
  label: string;
  suppressed: boolean;
  activityShare: number | null;
  averageMoodLevel: number | null;
  dominantMoodKey: string | null;
  dominantMoodLabel: string | null;
  strainedShare: number | null;
  eventCount: number;
  userCount: number;
  valenceBreakdown: EmotionalActivityBucket[];
  moodBreakdown: EmotionalActivityBucket[];
}

export interface EmotionalActivityElevationSignal {
  key: string;
  label: string;
  severity: ElevationSeverity;
  currentWeekLabel: string;
  baselineLabel: string;
  currentPercentage: number;
  baselinePercentage: number;
  deltaPoints: number;
  weekOverWeekDelta: number | null;
  summary: string;
}

export interface EmotionalActivityWeekdayBucket {
  key: string;
  label: string;
  activityShare: number | null;
  strainedShare: number | null;
  dominantMoodLabel: string | null;
  suppressed: boolean;
  eventCount: number;
  userCount: number;
}

export interface EmotionalActivityMoodEngagement {
  averageMoodLevel: number | null;
  avgCheckInsPerParticipant: number | null;
  repeatParticipantRate: number | null;
  entryMethodBreakdown: EmotionalActivityBucket[];
}

export interface EmotionalActivityReport {
  status: EmotionalActivityStatus;
  suppressed: boolean;
  suppressionThreshold: number;
  suppressionReason: string | null;
  sourceScopeKey: EmotionalActivitySourceScope;
  sourceScopeLabel: string;
  schoolYear: string;
  dateRangeLabel: string;
  participationRate: number | null;
  appUserCohortShare: number | null;
  dominantValenceLabel: string | null;
  dominantMoodLabel: string | null;
  dominantMoodShare: number | null;
  hasMixedCategories: boolean;
  moodCheckInShare: number | null;
  assessmentShare: number | null;
  dataSummary: EmotionalActivityDataSummary;
  elevatedUsersSummary: EmotionalActivityElevatedSummary;
  weeklyStudentLogs: EmotionalActivityWeeklyStudentGroup[];
  defaultStudentLogWeekKey: string | null;
  valenceBreakdown: EmotionalActivityBucket[];
  moodBreakdown: EmotionalActivityBucket[];
  assessmentBreakdown: EmotionalActivityBucket[];
  periodTrends: EmotionalActivityBucket[];
  weeklyTrends: EmotionalActivityWeeklyTrend[];
  elevatedMoodSignals: EmotionalActivityElevationSignal[];
  weekdayBreakdown: EmotionalActivityWeekdayBucket[];
  moodEngagement: EmotionalActivityMoodEngagement | null;
  actionableInsights: string[];
  departmentCoverageNote: string;
}

type RecordData = Record<string, unknown>;

type BucketAccumulator = {
  key: string;
  label: string;
  users: Set<string>;
  events: number;
};

type WeekAccumulator = {
  weekKey: string;
  label: string;
  users: Set<string>;
  totalEvents: number;
  moodUsers: Set<string>;
  moodEvents: number;
  moodLevelSum: number;
  valenceMap: Map<string, BucketAccumulator>;
  moodMap: Map<string, BucketAccumulator>;
};

type WeekdayAccumulator = {
  key: string;
  label: string;
  users: Set<string>;
  totalEvents: number;
  moodUsers: Set<string>;
  valenceMap: Map<string, BucketAccumulator>;
  moodMap: Map<string, BucketAccumulator>;
};

type ScopedUserMeta = {
  userId: string;
  displayName: string;
  studentNumber: string | null;
  roleKey: string;
  primaryDept: string;
  primaryProgram: string;
  yearLevel: string;
};

type StudentDayAccumulator = {
  dayKey: SchoolDayKey;
  dayLabel: "Mon" | "Tue" | "Wed" | "Thu" | "Fri" | "Sat";
  dateKey: string;
  checkInCount: number;
  negativeCount: number;
  moodCounts: Map<string, {
    key: string;
    label: string;
    level: number;
    isNegative: boolean;
    count: number;
    latestMs: number;
  }>;
};

type StudentWeekAccumulator = {
  userId: string;
  weekKey: string;
  weekLabel: string;
  weekDayDateKeys: ReadonlyArray<{
    dayKey: SchoolDayKey;
    dayLabel: "Mon" | "Tue" | "Wed" | "Thu" | "Fri" | "Sat";
    dateKey: string;
  }>;
  days: Map<SchoolDayKey, StudentDayAccumulator>;
  totalCheckIns: number;
  negativeCheckIns: number;
  moodLevelSum: number;
  negativeMoodCounts: {stressed: number; sad: number; angry: number};
  lastNegativeMs: number;
};

const SOURCE_LABELS: Record<EmotionalActivitySourceScope, string> = {
  all: "Mood check-ins & assessments",
  mood: "Mood check-ins only",
  assessment: "Well-being assessments only",
};

const VALENCE_LABELS: Record<"positive" | "neutral" | "strained", string> = {
  positive: "Positive (Great, Excited, Okay)",
  neutral: "Low Energy (Tired)",
  strained: "Negative / Strained (Stressed, Sad, Angry)",
};

// Aligned 1-to-1 with LogMoodScreen (_moodChoices in log_mood_screen.dart).
const CANONICAL_MOODS: Record<
  string,
  {key: string; label: string; level: number; valence: "positive" | "neutral" | "strained"}
> = {
  great: {key: "great", label: "Great", level: 5, valence: "positive"},
  excited: {key: "excited", label: "Excited", level: 5, valence: "positive"},
  okay: {key: "okay", label: "Okay", level: 4, valence: "positive"},
  tired: {key: "tired", label: "Tired", level: 3, valence: "neutral"},
  stressed: {key: "stressed", label: "Stressed", level: 2, valence: "strained"},
  sad: {key: "sad", label: "Sad", level: 1, valence: "strained"},
  angry: {key: "angry", label: "Angry", level: 1, valence: "strained"},
};

const NEGATIVE_MOOD_KEYS = new Set<"stressed" | "sad" | "angry">([
  "stressed",
  "sad",
  "angry",
]);

const STRAINED_OR_DRAINED_KEYS = new Set([
  "strained_combined",
  "stressed",
  "sad",
  "angry",
  "tired",
]);

const POSITIVE_MOOD_KEYS = new Set(["great", "excited", "okay"]);

const ASSESSMENT_BANDS = {
  supported: {key: "supported", label: "Generally Supported"},
  mostly_supported: {key: "mostly_supported", label: "Mostly Supported"},
  needs_attention: {key: "needs_attention", label: "Areas Needing Attention"},
  support_may_help: {key: "support_may_help", label: "Support May Help"},
} as const;

// Monday-Saturday (6 school days). Sunday is intentionally excluded.
const SCHOOL_WEEKDAYS: ReadonlyArray<{
  bucketKey: string;
  dayKey: SchoolDayKey;
  label: "Mon" | "Tue" | "Wed" | "Thu" | "Fri" | "Sat";
}> = [
  {bucketKey: "1_mon", dayKey: "mon", label: "Mon"},
  {bucketKey: "2_tue", dayKey: "tue", label: "Tue"},
  {bucketKey: "3_wed", dayKey: "wed", label: "Wed"},
  {bucketKey: "4_thu", dayKey: "thu", label: "Thu"},
  {bucketKey: "5_fri", dayKey: "fri", label: "Fri"},
  {bucketKey: "6_sat", dayKey: "sat", label: "Sat"},
];

const SYNTHETIC_EMAIL_SUFFIXES = [
  "@students.mindmate.local",
  "@student.mindmate.local",
  "@mindmate.local",
];

const SHORT_MONTHS = [
  "Jan",
  "Feb",
  "Mar",
  "Apr",
  "May",
  "Jun",
  "Jul",
  "Aug",
  "Sep",
  "Oct",
  "Nov",
  "Dec",
];

function text(value: unknown): string {
  return typeof value === "string" ? value.trim() : "";
}

function round1(value: number): number {
  return Math.round(value * 10) / 10;
}

function round2(value: number): number {
  return Math.round(value * 100) / 100;
}

function percent(part: number, total: number): number {
  if (total <= 0) return 0;
  return round1((part / total) * 100);
}

function isSyntheticStudentEmail(email: string): boolean {
  const lower = email.trim().toLowerCase();
  return SYNTHETIC_EMAIL_SUFFIXES.some((suffix) => lower.endsWith(suffix));
}

function extractStudentNumberFromSyntheticEmail(email: string): string {
  const trimmed = email.trim();
  if (!isSyntheticStudentEmail(trimmed)) return "";
  const atIndex = trimmed.indexOf("@");
  return atIndex > 0 ? trimmed.slice(0, atIndex).trim() : "";
}

/**
 * Censors a student's name for privacy on Emotional Activity logs by keeping
 * only the first character of each word followed by a fixed mask (`***`) so
 * neither the full name nor word lengths are disclosed.
 */
export function censorStudentName(raw: string): string {
  const trimmed = raw.trim().replace(/\s+/g, " ");
  if (!trimmed || trimmed.toLowerCase() === "student") return "Student";
  const withoutEmailDomain = trimmed.includes("@")
    ? trimmed.split("@")[0].trim()
    : trimmed;
  if (!withoutEmailDomain || !/[\p{L}\p{N}]/u.test(withoutEmailDomain)) {
    return "Student";
  }
  return withoutEmailDomain.replace(
    /([\p{L}\p{N}])[\p{L}\p{N}'*.]*/gu,
    "$1***",
  );
}

function resolveUserDisplayName(user: RecordData): string {
  const candidates = [
    text(user.fullName),
    text(user.name),
    text(user.displayName),
    `${text(user.firstName)} ${text(user.lastName)}`.trim(),
  ];
  for (const candidate of candidates) {
    if (candidate && !isSyntheticStudentEmail(candidate)) {
      return censorStudentName(candidate);
    }
  }
  return "Student";
}

function resolveStudentNumber(user: RecordData): string | null {
  const explicit =
    text(user.schoolId) ||
    text(user.studentNumber) ||
    text(user.studentId);
  if (explicit) return explicit;
  const fromEmail = extractStudentNumberFromSyntheticEmail(text(user.email));
  return fromEmail || null;
}

function normalizedPopulationRole(user: RecordData): string {
  const raw = text(user.populationRole || user.declaredRole || user.role)
    .toLowerCase()
    .replace(/[\s_-]+/g, "");
  if (raw === "student") return "student";
  if (["faculty", "teaching", "teachingpersonnel"].includes(raw)) return "teaching";
  if (["staff", "nonteaching", "nonteachingpersonnel"].includes(raw)) {
    return "nonTeaching";
  }
  return "unspecified";
}

function dateValue(value: unknown): Date | undefined {
  if (value instanceof Timestamp) return value.toDate();
  if (value instanceof Date) return Number.isNaN(value.getTime()) ? undefined : value;
  if (typeof value === "number" && Number.isFinite(value) && value > 0) {
    const parsed = new Date(value);
    return Number.isNaN(parsed.getTime()) ? undefined : parsed;
  }
  if (value && typeof value === "object") {
    const obj = value as {toDate?: unknown; _seconds?: unknown; seconds?: unknown};
    if (typeof obj.toDate === "function") {
      try {
        const converted = (obj.toDate as () => Date)();
        if (converted instanceof Date && !Number.isNaN(converted.getTime())) {
          return converted;
        }
      } catch {
        // Fall through to other representations.
      }
    }
    const secs =
      typeof obj._seconds === "number"
        ? obj._seconds
        : typeof obj.seconds === "number"
        ? obj.seconds
        : undefined;
    if (secs !== undefined && Number.isFinite(secs)) {
      const parsed = new Date(secs * 1000);
      return Number.isNaN(parsed.getTime()) ? undefined : parsed;
    }
  }
  if (typeof value === "string") {
    const trimmed = value.trim();
    if (!trimmed) return undefined;
    if (/^\d{4}-\d{2}-\d{2}$/.test(trimmed)) {
      const parsed = new Date(`${trimmed}T00:00:00+08:00`);
      return Number.isNaN(parsed.getTime()) ? undefined : parsed;
    }
    const parsed = new Date(trimmed);
    return Number.isNaN(parsed.getTime()) ? undefined : parsed;
  }
  return undefined;
}

function resolveMoodUserId(entry: RecordData): string {
  const direct = text(entry.userId) || text(entry.uid);
  if (direct) return direct;
  const docId = text(entry.entryId || entry.id);
  const dailyMatch = /^daily_(.+)_\d{8}$/.exec(docId);
  if (dailyMatch?.[1]) return dailyMatch[1].trim();
  return "";
}

function pad2(value: number): string {
  return String(value).padStart(2, "0");
}

function formatUtcDateKey(date: Date): string {
  return `${date.getUTCFullYear()}-${pad2(date.getUTCMonth() + 1)}-${pad2(date.getUTCDate())}`;
}

function manilaCalendarParts(instant: Date): {
  year: number;
  month: number;
  day: number;
  isoWeekday: number; // 1 = Mon .. 6 = Sat, 7 = Sun
  dateKey: string;
} {
  const parts = new Intl.DateTimeFormat("en-CA", {
    timeZone: "Asia/Manila",
    year: "numeric",
    month: "2-digit",
    day: "2-digit",
  }).formatToParts(instant);
  const year = Number(parts.find((p) => p.type === "year")?.value ?? "1970");
  const month = Number(parts.find((p) => p.type === "month")?.value ?? "1");
  const day = Number(parts.find((p) => p.type === "day")?.value ?? "1");
  const utcDay = new Date(Date.UTC(year, month - 1, day)).getUTCDay(); // 0=Sun..6=Sat
  const isoWeekday = utcDay === 0 ? 7 : utcDay;
  return {
    year,
    month,
    day,
    isoWeekday,
    dateKey: `${year}-${pad2(month)}-${pad2(day)}`,
  };
}

function manilaMonth(instant: Date): {key: string; label: string} {
  const parts = manilaCalendarParts(instant);
  return {
    key: `${parts.year}-${pad2(parts.month)}`,
    label: `${SHORT_MONTHS[parts.month - 1] ?? ""} ${parts.year}`,
  };
}

/**
 * Computes the Monday-Saturday (6-day, Sunday-excluded) school week for a
 * Manila-local instant. Callers should skip Sunday (`isoWeekday === 7`) before
 * attributing records to a school week.
 */
function manilaSchoolWeek(instant: Date): {
  weekKey: string;
  label: string;
  startUtcMs: number;
  dayDateKeys: ReadonlyArray<{
    dayKey: SchoolDayKey;
    dayLabel: "Mon" | "Tue" | "Wed" | "Thu" | "Fri" | "Sat";
    dateKey: string;
  }>;
} {
  const parts = manilaCalendarParts(instant);
  const monday = new Date(Date.UTC(parts.year, parts.month - 1, parts.day - (parts.isoWeekday - 1)));
  const saturday = new Date(monday.getTime() + 5 * 86400000);
  const mYear = monday.getUTCFullYear();
  const mMonth = monday.getUTCMonth();
  const mDay = monday.getUTCDate();
  const sYear = saturday.getUTCFullYear();
  const sMonth = saturday.getUTCMonth();
  const sDay = saturday.getUTCDate();
  const weekKey = `${mYear}-${pad2(mMonth + 1)}-${pad2(mDay)}`;
  let rangeText: string;
  if (mYear === sYear && mMonth === sMonth) {
    rangeText = `${SHORT_MONTHS[mMonth]} ${mDay}-${sDay}, ${mYear}`;
  } else if (mYear === sYear) {
    rangeText = `${SHORT_MONTHS[mMonth]} ${mDay}-${SHORT_MONTHS[sMonth]} ${sDay}, ${mYear}`;
  } else {
    rangeText = `${SHORT_MONTHS[mMonth]} ${mDay}, ${mYear}-${SHORT_MONTHS[sMonth]} ${sDay}, ${sYear}`;
  }
  const dayDateKeys = SCHOOL_WEEKDAYS.map((wd, index) => ({
    dayKey: wd.dayKey,
    dayLabel: wd.label,
    dateKey: formatUtcDateKey(new Date(monday.getTime() + index * 86400000)),
  }));
  return {
    weekKey,
    label: `${rangeText} (Mon-Sat)`,
    startUtcMs: monday.getTime(),
    dayDateKeys,
  };
}

function resolveUserDepartmentKeys(
  user: RecordData,
  collegeNameById: ReadonlyMap<string, string>,
): {primaryLabel: string; keys: Set<string>} {
  const collegeId = text(user.collegeId);
  const resolvedCollegeName = collegeId ? text(collegeNameById.get(collegeId)) : "";
  const department = text(user.department);
  const college = text(user.college);
  const primaryLabel = department || college || resolvedCollegeName || "Not specified";
  const keys = new Set<string>();
  for (const candidate of [department, college, resolvedCollegeName, collegeId]) {
    if (candidate) keys.add(candidate.toLocaleLowerCase("en-US"));
  }
  if (keys.size === 0) keys.add("not specified");
  return {primaryLabel, keys};
}

function resolveUserProgramKeys(
  user: RecordData,
  courseNameById: ReadonlyMap<string, string>,
): {primaryLabel: string; keys: Set<string>} {
  const courseId = text(user.courseId);
  const resolvedCourseName = courseId ? text(courseNameById.get(courseId)) : "";
  const course = text(user.course);
  const program = text(user.program);
  const primaryLabel = course || program || resolvedCourseName || "Not specified";
  const keys = new Set<string>();
  for (const candidate of [course, program, resolvedCourseName, courseId]) {
    if (candidate) keys.add(candidate.toLocaleLowerCase("en-US"));
  }
  if (keys.size === 0) keys.add("not specified");
  return {primaryLabel, keys};
}

const MOOD_LABEL_ALIASES: Record<string, keyof typeof CANONICAL_MOODS> = {
  happy: "great",
  joyful: "great",
  amazing: "great",
  awesome: "great",
  calm: "okay",
  fine: "okay",
  good: "okay",
  neutral: "okay",
  steady: "okay",
  sleepy: "tired",
  exhausted: "tired",
  drained: "tired",
  fatigued: "tired",
  anxious: "stressed",
  overwhelmed: "stressed",
  worried: "stressed",
  tense: "stressed",
  pressured: "stressed",
  down: "sad",
  lonely: "sad",
  depressed: "sad",
  upset: "sad",
  hurt: "sad",
  frustrated: "angry",
  mad: "angry",
  irritated: "angry",
  annoyed: "angry",
};

function canonicalMood(record: RecordData): {
  key: string;
  label: string;
  level: number;
  valenceKey: "positive" | "neutral" | "strained";
} | null {
  if (record.archivedAt != null || record.deletedAt != null) return null;
  const rawLabel = text(record.label).toLocaleLowerCase("en-US");
  const aliasKey = MOOD_LABEL_ALIASES[rawLabel];
  const matchedLabel = CANONICAL_MOODS[rawLabel] ?? (aliasKey ? CANONICAL_MOODS[aliasKey] : undefined);
  const numericLevel = typeof record.level === "number" ? record.level : Number(record.level);
  const hasValidLevel = Number.isFinite(numericLevel) && numericLevel >= 1 && numericLevel <= 5;
  if (matchedLabel) {
    return {
      key: matchedLabel.key,
      label: matchedLabel.label,
      level: hasValidLevel ? Math.round(numericLevel) : matchedLabel.level,
      valenceKey: matchedLabel.valence,
    };
  }
  if (!hasValidLevel) return null;
  const rounded = Math.round(numericLevel);
  if (rounded >= 5) return {key: "great", label: "Great", level: 5, valenceKey: "positive"};
  if (rounded === 4) return {key: "okay", label: "Okay", level: 4, valenceKey: "positive"};
  if (rounded === 3) return {key: "tired", label: "Tired", level: 3, valenceKey: "neutral"};
  if (rounded === 2) return {key: "stressed", label: "Stressed", level: 2, valenceKey: "strained"};
  return {key: "sad", label: "Sad", level: 1, valenceKey: "strained"};
}

function isNegativeMoodKey(key: string): key is "stressed" | "sad" | "angry" {
  return NEGATIVE_MOOD_KEYS.has(key as "stressed" | "sad" | "angry");
}

function resolveEntryMethod(record: RecordData): {key: string; label: string} {
  const method = text(record.entryMethod).toLowerCase();
  if (method === "expression_assisted" || record.expressionAssistUsed === true) {
    return {key: "expression_assisted", label: "Camera expression assist"};
  }
  return {key: "manual", label: "Manual mood selection"};
}

function mapStatusString(raw: string): keyof typeof ASSESSMENT_BANDS | null {
  const key = raw.toLowerCase().replace(/[\s_-]+/g, "");
  if (["generallysupported", "supported", "thriving", "good", "low"].includes(key)) {
    return "supported";
  }
  if (["mostlysupported", "stable", "moderate", "watchful"].includes(key)) {
    return "mostly_supported";
  }
  if (["someareasneedattention", "somestrain", "needsimprovement", "elevated", "high"].includes(key)) {
    return "needs_attention";
  }
  if (["supportmayhelp", "atrisk", "severe"].includes(key)) {
    return "support_may_help";
  }
  return null;
}

function canonicalAssessmentBand(
  record: RecordData,
): {key: string; label: string; valenceKey: "positive" | "neutral" | "strained"} | null {
  if (
    record.archivedAt != null ||
    record.deletedAt != null ||
    record.privacyOptOut === true ||
    record.reportConsent === false ||
    record.consent === false
  ) {
    return null;
  }
  const verificationStatus = text(record.verificationStatus).toLowerCase();
  const topStatus = text(record.status).toLowerCase();
  if (verificationStatus === "rejected" || topStatus === "draft") {
    return null;
  }

  let mapped: keyof typeof ASSESSMENT_BANDS | null = null;
  const result = record.result;
  if (result && typeof result === "object" && !Array.isArray(result)) {
    const resultObj = result as RecordData;
    if (Array.isArray(resultObj.domainResults)) {
      const emotionalDomain = resultObj.domainResults.find(
        (d) =>
          d &&
          typeof d === "object" &&
          (d as RecordData).domainId === "emotionalWellbeing" &&
          (d as RecordData).isScorable !== false,
      ) as RecordData | undefined;
      if (emotionalDomain) {
        mapped = mapStatusString(text(emotionalDomain.status));
      }
    }
    if (!mapped) {
      mapped = mapStatusString(text(resultObj.profileStatus));
    }
  }
  if (!mapped) {
    mapped = mapStatusString(topStatus);
  }
  if (!mapped) return null;

  const band = ASSESSMENT_BANDS[mapped];
  const valenceKey =
    mapped === "supported"
      ? "positive"
      : mapped === "mostly_supported"
      ? "neutral"
      : "strained";
  return {key: band.key, label: band.label, valenceKey};
}

function addToBucket(
  map: Map<string, BucketAccumulator>,
  key: string,
  label: string,
  userId: string,
): void {
  const current = map.get(key);
  if (current) {
    current.users.add(userId);
    current.events += 1;
    return;
  }
  map.set(key, {key, label, users: new Set([userId]), events: 1});
}

function finalizeBuckets(
  map: Map<string, BucketAccumulator>,
  order: "percentage" | "chronological",
): EmotionalActivityBucket[] {
  const nonEmpty = [...map.values()].filter((b) => b.events > 0 && b.users.size > 0);
  if (nonEmpty.length === 0) return [];

  const totalEvents = nonEmpty.reduce((sum, b) => sum + b.events, 0);
  const mapped = nonEmpty.map((bucket): EmotionalActivityBucket => ({
    key: bucket.key,
    label: bucket.label,
    percentage: percent(bucket.events, totalEvents),
    suppressed: false,
    eventCount: bucket.events,
    userCount: bucket.users.size,
  }));

  if (order === "chronological") {
    return mapped.sort((a, b) => a.key.localeCompare(b.key));
  }
  return mapped.sort(
    (a, b) =>
      b.eventCount - a.eventCount ||
      (b.percentage ?? -1) - (a.percentage ?? -1) ||
      a.label.localeCompare(b.label),
  );
}

function getOrCreateWeek(
  map: Map<string, WeekAccumulator>,
  weekKey: string,
  label: string,
): WeekAccumulator {
  const existing = map.get(weekKey);
  if (existing) return existing;
  const created: WeekAccumulator = {
    weekKey,
    label,
    users: new Set<string>(),
    totalEvents: 0,
    moodUsers: new Set<string>(),
    moodEvents: 0,
    moodLevelSum: 0,
    valenceMap: new Map<string, BucketAccumulator>(),
    moodMap: new Map<string, BucketAccumulator>(),
  };
  map.set(weekKey, created);
  return created;
}

function recordWeekMood(
  week: WeekAccumulator,
  uid: string,
  mood: {key: string; label: string; level: number; valenceKey: "positive" | "neutral" | "strained"},
): void {
  week.users.add(uid);
  week.totalEvents += 1;
  week.moodUsers.add(uid);
  week.moodEvents += 1;
  week.moodLevelSum += mood.level;
  addToBucket(week.moodMap, mood.key, mood.label, uid);
  addToBucket(week.valenceMap, mood.valenceKey, VALENCE_LABELS[mood.valenceKey], uid);
}

function recordWeekAssessment(
  week: WeekAccumulator,
  uid: string,
  band: {key: string; label: string; valenceKey: "positive" | "neutral" | "strained"},
): void {
  week.users.add(uid);
  week.totalEvents += 1;
  addToBucket(week.valenceMap, band.valenceKey, VALENCE_LABELS[band.valenceKey], uid);
}

function finalizeSingleWeek(
  week: WeekAccumulator,
  activityShare: number | null,
): EmotionalActivityWeeklyTrend {
  const valenceBreakdown = finalizeBuckets(week.valenceMap, "percentage");
  const moodBreakdown =
    week.moodEvents > 0 ? finalizeBuckets(week.moodMap, "percentage") : [];
  const topMood = moodBreakdown[0];
  const strainedBucket = valenceBreakdown.find((b) => b.key === "strained");
  const strainedShare =
    strainedBucket != null
      ? strainedBucket.percentage
      : valenceBreakdown.length > 0
      ? 0
      : null;
  const averageMoodLevel =
    week.moodEvents > 0 ? round2(week.moodLevelSum / week.moodEvents) : null;

  return {
    weekKey: week.weekKey,
    label: week.label,
    suppressed: false,
    activityShare,
    averageMoodLevel,
    dominantMoodKey: topMood?.key ?? null,
    dominantMoodLabel: topMood?.label ?? null,
    strainedShare,
    eventCount: week.totalEvents,
    userCount: week.users.size,
    valenceBreakdown,
    moodBreakdown,
  };
}

function finalizeWeeklyTrends(
  weekMap: Map<string, WeekAccumulator>,
): EmotionalActivityWeeklyTrend[] {
  const activityBuckets = new Map<string, BucketAccumulator>();
  for (const week of weekMap.values()) {
    activityBuckets.set(week.weekKey, {
      key: week.weekKey,
      label: week.label,
      users: week.users,
      events: week.totalEvents,
    });
  }
  const finalizedActivity = finalizeBuckets(activityBuckets, "chronological");
  const shareByKey = new Map(finalizedActivity.map((b) => [b.key, b]));

  return [...weekMap.values()]
    .sort((a, b) => a.weekKey.localeCompare(b.weekKey))
    .map((week) => {
      const shareBucket = shareByKey.get(week.weekKey);
      return finalizeSingleWeek(week, shareBucket?.percentage ?? null);
    });
}

function classifyElevation(
  key: string,
  current: number,
  deltaPoints: number,
): ElevationSeverity {
  if (STRAINED_OR_DRAINED_KEYS.has(key)) {
    if (
      deltaPoints >= 5.0 ||
      (key === "strained_combined" && current >= 35.0 && deltaPoints >= 3.0)
    ) {
      return "elevated";
    }
    if (deltaPoints >= 2.5) return "watch";
    if (deltaPoints <= -5.0) return "improving";
    return "stable";
  }
  if (POSITIVE_MOOD_KEYS.has(key)) {
    if (deltaPoints >= 5.0) return "improving";
    if (deltaPoints <= -5.0) return "watch";
    return "stable";
  }
  return "stable";
}

function formatSignedPoints(delta: number): string {
  const prefix = delta > 0 ? "+" : "";
  return `${prefix}${delta.toFixed(1)} pts`;
}

function buildElevationSignals(
  inRangeWeeks: EmotionalActivityWeeklyTrend[],
  lookbackWeeks: EmotionalActivityWeeklyTrend[],
): EmotionalActivityElevationSignal[] {
  const reportableInRange = inRangeWeeks.filter((w) => !w.suppressed && w.eventCount > 0);
  if (reportableInRange.length === 0) return [];

  const latest = reportableInRange[reportableInRange.length - 1];
  const priorPool = [
    ...lookbackWeeks.filter((w) => !w.suppressed && w.eventCount > 0 && w.weekKey < latest.weekKey),
    ...reportableInRange.slice(0, -1),
  ].sort((a, b) => a.weekKey.localeCompare(b.weekKey));

  const baselineWeeks = priorPool.slice(-4);
  if (baselineWeeks.length === 0) return [];

  const priorWeek = baselineWeeks[baselineWeeks.length - 1];
  const baselineLabel =
    baselineWeeks.length === 1
      ? `Prior week (${priorWeek.label})`
      : `Prior ${baselineWeeks.length}-week average`;

  const signals: EmotionalActivityElevationSignal[] = [];

  const pushSignal = (
    key: string,
    label: string,
    currentPct: number,
    baselineValues: number[],
    prevPct: number | null,
  ) => {
    if (baselineValues.length === 0) return;
    const baselinePct = round1(
      baselineValues.reduce((sum, v) => sum + v, 0) / baselineValues.length,
    );
    const deltaPoints = round1(currentPct - baselinePct);
    const weekOverWeekDelta = prevPct != null ? round1(currentPct - prevPct) : null;
    const severity = classifyElevation(key, currentPct, deltaPoints);

    let summary: string;
    if (severity === "elevated") {
      summary = `${label} rose to ${currentPct.toFixed(1)}% in ${latest.label} (${formatSignedPoints(deltaPoints)} compared with ${baselineLabel.toLowerCase()} of ${baselinePct.toFixed(1)}%).`;
    } else if (severity === "watch") {
      summary = `${label} shifted to ${currentPct.toFixed(1)}% in ${latest.label} (${formatSignedPoints(deltaPoints)} compared with ${baselineLabel.toLowerCase()} of ${baselinePct.toFixed(1)}%).`;
    } else if (severity === "improving") {
      summary = `${label} improved to ${currentPct.toFixed(1)}% in ${latest.label} (${formatSignedPoints(deltaPoints)} compared with ${baselineLabel.toLowerCase()} of ${baselinePct.toFixed(1)}%).`;
    } else {
      summary = `${label} stayed steady at ${currentPct.toFixed(1)}% in ${latest.label} (${formatSignedPoints(deltaPoints)} compared with ${baselineLabel.toLowerCase()}).`;
    }

    signals.push({
      key,
      label,
      severity,
      currentWeekLabel: latest.label,
      baselineLabel,
      currentPercentage: currentPct,
      baselinePercentage: baselinePct,
      deltaPoints,
      weekOverWeekDelta,
      summary,
    });
  };

  if (latest.strainedShare != null) {
    const baselineStrained = baselineWeeks
      .map((w) => w.strainedShare)
      .filter((v): v is number => v != null);
    pushSignal(
      "strained_combined",
      "Negative Moods (Stressed, Sad, Angry)",
      latest.strainedShare,
      baselineStrained,
      priorWeek.strainedShare,
    );
  }

  const moodValue = (week: EmotionalActivityWeeklyTrend, moodKey: string): number | null => {
    if (week.moodBreakdown.length === 0) return null;
    const found = week.moodBreakdown.find((b) => b.key === moodKey);
    if (!found) {
      return week.moodBreakdown.some((b) => b.percentage != null) ? 0 : null;
    }
    return found.percentage;
  };

  for (const mood of Object.values(CANONICAL_MOODS)) {
    const currentBucket = latest.moodBreakdown.find((b) => b.key === mood.key);
    if (!currentBucket || currentBucket.percentage == null) continue;
    const baselineVals = baselineWeeks
      .map((w) => moodValue(w, mood.key))
      .filter((v): v is number => v != null);
    pushSignal(
      mood.key,
      mood.label,
      currentBucket.percentage,
      baselineVals,
      moodValue(priorWeek, mood.key),
    );
  }

  const severityRank: Record<ElevationSeverity, number> = {
    elevated: 0,
    watch: 1,
    improving: 2,
    stable: 3,
  };

  signals.sort(
    (a, b) =>
      severityRank[a.severity] - severityRank[b.severity] ||
      Math.abs(b.deltaPoints) - Math.abs(a.deltaPoints) ||
      a.label.localeCompare(b.label),
  );

  const notable = signals.filter((s) => s.severity !== "stable");
  if (notable.length > 0) return notable;
  return signals.slice(0, 2);
}

function finalizeWeekdays(
  weekdayMap: Map<string, WeekdayAccumulator>,
): EmotionalActivityWeekdayBucket[] {
  const activityMap = new Map<string, BucketAccumulator>();
  for (const day of weekdayMap.values()) {
    activityMap.set(day.key, {
      key: day.key,
      label: day.label,
      users: day.users,
      events: day.totalEvents,
    });
  }
  const finalizedActivity = finalizeBuckets(activityMap, "chronological");
  const shareByKey = new Map(finalizedActivity.map((b) => [b.key, b]));

  return SCHOOL_WEEKDAYS.map((meta) => {
    const acc = weekdayMap.get(meta.bucketKey);
    if (!acc || acc.totalEvents === 0) {
      return {
        key: meta.bucketKey,
        label: meta.label,
        activityShare: 0,
        strainedShare: 0,
        dominantMoodLabel: null,
        suppressed: false,
        eventCount: 0,
        userCount: 0,
      };
    }

    const shareBucket = shareByKey.get(meta.bucketKey);
    const valence = finalizeBuckets(acc.valenceMap, "percentage");
    const strainedBucket = valence.find((b) => b.key === "strained");
    const strainedShare = strainedBucket?.percentage ?? 0;
    const moodBuckets = acc.moodUsers.size > 0 ? finalizeBuckets(acc.moodMap, "percentage") : [];
    const topMood = moodBuckets[0];

    return {
      key: meta.bucketKey,
      label: meta.label,
      activityShare: shareBucket?.percentage ?? 0,
      strainedShare,
      dominantMoodLabel: topMood?.label ?? null,
      suppressed: false,
      eventCount: acc.totalEvents,
      userCount: acc.users.size,
    };
  });
}

function pickDayDominantMood(day: StudentDayAccumulator): {
  key: string | null;
  label: string | null;
} {
  if (day.moodCounts.size === 0) return {key: null, label: null};
  const ranked = [...day.moodCounts.values()].sort((a, b) => {
    // Prioritize negative moods first so distress is never masked by an earlier positive check-in.
    if (a.isNegative !== b.isNegative) return a.isNegative ? -1 : 1;
    // Lower mood level (1 = Sad/Angry < 2 = Stressed < 3 = Tired < 4-5 Positive) first.
    if (a.level !== b.level) return a.level - b.level;
    if (b.count !== a.count) return b.count - a.count;
    return b.latestMs - a.latestMs;
  });
  return {key: ranked[0].key, label: ranked[0].label};
}

function finalizeWeeklyStudentLogs(
  studentWeekMap: Map<string, Map<string, StudentWeekAccumulator>>,
  scopedUsers: ReadonlyMap<string, ScopedUserMeta>,
  latestAssessmentByUser: ReadonlyMap<string, {
    key: string;
    label: string;
    isStrained: boolean;
    instantMs: number;
  }>,
): {
  groups: EmotionalActivityWeeklyStudentGroup[];
  defaultWeekKey: string | null;
  summary: EmotionalActivityElevatedSummary;
} {
  const tierRank: Record<StudentElevationTier, number> = {
    elevated: 0,
    watch: 1,
    logged: 2,
  };

  const groups: EmotionalActivityWeeklyStudentGroup[] = [];
  const periodElevatedUsers = new Set<string>();
  const periodNegativeUsers = new Set<string>();

  const sortedWeekKeys = [...studentWeekMap.keys()].sort((a, b) => b.localeCompare(a));

  for (const weekKey of sortedWeekKeys) {
    const userMap = studentWeekMap.get(weekKey);
    if (!userMap || userMap.size === 0) continue;

    let weekLabel = weekKey;
    const students: EmotionalActivityStudentWeeklyLog[] = [];

    for (const acc of userMap.values()) {
      weekLabel = acc.weekLabel;
      const dailyStrip: EmotionalActivityDayCell[] = acc.weekDayDateKeys.map((slot) => {
        const dayAcc = acc.days.get(slot.dayKey);
        if (!dayAcc || dayAcc.checkInCount === 0) {
          return {
            dayKey: slot.dayKey,
            dayLabel: slot.dayLabel,
            dateKey: slot.dateKey,
            hasLog: false,
            hasNegative: false,
            dominantMoodKey: null,
            dominantMoodLabel: null,
            checkInCount: 0,
            negativeCount: 0,
          };
        }
        const dom = pickDayDominantMood(dayAcc);
        return {
          dayKey: slot.dayKey,
          dayLabel: slot.dayLabel,
          dateKey: slot.dateKey,
          hasLog: true,
          hasNegative: dayAcc.negativeCount > 0,
          dominantMoodKey: dom.key,
          dominantMoodLabel: dom.label,
          checkInCount: dayAcc.checkInCount,
          negativeCount: dayAcc.negativeCount,
        };
      });

      const negativeDaysCount = dailyStrip.filter((d) => d.hasNegative).length;
      if (negativeDaysCount <= 0 || acc.negativeCheckIns <= 0) continue;

      const loggedDaysCount = dailyStrip.filter((d) => d.hasLog).length;
      const elevationTier: StudentElevationTier =
        negativeDaysCount >= ELEVATED_NEGATIVE_DAYS_THRESHOLD
          ? "elevated"
          : negativeDaysCount >= WATCH_NEGATIVE_DAYS_THRESHOLD
          ? "watch"
          : "logged";

      periodNegativeUsers.add(acc.userId);
      if (elevationTier === "elevated") {
        periodElevatedUsers.add(acc.userId);
      }

      const negPairs: Array<["stressed" | "sad" | "angry", number]> = [
        ["stressed", acc.negativeMoodCounts.stressed],
        ["sad", acc.negativeMoodCounts.sad],
        ["angry", acc.negativeMoodCounts.angry],
      ];
      negPairs.sort((a, b) => b[1] - a[1] || a[0].localeCompare(b[0]));
      const domNegKey = negPairs[0][0];
      const domNegLabel = CANONICAL_MOODS[domNegKey].label;

      const userMeta = scopedUsers.get(acc.userId);
      const assessmentMeta = latestAssessmentByUser.get(acc.userId);

      students.push({
        userId: acc.userId,
        displayName: userMeta?.displayName ?? "Student",
        studentNumber: userMeta?.studentNumber ?? null,
        college: userMeta?.primaryDept ?? "Not specified",
        program: userMeta?.primaryProgram ?? "Not specified",
        yearLevel: userMeta?.yearLevel ?? "Not specified",
        populationRole: userMeta?.roleKey ?? "unspecified",
        weekKey: acc.weekKey,
        weekLabel: acc.weekLabel,
        elevationTier,
        negativeDaysCount,
        loggedDaysCount,
        negativeCheckInCount: acc.negativeCheckIns,
        totalCheckInCount: acc.totalCheckIns,
        negativeShare: percent(acc.negativeCheckIns, acc.totalCheckIns),
        dominantNegativeMoodKey: domNegKey,
        dominantNegativeMoodLabel: domNegLabel,
        negativeMoodCounts: {...acc.negativeMoodCounts},
        averageMoodLevel: round2(acc.moodLevelSum / acc.totalCheckIns),
        hasStrainedAssessment: assessmentMeta?.isStrained ?? false,
        latestAssessmentBandLabel: assessmentMeta?.label ?? null,
        lastNegativeAt: new Date(acc.lastNegativeMs).toISOString(),
        dailyStrip,
      });
    }

    if (students.length === 0) continue;

    students.sort(
      (a, b) =>
        tierRank[a.elevationTier] - tierRank[b.elevationTier] ||
        b.negativeDaysCount - a.negativeDaysCount ||
        b.negativeCheckInCount - a.negativeCheckInCount ||
        a.averageMoodLevel - b.averageMoodLevel ||
        a.displayName.localeCompare(b.displayName) ||
        a.userId.localeCompare(b.userId),
    );

    const elevatedCount = students.filter((s) => s.elevationTier === "elevated").length;
    const watchCount = students.filter((s) => s.elevationTier === "watch").length;
    const loggedCount = students.filter((s) => s.elevationTier === "logged").length;

    groups.push({
      weekKey,
      weekLabel,
      elevatedCount,
      watchCount,
      loggedCount,
      totalStudents: students.length,
      students,
    });
  }

  const latestGroup = groups[0] ?? null;

  return {
    groups,
    defaultWeekKey: latestGroup?.weekKey ?? null,
    summary: {
      activeWeekKey: latestGroup?.weekKey ?? null,
      activeWeekLabel: latestGroup?.weekLabel ?? null,
      elevatedStudentCount: latestGroup?.elevatedCount ?? 0,
      watchStudentCount: latestGroup?.watchCount ?? 0,
      singleDayNegativeCount: latestGroup?.loggedCount ?? 0,
      totalNegativeLogStudents: latestGroup?.totalStudents ?? 0,
      periodUniqueElevatedStudents: periodElevatedUsers.size,
      periodUniqueNegativeStudents: periodNegativeUsers.size,
    },
  };
}

function buildActionableInsights(input: {
  elevatedUsersSummary: EmotionalActivityElevatedSummary;
  elevatedSignals: EmotionalActivityElevationSignal[];
  weeklyTrends: EmotionalActivityWeeklyTrend[];
  weekdayBreakdown: EmotionalActivityWeekdayBucket[];
  moodEngagement: EmotionalActivityMoodEngagement | null;
  moodBreakdown: EmotionalActivityBucket[];
  assessmentBreakdown: EmotionalActivityBucket[];
  dataSummary: EmotionalActivityDataSummary;
}): string[] {
  const insights: string[] = [];
  const {elevatedUsersSummary, dataSummary} = input;

  if (elevatedUsersSummary.activeWeekLabel) {
    if (elevatedUsersSummary.elevatedStudentCount > 0) {
      const watchText =
        elevatedUsersSummary.watchStudentCount > 0
          ? ` and ${elevatedUsersSummary.watchStudentCount} on Watch (2 days)`
          : "";
      const noun = elevatedUsersSummary.elevatedStudentCount === 1 ? "user" : "users";
      insights.push(
        `In ${elevatedUsersSummary.activeWeekLabel}, ${elevatedUsersSummary.elevatedStudentCount} ${noun} logged negative moods (Stressed, Sad, or Angry) on 3 or more days${watchText}. Review the Weekly Negative Mood Log to prioritize supportive outreach.`,
      );
    } else if (elevatedUsersSummary.watchStudentCount > 0) {
      const noun = elevatedUsersSummary.watchStudentCount === 1 ? "user" : "users";
      insights.push(
        `In ${elevatedUsersSummary.activeWeekLabel}, ${elevatedUsersSummary.watchStudentCount} ${noun} logged negative moods on 2 days (Watch). Monitor next week's check-ins for continued strain.`,
      );
    } else if (elevatedUsersSummary.singleDayNegativeCount > 0) {
      const noun = elevatedUsersSummary.singleDayNegativeCount === 1 ? "user" : "users";
      insights.push(
        `In ${elevatedUsersSummary.activeWeekLabel}, ${elevatedUsersSummary.singleDayNegativeCount} ${noun} logged a single-day negative mood and none reached the 3-day Elevated threshold.`,
      );
    }
  } else if (dataSummary.moodCheckInCount > 0) {
    insights.push(
      "No users logged negative moods (Stressed, Sad, or Angry) during Monday-Saturday school weeks in the selected period.",
    );
  }

  const elevated = input.elevatedSignals.filter((s) => s.severity === "elevated");
  const watching = input.elevatedSignals.filter((s) => s.severity === "watch");
  const improving = input.elevatedSignals.filter((s) => s.severity === "improving");

  if (elevated.length > 0) {
    insights.push(
      `${elevated[0].summary} Consider publishing coping guides in Insights Content or sharing PACC wellness reminders.`,
    );
  } else if (watching.length > 0) {
    insights.push(`Early shift to monitor: ${watching[0].summary}`);
  } else if (improving.length > 0) {
    insights.push(`Positive weekly trend: ${improving[0].summary}`);
  }

  const activeWeekdays = input.weekdayBreakdown.filter(
    (d) => d.eventCount > 0 && d.strainedShare != null,
  );
  if (activeWeekdays.length > 0) {
    const peakDay = [...activeWeekdays].sort(
      (a, b) => (b.strainedShare ?? -1) - (a.strainedShare ?? -1) || b.eventCount - a.eventCount,
    )[0];
    if ((peakDay.strainedShare ?? 0) >= 25) {
      insights.push(
        `Negative mood check-ins peak on ${peakDay.label} (${peakDay.strainedShare!.toFixed(1)}% across ${peakDay.eventCount} check-ins). Sharing check-in prompts or counselor schedules around ${peakDay.label} may help.`,
      );
    }
  }

  if (
    input.moodEngagement != null &&
    input.moodEngagement.avgCheckInsPerParticipant != null
  ) {
    const repeatText =
      input.moodEngagement.repeatParticipantRate != null
        ? `, with ${input.moodEngagement.repeatParticipantRate.toFixed(1)}% checking in across multiple days`
        : "";
    const avgScoreText =
      input.moodEngagement.averageMoodLevel != null
        ? ` (average mood score ${input.moodEngagement.averageMoodLevel.toFixed(2)} / 5.00)`
        : "";
    insights.push(
      `${dataSummary.moodParticipantCount} mood ${dataSummary.moodParticipantCount === 1 ? "participant" : "participants"} averaged ${input.moodEngagement.avgCheckInsPerParticipant.toFixed(1)} check-ins each${repeatText}${avgScoreText}.`,
    );
  }

  const topStrainedAssessment = input.assessmentBreakdown.find(
    (b) =>
      (b.key === "needs_attention" || b.key === "support_may_help") &&
      b.percentage != null &&
      b.percentage >= 25,
  );
  const topStrainedMood = input.moodBreakdown.find(
    (b) =>
      isNegativeMoodKey(b.key) &&
      b.percentage != null &&
      b.percentage >= 20,
  );
  if (topStrainedAssessment && topStrainedMood) {
    insights.push(
      `Both sources align: ${topStrainedMood.label} check-ins (${topStrainedMood.percentage!.toFixed(1)}%, ${topStrainedMood.eventCount} logs) coincide with ${topStrainedAssessment.label} assessments (${topStrainedAssessment.percentage!.toFixed(1)}%).`,
    );
  }

  if (insights.length > 0) {
    insights.push(
      "Emotional Activity reflects self-reported app check-ins and verified assessments (Monday-Saturday weekly tracking, Sunday excluded) to support proactive counselor outreach, not clinical diagnosis.",
    );
  }

  return insights;
}

export function buildEmotionalActivityReport(input: {
  users: Array<{id: string; data: RecordData}>;
  moodEntries: RecordData[];
  moods: RecordData[];
  assessments: RecordData[];
  range: {start: Date; end: Date; label: string};
  schoolYear: string;
  userCategory?: string;
  department?: string;
  program?: string;
  source?: EmotionalActivitySourceScope;
  configuredPopulation?: number | null;
  collegeNameById?: ReadonlyMap<string, string>;
  courseNameById?: ReadonlyMap<string, string>;
}): EmotionalActivityReport {
  const source: EmotionalActivitySourceScope = input.source ?? "all";
  const requestedCategory = input.userCategory ?? "all";
  const requestedDept = (input.department ?? "all").toLocaleLowerCase("en-US");
  const requestedProgram = (input.program ?? "all").toLocaleLowerCase("en-US");
  const collegeNameById = input.collegeNameById ?? new Map<string, string>();
  const courseNameById = input.courseNameById ?? new Map<string, string>();

  const appUsers = input.users.filter(({data}) => {
    const legacyRole = text(data.role).toLowerCase().replace(/[\s_-]+/g, "");
    if (["admin", "superadmin", "counselor", "portalstaff"].includes(legacyRole)) {
      return false;
    }
    const normalizedAccess = text(data.accessRole).toLowerCase().replace(/[\s_-]+/g, "");
    if (["admin", "superadmin", "counselor", "portalstaff"].includes(normalizedAccess)) {
      return false;
    }
    const isAppAccess = normalizedAccess === "" || normalizedAccess === "appuser" || normalizedAccess === "student";
    return isAppAccess && !text(data.staffAccountStatus);
  });

  const scopedUsers = new Map<string, ScopedUserMeta>();
  for (const {id, data} of appUsers) {
    const roleKey = normalizedPopulationRole(data);
    if (requestedCategory !== "all" && roleKey !== requestedCategory) continue;
    const dept = resolveUserDepartmentKeys(data, collegeNameById);
    if (requestedDept !== "all" && !dept.keys.has(requestedDept)) continue;
    const prog = resolveUserProgramKeys(data, courseNameById);
    if (requestedProgram !== "all" && !prog.keys.has(requestedProgram)) continue;
    scopedUsers.set(id, {
      userId: id,
      displayName: resolveUserDisplayName(data),
      studentNumber: resolveStudentNumber(data),
      roleKey,
      primaryDept: dept.primaryLabel,
      primaryProgram: prog.primaryLabel,
      yearLevel: text(data.yearLevel) || "Not specified",
    });
  }

  const participants = new Set<string>();
  const participantCategories = new Set<string>();
  const valenceMap = new Map<string, BucketAccumulator>();
  const moodMap = new Map<string, BucketAccumulator>();
  const assessmentMap = new Map<string, BucketAccumulator>();
  const periodMap = new Map<string, BucketAccumulator>();
  const weekMap = new Map<string, WeekAccumulator>();
  const lookbackWeekMap = new Map<string, WeekAccumulator>();
  const weekdayMap = new Map<string, WeekdayAccumulator>();
  const entryMethodMap = new Map<string, BucketAccumulator>();
  const studentWeekMap = new Map<string, Map<string, StudentWeekAccumulator>>();
  const latestAssessmentByUser = new Map<string, {
    key: string;
    label: string;
    isStrained: boolean;
    instantMs: number;
  }>();
  const moodUsers = new Set<string>();
  const moodDaysByUser = new Map<string, Set<string>>();
  const assessmentUsers = new Set<string>();
  let moodEventCount = 0;
  let moodLevelSum = 0;
  let assessmentEventCount = 0;
  let sundayExcludedCount = 0;
  let missingDemographicsCount = 0;
  let lastRecordMs = 0;

  // 4-week lookback window before range.start so weekly baselines work even on short ranges.
  const rangeStartWeek = manilaSchoolWeek(input.range.start);
  const lookbackStartMs = rangeStartWeek.startUtcMs - 4 * 7 * 86400000;

  const matchesAcademicYear = (record: RecordData): boolean => {
    const recordYear = text(record.academicYearId);
    return !recordYear || recordYear === input.schoolYear;
  };

  const inRange = (record: RecordData, instant: Date | undefined): boolean => {
    const recordYear = text(record.academicYearId);
    if (recordYear) {
      if (recordYear !== input.schoolYear) return false;
      if (!instant) return true;
      return instant >= input.range.start && instant < input.range.end;
    }
    return Boolean(instant && instant >= input.range.start && instant < input.range.end);
  };

  const inLookback = (record: RecordData, instant: Date | undefined): boolean => {
    if (!instant || !matchesAcademicYear(record)) return false;
    return instant.getTime() >= lookbackStartMs && instant < input.range.start;
  };

  const getOrCreateWeekday = (isoWeekday: number): WeekdayAccumulator | null => {
    if (isoWeekday < 1 || isoWeekday > 6) return null;
    const meta = SCHOOL_WEEKDAYS[isoWeekday - 1];
    const existing = weekdayMap.get(meta.bucketKey);
    if (existing) return existing;
    const created: WeekdayAccumulator = {
      key: meta.bucketKey,
      label: meta.label,
      users: new Set<string>(),
      totalEvents: 0,
      moodUsers: new Set<string>(),
      valenceMap: new Map<string, BucketAccumulator>(),
      moodMap: new Map<string, BucketAccumulator>(),
    };
    weekdayMap.set(meta.bucketKey, created);
    return created;
  };

  const recordStudentSchoolDayMood = (
    uid: string,
    instant: Date,
    cal: {isoWeekday: number; dateKey: string},
    mood: {key: string; label: string; level: number; valenceKey: "positive" | "neutral" | "strained"},
  ) => {
    if (cal.isoWeekday < 1 || cal.isoWeekday > 6) return;
    const wk = manilaSchoolWeek(instant);
    const dayMeta = SCHOOL_WEEKDAYS[cal.isoWeekday - 1];
    let weekUsers = studentWeekMap.get(wk.weekKey);
    if (!weekUsers) {
      weekUsers = new Map<string, StudentWeekAccumulator>();
      studentWeekMap.set(wk.weekKey, weekUsers);
    }
    let acc = weekUsers.get(uid);
    if (!acc) {
      acc = {
        userId: uid,
        weekKey: wk.weekKey,
        weekLabel: wk.label,
        weekDayDateKeys: wk.dayDateKeys,
        days: new Map<SchoolDayKey, StudentDayAccumulator>(),
        totalCheckIns: 0,
        negativeCheckIns: 0,
        moodLevelSum: 0,
        negativeMoodCounts: {stressed: 0, sad: 0, angry: 0},
        lastNegativeMs: 0,
      };
      weekUsers.set(uid, acc);
    }

    acc.totalCheckIns += 1;
    acc.moodLevelSum += mood.level;
    const negative = isNegativeMoodKey(mood.key);
    if (isNegativeMoodKey(mood.key)) {
      acc.negativeCheckIns += 1;
      acc.negativeMoodCounts[mood.key] += 1;
      if (instant.getTime() > acc.lastNegativeMs) {
        acc.lastNegativeMs = instant.getTime();
      }
    }

    let dayAcc = acc.days.get(dayMeta.dayKey);
    if (!dayAcc) {
      dayAcc = {
        dayKey: dayMeta.dayKey,
        dayLabel: dayMeta.label,
        dateKey: cal.dateKey,
        checkInCount: 0,
        negativeCount: 0,
        moodCounts: new Map(),
      };
      acc.days.set(dayMeta.dayKey, dayAcc);
    }
    dayAcc.checkInCount += 1;
    if (negative) dayAcc.negativeCount += 1;
    const existingMood = dayAcc.moodCounts.get(mood.key);
    if (existingMood) {
      existingMood.count += 1;
      existingMood.latestMs = Math.max(existingMood.latestMs, instant.getTime());
    } else {
      dayAcc.moodCounts.set(mood.key, {
        key: mood.key,
        label: mood.label,
        level: mood.level,
        isNegative: negative,
        count: 1,
        latestMs: instant.getTime(),
      });
    }
  };

  const trackParticipant = (uid: string, monthInfo?: {key: string; label: string}) => {
    const userMeta = scopedUsers.get(uid);
    if (!userMeta) return;
    if (!participants.has(uid) && (userMeta.roleKey === "unspecified" || userMeta.primaryDept === "Not specified")) {
      missingDemographicsCount += 1;
    }
    participants.add(uid);
    participantCategories.add(userMeta.roleKey);
    if (monthInfo) {
      addToBucket(periodMap, monthInfo.key, monthInfo.label, uid);
    }
  };

  if (source === "all" || source === "mood") {
    const seenMoodKeys = new Set<string>();
    for (const entry of [...input.moodEntries, ...input.moods]) {
      const uid = resolveMoodUserId(entry);
      if (!uid || !scopedUsers.has(uid)) continue;

      const reqId = text(entry.clientRequestId);
      const docId = text(entry.entryId || entry.id);
      const dedupeKey = reqId
        ? `${uid}:req:${reqId}`
        : docId
        ? `${uid}:id:${docId}`
        : null;
      if (dedupeKey) {
        if (seenMoodKeys.has(dedupeKey)) continue;
        seenMoodKeys.add(dedupeKey);
      }

      const instant =
        dateValue(entry.occurredAt) ||
        dateValue(entry.createdAt) ||
        dateValue(entry.timestamp) ||
        dateValue(entry.loggedAt) ||
        dateValue(entry.dateKey);
      const mood = canonicalMood(entry);
      if (!mood) continue;

      if (inRange(entry, instant)) {
        if (instant && instant.getTime() > lastRecordMs) {
          lastRecordMs = instant.getTime();
        }
        trackParticipant(uid, instant ? manilaMonth(instant) : undefined);
        moodUsers.add(uid);
        moodEventCount += 1;
        moodLevelSum += mood.level;
        addToBucket(moodMap, mood.key, mood.label, uid);
        addToBucket(valenceMap, mood.valenceKey, VALENCE_LABELS[mood.valenceKey], uid);

        const method = resolveEntryMethod(entry);
        addToBucket(entryMethodMap, method.key, method.label, uid);

        if (instant) {
          const cal = manilaCalendarParts(instant);
          let userDays = moodDaysByUser.get(uid);
          if (!userDays) {
            userDays = new Set<string>();
            moodDaysByUser.set(uid, userDays);
          }
          userDays.add(cal.dateKey);

          // Sunday (isoWeekday === 7) is explicitly excluded from Mon-Sat weekly tracking.
          if (cal.isoWeekday === 7) {
            sundayExcludedCount += 1;
          } else {
            const wk = manilaSchoolWeek(instant);
            recordWeekMood(getOrCreateWeek(weekMap, wk.weekKey, wk.label), uid, mood);

            const wd = getOrCreateWeekday(cal.isoWeekday);
            if (wd) {
              wd.users.add(uid);
              wd.totalEvents += 1;
              wd.moodUsers.add(uid);
              addToBucket(wd.moodMap, mood.key, mood.label, uid);
              addToBucket(wd.valenceMap, mood.valenceKey, VALENCE_LABELS[mood.valenceKey], uid);
            }

            recordStudentSchoolDayMood(uid, instant, cal, mood);
          }
        }
      } else if (inLookback(entry, instant) && instant) {
        const cal = manilaCalendarParts(instant);
        if (cal.isoWeekday !== 7) {
          const wk = manilaSchoolWeek(instant);
          recordWeekMood(getOrCreateWeek(lookbackWeekMap, wk.weekKey, wk.label), uid, mood);
        }
      }
    }
  }

  if (source === "all" || source === "assessment") {
    for (const assessment of input.assessments) {
      const uid = text(assessment.userId);
      if (!uid || !scopedUsers.has(uid)) continue;
      const instant =
        dateValue(assessment.submittedAt) ||
        dateValue(assessment.createdAt) ||
        dateValue(assessment.verifiedAt);
      const band = canonicalAssessmentBand(assessment);
      if (!band) continue;

      if (inRange(assessment, instant)) {
        if (instant && instant.getTime() > lastRecordMs) {
          lastRecordMs = instant.getTime();
        }
        trackParticipant(uid, instant ? manilaMonth(instant) : undefined);
        assessmentUsers.add(uid);
        assessmentEventCount += 1;
        addToBucket(assessmentMap, band.key, band.label, uid);
        addToBucket(valenceMap, band.valenceKey, VALENCE_LABELS[band.valenceKey], uid);

        const instantMs = instant?.getTime() ?? 0;
        const prev = latestAssessmentByUser.get(uid);
        if (!prev || instantMs >= prev.instantMs) {
          latestAssessmentByUser.set(uid, {
            key: band.key,
            label: band.label,
            isStrained: band.key === "needs_attention" || band.key === "support_may_help",
            instantMs,
          });
        }

        if (instant) {
          const cal = manilaCalendarParts(instant);
          if (cal.isoWeekday !== 7) {
            const wk = manilaSchoolWeek(instant);
            recordWeekAssessment(getOrCreateWeek(weekMap, wk.weekKey, wk.label), uid, band);

            const wd = getOrCreateWeekday(cal.isoWeekday);
            if (wd) {
              wd.users.add(uid);
              wd.totalEvents += 1;
              addToBucket(wd.valenceMap, band.valenceKey, VALENCE_LABELS[band.valenceKey], uid);
            }
          }
        }
      } else if (inLookback(assessment, instant) && instant) {
        const cal = manilaCalendarParts(instant);
        if (cal.isoWeekday !== 7) {
          const wk = manilaSchoolWeek(instant);
          recordWeekAssessment(getOrCreateWeek(lookbackWeekMap, wk.weekKey, wk.label), uid, band);
        }
      }
    }
  }

  const departmentCoverageNote =
    missingDemographicsCount > 0 && participants.size > 0
      ? "Some participants have unspecified role or college metadata and appear under Category not specified / Not specified when viewing all."
      : requestedProgram !== "all"
      ? "Filtered strictly to the selected college and program within your access scope."
      : requestedDept === "all"
      ? "Includes all app-user colleges and departments within your access scope."
      : "Filtered to the selected college or department only.";

  const dataSources: EmotionalActivityDataSourceInfo[] = [
    ...(source === "all" || source === "mood"
      ? [{
          key: "mood" as const,
          label: "Mobile App Mood Check-ins",
          description: "Daily Log your Mood entries (Great, Excited, Okay, Tired, Stressed, Sad, Angry). Journal notes and photos are never fetched.",
          recordCount: moodEventCount,
          userCount: moodUsers.size,
        }]
      : []),
    ...(source === "all" || source === "assessment"
      ? [{
          key: "assessment" as const,
          label: "Well-being Assessments",
          description: "Verified self-assessment well-being status bands submitted through the MindMate app.",
          recordCount: assessmentEventCount,
          userCount: assessmentUsers.size,
        }]
      : []),
  ];

  const populationApplies =
    (requestedCategory === "all" || requestedCategory === "student") &&
    input.configuredPopulation != null &&
    input.configuredPopulation > 0;

  const dataSummary: EmotionalActivityDataSummary = {
    payloadVersion: EMOTIONAL_ACTIVITY_PAYLOAD_VERSION,
    lastRecordAt: lastRecordMs > 0 ? new Date(lastRecordMs).toISOString() : null,
    uniqueParticipants: participants.size,
    scopedUsersCount: scopedUsers.size,
    configuredPopulation: populationApplies ? input.configuredPopulation! : null,
    totalRecords: moodEventCount + assessmentEventCount,
    moodCheckInCount: moodEventCount,
    moodParticipantCount: moodUsers.size,
    assessmentCount: assessmentEventCount,
    assessmentParticipantCount: assessmentUsers.size,
    sundayExcludedCount,
    isSmallSample: participants.size > 0 && participants.size < SMALL_SAMPLE_THRESHOLD,
    smallSampleThreshold: SMALL_SAMPLE_THRESHOLD,
    dataSources,
  };

  if (participants.size === 0) {
    return {
      status: "no_data",
      suppressed: false,
      suppressionThreshold: SMALL_SAMPLE_THRESHOLD,
      suppressionReason: null,
      sourceScopeKey: source,
      sourceScopeLabel: SOURCE_LABELS[source],
      schoolYear: input.schoolYear,
      dateRangeLabel: input.range.label,
      participationRate: null,
      appUserCohortShare: null,
      dominantValenceLabel: null,
      dominantMoodLabel: null,
      dominantMoodShare: null,
      hasMixedCategories: false,
      moodCheckInShare: null,
      assessmentShare: null,
      dataSummary,
      elevatedUsersSummary: {
        activeWeekKey: null,
        activeWeekLabel: null,
        elevatedStudentCount: 0,
        watchStudentCount: 0,
        singleDayNegativeCount: 0,
        totalNegativeLogStudents: 0,
        periodUniqueElevatedStudents: 0,
        periodUniqueNegativeStudents: 0,
      },
      weeklyStudentLogs: [],
      defaultStudentLogWeekKey: null,
      valenceBreakdown: [],
      moodBreakdown: [],
      assessmentBreakdown: [],
      periodTrends: [],
      weeklyTrends: [],
      elevatedMoodSignals: [],
      weekdayBreakdown: [],
      moodEngagement: null,
      actionableInsights: [],
      departmentCoverageNote,
    };
  }

  const valenceBreakdown = finalizeBuckets(valenceMap, "percentage");
  const moodBreakdown =
    moodEventCount > 0 ? finalizeBuckets(moodMap, "percentage") : [];
  const assessmentBreakdown =
    assessmentEventCount > 0 ? finalizeBuckets(assessmentMap, "percentage") : [];
  const periodTrends = finalizeBuckets(periodMap, "chronological");
  const weeklyTrends = finalizeWeeklyTrends(weekMap);
  const lookbackTrends = finalizeWeeklyTrends(lookbackWeekMap);
  const elevatedMoodSignals = buildElevationSignals(weeklyTrends, lookbackTrends);
  const weekdayBreakdown = weekdayMap.size > 0 ? finalizeWeekdays(weekdayMap) : [];
  const studentLogsResult = finalizeWeeklyStudentLogs(
    studentWeekMap,
    scopedUsers,
    latestAssessmentByUser,
  );

  let moodEngagement: EmotionalActivityMoodEngagement | null = null;
  if (moodUsers.size > 0 && moodEventCount > 0) {
    let repeatCount = 0;
    for (const uid of moodUsers) {
      if ((moodDaysByUser.get(uid)?.size ?? 1) >= 2) {
        repeatCount += 1;
      }
    }
    moodEngagement = {
      averageMoodLevel: round2(moodLevelSum / moodEventCount),
      avgCheckInsPerParticipant: round1(moodEventCount / moodUsers.size),
      repeatParticipantRate: percent(repeatCount, moodUsers.size),
      entryMethodBreakdown: finalizeBuckets(entryMethodMap, "percentage"),
    };
  }

  const actionableInsights = buildActionableInsights({
    elevatedUsersSummary: studentLogsResult.summary,
    elevatedSignals: elevatedMoodSignals,
    weeklyTrends,
    weekdayBreakdown,
    moodEngagement,
    moodBreakdown,
    assessmentBreakdown,
    dataSummary,
  });

  const topValence = valenceBreakdown[0];
  const topMood = moodBreakdown[0];
  const totalEvents = moodEventCount + assessmentEventCount;
  const canSplitSources = source === "all" && totalEvents > 0;

  return {
    status: "ready",
    suppressed: false,
    suppressionThreshold: SMALL_SAMPLE_THRESHOLD,
    suppressionReason: null,
    sourceScopeKey: source,
    sourceScopeLabel: SOURCE_LABELS[source],
    schoolYear: input.schoolYear,
    dateRangeLabel: input.range.label,
    participationRate: populationApplies
      ? percent(participants.size, input.configuredPopulation!)
      : null,
    appUserCohortShare:
      scopedUsers.size > 0 ? percent(participants.size, scopedUsers.size) : null,
    dominantValenceLabel: topValence ? topValence.label : null,
    dominantMoodLabel: topMood ? topMood.label : null,
    dominantMoodShare: topMood?.percentage ?? null,
    hasMixedCategories: participantCategories.size > 1,
    moodCheckInShare: canSplitSources ? percent(moodEventCount, totalEvents) : null,
    assessmentShare: canSplitSources ? percent(assessmentEventCount, totalEvents) : null,
    dataSummary,
    elevatedUsersSummary: studentLogsResult.summary,
    weeklyStudentLogs: studentLogsResult.groups,
    defaultStudentLogWeekKey: studentLogsResult.defaultWeekKey,
    valenceBreakdown,
    moodBreakdown,
    assessmentBreakdown,
    periodTrends,
    weeklyTrends,
    elevatedMoodSignals,
    weekdayBreakdown,
    moodEngagement,
    actionableInsights,
    departmentCoverageNote,
  };
}
