import assert from "node:assert/strict";
import {after, before, test} from "node:test";
import {getApps, initializeApp} from "firebase-admin/app";
import {getFirestore} from "firebase-admin/firestore";

import {
  downloadStudentRequirementFile, getStudentRequirementSummary, listStudentRequirements, saveStudentRequirementItems,
  setStudentRequirementMark, uploadStudentRequirementFile,
} from "./student_requirements";
import {ensureAuthUser} from "./test_auth_helper";

if (!getApps().length) initializeApp({projectId: process.env.GCLOUD_PROJECT});

type Callable = {run: (request: {auth?: {uid: string}; data?: unknown}) => Promise<unknown>};
type Item = {id: string; label: string; requiresFile: boolean; active: boolean};
type Row = {studentKey: string; studentNo: string; name: string; complete: boolean;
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
let savedConfig: FirebaseFirestore.DocumentData | undefined;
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

async function seedRoster(key: string, collegeId: string, surname: string) {
  const ref = db.collection("student_roster").doc(key);
  refs.push(ref, db.collection("student_requirements").doc(key));
  await ref.set({studentKey: key, studentNo: key, surname, firstName: "Ana", middleName: "", collegeId,
    college: collegeId === c1 ? "College One" : "College Two", course: "BS Testing", yearLevel: "1st Year",
    status: "active", activated: false});
}

async function saveItems(items: Partial<Item>[]): Promise<Item[]> {
  return ((await call(saveStudentRequirementItems, adminUid, {items})) as {items: Item[]}).items;
}

async function listFor(uid: string, data: Record<string, unknown> = {}) {
  return (await call(listStudentRequirements, uid, data)) as {items: Item[]; rows: Row[]; nextPageToken: string | null};
}

const pdf = Buffer.from("%PDF-1.4 requirement test file");
const upload = (uid: string, key: string, itemId: string, extra: Record<string, unknown> = {}) =>
  call(uploadStudentRequirementFile, uid, {studentKey: key, itemId, name: "form.pdf", contentType: "application/pdf",
    dataBase64: pdf.toString("base64"), ...extra});

before(async () => {
  assert.ok(process.env.FIRESTORE_EMULATOR_HOST && process.env.FIREBASE_STORAGE_EMULATOR_HOST && adminUid,
    "emulators + SUPER_ADMIN_UID required");
  savedConfig = (await db.collection("system_config").doc("student_requirements").get()).data();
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
});

after(async () => {
  await Promise.all(refs.map((r) => r.delete()));
  const config = db.collection("system_config").doc("student_requirements");
  await (savedConfig ? config.set(savedConfig) : config.delete());
  if (adminCreated) await db.collection("users").doc(adminUid).delete();
});

test("portalStaff and students are denied every callable", async () => {
  for (const uid of [staff, student]) {
    await denied(call(listStudentRequirements, uid), "permission-denied");
    await denied(call(setStudentRequirementMark, uid, {studentKey: keyA, itemId: "x", done: true}), "permission-denied");
    await denied(upload(uid, keyA, "x"), "permission-denied");
    await denied(call(downloadStudentRequirementFile, uid, {studentKey: keyA, itemId: "x"}), "permission-denied");
    await denied(call(getStudentRequirementSummary, uid), "permission-denied");
    await denied(call(saveStudentRequirementItems, uid, {items: [{label: "X", requiresFile: false, active: true}]}),
      "permission-denied");
  }
  await denied(call(saveStudentRequirementItems, counselor, {items: []}), "permission-denied");
  await denied(call(getStudentRequirementSummary, counselor), "permission-denied");
});

test("item labels are validated", async () => {
  await denied(call(saveStudentRequirementItems, adminUid, {items: [{label: " ", requiresFile: false, active: true}]}),
    "invalid-argument");
  await denied(call(saveStudentRequirementItems, adminUid,
    {items: Array.from({length: 31}, (_, i) => ({label: `L${i}`, requiresFile: false, active: true}))}), "invalid-argument");
});

test("counselor lists only assigned-college students", async () => {
  const items = await saveItems([
    {label: "Individual Inventory Form", requiresFile: true, active: true},
    {label: "Consent Form", requiresFile: false, active: true},
  ]);
  assert.equal(items.length, 2);
  assert.ok(items.every((i) => i.id && i.active));
  const result = await listFor(counselor);
  const keys = result.rows.map((r) => r.studentKey);
  assert.ok(keys.includes(keyA) && keys.includes(keyB));
  assert.ok(!keys.includes(keyOther));
  assert.equal(result.items.length, 2);
  const a = result.rows.find((r) => r.studentKey === keyA)!;
  assert.equal(a.name, "Alpha, Ana");
  assert.equal(a.complete, false);
  await denied(listFor(counselor, {collegeId: c2}), "permission-denied");
  const searched = await listFor(counselor, {search: keyB});
  assert.deepEqual(searched.rows.map((r) => r.studentKey), [keyB]);
  const admin = await listFor(adminUid, {collegeId: c2});
  assert.deepEqual(admin.rows.map((r) => r.studentKey), [keyOther]);
});

test("counselor marks and unmarks; complete is true only when all active items are done", async () => {
  const [form, consent] = (await listFor(counselor)).items;
  await call(setStudentRequirementMark, counselor, {studentKey: keyB, itemId: consent.id, done: true});
  let b = (await listFor(counselor, {search: keyB})).rows[0];
  assert.equal(b.marks[consent.id].done, true);
  assert.equal(b.complete, false);
  await upload(counselor, keyB, form.id);
  await call(setStudentRequirementMark, counselor, {studentKey: keyB, itemId: form.id, done: false});
  const res = await call(setStudentRequirementMark, counselor, {studentKey: keyB, itemId: form.id, done: true}) as {complete: boolean};
  assert.equal(res.complete, true);
  await call(setStudentRequirementMark, counselor, {studentKey: keyB, itemId: form.id, done: false});
  b = (await listFor(counselor, {search: keyB})).rows[0];
  assert.equal(b.complete, false);
  await denied(call(setStudentRequirementMark, counselor, {studentKey: keyB, itemId: "nope", done: true}), "invalid-argument");
});

test("counselor upload stores file and marks done; download returns same bytes", async () => {
  const [form] = (await listFor(counselor)).items;
  const res = await upload(counselor, keyA, form.id) as {fileName: string};
  assert.equal(res.fileName, "form.pdf");
  const a = (await listFor(counselor, {search: keyA})).rows[0];
  assert.equal(a.marks[form.id].done, true);
  assert.equal(a.marks[form.id].fileName, "form.pdf");
  const file = await call(downloadStudentRequirementFile, counselor, {studentKey: keyA, itemId: form.id}) as
    {fileName: string; contentType: string; dataBase64: string};
  assert.equal(file.contentType, "application/pdf");
  assert.equal(file.fileName, "form.pdf");
  assert.deepEqual(Buffer.from(file.dataBase64, "base64"), pdf);
});

test("upload rejects mime/extension mismatch, bad data and >5 MiB", async () => {
  const [form, consent] = (await listFor(counselor)).items;
  await denied(upload(counselor, keyA, form.id, {name: "form.png"}), "invalid-argument");
  await denied(upload(counselor, keyA, form.id, {name: "form.exe", contentType: "application/octet-stream"}),
    "invalid-argument");
  await denied(upload(counselor, keyA, form.id, {dataBase64: "not base64!"}), "invalid-argument");
  const big = Buffer.alloc(5 * 1024 * 1024 + 1).toString("base64");
  await denied(upload(counselor, keyA, form.id, {dataBase64: big}), "invalid-argument");
  await denied(upload(counselor, keyA, consent.id), "invalid-argument");
});

test("counselor cannot mark/upload/download a student outside assigned colleges", async () => {
  const [form] = (await listFor(counselor)).items;
  await denied(call(setStudentRequirementMark, counselor, {studentKey: keyOther, itemId: form.id, done: true}),
    "permission-denied");
  await denied(upload(counselor, keyOther, form.id), "permission-denied");
  await upload(adminUid, keyOther, form.id);
  await denied(call(downloadStudentRequirementFile, counselor, {studentKey: keyOther, itemId: form.id}), "permission-denied");
  await denied(call(setStudentRequirementMark, counselor, {studentKey: `${run}NOPE`, itemId: form.id, done: true}),
    "permission-denied");
});

test("archiving an item recomputes complete and keeps its marks and file", async () => {
  const items = (await listFor(counselor)).items;
  const [form, consent] = items;
  await call(setStudentRequirementMark, counselor, {studentKey: keyA, itemId: consent.id, done: true});
  assert.equal((await listFor(counselor, {search: keyA})).rows[0].complete, true);
  // keyB has consent done, form not done: archiving form makes it complete.
  const saved = await saveItems([{...form, active: false}, consent]);
  assert.equal(saved.find((i) => i.id === form.id)?.active, false);
  const afterArchive = await listFor(counselor);
  assert.deepEqual(afterArchive.items.map((i) => i.id), [consent.id]);
  const a = afterArchive.rows.find((r) => r.studentKey === keyA)!;
  assert.equal(a.complete, true);
  assert.equal(a.marks[form.id].fileName, "form.pdf", "archived marks and files stay");
  assert.equal(afterArchive.rows.find((r) => r.studentKey === keyB)!.complete, true);
  // An item left out of the list is archived, never deleted.
  const omitted = await saveItems([consent]);
  assert.equal(omitted.find((i) => i.id === form.id)?.active, false);
  const withNew = await saveItems([...omitted, {label: "Photo", requiresFile: true, active: true}]);
  assert.equal(withNew.length, 3);
  assert.equal((await listFor(counselor, {search: keyA})).rows[0].complete, false);
  await saveItems(withNew.filter((i) => i.label !== "Photo").concat(withNew.filter((i) => i.label === "Photo")
    .map((i) => ({...i, active: false}))));
});

test("summary counts active students, complete students, per item and per college", async () => {
  const summary = await call(getStudentRequirementSummary, adminUid) as {
    activeStudents: number; completeStudents: number; items: {id: string; label: string; doneCount: number}[];
    colleges: {collegeId: string; college: string; total: number; complete: number}[];
  };
  assert.ok(summary.activeStudents >= 3);
  const one = summary.colleges.find((c) => c.collegeId === c1)!;
  const two = summary.colleges.find((c) => c.collegeId === c2)!;
  assert.deepEqual({total: one.total, complete: one.complete, college: one.college}, {total: 2, complete: 2, college: "College One"});
  assert.deepEqual({total: two.total, complete: two.complete}, {total: 1, complete: 0});
  const consent = summary.items.find((i) => i.label === "Consent Form")!;
  assert.ok(consent.doneCount >= 2);
  assert.ok(!summary.items.some((i) => i.label === "Individual Inventory Form"), "archived items are not charted");
});

test("a file requirement cannot be marked done until a file is uploaded", async () => {
  const items = await saveItems([
    ...(await listFor(counselor)).items, {label: "Signed Contract", requiresFile: true, active: true},
  ]);
  const contract = items.find((i) => i.label === "Signed Contract")!;
  await denied(call(setStudentRequirementMark, counselor, {studentKey: keyB, itemId: contract.id, done: true}),
    "failed-precondition");
  await upload(counselor, keyB, contract.id);
  await call(setStudentRequirementMark, counselor, {studentKey: keyB, itemId: contract.id, done: false});
  await call(setStudentRequirementMark, counselor, {studentKey: keyB, itemId: contract.id, done: true});
  assert.equal((await listFor(counselor, {search: keyB})).rows[0].marks[contract.id].done, true);
  await saveItems(items.map((i) => i.id === contract.id ? {...i, active: false} : i));
});

test("saving the item list repairs a stale complete flag even when the active items did not change", async () => {
  const items = (await listFor(counselor)).items;
  await db.collection("student_requirements").doc(keyA).update({complete: false, completedCount: 0});
  await saveItems(items);
  const record = (await db.collection("student_requirements").doc(keyA).get()).data()!;
  assert.equal(record.complete, true);
});
