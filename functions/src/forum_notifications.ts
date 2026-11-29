import {FieldValue, Firestore, getFirestore, Timestamp} from "firebase-admin/firestore";
import {onDocumentCreated} from "firebase-functions/v2/firestore";
import {HttpsError, onCall} from "firebase-functions/v2/https";

import {requireUid} from "./access";
import {OPEN_FORUM_TOPIC_LABELS, OpenForumTopic} from "./secret_chat_publish";

const FORUM_NOTIFICATION_TTL_DAYS = 30;
const DAY_MILLIS = 24 * 60 * 60 * 1000;
const MAX_NEW_POST_RECIPIENTS = 1500;
const BATCH_WRITE_LIMIT = 450;

export type ForumNotificationType = "forum_reaction" | "forum_comment" | "forum_post";

export function trimForumPreview(raw: unknown, maxLength = 90): string {
  const cleaned = typeof raw === "string" ? raw.trim().replace(/\s+/g, " ") : "";
  if (!cleaned) return "";
  if (cleaned.length <= maxLength) return cleaned;
  return `${cleaned.slice(0, Math.max(1, maxLength - 1)).trimEnd()}…`;
}

export function openForumTopicLabel(topic: unknown): string | null {
  if (typeof topic !== "string") return null;
  const key = topic.trim() as OpenForumTopic;
  return key in OPEN_FORUM_TOPIC_LABELS ? OPEN_FORUM_TOPIC_LABELS[key] : null;
}

export function isEligibleForumPostRecipient(
  userId: string,
  userData: Record<string, unknown>,
  authorId: string,
  mutedUserIds: ReadonlySet<string>,
): boolean {
  if (!userId || userId === authorId) return false;
  if (mutedUserIds.has(userId)) return false;
  const accountStatus = String(userData.accountStatus ?? "active").trim().toLowerCase();
  if (accountStatus && accountStatus !== "active") return false;
  const staffStatus = String(userData.staffAccountStatus ?? "").trim();
  if (staffStatus) return false;
  const legacyRole = String(userData.role ?? "").trim().toLowerCase().replace(/[\s_-]+/g, "");
  if (["admin", "superadmin", "counselor", "portalstaff"].includes(legacyRole)) return false;
  const accessRole = String(userData.accessRole ?? "").trim().toLowerCase().replace(/[\s_-]+/g, "");
  if (["admin", "superadmin", "counselor", "portalstaff"].includes(accessRole)) return false;
  return accessRole === "" || accessRole === "appuser" || accessRole === "student";
}

export function buildForumNotificationRecord(input: {
  userId: string;
  type: ForumNotificationType;
  postId: string;
  forumTopic?: string | null;
  actorAlias: string;
  preview: string;
  nowMs?: number;
}): Record<string, unknown> {
  const alias = input.actorAlias.trim() || "Someone";
  const preview = trimForumPreview(input.preview);
  const topicLabel = openForumTopicLabel(input.forumTopic);
  const nowMs = input.nowMs ?? Date.now();
  const expiresAt = Timestamp.fromMillis(nowMs + FORUM_NOTIFICATION_TTL_DAYS * DAY_MILLIS);

  let title: string;
  let body: string;
  if (input.type === "forum_reaction") {
    title = "New reaction on your Forum post";
    body = preview
      ? `${alias} reacted to your post: "${preview}"`
      : `${alias} reacted to your Forum post.`;
  } else if (input.type === "forum_comment") {
    title = "New reply on your Forum post";
    body = preview
      ? `${alias} replied: "${preview}"`
      : `${alias} replied to your Forum post.`;
  } else {
    title = topicLabel ? `New post in Open Forum · ${topicLabel}` : "New post in Forum";
    body = preview
      ? `${alias} shared: "${preview}"`
      : `${alias} shared a new post in the Forum.`;
  }

  return {
    userId: input.userId,
    type: input.type,
    title,
    body,
    postId: input.postId,
    ...(typeof input.forumTopic === "string" && input.forumTopic.trim()
      ? {forumTopic: input.forumTopic.trim()}
      : {}),
    actorAlias: alias,
    readAt: null,
    createdAt: FieldValue.serverTimestamp(),
    expiresAt,
  };
}

export async function resolveForumActorAlias(db: Firestore, actorId: string): Promise<string> {
  if (!actorId) return "Someone";
  const snap = await db.collection("secret_chat_profiles").doc(actorId).get();
  const alias = typeof snap.data()?.alias === "string" ? snap.data()!.alias.trim() : "";
  return alias || "Someone";
}

export async function isForumNotificationsEnabled(db: Firestore, userId: string): Promise<boolean> {
  if (!userId) return false;
  const snap = await db.collection("secret_chat_profiles").doc(userId).get();
  return snap.data()?.notificationsEnabled !== false;
}

export async function notifyForumReaction(input: {
  db: Firestore;
  postId: string;
  postAuthorId: string;
  postPreview: string;
  actorId: string;
  forumTopic?: string | null;
}): Promise<boolean> {
  if (!input.postAuthorId || !input.actorId || input.postAuthorId === input.actorId) {
    return false;
  }
  const enabled = await isForumNotificationsEnabled(input.db, input.postAuthorId);
  if (!enabled) return false;

  const actorAlias = await resolveForumActorAlias(input.db, input.actorId);
  const docId = `forum_react_${input.postId}_${input.actorId}`;
  const ref = input.db.collection("notifications").doc(docId);
  try {
    await ref.create(
      buildForumNotificationRecord({
        userId: input.postAuthorId,
        type: "forum_reaction",
        postId: input.postId,
        forumTopic: input.forumTopic,
        actorAlias,
        preview: input.postPreview,
      }),
    );
    return true;
  } catch (error) {
    // Already notified for this (postId, actorId) pair; avoid spam on re-likes.
    const code = (error as {code?: unknown})?.code;
    if (code === 6 || code === "already-exists") return false;
    throw error;
  }
}

