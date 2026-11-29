import {FieldValue, Firestore, getFirestore} from "firebase-admin/firestore";
import {HttpsError, onCall} from "firebase-functions/v2/https";

import {requireClinical, requireUid} from "./access";

/** Distinct reporters needed before an item is hidden for staff review. */
export const REPORT_THRESHOLD = 3;
/** Must match `SecretChatReportReason` in lib/models/secret_chat_model.dart. */
export const REPORT_REASONS = ["bullying", "self_harm_concern", "personal_info", "spam", "other"] as const;
export type ReportReason = typeof REPORT_REASONS[number];
export type ReportTarget = "post" | "comment";
export type ModerationAction = "restore" | "remove";

const TARGET_COLLECTIONS: Record<ReportTarget, string> = {
  post: "secret_chats",
  comment: "secret_chat_comments",
};
const ID_PATTERN = /^[A-Za-z0-9_-]{1,150}$/;
const MAX_DETAILS = 300;
const PREVIEW_LENGTH = 280;
export const REPORTS = "secret_chat_reports";
export const REPORT_SUMMARIES = "secret_chat_report_summaries";

export interface ReportInput {
  targetType: ReportTarget;
  targetId: string;
  reason: ReportReason;
  details: string;
}

export interface ModerationInput {
  targetType: ReportTarget;
  targetId: string;
  action: ModerationAction;
}

function parseTarget(data: Record<string, unknown>): {targetType: ReportTarget; targetId: string} {
  const targetType = data.targetType;
  if (targetType !== "post" && targetType !== "comment") {
    throw new HttpsError("invalid-argument", "Choose a post or reply to report.");
  }
  const targetId = typeof data.targetId === "string" ? data.targetId.trim() : "";
  if (!ID_PATTERN.test(targetId)) {
    throw new HttpsError("invalid-argument", "The reported item is invalid.");
  }
  return {targetType, targetId};
}

export function parseReportInput(raw: unknown): ReportInput {
  const data = (raw ?? {}) as Record<string, unknown>;
  const target = parseTarget(data);
  const reason = data.reason;
  if (typeof reason !== "string" || !(REPORT_REASONS as readonly string[]).includes(reason)) {
    throw new HttpsError("invalid-argument", "Choose a reason for this report.");
  }
  const details = typeof data.details === "string" ? data.details.trim() : "";
  if (details.length > MAX_DETAILS) {
    throw new HttpsError("invalid-argument", `Keep report details under ${MAX_DETAILS} characters.`);
  }
  return {...target, reason: reason as ReportReason, details};
}

export function parseModerationInput(raw: unknown): ModerationInput {
  const data = (raw ?? {}) as Record<string, unknown>;
  const target = parseTarget(data);
  if (data.action !== "restore" && data.action !== "remove") {
    throw new HttpsError("invalid-argument", "Choose restore or remove.");
  }
  return {...target, action: data.action};
}

const summaryId = (type: ReportTarget, id: string) => `${type}_${id}`;

/**
 * Records one report per person per item. Once [REPORT_THRESHOLD] different
 * people have reported an active item, it becomes `under_review`, which the
 * rules already hide from students (and the comment trigger un-counts).
 */
