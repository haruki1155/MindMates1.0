import {randomBytes} from "node:crypto";
import {getApps, initializeApp} from "firebase-admin/app";
import {FieldPath, FieldValue, Timestamp, getFirestore} from "firebase-admin/firestore";
import {HttpsError, onCall} from "firebase-functions/v2/https";

import {configuredSuperAdminUid, requireAdmin, requireClinical, requireUid, roleOf} from "./access";
import {resolveEvidenceBucket} from "./appointment_session_evidence";
import {AUDIT_CATEGORIES, actorName, writeAudit} from "./audit";

if (!getApps().length) initializeApp();

/**
 * Student requirements checklist. The super administrator manages the item list; counselors tick items and upload the
 * student's submitted file, only for students of their assigned colleges. Every read and write goes through these
 * callables: `student_requirements` and its Storage prefix have no client access.
 */
const db = () => getFirestore();
const CONFIG = () => db().collection("system_config").doc("student_requirements");
const RECORDS = "student_requirements";
const PAGE_SIZE = 50;
const MAX_ITEMS = 30;
const MAX_FILE_BYTES = 5 * 1024 * 1024;
const MIME_BY_EXTENSION: Record<string, string> = {pdf: "application/pdf", jpg: "image/jpeg", jpeg: "image/jpeg", png: "image/png"};

export type RequirementItem = {id: string; label: string; requiresFile: boolean; active: boolean};
type Mark = {
  done?: boolean; file?: {path: string; name: string; contentType: string; size: number}; updatedAt?: Timestamp; updatedBy?: string;
};
type Actor = {uid: string; profile: FirebaseFirestore.DocumentData; superAdmin: boolean};

const payload = (data: unknown): Record<string, unknown> =>
  data && typeof data === "object" && !Array.isArray(data) ? data as Record<string, unknown> : {};
const text = (raw: Record<string, unknown>, field: string, max = 120): string => {
  const value = raw[field];
  if (typeof value !== "string" || !value.trim() || value.length > max) {
    throw new HttpsError("invalid-argument", `${field} is invalid.`);
  }
  return value.trim();
};

async function loadItems(): Promise<RequirementItem[]> {
  const raw = (await CONFIG().get()).data()?.items;
  return Array.isArray(raw) ? raw as RequirementItem[] : [];
}

function completion(marks: Record<string, Mark> | undefined, items: RequirementItem[]) {
  const active = items.filter((i) => i.active);
  const completedCount = active.filter((i) => marks?.[i.id]?.done === true).length;
  return {completedCount, complete: active.length > 0 && completedCount === active.length};
}

async function clinicalActor(request: {auth?: {uid: string} | null}): Promise<Actor> {
  const uid = requireUid(request);
  const profile = await requireClinical(uid);
  let superAdmin = false;
  try {
    superAdmin = uid === configuredSuperAdminUid();
  } catch {
    superAdmin = false;
  }
  return {uid, profile, superAdmin};
}

const assignedColleges = (actor: Actor): string[] =>
  Array.isArray(actor.profile.assignedCollegeIds) ? actor.profile.assignedCollegeIds.filter((c) => typeof c === "string") : [];

/** The active roster row of a student this actor may act on. A missing row and an out-of-scope row look the same. */
async function requireStudentInScope(actor: Actor, studentKey: string): Promise<FirebaseFirestore.DocumentData> {
  const row = /^[A-Z0-9]{1,60}$/.test(studentKey) ? (await db().collection("student_roster").doc(studentKey).get()).data() : undefined;
  const allowed = row?.status === "active" && (actor.superAdmin || assignedColleges(actor).includes(String(row.collegeId ?? "")));
  if (!row || !allowed) throw new HttpsError("permission-denied", "You cannot manage this student's requirements.");
  return row;
}

function activeItem(items: RequirementItem[], itemId: string): RequirementItem {
  const item = items.find((i) => i.id === itemId && i.active);
  if (!item) throw new HttpsError("invalid-argument", "itemId is not an active requirement.");
  return item;
}

