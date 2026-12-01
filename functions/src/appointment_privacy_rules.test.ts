import assert from "node:assert/strict";
import {after, before, beforeEach, test} from "node:test";
import {readFileSync} from "node:fs";
import {resolve} from "node:path";

import {
  assertFails,
  assertSucceeds,
  initializeTestEnvironment,
  RulesTestEnvironment,
} from "@firebase/rules-unit-testing";
import {collection, doc, getDoc, getDocs, query, setDoc, where} from "firebase/firestore";

const projectId = "mind-mates-appointment-privacy-rules-test";
let environment: RulesTestEnvironment;

const verified = {email_verified: true};

before(async () => {
  environment = await initializeTestEnvironment({
    projectId,
    firestore: {
      rules: readFileSync(resolve(__dirname, "../../firestore.rules"), "utf8"),
    },
  });
});

beforeEach(async () => {
  await environment.clearFirestore();
  await environment.withSecurityRulesDisabled(async (context) => {
    const firestore = context.firestore();
    await Promise.all([
      setDoc(doc(firestore, "system_config/security"), {superAdminUid: "super-admin"}),
      setDoc(doc(firestore, "users/student"), {
        accessRole: "appUser", collegeId: "cite", verificationStatus: "verified",
      }),
      setDoc(doc(firestore, "users/student-cas"), {
        accessRole: "appUser", collegeId: "cas", verificationStatus: "verified",
      }),
      setDoc(doc(firestore, "users/student-unverified"), {
        accessRole: "appUser", collegeId: "cite", verificationStatus: "needsReview",
      }),
      setDoc(doc(firestore, "users/other-student"), {
        accessRole: "appUser", collegeId: "cite", verificationStatus: "verified",
      }),
      setDoc(doc(firestore, "users/portal-staff"), {
        accessRole: "portalStaff", staffAccountStatus: "approved", accountStatus: "active", assignedCollegeIds: ["cite"],
      }),
      setDoc(doc(firestore, "users/counselor"), {
        accessRole: "counselor", staffAccountStatus: "approved", accountStatus: "active", assignedCollegeIds: ["cite"],
      }),
      setDoc(doc(firestore, "users/other-counselor"), {
        accessRole: "counselor", staffAccountStatus: "approved", accountStatus: "active", assignedCollegeIds: ["cas"],
      }),
      setDoc(doc(firestore, "users/counselor-suspended"), {
        accessRole: "counselor", staffAccountStatus: "disabled", accountStatus: "suspended", assignedCollegeIds: ["cite"],
      }),
      setDoc(doc(firestore, "users/counselor-legacy-suspended"), {
        accessRole: "counselor", accountStatus: "suspended", assignedCollegeIds: ["cite"],
      }),
      setDoc(doc(firestore, "users/super-admin"), {accessRole: "admin", accountStatus: "active"}),
      setDoc(doc(firestore, "users/other-admin"), {accessRole: "admin", accountStatus: "active"}),
      setDoc(doc(firestore, "appointments/appointment-1"), {
        userId: "student",
        assignedStaffId: "counselor",
        collegeId: "cite",
        studentVerificationStatus: "verified",
        concern: "Sensitive concern",
      }),
      setDoc(doc(firestore, "appointments/appointment-1/history/terminal"), {
        outcome: "Sensitive history",
      }),
      setDoc(doc(firestore, "appointments/appointment-1/clinical_notes/session"), {
        summary: "Sensitive clinical note",
      }),
      setDoc(doc(firestore, "appointments/appointment-cas"), {
        userId: "student-cas",
        collegeId: "cas",
        studentVerificationStatus: "verified",
        concern: "CAS sensitive concern",
      }),
      setDoc(doc(firestore, "appointments/appointment-cas/history/terminal"), {
        outcome: "CAS history",
      }),
      setDoc(doc(firestore, "appointments/appointment-cas/clinical_notes/session"), {
        summary: "CAS clinical note",
      }),
      setDoc(doc(firestore, "appointments/appointment-unverified"), {
        userId: "student-unverified",
        collegeId: "cite",
        studentVerificationStatus: "needsReview",
        concern: "Unverified concern",
      }),
      setDoc(doc(firestore, "appointments/appointment-unverified/history/terminal"), {
        outcome: "Unverified history",
      }),
      setDoc(doc(firestore, "appointments/appointment-unverified/clinical_notes/session"), {
        summary: "Unverified clinical note",
      }),
      setDoc(doc(firestore, "appointment_queue/appointment-1"), {
        appointmentId: "appointment-1",
        studentDisplayName: "Student Name",
        scheduledTime: "5:00 PM",
        status: "requested",
      }),
    ]);
  });
});