export async function fileSecretChatReport(
  db: Firestore,
  reporterId: string,
  input: ReportInput,
): Promise<{duplicate: boolean; hidden: boolean}> {
  const key = summaryId(input.targetType, input.targetId);
  const targetRef = db.collection(TARGET_COLLECTIONS[input.targetType]).doc(input.targetId);
  const reportRef = db.collection(REPORTS).doc(`${key}_${reporterId}`);
  const summaryRef = db.collection(REPORT_SUMMARIES).doc(key);

  return db.runTransaction(async (transaction) => {
    const [target, existing, summary] = await Promise.all([
      transaction.get(targetRef),
      transaction.get(reportRef),
      transaction.get(summaryRef),
    ]);
    const data = target.data();
    const status = String(data?.moderationStatus ?? "");
    if (!data || (status !== "active" && status !== "under_review")) {
      throw new HttpsError("not-found", "This content is no longer available.");
    }
    if (data.authorId === reporterId) {
      throw new HttpsError("failed-precondition", "You can't report your own post or reply.");
    }
    if (existing.exists) return {duplicate: true, hidden: status === "under_review"};

    const reportCount = Number(summary.data()?.reportCount ?? 0) + 1;
    const hide = status === "active" && reportCount >= REPORT_THRESHOLD;
    const now = FieldValue.serverTimestamp();
    transaction.create(reportRef, {
      targetType: input.targetType,
      targetId: input.targetId,
      postId: input.targetType === "post" ? input.targetId : String(data.postId ?? ""),
      reporterId,
      reason: input.reason,
      details: input.details,
      createdAt: now,
    });
    transaction.set(summaryRef, {
      targetType: input.targetType,
      targetId: input.targetId,
      postId: input.targetType === "post" ? input.targetId : String(data.postId ?? ""),
      preview: String(data.message ?? "").slice(0, PREVIEW_LENGTH),
      reportCount,
      reasons: FieldValue.arrayUnion(input.reason),
      latestDetails: input.details || (summary.data()?.latestDetails ?? ""),
      status: hide || status === "under_review" ? "under_review" : "open",
      resolved: false,
      lastReportedAt: now,
      ...(summary.exists ? {} : {createdAt: now}),
    }, {merge: true});
    if (hide) transaction.update(targetRef, {moderationStatus: "under_review", updatedAt: now});
    return {duplicate: false, hidden: hide || status === "under_review"};
  });
}

/**
 * Staff decision on a reported item. Restoring resets the count, so the same
 * people's earlier reports cannot hide it again; new reporters still can.
 */
export async function moderateSecretChatReport(
  db: Firestore,
  moderatorId: string,
  input: ModerationInput,
): Promise<{status: string}> {
  const key = summaryId(input.targetType, input.targetId);
  const targetRef = db.collection(TARGET_COLLECTIONS[input.targetType]).doc(input.targetId);
  const summaryRef = db.collection(REPORT_SUMMARIES).doc(key);
  const matchingReports = input.action === "restore"
    ? await db.collection(REPORTS).where("targetId", "==", input.targetId).get()
    : null;
  const targetReportRefs = matchingReports
    ? matchingReports.docs
      .filter((doc) => doc.data().targetType === input.targetType)
      .map((doc) => doc.ref)
    : [];

  return db.runTransaction(async (transaction) => {
    const [target, summary] = await Promise.all([transaction.get(targetRef), transaction.get(summaryRef)]);
    if (!summary.exists) throw new HttpsError("not-found", "This report was not found.");
    const now = FieldValue.serverTimestamp();
    const status = !target.exists ? "removed" : input.action === "restore" ? "restored" : "removed";
    if (target.exists) {
      transaction.update(targetRef, {
        moderationStatus: input.action === "restore" ? "active" : "removed",
        ...(input.action === "restore" ? {restoredAt: now} : {}),
        updatedAt: now,
      });
    }
    transaction.set(summaryRef, {
      status,
      resolved: true,
      resolvedBy: moderatorId,
      resolvedAt: now,
      ...(status === "restored" ? {reportCount: 0} : {}),
    }, {merge: true});
    if (status === "restored") {
      // Keep the report doc so earlier reporters still cannot re-hide the item,
      // while marking it restored so the app immediately unhides it for them.
      for (const reportRef of targetReportRefs) {
        transaction.set(reportRef, {
          moderationOutcome: "restored",
          restoredAt: now,
        }, {merge: true});
      }
    }
    return {status};
  });
}

export const reportSecretChatContent = onCall(async (request) => {
  const reporterId = requireUid(request);
  const input = parseReportInput(request.data);
  return fileSecretChatReport(getFirestore(), reporterId, input);
});

export const moderateSecretChatContent = onCall(async (request) => {
  const moderatorId = requireUid(request);
  // Same staff who may change moderationStatus in the rules (isAdmin()).
  await requireClinical(moderatorId);
  const input = parseModerationInput(request.data);
  return moderateSecretChatReport(getFirestore(), moderatorId, input);
});
