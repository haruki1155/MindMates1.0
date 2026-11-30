import {FieldPath, FieldValue, Firestore, getFirestore, Timestamp} from "firebase-admin/firestore";
import {onDocumentWritten} from "firebase-functions/v2/firestore";

import {ANNOUNCEMENT_AUDIENCE_ROLES, AnnouncementAudienceRole} from "./announcements";

const ANNOUNCEMENT_NOTIFICATION_TTL_DAYS = 30;
const DAY_MILLIS = 24 * 60 * 60 * 1000;
const USER_PAGE_SIZE = 500;
const MAX_USERS_SCANNED = 5000;
const BATCH_WRITE_LIMIT = 450;

const AUDIENCE_SET = new Set<string>(ANNOUNCEMENT_AUDIENCE_ROLES);
const PORTAL_ROLES = new Set(["admin", "superadmin", "counselor", "portalstaff"]);

export const ANNOUNCEMENT_PUBLISHED_NOTIFICATION_TYPE = "announcement_published";

export function trimAnnouncementPreview(raw: unknown, maxLength = 120): string {
  const cleaned = typeof raw === "string" ? raw.trim().replace(/\s+/g, " ") : "";
  if (!cleaned) return "";
  if (cleaned.length <= maxLength) return cleaned;
  return `${cleaned.slice(0, Math.max(1, maxLength - 1)).trimEnd()}…`;
}

export function normalizeAnnouncementAudienceRoles(raw: unknown): AnnouncementAudienceRole[] {
  if (!Array.isArray(raw)) return [...ANNOUNCEMENT_AUDIENCE_ROLES];
  const valid = ANNOUNCEMENT_AUDIENCE_ROLES.filter((role) => raw.includes(role));
  return valid.length ? valid : [...ANNOUNCEMENT_AUDIENCE_ROLES];
}

/**
 * Resolves the mobile app-user audience role (`student`, `teaching`, or `nonTeaching`)
 * matching `firestore.rules::effectiveAnnouncementAudienceRole()`, while excluding
 * suspended/inactive accounts and portal-only staff/admin/counselor accounts.
 */
export function resolveAnnouncementRecipientRole(
  userData: Record<string, unknown>,
): AnnouncementAudienceRole | null {
  const accountStatus = String(userData.accountStatus ?? "active").trim().toLowerCase();
  if (accountStatus && accountStatus !== "active") return null;

  const staffStatus = String(userData.staffAccountStatus ?? "").trim();
  if (staffStatus) return null;

  const normalizedAccess = String(userData.accessRole ?? "").trim().toLowerCase().replace(/[\s_-]+/g, "");
  const normalizedLegacy = String(userData.role ?? "").trim().toLowerCase().replace(/[\s_-]+/g, "");
  if (PORTAL_ROLES.has(normalizedAccess) || PORTAL_ROLES.has(normalizedLegacy)) return null;

  const pop = typeof userData.populationRole === "string" ? userData.populationRole.trim() : "";
  if (AUDIENCE_SET.has(pop)) return pop as AnnouncementAudienceRole;

  const declared = typeof userData.declaredRole === "string" ? userData.declaredRole.trim() : "";
  if (AUDIENCE_SET.has(declared)) return declared as AnnouncementAudienceRole;

  if (normalizedAccess && normalizedAccess !== "appuser" && normalizedAccess !== "student") {
    return null;
  }

  if (normalizedLegacy === "student") return "student";
  if (normalizedLegacy === "teaching" || normalizedLegacy === "faculty") return "teaching";
  if (normalizedLegacy === "nonteaching" || normalizedLegacy === "staff") return "nonTeaching";
  return null;
}

export function isEligibleAnnouncementRecipient(
  userId: string,
  userData: Record<string, unknown>,
  targetAudiences: ReadonlySet<AnnouncementAudienceRole>,
): boolean {
  if (!userId || !targetAudiences.size) return false;
  const role = resolveAnnouncementRecipientRole(userData);
  return role != null && targetAudiences.has(role);
}

export function shouldNotifyAnnouncementTransition(
  beforeData: Record<string, unknown> | undefined | null,
  afterData: Record<string, unknown> | undefined | null,
): boolean {
  if (!afterData || afterData.status !== "published") return false;
  return beforeData?.status !== "published";
}