after(async () => environment.cleanup());

test("counselors read assigned-college verified appointments only; cross-college and unfiltered reads are denied", async () => {
  const counselor = environment.authenticatedContext("counselor", verified).firestore();
  const otherCounselor = environment.authenticatedContext("other-counselor", verified).firestore();

  // Assigned college get + structured query allowed.
  await assertSucceeds(getDoc(doc(counselor, "appointments/appointment-1")));
  await assertSucceeds(getDoc(doc(counselor, "appointments/appointment-1/history/terminal")));
  await assertSucceeds(getDoc(doc(counselor, "appointments/appointment-1/clinical_notes/session")));
  await assertSucceeds(getDocs(query(
    collection(counselor, "appointments"),
    where("studentVerificationStatus", "==", "verified"),
    where("collegeId", "in", ["cite"]),
  )));

  // Cross-college get and queries denied.
  await assertFails(getDoc(doc(counselor, "appointments/appointment-cas")));
  await assertFails(getDoc(doc(counselor, "appointments/appointment-cas/history/terminal")));
  await assertFails(getDoc(doc(counselor, "appointments/appointment-cas/clinical_notes/session")));
  await assertFails(getDoc(doc(otherCounselor, "appointments/appointment-1")));
  await assertFails(getDoc(doc(otherCounselor, "appointments/appointment-1/history/terminal")));
  await assertFails(getDoc(doc(otherCounselor, "appointments/appointment-1/clinical_notes/session")));

  // Unfiltered collection list or assignedStaffId-only query without college scope must fail.
  await assertFails(getDocs(collection(counselor, "appointments")));
  await assertFails(getDocs(query(collection(counselor, "appointments"), where("assignedStaffId", "==", "counselor"))));
  await assertFails(getDocs(query(
    collection(counselor, "appointments"),
    where("studentVerificationStatus", "==", "verified"),
    where("collegeId", "in", ["cas"]),
  )));
});

test("counselors list verified assigned-college appointments without assignedStaffId while cross-college counselors are denied", async () => {
  await environment.withSecurityRulesDisabled(async (context) => {
    await setDoc(doc(context.firestore(), "appointments/appointment-no-staff"), {
      userId: "student",
      collegeId: "cite",
      studentVerificationStatus: "verified",
      concern: "Synthetic concern without assignedStaffId",
    });
  });

  const citeCounselor = environment.authenticatedContext("counselor", verified).firestore();
  const casCounselor = environment.authenticatedContext("other-counselor", verified).firestore();

  const snapshot = await assertSucceeds(getDocs(query(
    collection(citeCounselor, "appointments"),
    where("studentVerificationStatus", "==", "verified"),
    where("collegeId", "in", ["cite"]),
  )));
  assert.ok(snapshot.docs.some((d) => d.id === "appointment-no-staff"));

  await assertFails(getDoc(doc(casCounselor, "appointments/appointment-no-staff")));
  await assertFails(getDocs(query(
    collection(casCounselor, "appointments"),
    where("studentVerificationStatus", "==", "verified"),
    where("collegeId", "in", ["cite"]),
  )));
});

test("losing college assignment or student college/verification change immediately revokes counselor access", async () => {
  const counselor = environment.authenticatedContext("counselor", verified).firestore();
  await assertSucceeds(getDoc(doc(counselor, "appointments/appointment-1")));

  // Counselor loses cite assignment -> immediate denial on get, subcollections, and list.
  await environment.withSecurityRulesDisabled(async (context) => {
    await setDoc(doc(context.firestore(), "users/counselor"), {
      accessRole: "counselor", staffAccountStatus: "approved", accountStatus: "active", assignedCollegeIds: ["cas"],
    });
  });
  await assertFails(getDoc(doc(counselor, "appointments/appointment-1")));
  await assertFails(getDoc(doc(counselor, "appointments/appointment-1/history/terminal")));
  await assertFails(getDoc(doc(counselor, "appointments/appointment-1/clinical_notes/session")));
  await assertFails(getDocs(query(
    collection(counselor, "appointments"),
    where("studentVerificationStatus", "==", "verified"),
    where("collegeId", "in", ["cite"]),
  )));

  // Restore cite assignment, then change live student profile even while appointment fields lag -> get immediately denied.
  await environment.withSecurityRulesDisabled(async (context) => {
    await setDoc(doc(context.firestore(), "users/counselor"), {
      accessRole: "counselor", staffAccountStatus: "approved", accountStatus: "active", assignedCollegeIds: ["cite"],
    });
    await setDoc(doc(context.firestore(), "users/student"), {
      accessRole: "appUser", collegeId: "cas", verificationStatus: "verified",
    });
  });
  await assertFails(getDoc(doc(counselor, "appointments/appointment-1")));
  await assertFails(getDoc(doc(counselor, "appointments/appointment-1/history/terminal")));
  await assertFails(getDoc(doc(counselor, "appointments/appointment-1/clinical_notes/session")));
});