/** Writes one item's mark and the record's completion in a transaction, with an audit row. */
async function writeMark(actor: Actor, row: FirebaseFirestore.DocumentData, itemId: string, mark: Mark, action: string) {
  const key = String(row.studentKey);
  const ref = db().collection(RECORDS).doc(key);
  return db().runTransaction(async (transaction) => {
    const [record, config] = await Promise.all([transaction.get(ref), transaction.get(CONFIG())]);
    const items = Array.isArray(config.data()?.items) ? config.data()!.items as RequirementItem[] : [];
    const item = activeItem(items, itemId);
    const marks = {...(record.data()?.marks ?? {}) as Record<string, Mark>};
    if (item.requiresFile && mark.done === true && !mark.file && !marks[itemId]?.file) {
      throw new HttpsError("failed-precondition", "Upload the file before marking this requirement done.");
    }
    marks[itemId] = {...marks[itemId], ...mark, updatedAt: Timestamp.now(), updatedBy: actor.uid};
    const result = completion(marks, items);
    transaction.set(ref, {studentKey: key, collegeId: String(row.collegeId ?? ""), marks, ...result,
      updatedAt: FieldValue.serverTimestamp()});
    writeAudit(transaction, db(), {
      actorId: actor.uid, actorNameSnapshot: actorName(actor.profile), actorRoleSnapshot: roleOf(actor.profile),
      action, category: AUDIT_CATEGORIES.profiling, targetType: "student", targetId: key,
      metadata: {itemId, done: mark.done === true, ...(mark.file ? {fileName: mark.file.name} : {})},
    });
    return result;
  });
}

// ------------------------------------------------------------------ items (super administrator)

function slug(label: string): string {
  const base = label.toLowerCase().replace(/[^a-z0-9]+/g, "-").replace(/^-|-$/g, "").slice(0, 40) || "item";
  return `${base}-${randomBytes(3).toString("hex")}`;
}

/**
 * Rewrites every record's completion for `items`. Runs on every save, so a save also repairs records an interrupted
 * earlier run left stale. A record a counselor changed since it was read keeps its write and is recomputed again in a
 * transaction instead of being overwritten.
 */
async function recomputeAll(items: RequirementItem[]): Promise<void> {
  const records = await db().collection(RECORDS).get();
  const raced: FirebaseFirestore.DocumentReference[] = [];
  const writer = db().bulkWriter();
  writer.onWriteError((error) => {
    if (error.code !== 9 /* FAILED_PRECONDITION */) return error.failedAttempts < 5;
    raced.push(error.documentRef as FirebaseFirestore.DocumentReference);
    return false;
  });
  for (const doc of records.docs) {
    writer.update(doc.ref, completion(doc.data().marks, items), {lastUpdateTime: doc.updateTime})
      .catch(() => undefined);
  }
  await writer.close();
  for (const ref of raced) {
    await db().runTransaction(async (transaction) => {
      const [record, config] = await Promise.all([transaction.get(ref), transaction.get(CONFIG())]);
      const live = Array.isArray(config.data()?.items) ? config.data()!.items as RequirementItem[] : items;
      if (record.exists) transaction.update(ref, completion(record.data()?.marks, live));
    });
  }
}

export const saveStudentRequirementItems = onCall({timeoutSeconds: 540}, async (request) => {
  const uid = requireUid(request);
  const actor = await requireAdmin(uid);
  const raw = payload(request.data).items;
  if (!Array.isArray(raw) || raw.length > MAX_ITEMS) throw new HttpsError("invalid-argument", "items is invalid.");
  const previous = await loadItems();
  const seen = new Set<string>();
  const items: RequirementItem[] = raw.map((entry) => {
    const e = payload(entry);
    const label = text(e, "label", 80);
    const known = typeof e.id === "string" ? previous.find((p) => p.id === e.id) : undefined;
    const id = known?.id ?? slug(label);
    if (seen.has(id)) throw new HttpsError("invalid-argument", "items has a duplicate id.");
    seen.add(id);
    return {id, label, requiresFile: e.requiresFile === true, active: e.active !== false};
  });
  // An item left out is archived, never deleted: its marks and files stay on student records.
  for (const p of previous) if (!seen.has(p.id)) items.push({...p, active: false});
  await CONFIG().set({items, updatedAt: FieldValue.serverTimestamp(), updatedBy: uid});

  await recomputeAll(items);
  await db().runTransaction(async (transaction) => writeAudit(transaction, db(), {
    actorId: uid, actorNameSnapshot: actorName(actor), actorRoleSnapshot: roleOf(actor),
    action: "STUDENT_REQUIREMENT_ITEMS_SAVED", category: AUDIT_CATEGORIES.profiling, targetType: "system_config",
    targetId: "student_requirements", metadata: {items: items.map((i) => ({id: i.id, label: i.label, active: i.active}))},
  }));
  return {items};
});

