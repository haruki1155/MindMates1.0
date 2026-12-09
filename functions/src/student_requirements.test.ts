import assert from "node:assert/strict";
import {after, before, test} from "node:test";
import {getApps, initializeApp} from "firebase-admin/app";
import {getFirestore} from "firebase-admin/firestore";

import {
  REQUIREMENT_ITEMS, downloadStudentRequirementFile, getStudentRequirementSummary, listStudentRequirements,
  removeStudentRequirementFile, setStudentRequirementMark, setStudentRequirementTrack, uploadStudentRequirementFile,
} from "./student_requirements";
import {ensureAuthUser} from "./test_auth_helper";

if (!getApps().length) initializeApp({projectId: process.env.GCLOUD_PROJECT});

type Callable = {run: (request: {auth?: {uid: string}; data?: unknown}) => Promise<unknown>};
type Item = {id: string; label: string; regular: boolean; transferee: boolean};
type Row = {studentKey: string; studentNo: string; name: string; complete: boolean; transferee: boolean;
  marks: Record<string, {done: boolean; fileName?: string}>};

const db = getFirestore();
const call = (fn: unknown, uid: string, data: unknown = {}) => (fn as Callable).run({auth: {uid}, data});
const run = `RQ${Date.now()}`;
const adminUid = process.env.SUPER_ADMIN_UID ?? "";
const counselor = `${run}-counselor`;
const staff = `${run}-staff`;
const student = `${run}-student`;
const c1 = `${run}-c1`;
const c2 = `${run}-c2`;
const keyA = `${run}A1`.toUpperCase();
const keyB = `${run}A2`.toUpperCase();
const keyOther = `${run}B1`.toUpperCase();
const refs: FirebaseFirestore.DocumentReference[] = [];
let adminCreated = false;

async function denied(p: Promise<unknown>, code: string) {
  await assert.rejects(p, (e: {code?: unknown}) => e?.code === code);
}

async function seedUser(uid: string, data: Record<string, unknown>) {
  await ensureAuthUser(uid, true);
  const ref = db.collection("users").doc(uid);
  refs.push(ref);
  await ref.set(data);
}

async function seedRoster(key: string, collegeId: string, surname: string, yearLevel = "1st Year") {
  const ref = db.collection("student_roster").doc(key);
  refs.push(ref, db.collection("student_requirements").doc(key));
  await ref.set({studentKey: key, studentNo: key, surname, firstName: "Ana", middleName: "", collegeId,
    college: collegeId === c1 ? "College One" : "College Two", course: "BS Testing", yearLevel,
    surnameNormalized: surname.toLowerCase(), status: "active", activated: false});
}

async function listFor(uid: string, data: Record<string, unknown> = {}) {
  return (await call(listStudentRequirements, uid, data)) as {items: Item[]; rows: Row[]; nextPageToken: string | null;
    colleges?: {collegeId: string; college: string}[]};
}

const pdf = Buffer.from("%PDF-1.4 requirement test file");
const upload = (uid: string, key: string, itemId: string, extra: Record<string, unknown> = {}) =>
  call(uploadStudentRequirementFile, uid, {studentKey: key, itemId, name: "form.pdf", contentType: "application/pdf",
    dataBase64: pdf.toString("base64"), ...extra});

before(async () => {
  assert.ok(process.env.FIRESTORE_EMULATOR_HOST && process.env.FIREBASE_STORAGE_EMULATOR_HOST && adminUid,
    "emulators + SUPER_ADMIN_UID required");
  await ensureAuthUser(adminUid, true);
  if (!(await db.collection("users").doc(adminUid).get()).exists) {
    adminCreated = true;
    await db.collection("users").doc(adminUid).set({accessRole: "admin", firstName: "Super", lastName: "Admin"});
  }
  await seedUser(counselor, {accessRole: "counselor", staffAccountStatus: "approved", accountStatus: "active",
    assignedCollegeIds: [c1], firstName: "Cora", lastName: "Counselor"});
  await seedUser(staff, {accessRole: "portalStaff", staffAccountStatus: "approved", accountStatus: "active"});
  await seedUser(student, {accessRole: "appUser", role: "student"});
  await Promise.all([
    db.collection("colleges").doc(c1).set({name: "College One", active: true}),
    db.collection("colleges").doc(c2).set({name: "College Two", active: true}),
  ]);
  refs.push(db.collection("colleges").doc(c1), db.collection("colleges").doc(c2));
  await seedRoster(keyA, c1, "Alpha");
  await seedRoster(keyB, c1, "Bravo");
  await seedRoster(keyOther, c2, "Charlie");
  await db.collection("student_roster").doc(keyA).update({userId: student});
});

after(async () => {
  await Promise.all(refs.map((r) => r.delete()));
  if (adminCreated) await db.collection("users").doc(adminUid).delete();
});