test("suspended counselors cannot read any appointments", async () => {
  for (const uid of ["counselor-suspended", "counselor-legacy-suspended"]) {
    const firestore = environment.authenticatedContext(uid, verified).firestore();
    await assertFails(getDoc(doc(firestore, "appointments/appointment-1")));
    await assertFails(getDoc(doc(firestore, "appointments/appointment-1/history/terminal")));
    await assertFails(getDoc(doc(firestore, "appointments/appointment-1/clinical_notes/session")));
    await assertFails(getDocs(query(
      collection(firestore, "appointments"),
      where("studentVerificationStatus", "==", "verified"),
      where("collegeId", "in", ["cite"]),
    )));
  }
});

test("portal staff can read only the minimal appointment queue, never clinical appointments", async () => {
  const portalStaff = environment.authenticatedContext("portal-staff", verified).firestore();
  await assertFails(getDoc(doc(portalStaff, "appointments/appointment-1")));
  await assertFails(getDoc(doc(portalStaff, "appointments/appointment-1/history/terminal")));
  await assertFails(getDoc(doc(portalStaff, "appointments/appointment-1/clinical_notes/session")));
  await assertFails(getDocs(collection(portalStaff, "appointments")));
  await assertFails(getDocs(query(
    collection(portalStaff, "appointments"),
    where("studentVerificationStatus", "==", "verified"),
    where("collegeId", "in", ["cite"]),
  )));
  await assertSucceeds(getDoc(doc(portalStaff, "appointment_queue/appointment-1")));
  await assertSucceeds(getDocs(collection(portalStaff, "appointment_queue")));
});

test("students access only their own appointments and history, never clinical notes or other students", async () => {
  const student = environment.authenticatedContext("student").firestore();
  const otherStudent = environment.authenticatedContext("other-student").firestore();

  await assertSucceeds(getDoc(doc(student, "appointments/appointment-1")));
  await assertSucceeds(getDoc(doc(student, "appointments/appointment-1/history/terminal")));
  await assertSucceeds(getDocs(query(collection(student, "appointments"), where("userId", "==", "student"))));
  await assertFails(getDoc(doc(student, "appointments/appointment-1/clinical_notes/session")));
  await assertFails(getDocs(collection(student, "appointments")));

  await assertFails(getDoc(doc(otherStudent, "appointments/appointment-1")));
  await assertFails(getDoc(doc(otherStudent, "appointments/appointment-1/history/terminal")));
  await assertFails(getDoc(doc(otherStudent, "appointments/appointment-1/clinical_notes/session")));
  await assertFails(getDocs(query(collection(otherStudent, "appointments"), where("userId", "==", "student"))));
});

