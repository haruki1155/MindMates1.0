import {randomBytes} from "node:crypto";
import {getApps, initializeApp} from "firebase-admin/app";
import {FieldPath, FieldValue, Timestamp, getFirestore} from "firebase-admin/firestore";
import {HttpsError, onCall} from "firebase-functions/v2/https";

import {configuredSuperAdminUid, requireAdmin, requireClinical, requireUid, roleOf} from "./access";
import {resolveEvidenceBucket} from "./appointment_session_evidence";
import {AUDIT_CATEGORIES, actorName, writeAudit} from "./audit";
import {normalizeYearLevel} from "./student_roster_domain";

if (!getApps().length) initializeApp();

/**
 * Student requirements checklist. The lists are fixed: Regular students and Transferees each have their own documents,
 * and a counselor sets which list applies to a student. Counselors tick items and upload the student's submitted file,
 * only for students of their assigned colleges. Every read and write goes through these callables:
 * `student_requirements` and its Storage prefix have no client access.
 */
const db = () => getFirestore();
const RECORDS = "student_requirements";
const PAGE_SIZE = 50;
const MAX_FILE_BYTES = 5 * 1024 * 1024;
const MIME_BY_EXTENSION: Record<string, string> = {pdf: "application/pdf", jpg: "image/jpeg", jpeg: "image/jpeg", png: "image/png"};

export type RequirementItem = {id: string; label: string; regular: boolean; transferee: boolean};
const both = {regular: true, transferee: true};
/** Display order of both lists. Ids are stored on student records: never rename one. */
export const REQUIREMENT_ITEMS: readonly RequirementItem[] = [
  {id: "form-138", label: "Form 138/137", regular: true, transferee: false},
  {id: "transcript-of-records", label: "Official Transcript of Records (OTR)/Copy of Grades (if OTR is not yet available)",
    regular: false, transferee: true},
  {id: "honorable-dismissal", label: "Honorable Dismissal/Transfer Credentials", regular: false, transferee: true},
  {id: "good-moral", label: "Certificate of Good Moral Character", ...both},
  {id: "barangay-clearance", label: "Barangay Clearance", ...both},
  {id: "psa-birth-certificate", label: "PSA copy of Birth Certificate (photocopy only)", ...both},
  {id: "passport-photo", label: "Passport size Picture (3pcs)", ...both},
  {id: "medical-certificate", label: "Medical Certificate with results of the following: Chest X-ray, CBC, and Urinalysis",
    ...both},
];
const itemsFor = (transferee: boolean) => REQUIREMENT_ITEMS.filter((i) => transferee ? i.transferee : i.regular);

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

