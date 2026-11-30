import {FieldValue, Firestore} from "firebase-admin/firestore";
import {HttpsError} from "firebase-functions/v2/https";
import {actorName, AUDIT_CATEGORIES, writeAudit} from "./audit";
import {
  ANNOUNCEMENT_EMBED_PROVIDERS,
  ANNOUNCEMENT_EMBED_TYPES,
  AnnouncementEmbedProvider,
  AnnouncementEmbedType,
  classifyFacebookEmbed,
  extractAnnouncementSourceInput,
  isAllowedFacebookEmbedUrl,
} from "./facebook_embed";

type Profile = Record<string, unknown>;
export const ANNOUNCEMENT_AUDIENCE_ROLES = ["student", "teaching", "nonTeaching"] as const;
export type AnnouncementAudienceRole = typeof ANNOUNCEMENT_AUDIENCE_ROLES[number];
export type AnnouncementInput = {
  kind: "original" | "link";
  postType: "announcement" | "information";
  audienceRoles: AnnouncementAudienceRole[];
  mediaType: "standard" | "video";
  category?: "careerGuidance" | "placements";
  title: string;
  body: string;
  imageUrl: string;
  sourceUrl: string;
  embedProvider?: AnnouncementEmbedProvider;
  embedType?: AnnouncementEmbedType;
  embedUrl?: string;
};

const ALLOWED_POST_KEYS = new Set([
  "kind",
  "postType",
  "audienceRoles",
  "mediaType",
  "category",
  "title",
  "body",
  "imageUrl",
  "sourceUrl",
  "embedProvider",
  "embedType",
  "embedUrl",
]);

export function announcementAudienceRoles(value: unknown): AnnouncementAudienceRole[] {
  if (
    !Array.isArray(value) ||
    !value.length ||
    value.some((role) => !(ANNOUNCEMENT_AUDIENCE_ROLES as readonly unknown[]).includes(role)) ||
    new Set(value).size !== value.length
  ) {
    throw new HttpsError("invalid-argument", "Select at least one valid audience.");
  }
  return ANNOUNCEMENT_AUDIENCE_ROLES.filter((role) => value.includes(role));
}

export function canManageAnnouncements(actor: Profile): boolean {
  const role = actor.accessRole ?? actor.role;
  return (
    ["portalStaff", "admin"].includes(String(role)) &&
    (actor.accountStatus == null || actor.accountStatus === "active") &&
    (role === "admin" || actor.staffAccountStatus == null || actor.staffAccountStatus === "approved")
  );
}

export function announcementUrl(value: unknown, required = false): string {
  if (value == null || value === "") {
    if (required) throw new HttpsError("invalid-argument", "A source link is required.");
    return "";
  }
  if (typeof value !== "string" || value.length > 2048) {
    throw new HttpsError("invalid-argument", "Invalid link.");
  }
  try {
    const url = new URL(value.trim());
    if (!["http:", "https:"].includes(url.protocol) || url.username || url.password) {
      throw new Error();
    }
    return url.href;
  } catch {
    throw new HttpsError("invalid-argument", "Use an http or https link without credentials.");
  }
}