export function buildAnnouncementNotificationRecord(input: {
  userId: string;
  announcementId: string;
  postType?: unknown;
  title?: unknown;
  body?: unknown;
  nowMs?: number;
}): Record<string, unknown> {
  const postType = input.postType === "information" ? "information" : "announcement";
  const headline = trimAnnouncementPreview(input.title, 90);
  const excerpt = trimAnnouncementPreview(input.body, 110);
  const nowMs = input.nowMs ?? Date.now();
  const expiresAt = Timestamp.fromMillis(nowMs + ANNOUNCEMENT_NOTIFICATION_TTL_DAYS * DAY_MILLIS);

  const notificationTitle = postType === "information"
    ? "New PACC Information"
    : "New PACC Announcement";

  let notificationBody: string;
  if (headline && excerpt) {
    notificationBody = trimAnnouncementPreview(`${headline} — ${excerpt}`, 160);
  } else if (headline) {
    notificationBody = headline;
  } else if (excerpt) {
    notificationBody = excerpt;
  } else {
    notificationBody = "Open Announcements to view the latest update from PACC.";
  }

  return {
    userId: input.userId,
    type: ANNOUNCEMENT_PUBLISHED_NOTIFICATION_TYPE,
    title: notificationTitle,
    body: notificationBody,
    announcementId: input.announcementId,
    postType,
    readAt: null,
    createdAt: FieldValue.serverTimestamp(),
    expiresAt,
  };
}

export async function notifyPublishedAnnouncement(input: {
  db: Firestore;
  announcementId: string;
  data: Record<string, unknown>;
}): Promise<number> {
  if (!input.announcementId || input.data.status !== "published") return 0;

  const targetAudiences = new Set<AnnouncementAudienceRole>(
    normalizeAnnouncementAudienceRoles(input.data.audienceRoles),
  );
  const recipientIds: string[] = [];

  let scanned = 0;
  let lastDocId: string | null = null;
  while (scanned < MAX_USERS_SCANNED) {
    let query = input.db
      .collection("users")
      .orderBy(FieldPath.documentId())
      .limit(Math.min(USER_PAGE_SIZE, MAX_USERS_SCANNED - scanned));
    if (lastDocId) query = query.startAfter(lastDocId);
    const snap = await query.get();
    if (snap.empty) break;
    scanned += snap.docs.length;
    lastDocId = snap.docs[snap.docs.length - 1].id;
    for (const doc of snap.docs) {
      if (isEligibleAnnouncementRecipient(doc.id, doc.data(), targetAudiences)) {
        recipientIds.push(doc.id);
      }
    }
    if (snap.docs.length < USER_PAGE_SIZE) break;
  }

  if (!recipientIds.length) return 0;

  let written = 0;
  for (let i = 0; i < recipientIds.length; i += BATCH_WRITE_LIMIT) {
    const chunk = recipientIds.slice(i, i + BATCH_WRITE_LIMIT);
    const refs = chunk.map((recipientId) =>
      input.db.collection("notifications").doc(`announcement_${input.announcementId}_${recipientId}`),
    );
    const existingSnaps = await input.db.getAll(...refs);
    const batch = input.db.batch();
    let batchCount = 0;
    for (let index = 0; index < chunk.length; index++) {
      if (existingSnaps[index].exists) continue;
      batch.create(
        refs[index],
        buildAnnouncementNotificationRecord({
          userId: chunk[index],
          announcementId: input.announcementId,
          postType: input.data.postType,
          title: input.data.title,
          body: input.data.body,
        }),
      );
      batchCount++;
    }
    if (batchCount > 0) {
      await batch.commit();
      written += batchCount;
    }
  }

  return written;
}

export const notifyOnAnnouncementPublished = onDocumentWritten(
  {document: "announcements/{announcementId}", region: "asia-east1", retry: true},
  async (event) => {
    const before = event.data?.before.exists ? event.data.before.data() : null;
    const after = event.data?.after.exists ? event.data.after.data() : null;
    if (!shouldNotifyAnnouncementTransition(before, after)) return;
    const announcementId = event.params.announcementId;
    if (!announcementId || !after) return;
    await notifyPublishedAnnouncement({
      db: getFirestore(),
      announcementId,
      data: after,
    });
  },
);
