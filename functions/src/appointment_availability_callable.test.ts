import assert from "node:assert/strict";
import {after, before, beforeEach, test} from "node:test";
import {FieldPath, getFirestore, Timestamp} from "firebase-admin/firestore";

import {getAvailableAppointmentSlots, savePaccAvailability} from "./index";
import {ensureAuthUser} from "./test_auth_helper";

type Callable = {run: (request: {auth?: {uid: string}; data?: Record<string, unknown>}) => Promise<unknown>};
const db = getFirestore();
const prefix = `availability-save-${Date.now()}`;
const adminId = `${prefix}-admin`;
const counselorId = `${prefix}-counselor`;
const staffId = `${prefix}-staff`;
const studentId = `${prefix}-student`;
const current = db.collection("pacc_availability").doc("current");
const save = savePaccAvailability as unknown as Callable;
const slots = getAvailableAppointmentSlots as unknown as Callable;
const v1 = {openDays: [1, 2, 3, 4, 5], opensAt: "09:00", closesAt: "17:00", presence: "in_office", acceptsWalkIns: false, notice: "", blackoutDates: []};
const v2 = {
  schemaVersion: 2, timezone: "Asia/Manila", notice: "",
  weekdays: Object.fromEntries(Array.from({length: 7}, (_, index) => [String(index + 1), {enabled: index < 5, opensAt: "09:00", closesAt: "17:00", presence: index < 5 ? "in_office" : "out_of_office", appointmentsEnabled: index < 5, acceptsWalkIns: false}])),
  overrides: [],
};
const request = (availability: Record<string, unknown>, expectedRevision: number, confirmConflicts = true, uid = adminId) => save.run({auth: {uid}, data: {availability, expectedRevision, confirmConflicts}});
// Other appointment suites choose dates relative to Date.now() and share this emulator, so on some
// calendar days they leave occupied slots on the fixed fixture day (2027-01-08 Asia/Manila). Clear
// that whole Manila day (2027-01-07T16:00Z inclusive to 2027-01-08T16:00Z exclusive) before each test.
async function clearSlotsForFixtureDay() {
  const startMillis = Date.UTC(2027, 0, 7, 16);
  const endMillis = Date.UTC(2027, 0, 8, 16);
  const start = `pacc_${startMillis}`;
  const end = `pacc_${endMillis}`;
  const [staleSlots, staleAppointments] = await Promise.all([
    db.collection("appointment_slots").where(FieldPath.documentId(), ">=", start).where(FieldPath.documentId(), "<", end).get(),
    db.collection("appointments").where("scheduledAt", ">=", Timestamp.fromMillis(startMillis)).where("scheduledAt", "<", Timestamp.fromMillis(endMillis)).get(),
  ]);
  await Promise.all([
    ...staleSlots.docs.map((doc) => doc.ref.delete()),
    ...staleAppointments.docs.map((doc) => doc.ref.delete()),
  ]);
}
async function rejects(promise: Promise<unknown>, code: string) { await assert.rejects(promise, (error: {code?: string}) => error.code === code); }

before(async () => {
  if (!process.env.FIRESTORE_EMULATOR_HOST) throw new Error("FIRESTORE_EMULATOR_HOST is required for availability callable tests.");
  await Promise.all([
    ensureAuthUser(adminId, true),
    ensureAuthUser(counselorId, true),
    db.collection("users").doc(adminId).set({accessRole: "admin", name: "Availability Test Admin"}),
    db.collection("users").doc(counselorId).set({accessRole: "counselor", name: "Availability Test Counselor"}),
    db.collection("users").doc(staffId).set({accessRole: "staff", name: "Availability Test Staff"}),
    db.collection("users").doc(studentId).set({accessRole: "student", name: "Availability Test Student"}),
  ]);
});
beforeEach(async () => {
  await current.set(v1);
  await clearSlotsForFixtureDay();
  const appointments = await db.collection("appointments").where("testOwner", "==", prefix).get();
  await Promise.all(appointments.docs.map((doc) => doc.ref.delete()));
  const audits = await db.collection("admin_audit_logs").where("actorId", "==", adminId).get();
  await Promise.all(audits.docs.map((doc) => doc.ref.delete()));
});
after(async () => {
  await Promise.all([adminId, counselorId, staffId, studentId].map((userId) => db.collection("users").doc(userId).delete()));
  await current.set(v1);
});

test("availability save allows administrators and counselors, but denies staff, students, and unauthenticated callers", async () => {
  await assert.doesNotReject(request(v2, 0, true, counselorId));
  await current.set(v1);
  await rejects(request(v2, 0, true, staffId), "permission-denied");
  await rejects(request(v2, 0, true, studentId), "permission-denied");
  await assert.rejects(save.run({data: {availability: v2, expectedRevision: 0, confirmConflicts: true}}), (error: {code?: string}) => error.code === "unauthenticated");
});

test("missing revision behaves as zero and V1 to V2 saves replace legacy fields", async () => {
  const result = await request(v2, 0) as {ok: boolean; revision: number; conflicts: unknown[]};
  const stored = (await current.get()).data()!;
  assert.equal(result.ok, true);
  assert.equal(result.revision, 1);
  assert.equal(stored.revision, 1);
  assert.equal(stored.schemaVersion, 2);
  for (const field of ["openDays", "opensAt", "closesAt", "presence", "acceptsWalkIns", "blackoutDates"]) assert.equal(stored[field], undefined);
});