test("super-admin accesses appointments within administrative scope including unverified triage; non-super admins and counselors on unverified are denied", async () => {
  const superAdmin = environment.authenticatedContext("super-admin", verified).firestore();
  const otherAdmin = environment.authenticatedContext("other-admin", verified).firestore();
  const counselor = environment.authenticatedContext("counselor", verified).firestore();

  // Super-admin allowed.
  await assertSucceeds(getDoc(doc(superAdmin, "appointments/appointment-unverified")));
  await assertSucceeds(getDoc(doc(superAdmin, "appointments/appointment-unverified/history/terminal")));
  await assertSucceeds(getDoc(doc(superAdmin, "appointments/appointment-unverified/clinical_notes/session")));
  await assertSucceeds(getDocs(collection(superAdmin, "appointments")));

  // Non-super admin denied.
  await assertFails(getDoc(doc(otherAdmin, "appointments/appointment-1")));
  await assertFails(getDoc(doc(otherAdmin, "appointments/appointment-1/history/terminal")));
  await assertFails(getDoc(doc(otherAdmin, "appointments/appointment-1/clinical_notes/session")));
  await assertFails(getDocs(collection(otherAdmin, "appointments")));

  // Unverified student's appointment denied to assigned-college counselor.
  await assertFails(getDoc(doc(counselor, "appointments/appointment-unverified")));
  await assertFails(getDoc(doc(counselor, "appointments/appointment-unverified/history/terminal")));
  await assertFails(getDoc(doc(counselor, "appointments/appointment-unverified/clinical_notes/session")));

  // Legacy verified-student appointment missing projection fields: readable via direct get
  // (live student profile), excluded from list until backfilled with scoping fields.
  await environment.withSecurityRulesDisabled(async (context) => {
    await setDoc(doc(context.firestore(), "appointments/appointment-legacy"), {
      userId: "student",
      status: "completed",
      concern: "Legacy record",
    });
  });
  await assertSucceeds(getDoc(doc(counselor, "appointments/appointment-legacy")));
  await assertFails(getDocs(query(collection(counselor, "appointments"), where("userId", "==", "student"))));
  await environment.withSecurityRulesDisabled(async (context) => {
    await setDoc(doc(context.firestore(), "appointments/appointment-legacy"), {
      collegeId: "cite",
      studentVerificationStatus: "verified",
    }, {merge: true});
  });
  const backfilledList = await assertSucceeds(getDocs(query(
    collection(counselor, "appointments"),
    where("studentVerificationStatus", "==", "verified"),
    where("collegeId", "in", ["cite"]),
  )));
  assert.ok(backfilledList.docs.some((d) => d.id === "appointment-legacy"));
});

test("direct appointment revision, schedule, and reservation mutations are denied", async () => {
  for (const uid of ["student", "other-student", "portal-staff", "counselor", "super-admin"]) {
    const firestore = environment.authenticatedContext(uid, verified).firestore();
    await assertFails(setDoc(doc(firestore, "appointments/appointment-1"), {scheduleRevision: 0, status: "confirmed", scheduledAt: 123}, {merge: true}));
    await assertFails(setDoc(doc(firestore, "appointment_slots/pacc_123"), {appointmentId: "appointment-1"}));
    await assertFails(setDoc(doc(firestore, "appointment_user_locks/student"), {appointmentId: "appointment-1"}));
  }
});

async function seedEmployeeAppointmentFixtures() {
  await environment.withSecurityRulesDisabled(async (context) => {
    const firestore = context.firestore();
    await Promise.all([
      setDoc(doc(firestore, "users/emp-nonteaching"), {
        accessRole: "appUser", populationRole: "nonTeaching", collegeId: "", verificationStatus: "verified",
      }),
      setDoc(doc(firestore, "users/emp-teaching-unscoped"), {
        accessRole: "appUser", populationRole: "teaching", verificationStatus: "verified",
      }),
      setDoc(doc(firestore, "users/emp-teaching-cite"), {
        accessRole: "appUser", populationRole: "teaching", collegeId: "cite", verificationStatus: "verified",
      }),
      setDoc(doc(firestore, "users/emp-nonteaching-unverified"), {
        accessRole: "appUser", populationRole: "nonTeaching", collegeId: "", verificationStatus: "needsReview",
      }),
      setDoc(doc(firestore, "users/student-no-college"), {
        accessRole: "appUser", populationRole: "student", collegeId: "", verificationStatus: "verified",
      }),
      setDoc(doc(firestore, "users/counselor-unassigned"), {
        accessRole: "counselor", staffAccountStatus: "approved", accountStatus: "active", assignedCollegeIds: [],
      }),
      setDoc(doc(firestore, "users/counselor-pending"), {
        accessRole: "counselor", staffAccountStatus: "pending", accountStatus: "active", assignedCollegeIds: ["cite"],
      }),
      setDoc(doc(firestore, "appointments/appt-emp-nonteaching"), {
        userId: "emp-nonteaching",
        collegeId: "",
        studentVerificationStatus: "verified",
        counselorScope: "employee",
        concern: "Non-teaching employee concern",
      }),
      setDoc(doc(firestore, "appointments/appt-emp-nonteaching/history/terminal"), {
        outcome: "Employee history",
      }),
      setDoc(doc(firestore, "appointments/appt-emp-nonteaching/clinical_notes/session"), {
        summary: "Employee clinical note",
      }),
      setDoc(doc(firestore, "appointments/appt-emp-teaching-unscoped"), {
        userId: "emp-teaching-unscoped",
        collegeId: "",
        studentVerificationStatus: "verified",
        counselorScope: "employee",
        concern: "Unscoped teaching concern",
      }),
      setDoc(doc(firestore, "appointments/appt-emp-teaching-unscoped/history/terminal"), {
        outcome: "Unscoped teaching history",
      }),
      setDoc(doc(firestore, "appointments/appt-emp-teaching-unscoped/clinical_notes/session"), {
        summary: "Unscoped teaching note",
      }),
      setDoc(doc(firestore, "appointments/appt-emp-teaching-cite"), {
        userId: "emp-teaching-cite",
        collegeId: "cite",
        studentVerificationStatus: "verified",
        counselorScope: "college",
        concern: "CITE teaching concern",
      }),
      setDoc(doc(firestore, "appointments/appt-emp-teaching-cite/history/terminal"), {
        outcome: "CITE teaching history",
      }),
      setDoc(doc(firestore, "appointments/appt-emp-teaching-cite/clinical_notes/session"), {
        summary: "CITE teaching note",
      }),
      setDoc(doc(firestore, "appointments/appt-emp-unverified"), {
        userId: "emp-nonteaching-unverified",
        collegeId: "",
        studentVerificationStatus: "needsReview",
        counselorScope: "college",
        concern: "Unverified employee concern",
      }),
      setDoc(doc(firestore, "appointments/appt-emp-unverified/history/terminal"), {
        outcome: "Unverified employee history",
      }),
      setDoc(doc(firestore, "appointments/appt-emp-unverified/clinical_notes/session"), {
        summary: "Unverified employee note",
      }),
      setDoc(doc(firestore, "appointments/appt-student-no-college"), {
        userId: "student-no-college",
        collegeId: "",
        studentVerificationStatus: "verified",
        counselorScope: "college",
        concern: "Student without college concern",
      }),
      setDoc(doc(firestore, "appointments/appt-student-no-college/history/terminal"), {
        outcome: "Student without college history",
      }),
      setDoc(doc(firestore, "appointments/appt-student-no-college/clinical_notes/session"), {
        summary: "Student without college note",
      }),
    ]);
  });
}