export function validateAnnouncementPayload(value: unknown): AnnouncementInput {
  if (!value || typeof value !== "object" || Array.isArray(value)) {
    throw new HttpsError("invalid-argument", "Enter announcement details.");
  }
  const data = value as Profile;
  if (Object.keys(data).some((key) => !ALLOWED_POST_KEYS.has(key))) {
    throw new HttpsError("invalid-argument", "Unexpected announcement field.");
  }
  if (
    !["original", "link"].includes(String(data.kind)) ||
    !["announcement", "information"].includes(String(data.postType)) ||
    !["standard", "video"].includes(String(data.mediaType)) ||
    (data.category != null && !["careerGuidance", "placements"].includes(String(data.category)))
  ) {
    throw new HttpsError("invalid-argument", "Choose a post type and media type.");
  }
  if (data.kind === "original" && data.mediaType === "video") {
    throw new HttpsError("invalid-argument", "Video posts need a source link.");
  }

  const audienceRoles = announcementAudienceRoles(data.audienceRoles);
  const rawEmbedProvider = data.embedProvider == null || data.embedProvider === ""
    ? null
    : String(data.embedProvider);
  const rawEmbedType = data.embedType == null || data.embedType === ""
    ? null
    : String(data.embedType);
  const rawEmbedUrl = data.embedUrl == null || data.embedUrl === ""
    ? null
    : data.embedUrl;

  if (rawEmbedProvider != null) {
    if (data.kind !== "link") {
      throw new HttpsError("invalid-argument", "Original posts cannot use embeds.");
    }
    if (!(ANNOUNCEMENT_EMBED_PROVIDERS as readonly unknown[]).includes(rawEmbedProvider)) {
      throw new HttpsError("invalid-argument", "Unsupported embed provider.");
    }
    if (rawEmbedType != null && !(ANNOUNCEMENT_EMBED_TYPES as readonly unknown[]).includes(rawEmbedType)) {
      throw new HttpsError("invalid-argument", "Unsupported embed type.");
    }
    if (rawEmbedUrl != null && !isAllowedFacebookEmbedUrl(rawEmbedUrl)) {
      throw new HttpsError("invalid-argument", "Invalid Facebook embed link.");
    }
  } else if (rawEmbedType != null || rawEmbedUrl != null) {
    throw new HttpsError("invalid-argument", "Choose a valid embed provider.");
  }

  let sourceUrl = "";
  let explicitEmbedType: AnnouncementEmbedType | undefined;
  if (data.kind === "link") {
    if (typeof data.sourceUrl === "string" && /<iframe\b/i.test(data.sourceUrl)) {
      const extracted = extractAnnouncementSourceInput(data.sourceUrl);
      sourceUrl = extracted.sourceUrl;
      explicitEmbedType = extracted.explicitEmbedType;
    } else {
      sourceUrl = announcementUrl(data.sourceUrl, true);
    }
  } else if (data.sourceUrl != null && data.sourceUrl !== "") {
    throw new HttpsError("invalid-argument", "Original posts cannot have a source link.");
  }

  let verifiedEmbed: {
    embedProvider: AnnouncementEmbedProvider;
    embedType: AnnouncementEmbedType;
    embedUrl: string;
  } | null = null;
  if (rawEmbedProvider === "facebook") {
    const requestedType = (rawEmbedType as AnnouncementEmbedType | null) ?? explicitEmbedType;
    const classified = classifyFacebookEmbed(sourceUrl, requestedType);
    if (!classified) {
      throw new HttpsError(
        "invalid-argument",
        "Use a public Facebook post, video, or page link to enable Facebook embeds.",
      );
    }
    sourceUrl = classified.canonicalUrl;
    verifiedEmbed = {
      embedProvider: "facebook",
      embedType: classified.type,
      embedUrl: classified.embedUrl,
    };
  }

  const requiredText = (key: string, max: number) => {
    const v = data[key];
    if (typeof v !== "string" || !v.trim() || v.length > max) {
      throw new HttpsError("invalid-argument", `Invalid ${key}.`);
    }
    return v.trim();
  };

  const title = requiredText("title", 160);
  let body: string;
  if (verifiedEmbed) {
    const rawBody = data.body == null ? "" : data.body;
    if (typeof rawBody !== "string" || rawBody.length > 10000) {
      throw new HttpsError("invalid-argument", "Invalid body.");
    }
    body = rawBody.trim();
  } else {
    body = requiredText("body", 10000);
  }

  const post: AnnouncementInput = {
    kind: data.kind as AnnouncementInput["kind"],
    postType: data.postType as AnnouncementInput["postType"],
    audienceRoles,
    mediaType: data.mediaType as AnnouncementInput["mediaType"],
    title,
    body,
    imageUrl: announcementUrl(data.imageUrl),
    sourceUrl,
  };
  if (data.category != null) post.category = data.category as AnnouncementInput["category"];
  if (verifiedEmbed) {
    post.embedProvider = verifiedEmbed.embedProvider;
    post.embedType = verifiedEmbed.embedType;
    post.embedUrl = verifiedEmbed.embedUrl;
  }
  return post;
}