test("correct revisions save, stale revisions fail without mutation, and concurrent saves increment once", async () => {
  await request(v2, 0);
  await assert.doesNotReject(request({...v2, notice: "revision two"}, 1));
  const beforeStale = (await current.get()).data()!;
  await rejects(request({...v2, notice: "stale"}, 1), "failed-precondition");
  assert.deepEqual((await current.get()).data(), beforeStale);
  const sameRevision = beforeStale.revision as number;
  const results = await Promise.allSettled([request({...v2, notice: "A"}, sameRevision), request({...v2, notice: "B"}, sameRevision)]);
  assert.equal(results.filter((result) => result.status === "fulfilled").length, 1, JSON.stringify(results));
  assert.equal(results.filter((result) => result.status === "rejected").length, 1, JSON.stringify(results));
  assert.equal((await current.get()).data()?.revision, sameRevision + 1);
});

test("V1 writes remain allowed only while stored schedule is V1 and V2 cannot be downgraded", async () => {
  await assert.doesNotReject(request({...v1, notice: "legacy"}, 0));
  assert.equal((await current.get()).data()?.schemaVersion, undefined);
  await request(v2, 1);
  await rejects(request(v1, 2), "failed-precondition");
  assert.equal((await current.get()).data()?.schemaVersion, 2);
});

test("conflicts require confirmation, preserve appointments, recalculate at save, and emit bounded audit metadata", async () => {
  const appointment = db.collection("appointments").doc(`${prefix}-conflict`);
  const scheduledAt = new Date("2027-01-04T01:00:00.000Z");
  await appointment.set({testOwner: prefix, status: "confirmed", scheduledAt, concern: "private concern", sessionSummary: "private summary", contactNumber: "09123456789"});
  const closed = {...v2, overrides: [{date: "2027-01-04", closedAllDay: true, reason: "University event"}]};
  await rejects(request(closed, 0, false), "failed-precondition");
  assert.equal((await current.get()).data()?.revision, undefined);
  const unchanged = (await appointment.get()).data()!;
  assert.equal(unchanged.status, "confirmed");
  assert.equal(unchanged.scheduledAt.toMillis(), scheduledAt.getTime());
  assert.equal(unchanged.concern, "private concern");
  assert.equal(unchanged.sessionSummary, "private summary");
  assert.equal(unchanged.contactNumber, "09123456789");
  const result = await request(closed, 0, true) as {revision: number; conflicts: Array<{appointmentId: string}>};
  assert.equal(result.revision, 1);
  assert.equal(result.conflicts.some((conflict) => conflict.appointmentId === appointment.id), true);
  assert.equal((await appointment.get()).data()?.status, "confirmed");
  const audit = (await db.collection("admin_audit_logs").where("actorId", "==", adminId).get()).docs.at(-1)?.data();
  assert.equal(audit?.action, "SCHEDULE_UPDATED");
  assert.deepEqual(Object.keys(audit?.metadata ?? {}).sort(), ["changedWeekdays", "conflictCount", "conflictsConfirmed", "newRevision", "overridesAdded", "overridesRemoved", "overridesUpdated", "previousRevision", "schemaVersion"].sort());
  assert.equal(JSON.stringify(audit?.metadata).includes("private concern"), false);
  assert.equal(JSON.stringify(audit?.metadata).includes("private summary"), false);
  await appointment.delete();
});

test("slot callable returns safe unavailable metadata and preserves whole-hour starts", async () => {
  const friday = "2027-01-08";
  const day = (overrides: Record<string, unknown> = {}) => ({enabled: true, opensAt: "08:00", closesAt: "17:00", presence: "in_office", appointmentsEnabled: true, acceptsWalkIns: true, ...overrides});
  const schedule = (fridayDay: Record<string, unknown>) => ({...v2, weekdays: {...v2.weekdays, 5: fridayDay}});
  const read = async () => slots.run({auth: {uid: studentId}, data: {date: friday}}) as Promise<{slots: Array<{label: string}>; availability: {status: string}}>;

  await current.set(schedule(day({enabled: false, appointmentsEnabled: false, acceptsWalkIns: false, presence: "out_of_office"})));
  assert.equal((await read()).availability.status, "office_closed");
  await current.set(schedule(day({presence: "on_leave", appointmentsEnabled: false})));
  assert.equal((await read()).availability.status, "counselor_unavailable");
  await current.set(schedule(day({appointmentsEnabled: false})));
  assert.equal((await read()).availability.status, "appointments_disabled");
  await current.set(schedule(day()));
  assert.deepEqual((await read()).slots.map((slot) => slot.label), ["08:00 AM", "09:00 AM", "10:00 AM", "11:00 AM", "12:00 PM", "01:00 PM", "02:00 PM", "03:00 PM", "04:00 PM"]);
  await current.set(schedule(day({opensAt: "07:30", closesAt: "12:00"})));
  assert.equal((await read()).slots[0].label, "08:00 AM");
  await current.set(schedule(day({opensAt: "08:00", closesAt: "09:00"})));
  await db.collection("appointment_slots").doc(`pacc_${Date.UTC(2027, 0, 8, 0)}`).set({appointmentId: `${prefix}-occupied`});
  assert.equal((await read()).availability.status, "fully_booked");
  const saturday = await slots.run({auth: {uid: studentId}, data: {date: "2027-01-09"}}) as {slots: unknown[]; availability: {status: string}};
  assert.equal(saturday.slots.length, 0);
  assert.equal(saturday.availability.status, "office_closed");
});