const regular = REQUIREMENT_ITEMS.filter((i) => i.regular).map((i) => i.id);
const transfer = REQUIREMENT_ITEMS.filter((i) => i.transferee).map((i) => i.id);
const markAll = (uid: string, key: string, ids: string[], done = true) =>
  Promise.all(ids.map((itemId) => call(setStudentRequirementMark, uid, {studentKey: key, itemId, done})));

test("portalStaff and students are denied every callable", async () => {
  for (const uid of [staff, student]) {
    await denied(call(listStudentRequirements, uid), "permission-denied");
    await denied(call(setStudentRequirementMark, uid, {studentKey: keyA, itemId: "form-138", done: true}), "permission-denied");
    await denied(call(setStudentRequirementTrack, uid, {studentKey: keyA, transferee: true}), "permission-denied");
    await denied(upload(uid, keyA, "form-138"), "permission-denied");
    await denied(call(downloadStudentRequirementFile, uid, {studentKey: keyA, itemId: "form-138"}), "permission-denied");
    await denied(call(getStudentRequirementSummary, uid), "permission-denied");
  }
  await denied(call(getStudentRequirementSummary, counselor), "permission-denied");
});

test("the fixed lists: 6 regular and 7 transferee documents", () => {
  assert.equal(regular.length, 6);
  assert.equal(transfer.length, 7);
  assert.ok(regular.includes("form-138") && !transfer.includes("form-138"));
  assert.ok(transfer.includes("transcript-of-records") && transfer.includes("honorable-dismissal"));
});

test("counselor lists only assigned-college students, by search or by linked account", async () => {
  const result = await listFor(counselor);
  const keys = result.rows.map((r) => r.studentKey);
  assert.ok(keys.includes(keyA) && keys.includes(keyB));
  assert.ok(!keys.includes(keyOther));
  assert.equal(result.items.length, REQUIREMENT_ITEMS.length);
  const a = result.rows.find((r) => r.studentKey === keyA)!;
  assert.equal(a.name, "Alpha, Ana");
  assert.equal(a.complete, false);
  assert.equal(a.transferee, false);
  await denied(listFor(counselor, {collegeId: c2}), "permission-denied");
  assert.deepEqual((await listFor(counselor, {search: keyB})).rows.map((r) => r.studentKey), [keyB]);
  assert.deepEqual((await listFor(counselor, {userId: student})).rows.map((r) => r.studentKey), [keyA]);
  assert.deepEqual((await listFor(counselor, {userId: `${run}-nobody`})).rows, []);
  const admin = await listFor(adminUid, {collegeId: c2});
  assert.deepEqual(admin.rows.map((r) => r.studentKey), [keyOther]);
});

test("filters by year level, sorts A-Z by surname and returns scoped college choices", async () => {
  const keyZ = `${run}A0`.toUpperCase(); // first by Student No., last by name
  await seedRoster(keyZ, c1, "Zulu", "2nd Year");
  const ours = (rows: Row[]) => rows.map((r) => r.studentKey).filter((k) => [keyA, keyB, keyZ].includes(k));
  assert.deepEqual(ours((await listFor(counselor)).rows), [keyZ, keyA, keyB]);
  assert.deepEqual(ours((await listFor(counselor, {sort: "name"})).rows), [keyA, keyB, keyZ]);
  assert.deepEqual(ours((await listFor(counselor, {yearLevel: "2nd"})).rows), [keyZ]);
  assert.deepEqual(ours((await listFor(counselor, {yearLevel: "1st Year", sort: "name"})).rows), [keyA, keyB]);
  assert.deepEqual((await listFor(adminUid, {collegeId: c1, yearLevel: "2nd Year", sort: "name"}))
    .rows.map((r) => r.studentKey), [keyZ]);
  await denied(listFor(counselor, {yearLevel: "senior"}), "invalid-argument");
  await denied(listFor(counselor, {sort: "name", pageToken: "not-json"}), "invalid-argument");
  const colleges = (await listFor(counselor)).colleges ?? [];
  assert.ok(colleges.some((c) => c.collegeId === c1) && !colleges.some((c) => c.collegeId === c2));
  assert.equal((await listFor(counselor, {pageToken: keyA})).colleges, undefined);
  await db.collection("student_roster").doc(keyZ).delete(); // keep later per-college counts unchanged
});

test("complete follows the student's list; switching list keeps marks", async () => {
  await markAll(counselor, keyB, regular.slice(0, -1));
  assert.equal((await listFor(counselor, {search: keyB})).rows[0].complete, false);
  const res = await call(setStudentRequirementMark, counselor, {studentKey: keyB, itemId: regular.at(-1), done: true}) as
    {complete: boolean};
  assert.equal(res.complete, true);
  // A transferee item is not on a regular student's list.
  await denied(call(setStudentRequirementMark, counselor, {studentKey: keyB, itemId: "honorable-dismissal", done: true}),
    "invalid-argument");
  await denied(call(setStudentRequirementMark, counselor, {studentKey: keyB, itemId: "nope", done: true}), "invalid-argument");
  const switched = await call(setStudentRequirementTrack, counselor, {studentKey: keyB, transferee: true}) as {complete: boolean};
  assert.equal(switched.complete, false);
  let b = (await listFor(counselor, {search: keyB})).rows[0];
  assert.equal(b.transferee, true);
  assert.equal(b.marks["form-138"].done, true, "marks off the list are kept");
  await markAll(counselor, keyB, ["transcript-of-records", "honorable-dismissal"]);
  b = (await listFor(counselor, {search: keyB})).rows[0];
  assert.equal(b.complete, true);
  await denied(call(setStudentRequirementTrack, counselor, {studentKey: keyB, transferee: "yes"}), "invalid-argument");
});

