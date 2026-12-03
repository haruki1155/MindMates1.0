import {getApps, initializeApp} from "firebase-admin/app";
import assert from "node:assert/strict";
import test from "node:test";

if (!getApps().length) initializeApp({projectId: "mind-mates-account-integrity-test"});

test("profile provisioning validates each population role", async () => {
  const {validatedProfileInput} = await import("./account_integrity");
  const base = {firstName: "Mind", lastName: "Mate", gender: "Prefer not to say", dateOfBirth: "2005-01-15T00:00:00.000Z"};
  assert.equal(validatedProfileInput({...base, populationRole: "student", department: "CITE", course: "BSIT", yearLevel: "2"}).populationRole, "student");
  const teaching = validatedProfileInput({...base, populationRole: "teaching", employeeId: "jot1234", department: "College of Nursing", position: "Instructor"});
  assert.equal(teaching.populationRole, "teaching");
  assert.equal(teaching.employeeId, "JOT1234");
  const nonTeaching = validatedProfileInput({...base, populationRole: "nonTeaching", employeeId: "abc5678", department: "Non-Teaching", position: "Officer"});
  assert.equal(nonTeaching.populationRole, "nonTeaching");
  assert.equal(nonTeaching.employeeId, "ABC5678");
  assert.equal(nonTeaching.department, "Non-Teaching");
  assert.equal(nonTeaching.sector, "Non-Teaching");
  const legacySectorNonTeaching = validatedProfileInput({...base, populationRole: "nonTeaching", employeeId: "XYZ9012", sector: "Registrar", position: "Officer"});
  assert.equal(legacySectorNonTeaching.populationRole, "nonTeaching");
  assert.equal(legacySectorNonTeaching.sector, "Registrar");
  assert.throws(
    () => validatedProfileInput({...base, populationRole: "teaching", employeeId: "JOT1234", department: "Non-Teaching", position: "Instructor"}),
    /Teaching employees must provide/,
  );
});

test("profile provisioning rejects incomplete student input", async () => {
  const {validatedProfileInput} = await import("./account_integrity");
  assert.throws(() => validatedProfileInput({firstName: "Mind", lastName: "Mate", gender: "Female", dateOfBirth: "2005-01-15T00:00:00.000Z", populationRole: "student"}), /Students must provide/);
});

test("profile provisioning requires a supported sex or gender value", async () => {
  const {validatedProfileInput} = await import("./account_integrity");
  const profile = {firstName: "Mind", lastName: "Mate", dateOfBirth: "2005-01-15T00:00:00.000Z",
    populationRole: "student", department: "CITE", course: "BSIT", yearLevel: "2"};
  assert.throws(() => validatedProfileInput(profile), /Sex \/ gender/);
  assert.throws(() => validatedProfileInput({...profile, gender: "unsupported"}), /valid sex \/ gender/);
});

test("employee number enforces 7 characters: 3 letters followed by 4 digits", async () => {
  const {canonicalEmployeeNo, assertValidEmployeeAuthEmail} = await import("./account_integrity");
  assert.equal(canonicalEmployeeNo("JOT1234"), "JOT1234");
  assert.equal(canonicalEmployeeNo(" jot1234 "), "JOT1234");
  for (const invalid of ["", "JO1234", "JOT12345", "JOT-1234", "1234JOT", "20260001", "EMP-1001", "JOT123A"]) {
    assert.throws(
      () => canonicalEmployeeNo(invalid),
      (err: {message?: string}) => {
        const msg = String(err?.message ?? "");
        return msg === "Enter a valid Employee No." &&
          !msg.includes("JOT1234") &&
          !msg.includes("3 letters");
      },
      invalid,
    );
  }
  assert.equal(assertValidEmployeeAuthEmail(" Employee@Gmail.com "), "employee@gmail.com");
  assert.equal(assertValidEmployeeAuthEmail("juandelacruz@ucu.edu.ph"), "juandelacruz@ucu.edu.ph");
  assert.throws(() => assertValidEmployeeAuthEmail("20260001@students.mindmate.local"), /valid email address/);
  assert.throws(() => assertValidEmployeeAuthEmail("emp@mindmate.local"), /valid email address/);
  assert.throws(() => assertValidEmployeeAuthEmail("not-an-email"), /valid email address/);
});

test("recovery normalizes School IDs consistently", async () => {
  const {authEmailForSchoolId, canonicalLoginId} = await import("./account_recovery");
  assert.equal(authEmailForSchoolId(" 2024 / 001 "), "2024.001@mindmate.local");
  assert.throws(() => authEmailForSchoolId("***"), /valid School ID/);
  assert.equal(canonicalLoginId(" 2026-0001 "), "20260001");
  assert.equal(canonicalLoginId(" fac_001 "), "FAC001");
  assert.throws(() => canonicalLoginId("--"), /valid School ID/);
});

test("student IDs follow the supplied five-year allowlist structure", async () => {
  const {canonicalStudentId} = await import("./account_integrity");
  assert.equal(canonicalStudentId("20260001"), "20260001");
  assert.throws(() => canonicalStudentId("20210001"), /approved list/);
  assert.throws(() => canonicalStudentId("2026-0001"), /approved list/);
});

test("pending cancellation eligibility uses Auth-flow fields, not Firestore verificationStatus", async () => {
  const {cancellationRegistrationType} = await import("./account_integrity");
  assert.equal(cancellationRegistrationType({
    accessRole: "appUser", populationRole: "student", profileSetupCompleted: false,
    quickAssessmentCompleted: false, verificationStatus: "verified",
  }), "standard");
  assert.equal(cancellationRegistrationType({
    accessRole: "appUser", populationRole: "student", profileSetupCompleted: true,
    quickAssessmentCompleted: false,
  }), null);
  assert.equal(cancellationRegistrationType({
    accessRole: "appUser", populationRole: "nonTeaching", profileSetupCompleted: false,
    quickAssessmentCompleted: false, verificationStatus: "verified",
  }), "standard");
  assert.equal(cancellationRegistrationType({
    accessRole: "appUser", populationRole: "nonTeaching", staffAccountStatus: "pending",
    registrationStatus: "email_verification_required",
  }), "staff");
});

test("cancellation retry markers must be server-shaped for the same user", async () => {
  const {isCancellationRetryMarker} = await import("./account_integrity");
  assert.equal(isCancellationRetryMarker({
    uid: "user_1", reason: "wrong_email_registration_cancellation",
  }, "user_1"), true);
  assert.equal(isCancellationRetryMarker({
    uid: "other_user", reason: "wrong_email_registration_cancellation",
  }, "user_1"), false);
  assert.equal(isCancellationRetryMarker({uid: "user_1", reason: "other"}, "user_1"), false);
});

test("students cannot self-provision; teaching and non-teaching employees can", async () => {
  const {assertSelfProvisioningAllowed} = await import("./account_integrity");
  assert.throws(() => assertSelfProvisioningAllowed("student"), (e: {code?: string; message?: string}) => {
    assert.equal(e.code, "failed-precondition");
    assert.equal(e.message, "Students activate accounts through the roster. Tap 'Activate student account'.");
    return true;
  });
  assert.doesNotThrow(() => assertSelfProvisioningAllowed("teaching"));
  assert.doesNotThrow(() => assertSelfProvisioningAllowed("nonTeaching"));
});