// ------------------------------------------------------------------ checklist (counselor / super administrator)

export const listStudentRequirements = onCall(async (request) => {
  const actor = await clinicalActor(request);
  const raw = payload(request.data);
  const collegeId = typeof raw.collegeId === "string" ? raw.collegeId.trim() : "";
  const search = typeof raw.search === "string" ? raw.search.toUpperCase().replace(/[^A-Z0-9]/g, "") : "";
  const pageToken = typeof raw.pageToken === "string" ? raw.pageToken : "";
  const assigned = assignedColleges(actor);
  if (collegeId && !actor.superAdmin && !assigned.includes(collegeId)) {
    throw new HttpsError("permission-denied", "That college is not assigned to you.");
  }
  const scope = collegeId ? [collegeId] : actor.superAdmin ? null : assigned.slice(0, 30);
  const items = (await loadItems()).filter((i) => i.active);
  if (scope && scope.length === 0) return {items, rows: [], nextPageToken: null};

  let rosterDocs: FirebaseFirestore.DocumentSnapshot[];
  let nextPageToken: string | null = null;
  if (search) {
    const snap = await db().collection("student_roster").doc(search).get();
    const row = snap.data();
    const visible = row?.status === "active" && (!scope || scope.includes(String(row.collegeId ?? "")));
    rosterDocs = visible ? [snap] : [];
  } else {
    let query = db().collection("student_roster").where("status", "==", "active");
    if (scope) query = query.where("collegeId", "in", scope);
    query = query.orderBy(FieldPath.documentId()).limit(PAGE_SIZE);
    if (pageToken) query = query.startAfter(pageToken);
    const snap = await query.get();
    rosterDocs = snap.docs;
    if (snap.size === PAGE_SIZE) nextPageToken = snap.docs[snap.size - 1].id;
  }
  const records = rosterDocs.length ?
    await db().getAll(...rosterDocs.map((d) => db().collection(RECORDS).doc(d.id))) : [];
  const recordById = new Map(records.map((r) => [r.id, r.data()]));
  const rows = rosterDocs.map((doc) => {
    const r = doc.data() ?? {};
    const marks = (recordById.get(doc.id)?.marks ?? {}) as Record<string, Mark>;
    const given = [r.firstName, r.middleName].map((v) => String(v ?? "").trim()).filter(Boolean).join(" ");
    const surname = String(r.surname ?? "").trim();
    return {
      studentKey: doc.id, studentNo: String(r.studentNo ?? doc.id),
      name: surname && given ? `${surname}, ${given}` : surname || given || String(r.studentNo ?? doc.id),
      college: String(r.college ?? ""), course: String(r.course ?? ""), yearLevel: String(r.yearLevel ?? ""),
      marks: Object.fromEntries(Object.entries(marks).map(([id, m]) => [id, {
        done: m.done === true, ...(m.file ? {fileName: m.file.name} : {}),
        ...(m.updatedAt instanceof Timestamp ? {updatedAt: m.updatedAt.toDate().toISOString()} : {}),
      }])),
      complete: completion(marks, items).complete,
    };
  });
  return {items, rows, nextPageToken};
});

export const setStudentRequirementMark = onCall(async (request) => {
  const actor = await clinicalActor(request);
  const raw = payload(request.data);
  const row = await requireStudentInScope(actor, text(raw, "studentKey", 60));
  if (typeof raw.done !== "boolean") throw new HttpsError("invalid-argument", "done is invalid.");
  const {complete} = await writeMark(actor, row, text(raw, "itemId"), {done: raw.done}, "STUDENT_REQUIREMENT_MARKED");
  return {complete};
});