test("counselor upload stores file and marks done; download returns same bytes", async () => {
  const res = await upload(counselor, keyA, "form-138") as {fileName: string};
  assert.equal(res.fileName, "form.pdf");
  const a = (await listFor(counselor, {search: keyA})).rows[0];
  assert.equal(a.marks["form-138"].done, true);
  assert.equal(a.marks["form-138"].fileName, "form.pdf");
  const file = await call(downloadStudentRequirementFile, counselor, {studentKey: keyA, itemId: "form-138"}) as
    {fileName: string; contentType: string; dataBase64: string};
  assert.equal(file.contentType, "application/pdf");
  assert.equal(file.fileName, "form.pdf");
  assert.deepEqual(Buffer.from(file.dataBase64, "base64"), pdf);
});

test("remove clears the file and keeps the tick; scope and missing file are refused", async () => {
  await upload(counselor, keyA, "good-moral");
  await denied(call(removeStudentRequirementFile, staff, {studentKey: keyA, itemId: "good-moral"}), "permission-denied");
  await upload(adminUid, keyOther, "good-moral");
  await denied(call(removeStudentRequirementFile, counselor, {studentKey: keyOther, itemId: "good-moral"}),
    "permission-denied");
  await denied(call(removeStudentRequirementFile, counselor, {studentKey: keyA, itemId: "nope"}), "invalid-argument");
  await call(removeStudentRequirementFile, counselor, {studentKey: keyA, itemId: "good-moral"});
  const mark = (await listFor(counselor, {search: keyA})).rows[0].marks["good-moral"];
  assert.equal(mark.done, true, "the tick stays");
  assert.equal(mark.fileName, undefined);
  await denied(call(downloadStudentRequirementFile, counselor, {studentKey: keyA, itemId: "good-moral"}), "not-found");
  await denied(call(removeStudentRequirementFile, counselor, {studentKey: keyA, itemId: "good-moral"}), "not-found");
});

test("upload rejects mime/extension mismatch, bad data, >5 MiB and unknown items", async () => {
  await denied(upload(counselor, keyA, "form-138", {name: "form.png"}), "invalid-argument");
  await denied(upload(counselor, keyA, "form-138", {name: "form.exe", contentType: "application/octet-stream"}),
    "invalid-argument");
  await denied(upload(counselor, keyA, "form-138", {dataBase64: "not base64!"}), "invalid-argument");
  const big = Buffer.alloc(5 * 1024 * 1024 + 1).toString("base64");
  await denied(upload(counselor, keyA, "form-138", {dataBase64: big}), "invalid-argument");
  await denied(upload(counselor, keyA, "nope"), "invalid-argument");
});

test("counselor cannot act on a student outside assigned colleges", async () => {
  await denied(call(setStudentRequirementMark, counselor, {studentKey: keyOther, itemId: "form-138", done: true}),
    "permission-denied");
  await denied(call(setStudentRequirementTrack, counselor, {studentKey: keyOther, transferee: true}), "permission-denied");
  await denied(upload(counselor, keyOther, "form-138"), "permission-denied");
  await upload(adminUid, keyOther, "form-138");
  await denied(call(downloadStudentRequirementFile, counselor, {studentKey: keyOther, itemId: "form-138"}),
    "permission-denied");
  await denied(call(setStudentRequirementMark, counselor, {studentKey: `${run}NOPE`, itemId: "form-138", done: true}),
    "permission-denied");
});

test("summary counts active and complete students per college", async () => {
  await markAll(counselor, keyA, regular);
  // A record left by the earlier editable list does not count as complete.
  await db.collection("student_requirements").doc(keyOther).update({complete: true});
  const summary = await call(getStudentRequirementSummary, adminUid) as {
    activeStudents: number; completeStudents: number;
    colleges: {collegeId: string; college: string; total: number; complete: number}[];
  };
  assert.ok(summary.activeStudents >= 3);
  const one = summary.colleges.find((c) => c.collegeId === c1)!;
  const two = summary.colleges.find((c) => c.collegeId === c2)!;
  assert.deepEqual({total: one.total, complete: one.complete, college: one.college}, {total: 2, complete: 2, college: "College One"});
  assert.deepEqual({total: two.total, complete: two.complete}, {total: 1, complete: 0});
});
