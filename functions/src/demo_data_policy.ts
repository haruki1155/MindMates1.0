export const ALLOWED_DEMO_PROJECTS = new Set<string>([
  "mindmate-staging",
  "mindmate-dev-4e91c",
]);

export const FORBIDDEN_PRODUCTION_PROJECTS = new Set<string>([
  "mind-mates-cd2cf",
]);

export const DEMO_SEED_PREFIX = "demo_sim_";

/**
 * Top-level collections always preserved during a clean demo reset.
 * Note: `users`, `user_devices`, `employee_id_reservations`, and
 * `staffAccessRequests` are handled selectively (preserving only portal
 * admin/counselor/staff records).
 */
export const PRESERVED_COLLECTIONS = new Set<string>([
  "academic_catalogue_imports",
  "appointment_policy",
  "college_counselor_assignments",
  "colleges",
  "counseling_population",
  "courses",
  "departments",
  "insight_categories",
  "insight_content",
  "insight_rules",
  "mind_aid_config",
  "pacc_availability",
  "recommendations",
  "system_config",
]);

/**
 * Top-level collections that hold mixed portal & app records and are pruned
 * selectively (preserving records belonging to preserved portal UIDs).
 */
export const SELECTIVELY_PRUNED_COLLECTIONS = new Set<string>([
  "employee_id_reservations",
  "staffAccessRequests",
  "user_devices",
  "users",
]);

/**
 * Top-level collections wiped recursively during `demo:reset`.
 */
export const WIPE_COLLECTIONS = new Set<string>([
  "_analytics_events",
  "_announcement_preview_limits",
  "_appointment_rate_limits",
  "_email_verification_limits",
  "_mind_aid_active_emergency_alerts",
  "_mind_aid_events",
  "_mind_aid_rate_limits",
  "_notification_lifecycle",
  "_password_reset_limits",
  "_secret_chat_events",
  "_secret_chat_moderation_events",
  "_secret_chat_rate_limits",
  "admin_audit_logs",
  "admin_status_summaries",
  "analytics_daily",
  "announcements",
  "appointment_booking_requests",
  "appointment_queue",
  "appointment_slots",
  "appointment_user_locks",
  "appointments",
  "assessmentCounselorViews",
  "assessment_feedback",
  "assessment_limits",
  "assessments",
  "backup_jobs",
  "breathing_sessions",
  "case_remarks",
  "counselor_inbox_reads",
  "counselor_threads",
  "emotional_activity_ai_briefs",
  "emotional_activity_snapshots",
  "inquiries",
  "inquiry_statuses",
  "mind_aid_analytics_daily",
  "mind_aid_dialogue_state",
  "mind_aid_emergency_alerts",
  "mind_aid_feedback",
  "mind_aid_messages",
  "mind_aid_preferences",
  "moodEntries",
  "moods",
  "notifications",
  "pending_registration_cancellations",
  "public_user_id_reservations",
  "reminder_preferences",
  "reports",
  "role_audit_logs",
  "role_correction_requests",
  "secret_chat_aliases",
  "secret_chat_comments",
  "secret_chat_interactions",
  "secret_chat_profile_stats",
  "secret_chat_profiles",
  "secret_chat_report_summaries",
  "secret_chat_reports",
  "secret_chats",
  "service_monitoring_daily",
  "sleep_entries",
  "sleep_preferences",
  "student_activation_attempts",
  "student_correction_requests",
  "student_id_reservations",
  "student_login_issuance",
  "student_personal_info",
  "student_recovery_contacts",
  "student_recovery_emails",
  "student_roster",
  "student_roster_imports",
  "testing_service_user_locks",
  "user_activities",
  "user_public_ids",
  "walk_in_imports",
]);

export const STORAGE_WIPE_PREFIXES = [
  "secret_chat_profiles/",
  "counseling_session_files/",
  "testing_service_files/",
  "announcement_media/",
  "profile_images/",
] as const;

export type CollectionAction = "preserve" | "selective" | "wipe" | "unknown";

export function assertAllowedDemoProject(projectId: string): string {
  const cleaned = projectId.trim();
  if (!cleaned) {
    throw new Error("A target Firebase project ID is required.");
  }
  if (FORBIDDEN_PRODUCTION_PROJECTS.has(cleaned) || !ALLOWED_DEMO_PROJECTS.has(cleaned)) {
    throw new Error(
      `Refusing to run demo data manager on disallowed project "${cleaned}". Only staging (${[...ALLOWED_DEMO_PROJECTS].join(", ")}) is allowed.`,
    );
  }
  return cleaned;
}

export function classifyCollection(name: string): CollectionAction {
  if (PRESERVED_COLLECTIONS.has(name)) return "preserve";
  if (SELECTIVELY_PRUNED_COLLECTIONS.has(name)) return "selective";
  if (WIPE_COLLECTIONS.has(name)) return "wipe";
  return "unknown";
}