test("active assigned counselors can get, list, and read subcollections for verified unscoped employee appointments", async () => {
  await seedEmployeeAppointmentFixtures();
  const citeCounselor = environment.authenticatedContext("counselor", verified).firestore();
  const casCounselor = environment.authenticatedContext("other-counselor", verified).firestore();

  for (const counselorDb of [citeCounselor, casCounselor]) {
    for (const apptId of ["appt-emp-nonteaching", "appt-emp-teaching-unscoped"]) {
      await assertSucceeds(getDoc(doc(counselorDb, `appointments/${apptId}`)));
      await assertSucceeds(getDoc(doc(counselorDb, `appointments/${apptId}/history/terminal`)));
      await assertSucceeds(getDoc(doc(counselorDb, `appointments/${apptId}/clinical_notes/session`)));
    }
    const employeeList = await assertSucceeds(getDocs(query(
      collection(counselorDb, "appointments"),
      where("studentVerificationStatus", "==", "verified"),
      where("counselorScope", "==", "employee"),
    )));
    const ids = employeeList.docs.map((d) => d.id);
    assert.ok(ids.includes("appt-emp-nonteaching"));
    assert.ok(ids.includes("appt-emp-teaching-unscoped"));
    assert.ok(!ids.includes("appt-emp-teaching-cite"));
    assert.ok(!ids.includes("appointment-1"));
    assert.ok(!ids.includes("appt-student-no-college"));

    // Query omitting studentVerificationStatus == 'verified' must fail.
    await assertFails(getDocs(query(
      collection(counselorDb, "appointments"),
      where("counselorScope", "==", "employee"),
    )));
  }

  // Employee owner reads own appointment and history, never clinical notes.
  const empDb = environment.authenticatedContext("emp-nonteaching").firestore();
  await assertSucceeds(getDoc(doc(empDb, "appointments/appt-emp-nonteaching")));
  await assertSucceeds(getDoc(doc(empDb, "appointments/appt-emp-nonteaching/history/terminal")));
  await assertFails(getDoc(doc(empDb, "appointments/appt-emp-nonteaching/clinical_notes/session")));
});