/** Stored as `requirementsComplete`: records written for the earlier editable list keep a stale `complete` flag. */
function completion(marks: Record<string, Mark> | undefined, transferee: boolean) {
  const items = itemsFor(transferee);
  const completedCount = items.filter((i) => marks?.[i.id]?.done === true).length;
  return {completedCount, requirementsComplete: completedCount === items.length};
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

/**
 * The caller and the active roster row of `data.studentKey`, read in parallel (each Firestore round trip counts).
 * A missing row and an out-of-scope row look the same.
 */
async function actorAndStudent(request: {auth?: {uid: string} | null; data: unknown}) {
  const raw = payload(request.data);
  const key = typeof raw.studentKey === "string" ? raw.studentKey.trim() : "";
  const [actor, snap] = await Promise.all([
    clinicalActor(request),
    /^[A-Z0-9]{1,60}$/.test(key) ? db().collection("student_roster").doc(key).get() : undefined,
  ]);
  const row = snap?.data();
  const allowed = row?.status === "active" && (actor.superAdmin || assignedColleges(actor).includes(String(row.collegeId ?? "")));
  if (!row || !allowed) throw new HttpsError("permission-denied", "You cannot manage this student's requirements.");
  return {actor, row, raw};
}

/**
 * Applies `change` to the student's record and rewrites its completion in a transaction, with an audit row.
 * `change` may throw to refuse the write.
 */
async function writeRecord(actor: Actor, row: FirebaseFirestore.DocumentData, action: string,
  metadata: Record<string, unknown>,
  change: (current: {marks: Record<string, Mark>; transferee: boolean}) => {marks: Record<string, Mark>; transferee: boolean}) {
  const key = String(row.studentKey);
  const ref = db().collection(RECORDS).doc(key);
  return db().runTransaction(async (transaction) => {
    const data = (await transaction.get(ref)).data();
    const next = change({marks: {...(data?.marks ?? {}) as Record<string, Mark>}, transferee: data?.transferee === true});
    const result = completion(next.marks, next.transferee);
    transaction.set(ref, {studentKey: key, collegeId: String(row.collegeId ?? ""), marks: next.marks,
      transferee: next.transferee, ...result, updatedAt: FieldValue.serverTimestamp()});
    writeAudit(transaction, db(), {
      actorId: actor.uid, actorNameSnapshot: actorName(actor.profile), actorRoleSnapshot: roleOf(actor.profile),
      action, category: AUDIT_CATEGORIES.profiling, targetType: "student", targetId: key, metadata,
    });
    return result;
  });
}

/** Writes one item's mark; the item must be on the student's list. */
function writeMark(actor: Actor, row: FirebaseFirestore.DocumentData, itemId: string, mark: Mark, action: string) {
  return writeRecord(actor, row, action, {itemId, done: mark.done === true, ...(mark.file ? {fileName: mark.file.name} : {})},
    ({marks, transferee}) => {
      if (!itemsFor(transferee).some((i) => i.id === itemId)) {
        throw new HttpsError("invalid-argument", "itemId is not a requirement for this student.");
      }
      return {transferee, marks: {...marks, [itemId]: {...marks[itemId], ...mark, updatedAt: Timestamp.now(), updatedBy: actor.uid}}};
    });
}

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
  const userId = typeof raw.userId === "string" ? raw.userId.trim() : "";
  const rawYear = typeof raw.yearLevel === "string" ? raw.yearLevel.trim() : "";
  const yearLevel = rawYear ? normalizeYearLevel(rawYear) : "";
  if (yearLevel === null) throw new HttpsError("invalid-argument", "yearLevel is invalid.");
  const byName = raw.sort === "name";
  const scope = collegeId ? [collegeId] : actor.superAdmin ? null : assigned.slice(0, 30);
  const items = REQUIREMENT_ITEMS;
  // College filter choices, only with the first page: every active college for a super admin, else assigned ones.
  const collegesPromise = pageToken ? Promise.resolve(undefined) : db().collection("colleges").get().then((snap) =>
    snap.docs.filter((d) => d.data().active !== false && (actor.superAdmin || assigned.includes(d.id)))
      .map((d) => ({collegeId: d.id, college: String(d.data().name ?? d.id)}))
      .sort((a, b) => a.college.localeCompare(b.college)));
  if (scope && scope.length === 0) return {items, rows: [], nextPageToken: null, colleges: await collegesPromise};

  let rosterDocs: FirebaseFirestore.DocumentSnapshot[];
  let nextPageToken: string | null = null;
  if (search || userId) {
    // userId finds the roster row linked to an app account, e.g. from an appointment.
    const snap = search ? await db().collection("student_roster").doc(search).get() :
      (await db().collection("student_roster").where("userId", "==", userId).limit(1).get()).docs[0];
    const row = snap?.data();
    const visible = row?.status === "active" && (!scope || scope.includes(String(row.collegeId ?? "")));
    rosterDocs = visible ? [snap] : [];
  } else {
    let query = db().collection("student_roster").where("status", "==", "active");
    if (scope) query = query.where("collegeId", "in", scope);
    if (yearLevel) query = query.where("yearLevel", "==", yearLevel);
    // A-Z by surname (ties by Student No.); otherwise by Student No.
    query = byName ? query.orderBy("surnameNormalized").orderBy(FieldPath.documentId()) :
      query.orderBy(FieldPath.documentId());
    query = query.limit(PAGE_SIZE);
    if (pageToken) query = query.startAfter(...pageCursor(pageToken, byName));
    const snap = await query.get();
    rosterDocs = snap.docs;
    const last = snap.docs[snap.size - 1];
    if (snap.size === PAGE_SIZE) {
      nextPageToken = byName ? JSON.stringify([String(last.data().surnameNormalized ?? ""), last.id]) : last.id;
    }
  }
  const records = rosterDocs.length ?
    await db().getAll(...rosterDocs.map((d) => db().collection(RECORDS).doc(d.id))) : [];
  const recordById = new Map(records.map((r) => [r.id, r.data()]));
  const rows = rosterDocs.map((doc) => {
    const r = doc.data() ?? {};
    const record = recordById.get(doc.id);
    const marks = (record?.marks ?? {}) as Record<string, Mark>;
    const transferee = record?.transferee === true;
    const given = [r.firstName, r.middleName].map((v) => String(v ?? "").trim()).filter(Boolean).join(" ");
    const surname = String(r.surname ?? "").trim();
    return {
      studentKey: doc.id, studentNo: String(r.studentNo ?? doc.id),
      name: surname && given ? `${surname}, ${given}` : surname || given || String(r.studentNo ?? doc.id),
      college: String(r.college ?? ""), transferee, course: String(r.course ?? ""), yearLevel: String(r.yearLevel ?? ""),
      marks: Object.fromEntries(Object.entries(marks).map(([id, m]) => [id, {
        done: m.done === true, ...(m.file ? {fileName: m.file.name} : {}),
        ...(m.updatedAt instanceof Timestamp ? {updatedAt: m.updatedAt.toDate().toISOString()} : {}),
      }])),
      complete: completion(marks, transferee).requirementsComplete,
    };
  });
  return {items, rows, nextPageToken, colleges: await collegesPromise};
});

