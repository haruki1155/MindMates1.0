import assert from "node:assert/strict";
import {test} from "node:test";

import {
  allocateDemoUpcomingSlots,
  assertAllowedDemoProject,
  classifyCollection,
  isDemoSeedRecord,
  isPreservedPortalUser,
  PRESERVED_COLLECTIONS,
  SELECTIVELY_PRUNED_COLLECTIONS,
  shouldDeleteStoragePath,
  WIPE_COLLECTIONS,
} from "./demo_data_policy";

test("assertAllowedDemoProject permits staging/dev and strictly rejects production", () => {
  assert.equal(assertAllowedDemoProject("mindmate-staging"), "mindmate-staging");
  assert.equal(assertAllowedDemoProject("mindmate-dev-4e91c"), "mindmate-dev-4e91c");
  for (const bad of ["mind-mates-cd2cf", "production", "prod", "", "random-project"]) {
    assert.throws(() => assertAllowedDemoProject(bad), bad);
  }
});

test("collection policy sets are strictly disjoint and unknown collections fail closed", () => {
  for (const name of PRESERVED_COLLECTIONS) {
    assert.equal(WIPE_COLLECTIONS.has(name), false, `${name} in both PRESERVED and WIPE`);
    assert.equal(SELECTIVELY_PRUNED_COLLECTIONS.has(name), false, `${name} in both PRESERVED and SELECTIVE`);
    assert.equal(classifyCollection(name), "preserve");
  }
  for (const name of SELECTIVELY_PRUNED_COLLECTIONS) {
    assert.equal(WIPE_COLLECTIONS.has(name), false, `${name} in both SELECTIVE and WIPE`);
    assert.equal(classifyCollection(name), "selective");
  }
  for (const name of WIPE_COLLECTIONS) {
    assert.equal(classifyCollection(name), "wipe");
  }
  assert.equal(classifyCollection("unrecognized_future_collection"), "unknown");
});

test("isPreservedPortalUser protects Super Admin, Admin, Counselor, and Portal Staff only", () => {
  const superUid = "7TpJMChTQaW7wOATGN0giAMSEdr2";
  assert.equal(isPreservedPortalUser(superUid, {}, superUid), true);
  assert.equal(isPreservedPortalUser("u1", {accessRole: "admin"}, superUid), true);
  assert.equal(isPreservedPortalUser("u2", {accessRole: "counselor", staffAccountStatus: "approved"}, superUid), true);
  assert.equal(isPreservedPortalUser("u3", {accessRole: "portalStaff", staffAccountStatus: "approved"}, superUid), true);
  assert.equal(isPreservedPortalUser("u4", {accessRole: "appUser", staffAccountStatus: "pending"}, superUid), true);
  assert.equal(isPreservedPortalUser("u5", {role: "counselor"}, superUid), true);

  // App users must NOT be preserved as portal users.
  assert.equal(isPreservedPortalUser("s1", {accessRole: "appUser", populationRole: "student"}, superUid), false);
  assert.equal(isPreservedPortalUser("s2", {accessRole: "appUser", populationRole: "teaching"}, superUid), false);
  assert.equal(isPreservedPortalUser("s3", {accessRole: "appUser", populationRole: "nonTeaching"}, superUid), false);
  assert.equal(isPreservedPortalUser("s4", {role: "student"}, superUid), false);
  assert.equal(isPreservedPortalUser("s5", {role: "faculty"}, superUid), false);
  assert.equal(isPreservedPortalUser("s6", {role: "staff"}, superUid), false);
});

test("isDemoSeedRecord and shouldDeleteStoragePath guard portal files and tag simulated data", () => {
  assert.equal(isDemoSeedRecord("any_id", {demoSeed: true}), true);
  assert.equal(isDemoSeedRecord("demo_sim_student_001", {}), true);
  assert.equal(isDemoSeedRecord("quick_demo_sim_student_001", {}), true);
  assert.equal(isDemoSeedRecord("DEMO-2026-001", {}), true);
  assert.equal(isDemoSeedRecord("real_student_uid", {populationRole: "student"}), false);

  const portalUids = new Set(["admin-uid", "counselor-uid"]);
  assert.equal(shouldDeleteStoragePath("profile_images/admin-uid/avatar.jpg", portalUids), false);
  assert.equal(shouldDeleteStoragePath("profile_images/student-uid/avatar.jpg", portalUids), true);
  assert.equal(shouldDeleteStoragePath("secret_chat_profiles/student-uid/avatar_1.jpg", portalUids), true);
  assert.equal(shouldDeleteStoragePath("announcement_media/admin-uid/cover_1.png", portalUids), true);
  assert.equal(shouldDeleteStoragePath("other_system_assets/logo.png", portalUids), false);
});

test("allocateDemoUpcomingSlots yields strictly unique future Manila weekday slots", () => {
  const anchor = new Date("2026-12-02T04:00:00Z"); // 12:00 PM PHT Wednesday
  const reservedRealSlot = new Date("2026-12-03T09:00:00+08:00").getTime();
  const {activeSlots, proposalSlots} = allocateDemoUpcomingSlots(anchor, 57, 12, new Set([reservedRealSlot]));
  assert.equal(activeSlots.length, 57);
  assert.equal(proposalSlots.length, 12);
  const combined = [...activeSlots, ...proposalSlots];
  const uniqueMillis = new Set(combined.map((slot) => slot.millis));
  assert.equal(uniqueMillis.size, 69, "every active and proposed demo appointment must occupy a distinct time slot");
  assert.equal(uniqueMillis.has(reservedRealSlot), false, "must skip already-occupied real slots");
  for (const slot of combined) {
    assert.ok(slot.millis > anchor.getTime(), "slot must be in the future");
    assert.equal(slot.millis % (60 * 60 * 1000), 0, "slot must align on whole hour");
    const dow = new Date(`${slot.isoDate}T12:00:00+08:00`).getUTCDay();
    assert.ok(dow >= 1 && dow <= 5, `slot ${slot.isoDate} must be a weekday`);
    assert.match(slot.timeLabel, /^(?:0[1-9]|1[0-2]):00 (?:AM|PM)$/);
  }
});