test("unassigned, suspended, pending, unverified counselors, portalStaff, and non-super admins are denied employee appointments", async () => {
  await seedEmployeeAppointmentFixtures();
  const deniedActors = [
    environment.authenticatedContext("counselor-unassigned", verified).firestore(),
    environment.authenticatedContext("counselor-suspended", verified).firestore(),
    environment.authenticatedContext("counselor-legacy-suspended", verified).firestore(),
    environment.authenticatedContext("counselor-pending", verified).firestore(),
    environment.authenticatedContext("counselor", {email_verified: false}).firestore(),
    environment.authenticatedContext("portal-staff", verified).firestore(),
    environment.authenticatedContext("other-admin", verified).firestore(),
  ];

  for (const actorDb of deniedActors) {
    await assertFails(getDoc(doc(actorDb, "appointments/appt-emp-nonteaching")));
    await assertFails(getDoc(doc(actorDb, "appointments/appt-emp-nonteaching/history/terminal")));
    await assertFails(getDoc(doc(actorDb, "appointments/appt-emp-nonteaching/clinical_notes/session")));
    await assertFails(getDocs(query(
      collection(actorDb, "appointments"),
      where("studentVerificationStatus", "==", "verified"),
      where("counselorScope", "==", "employee"),
    )));
  }
});

test("college-assigned teaching appointments, unverified employees, and student appointments remain strictly college-scoped", async () => {
  await seedEmployeeAppointmentFixtures();
  const citeCounselor = environment.authenticatedContext("counselor", verified).firestore();
  const casCounselor = environment.authenticatedContext("other-counselor", verified).firestore();

  // College-assigned teaching appointment (cite): readable by cite counselor only, never cas counselor.
  await assertSucceeds(getDoc(doc(citeCounselor, "appointments/appt-emp-teaching-cite")));
  await assertSucceeds(getDoc(doc(citeCounselor, "appointments/appt-emp-teaching-cite/history/terminal")));
  await assertSucceeds(getDoc(doc(citeCounselor, "appointments/appt-emp-teaching-cite/clinical_notes/session")));
  await assertFails(getDoc(doc(casCounselor, "appointments/appt-emp-teaching-cite")));
  await assertFails(getDoc(doc(casCounselor, "appointments/appt-emp-teaching-cite/history/terminal")));
  await assertFails(getDoc(doc(casCounselor, "appointments/appt-emp-teaching-cite/clinical_notes/session")));

  // Unverified employee and unscoped student appointments are denied to counselors.
  for (const apptId of ["appt-emp-unverified", "appt-student-no-college"]) {
    await assertFails(getDoc(doc(citeCounselor, `appointments/${apptId}`)));
    await assertFails(getDoc(doc(citeCounselor, `appointments/${apptId}/history/terminal`)));
    await assertFails(getDoc(doc(citeCounselor, `appointments/${apptId}/clinical_notes/session`)));
  }

  // Live profile change: once an unscoped employee gets collegeId: 'cas', cite counselor loses get/subcollection access immediately.
  await environment.withSecurityRulesDisabled(async (context) => {
    await setDoc(doc(context.firestore(), "users/emp-nonteaching"), {
      accessRole: "appUser", populationRole: "teaching", collegeId: "cas", verificationStatus: "verified",
    });
  });
  await assertFails(getDoc(doc(citeCounselor, "appointments/appt-emp-nonteaching")));
  await assertFails(getDoc(doc(citeCounselor, "appointments/appt-emp-nonteaching/history/terminal")));
  await assertFails(getDoc(doc(citeCounselor, "appointments/appt-emp-nonteaching/clinical_notes/session")));
  await assertSucceeds(getDoc(doc(casCounselor, "appointments/appt-emp-nonteaching")));

  // Losing all college assignments immediately revokes counselor access to employee appointments.
  await environment.withSecurityRulesDisabled(async (context) => {
    await setDoc(doc(context.firestore(), "users/counselor"), {
      accessRole: "counselor", staffAccountStatus: "approved", accountStatus: "active", assignedCollegeIds: [],
    });
  });
  await assertFails(getDoc(doc(citeCounselor, "appointments/appt-emp-teaching-unscoped")));
  await assertFails(getDoc(doc(citeCounselor, "appointments/appt-emp-teaching-unscoped/history/terminal")));
  await assertFails(getDoc(doc(citeCounselor, "appointments/appt-emp-teaching-unscoped/clinical_notes/session")));
  await assertFails(getDocs(query(
    collection(citeCounselor, "appointments"),
    where("studentVerificationStatus", "==", "verified"),
    where("counselorScope", "==", "employee"),
  )));
});