export async function notifyForumComment(input: {
  db: Firestore;
  postId: string;
  commentId: string;
  postAuthorId: string;
  commentPreview: string;
  actorId: string;
  forumTopic?: string | null;
}): Promise<boolean> {
  if (!input.postAuthorId || !input.actorId || input.postAuthorId === input.actorId) {
    return false;
  }
  const enabled = await isForumNotificationsEnabled(input.db, input.postAuthorId);
  if (!enabled) return false;

  const actorAlias = await resolveForumActorAlias(input.db, input.actorId);
  const docId = `forum_comment_${input.commentId}`;
  const ref = input.db.collection("notifications").doc(docId);
  try {
    await ref.create(
      buildForumNotificationRecord({
        userId: input.postAuthorId,
        type: "forum_comment",
        postId: input.postId,
        forumTopic: input.forumTopic,
        actorAlias,
        preview: input.commentPreview,
      }),
    );
    return true;
  } catch (error) {
    const code = (error as {code?: unknown})?.code;
    if (code === 6 || code === "already-exists") return false;
    throw error;
  }
}

export async function notifyNewForumPost(input: {
  db: Firestore;
  postId: string;
  authorId: string;
  postPreview: string;
  forumTopic?: string | null;
}): Promise<number> {
  const [actorAlias, mutedSnap, usersSnap] = await Promise.all([
    resolveForumActorAlias(input.db, input.authorId),
    input.db.collection("secret_chat_profiles").where("notificationsEnabled", "==", false).get(),
    input.db.collection("users").limit(MAX_NEW_POST_RECIPIENTS).get(),
  ]);

  const mutedUserIds = new Set<string>(mutedSnap.docs.map((doc) => doc.id));
  const recipientIds: string[] = [];
  for (const doc of usersSnap.docs) {
    if (isEligibleForumPostRecipient(doc.id, doc.data(), input.authorId, mutedUserIds)) {
      recipientIds.push(doc.id);
    }
  }
  if (recipientIds.length === 0) return 0;

  let written = 0;
  for (let i = 0; i < recipientIds.length; i += BATCH_WRITE_LIMIT) {
    const chunk = recipientIds.slice(i, i + BATCH_WRITE_LIMIT);
    const batch = input.db.batch();
    for (const recipientId of chunk) {
      const ref = input.db.collection("notifications").doc(`forum_post_${input.postId}_${recipientId}`);
      batch.set(
        ref,
        buildForumNotificationRecord({
          userId: recipientId,
          type: "forum_post",
          postId: input.postId,
          forumTopic: input.forumTopic,
          actorAlias,
          preview: input.postPreview,
        }),
        {merge: false},
      );
    }
    await batch.commit();
    written += chunk.length;
  }
  return written;
}

export const notifyOnForumPostCreated = onDocumentCreated(
  {document: "secret_chats/{postId}", retry: true},
  async (event) => {
    const data = event.data?.data();
    if (!data || data.moderationStatus !== "active") return;
    const authorId = String(data.authorId ?? "").trim();
    const postId = event.params.postId;
    if (!authorId || !postId) return;
    await notifyNewForumPost({
      db: getFirestore(),
      postId,
      authorId,
      postPreview: String(data.message ?? ""),
      forumTopic: typeof data.openForumTopic === "string" ? data.openForumTopic : null,
    });
  },
);

export const updateForumNotificationPreference = onCall(async (request) => {
  const userId = requireUid(request);
  const enabled = request.data?.enabled;
  if (typeof enabled !== "boolean") {
    throw new HttpsError("invalid-argument", "Choose whether Forum notifications are enabled.");
  }
  const db = getFirestore();
  const profileRef = db.collection("secret_chat_profiles").doc(userId);
  const before = await profileRef.get();
  const existing = before.data() ?? {};
  await profileRef.set({
    userId,
    alias: typeof existing.alias === "string" && existing.alias.trim() ? existing.alias : "Anonymous",
    aliasKey: typeof existing.aliasKey === "string" ? existing.aliasKey : "",
    notificationsEnabled: enabled,
    ...(before.exists ? {} : {createdAt: FieldValue.serverTimestamp()}),
    updatedAt: FieldValue.serverTimestamp(),
  }, {merge: true});
  const after = await profileRef.get();
  const data = after.data() ?? {};
  const timestamp = data.updatedAt;
  return {
    profile: {
      userId: after.id,
      alias: String(data.alias ?? "Anonymous"),
      aliasKey: String(data.aliasKey ?? ""),
      notificationsEnabled: data.notificationsEnabled !== false,
      ...(typeof data.photoUrl === "string" ? {photoUrl: data.photoUrl} : {}),
      ...(typeof data.photoPath === "string" ? {photoPath: data.photoPath} : {}),
      ...(timestamp instanceof Timestamp ? {updatedAt: timestamp.toDate().toISOString()} : {}),
    },
  };
});