export const uploadStudentRequirementFile = onCall(async (request) => {
  const actor = await clinicalActor(request);
  const raw = payload(request.data);
  const row = await requireStudentInScope(actor, text(raw, "studentKey", 60));
  const itemId = text(raw, "itemId");
  if (!activeItem(await loadItems(), itemId).requiresFile) {
    throw new HttpsError("invalid-argument", "This requirement does not take a file.");
  }
  const name = text(raw, "name");
  const extension = name.split(".").pop()?.toLowerCase() ?? "";
  const contentType = MIME_BY_EXTENSION[extension];
  if (!contentType || raw.contentType !== contentType || /[\\/\x00-\x1f]/.test(name)) {
    throw new HttpsError("invalid-argument", "Upload a PDF, JPG or PNG file whose type matches its name.");
  }
  const encoded = typeof raw.dataBase64 === "string" ? raw.dataBase64 : "";
  const bytes = Buffer.from(encoded, "base64");
  if (!bytes.length || bytes.toString("base64") !== encoded || bytes.length > MAX_FILE_BYTES) {
    throw new HttpsError("invalid-argument", "The file is empty, unreadable or larger than 5 MB.");
  }
  const path = `${RECORDS}/${row.studentKey}/${itemId}/${randomBytes(16).toString("hex")}.${extension}`;
  // Earlier files of the item are kept; the record points at the latest one.
  await resolveEvidenceBucket().file(path).save(bytes, {
    resumable: false, preconditionOpts: {ifGenerationMatch: 0},
    metadata: {contentType, metadata: {uploadedBy: actor.uid, studentKey: String(row.studentKey)}},
  });
  await writeMark(actor, row, itemId, {done: true, file: {path, name, contentType, size: bytes.length}},
    "STUDENT_REQUIREMENT_FILE_UPLOADED");
  return {fileName: name};
});

export const downloadStudentRequirementFile = onCall(async (request) => {
  const actor = await clinicalActor(request);
  const raw = payload(request.data);
  const row = await requireStudentInScope(actor, text(raw, "studentKey", 60));
  const itemId = text(raw, "itemId");
  const file = ((await db().collection(RECORDS).doc(String(row.studentKey)).get()).data()?.marks?.[itemId] as Mark | undefined)?.file;
  if (!file) throw new HttpsError("not-found", "No file was uploaded for this requirement.");
  const [bytes] = await resolveEvidenceBucket().file(file.path).download();
  return {fileName: file.name, contentType: file.contentType, dataBase64: bytes.toString("base64")};
});

// ------------------------------------------------------------------ completion summary (super administrator)

export const getStudentRequirementSummary = onCall(async (request) => {
  await requireAdmin(requireUid(request));
  const count = async (query: FirebaseFirestore.Query) => (await query.count().get()).data().count;
  const roster = db().collection("student_roster").where("status", "==", "active");
  const records = db().collection(RECORDS);
  const items = (await loadItems()).filter((i) => i.active);
  const colleges = (await db().collection("colleges").get()).docs.filter((d) => d.data().active !== false);
  const [activeStudents, completeStudents, itemCounts, collegeCounts] = await Promise.all([
    count(roster),
    count(records.where("complete", "==", true)),
    Promise.all(items.map((i) => count(records.where(`marks.${i.id}.done`, "==", true)))),
    Promise.all(colleges.map((c) => Promise.all([
      count(roster.where("collegeId", "==", c.id)),
      count(records.where("collegeId", "==", c.id).where("complete", "==", true)),
    ]))),
  ]);
  return {
    activeStudents, completeStudents,
    items: items.map((i, n) => ({id: i.id, label: i.label, doneCount: itemCounts[n]})),
    colleges: colleges.map((c, n) => ({
      collegeId: c.id, college: String(c.data().name ?? c.id), total: collegeCounts[n][0], complete: collegeCounts[n][1],
    })),
  };
});