const PORTAL_ROLE_KEYS = new Set(["admin", "superadmin", "counselor", "portalstaff"]);

/**
 * Returns true if a `users/{uid}` profile belongs to an Admin Web Portal account
 * (Super Admin, Admin, Counselor, or Portal Staff) that must survive clean resets.
 */
export function isPreservedPortalUser(
  uid: string,
  userData: Record<string, unknown> | undefined | null,
  superAdminUid?: string | null,
): boolean {
  const cleanUid = uid.trim();
  if (!cleanUid) return false;
  if (superAdminUid && cleanUid === superAdminUid.trim()) return true;
  if (!userData) return false;

  const accessRole = String(userData.accessRole ?? "").trim().toLowerCase().replace(/[\s_-]+/g, "");
  const legacyRole = String(userData.role ?? "").trim().toLowerCase().replace(/[\s_-]+/g, "");
  if (PORTAL_ROLE_KEYS.has(accessRole) || PORTAL_ROLE_KEYS.has(legacyRole)) return true;

  if (userData.staffAccountStatus != null && String(userData.staffAccountStatus).trim() !== "") {
    return true;
  }
  return false;
}

export function isDemoSeedRecord(
  docId: string,
  data?: Record<string, unknown> | null,
): boolean {
  if (data?.demoSeed === true) return true;
  const lower = docId.toLowerCase();
  return lower.startsWith(DEMO_SEED_PREFIX) ||
    lower.includes(`_${DEMO_SEED_PREFIX}`) ||
    lower.startsWith("demo-2026-");
}

export function shouldDeleteStoragePath(
  objectPath: string,
  preservedPortalUids: ReadonlySet<string>,
): boolean {
  const path = objectPath.trim();
  if (!path) return false;
  if (path.startsWith("profile_images/")) {
    const parts = path.split("/");
    const ownerUid = parts[1] ?? "";
    if (ownerUid && preservedPortalUids.has(ownerUid)) return false;
    return true;
  }
  return STORAGE_WIPE_PREFIXES.some((prefix) => prefix !== "profile_images/" && path.startsWith(prefix));
}

export type DemoAppointmentSlot = {
  isoDate: string;
  hour: number;
  millis: number;
  timeLabel: string;
  offsetDays: number;
};

const DEMO_MANILA_OFFSET_MS = 8 * 60 * 60 * 1000;
const DEMO_DAY_MS = 24 * 60 * 60 * 1000;
const DEMO_APPOINTMENT_HOURS = [9, 10, 11, 13, 14, 15] as const;

function demoManilaIsoDateOffset(anchorDate: Date, deltaDays: number): string {
  const shifted = new Date(anchorDate.getTime() + DEMO_MANILA_OFFSET_MS + deltaDays * DEMO_DAY_MS);
  const y = shifted.getUTCFullYear();
  const m = String(shifted.getUTCMonth() + 1).padStart(2, "0");
  const d = String(shifted.getUTCDate()).padStart(2, "0");
  return `${y}-${m}-${d}`;
}

function formatDemoHourLabel(hour: number): string {
  const displayHour = hour > 12 ? hour - 12 : hour;
  return `${String(displayHour).padStart(2, "0")}:00 ${hour >= 12 ? "PM" : "AM"}`;
}

/**
 * Allocates strictly distinct future Manila weekday whole-hour slots for active
 * demo appointments and separate non-conflicting slots for reschedule proposals.
 */
export function allocateDemoUpcomingSlots(
  anchorDate: Date,
  activeCount: number,
  proposalCount = 0,
  occupiedMillis: ReadonlySet<number> = new Set(),
): {activeSlots: DemoAppointmentSlot[]; proposalSlots: DemoAppointmentSlot[]} {
  const totalNeeded = Math.max(0, activeCount) + Math.max(0, proposalCount);
  const all: DemoAppointmentSlot[] = [];
  for (let offsetDays = 1; all.length < totalNeeded; offsetDays += 1) {
    const isoDate = demoManilaIsoDateOffset(anchorDate, offsetDays);
    const dow = new Date(`${isoDate}T12:00:00+08:00`).getUTCDay();
    if (dow === 0 || dow === 6) continue; // PACC is closed on weekends.
    for (const hour of DEMO_APPOINTMENT_HOURS) {
      if (all.length >= totalNeeded) break;
      const hh = String(hour).padStart(2, "0");
      const millis = new Date(`${isoDate}T${hh}:00:00+08:00`).getTime();
      if (occupiedMillis.has(millis)) continue;
      all.push({
        isoDate,
        hour,
        millis,
        timeLabel: formatDemoHourLabel(hour),
        offsetDays,
      });
    }
  }
  return {
    activeSlots: all.slice(0, Math.max(0, activeCount)),
    proposalSlots: all.slice(Math.max(0, activeCount), totalNeeded),
  };
}