function pageCursor(token: string, byName: boolean): string[] {
  if (!byName) return [token];
  try {
    const cursor: unknown = JSON.parse(token);
    if (Array.isArray(cursor) && cursor.length === 2 && cursor.every((v) => typeof v === "string")) return cursor;
  } catch {
    // falls through to the error below
  }
  throw new HttpsError("invalid-argument", "pageToken is invalid.");
}

export const setStudentRequirementMark = onCall(async (request) => {
  const {actor, row, raw} = await actorAndStudent(request);
  if (typeof raw.done !== "boolean") throw new HttpsError("invalid-argument", "done is invalid.");
  const {requirementsComplete} = await writeMark(actor, row, text(raw, "itemId"), {done: raw.done},
    "STUDENT_REQUIREMENT_MARKED");
  return {complete: requirementsComplete};
});

export const setStudentRequirementTrack = onCall(async (request) => {
  const {actor, row, raw} = await actorAndStudent(request);
  if (typeof raw.transferee !== "boolean") throw new HttpsError("invalid-argument", "transferee is invalid.");
  const transferee = raw.transferee;
  // Marks of items off the new list are kept, so switching back restores them.
  const {requirementsComplete} = await writeRecord(actor, row, "STUDENT_REQUIREMENT_TRACK_SET", {transferee},
    ({marks}) => ({marks, transferee}));
  return {complete: requirementsComplete};
});

export const uploadStudentRequirementFile = onCall(async (request) => {
  const {actor, row, raw} = await actorAndStudent(request);
  const itemId = text(raw, "itemId");
  if (!REQUIREMENT_ITEMS.some((i) => i.id === itemId)) throw new HttpsError("invalid-argument", "itemId is invalid.");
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

/** Clears the item's file reference and keeps its tick. The stored object stays, like replaced uploads, for audit. */
export const removeStudentRequirementFile = onCall(async (request) => {
  const {actor, row, raw} = await actorAndStudent(request);
  const itemId = text(raw, "itemId");
  if (!REQUIREMENT_ITEMS.some((i) => i.id === itemId)) throw new HttpsError("invalid-argument", "itemId is invalid.");
  const {requirementsComplete} = await writeRecord(actor, row, "STUDENT_REQUIREMENT_FILE_REMOVED", {itemId},
    ({marks, transferee}) => {
      const {file, ...rest} = marks[itemId] ?? {};
      if (!file) throw new HttpsError("not-found", "No file was uploaded for this requirement.");
      return {transferee, marks: {...marks, [itemId]: {...rest, updatedAt: Timestamp.now(), updatedBy: actor.uid}}};
    });
  return {complete: requirementsComplete};
});

export const downloadStudentRequirementFile = onCall(async (request) => {
  const {actor, row, raw} = await actorAndStudent(request);
  const itemId = text(raw, "itemId");
  const file = ((await db().collection(RECORDS).doc(String(row.studentKey)).get()).data()?.marks?.[itemId] as Mark | undefined)?.file;
  if (!file) throw new HttpsError("not-found", "No file was uploaded for this requirement.");
  const [bytes] = await resolveEvidenceBucket().file(file.path).download();
  return {fileName: file.name, contentType: file.contentType, dataBase64: bytes.toString("base64")};
});

// ------------------------------------------------------------------ completion summary (super administrator)

export const getStudentRequirementSummary = onCall(async (request) => {
  const count = async (query: FirebaseFirestore.Query) => (await query.count().get()).data().count;
  const roster = db().collection("student_roster").where("status", "==", "active");
  const records = db().collection(RECORDS);
  const [, collegeSnap] = await Promise.all([requireAdmin(requireUid(request)), db().collection("colleges").get()]);
  const colleges = collegeSnap.docs.filter((d) => d.data().active !== false);
  const [activeStudents, completeStudents, collegeCounts] = await Promise.all([
    count(roster),
    count(records.where("requirementsComplete", "==", true)),
    Promise.all(colleges.map((c) => Promise.all([
      count(roster.where("collegeId", "==", c.id)),
      count(records.where("collegeId", "==", c.id).where("requirementsComplete", "==", true)),
    ]))),
  ]);
  return {
    activeStudents, completeStudents,
    colleges: colleges.map((c, n) => ({
      collegeId: c.id, college: String(c.data().name ?? c.id), total: collegeCounts[n][0], complete: collegeCounts[n][1],
    })),
  };
});