// Older publisher clients omit the targeting fields. Fill absent ones from the
// existing post (so an edit never widens its audience), else the backfill defaults.
function withTargetingDefaults(before: Profile | null, post: unknown): unknown {
  if (!post || typeof post !== "object" || Array.isArray(post)) return post;
  const data = {...post as Profile};
  const fill = (key: string, fallback: unknown) => {
    if (data[key] == null) data[key] = before?.[key] ?? fallback;
  };
  fill("postType", "announcement");
  fill("audienceRoles", [...ANNOUNCEMENT_AUDIENCE_ROLES]);
  if (data.mediaType == null) {
    data.mediaType = data.kind === "original" ? "standard" : before?.mediaType ?? "standard";
  }
  return data;
}

export function announcementMutation(
  before: Profile | null,
  input: Profile,
  uid: string,
  now: unknown,
): Profile {
  if (!Number.isSafeInteger(input.expectedRevision) || Number(input.expectedRevision) < 0) {
    throw new HttpsError("invalid-argument", "Invalid revision.");
  }
  if (Number(input.expectedRevision) !== (before?.revision ?? 0)) {
    throw new HttpsError("aborted", "This announcement changed. Reload before saving.");
  }
  if (!["saveDraft", "publish", "archive"].includes(String(input.action))) {
    throw new HttpsError("invalid-argument", "Invalid action.");
  }
  if (
    before?.status === "archived" ||
    (!before && input.action === "archive") ||
    (before?.status === "published" && input.action === "saveDraft")
  ) {
    throw new HttpsError("failed-precondition", "This action is unavailable for the current post status.");
  }
  const post: Profile = input.action === "archive"
    ? before!
    : validateAnnouncementPayload(withTargetingDefaults(before, input.post));
  // tx.set replaces the document, so legacy category must be carried over explicitly.
  if (post.category == null && before?.category != null) post.category = before.category;
  return {
    ...post,
    authorId: before?.authorId ?? uid,
    createdAt: before?.createdAt ?? now,
    publishedAt: before?.publishedAt ?? (input.action === "publish" ? now : null),
    updatedAt: now,
    status: input.action === "archive"
      ? "archived"
      : input.action === "publish"
        ? "published"
        : "draft",
    revision: Number(input.expectedRevision) + 1,
  };
}

export async function saveAnnouncement(
  db: Firestore,
  actorUid: string,
  input: Profile,
): Promise<{id: string; revision: number}> {
  const id = input.id;
  if (id != null && (typeof id !== "string" || !/^[a-zA-Z0-9_-]{1,128}$/.test(id))) {
    throw new HttpsError("invalid-argument", "Invalid announcement ID.");
  }
  const ref = id ? db.collection("announcements").doc(String(id)) : db.collection("announcements").doc();
  return db.runTransaction(async (tx) => {
    const [actor, current] = await Promise.all([tx.get(db.doc(`users/${actorUid}`)), tx.get(ref)]);
    const profile = actor.data() ?? {};
    if (!canManageAnnouncements(profile)) {
      throw new HttpsError("permission-denied", "Staff or administrator access is required.");
    }
    if (id && !current.exists) {
      throw new HttpsError("not-found", "Announcement no longer exists.");
    }
    const next = announcementMutation(current.data() ?? null, input, actorUid, FieldValue.serverTimestamp());
    tx.set(ref, next);
    writeAudit(tx, db, {
      actorId: actorUid,
      actorNameSnapshot: actorName(profile),
      actorRoleSnapshot: String(profile.accessRole ?? profile.role),
      action: input.action === "archive"
        ? "ANNOUNCEMENT_ARCHIVED"
        : input.action === "publish"
          ? "ANNOUNCEMENT_PUBLISHED"
          : "ANNOUNCEMENT_DRAFT_SAVED",
      category: AUDIT_CATEGORIES.system,
      targetType: "announcement",
      targetId: ref.id,
      metadata: {
        status: next.status,
        revision: next.revision,
        postType: next.postType ?? null,
        audienceRoles: next.audienceRoles ?? null,
        mediaType: next.mediaType ?? null,
        ...(next.embedProvider ? {embedProvider: next.embedProvider, embedType: next.embedType ?? null} : {}),
      },
    });
    return {id: ref.id, revision: Number(next.revision)};
  });
}
