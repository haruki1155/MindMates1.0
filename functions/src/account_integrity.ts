import {randomUUID} from "node:crypto";
import {assertNotFirstLogin} from "./access";
import {getApps, initializeApp} from "firebase-admin/app";
import {getAuth} from "firebase-admin/auth";
import {FieldValue, Timestamp, getFirestore} from "firebase-admin/firestore";
import {CallableRequest, HttpsError, onCall} from "firebase-functions/v2/https";

import {canonicalLoginId} from "./account_recovery";
import {readRecoveryRecords, releaseRecoveryRecords} from "./student_recovery_contacts";
import {
  applyStudentAppointmentsCollegeScopeInTransaction,
  readStudentAppointmentsForScopeSyncInTransaction,
} from "./appointment_approval_service";

if (!getApps().length) initializeApp();

const db = getFirestore();
const POPULATION_ROLES = ["student", "teaching", "nonTeaching"] as const;
type PopulationRole = typeof POPULATION_ROLES[number];
const GENDERS = ["Male", "Female", "Non-binary", "Prefer not to say"] as const;
// Source allowlist contains every ID in these five year blocks, 0001-9999.
const STUDENT_ID_PATTERN = /^(2022|2023|2024|2025|2026)[0-9]{4}$/;
// University Employee No. format: 3 ASCII letters followed by 4 digits (e.g. JOT1234).
const EMPLOYEE_NO_PATTERN = /^[A-Z]{3}[0-9]{4}$/;
const NON_TEACHING_DEPARTMENT = "non-teaching";

function safeErrorCode(error: unknown): string {
  if (error instanceof HttpsError) return error.code;
  if (error instanceof Error) return error.name || "unknown";
  return "unknown";
}

function requireUid(request: {auth?: {uid?: string}}): string {
  assertNotFirstLogin(request);
  const uid = request.auth?.uid?.trim();
  if (!uid) throw new HttpsError("unauthenticated", "Sign in is required.");
  return uid;
}

function objectData(value: unknown): Record<string, unknown> {
  if (!value || typeof value !== "object" || Array.isArray(value)) {
    throw new HttpsError("invalid-argument", "A valid profile is required.");
  }
  return value as Record<string, unknown>;
}

function requiredText(data: Record<string, unknown>, key: string, label: string, max = 120): string {
  const value = typeof data[key] === "string" ? data[key].trim() : "";
  if (!value || value.length > max) {
    throw new HttpsError("invalid-argument", `${label} is required and must be at most ${max} characters.`);
  }
  return value;
}

function optionalText(data: Record<string, unknown>, key: string, max = 120): string {
  const value = typeof data[key] === "string" ? data[key].trim() : "";
  if (value.length > max) throw new HttpsError("invalid-argument", `${key} is too long.`);
  return value;
}

function populationRole(value: unknown): PopulationRole {
  if (!POPULATION_ROLES.includes(value as PopulationRole)) {
    throw new HttpsError("invalid-argument", "Choose a valid population role.");
  }
  return value as PopulationRole;
}

export function canonicalEmployeeNo(value: string): string {
  const employeeNo = value.trim().toUpperCase();
  if (!EMPLOYEE_NO_PATTERN.test(employeeNo)) {
    throw new HttpsError(
      "invalid-argument",
      "Enter a valid 7-character Employee No. (3 letters and 4 numbers, e.g. JOT1234).",
    );
  }
  return employeeNo;
}

function legacyEmployeeReservationKey(value: string): string {
  const employeeId = value.trim().toUpperCase().replace(/[^A-Z0-9]/g, "");
  if (employeeId.length < 3) {
    throw new HttpsError("invalid-argument", "Enter a valid Employee No.");
  }
  return employeeId;
}

export function assertValidEmployeeAuthEmail(email: string | undefined): string {
  const normalized = String(email ?? "").trim().toLowerCase();
  if (
    !normalized ||
    normalized.length > 254 ||
    !/^[^@\s]+@[^@\s]+\.[^@\s]+$/.test(normalized) ||
    normalized.endsWith("@mindmate.local") ||
    normalized.endsWith("@students.mindmate.local")
  ) {
    throw new HttpsError(
      "failed-precondition",
      "A valid email address is required for employee registration.",
    );
  }
  return normalized;
}

export const STUDENT_SELF_PROVISIONING_BLOCKED =
  "Students activate accounts through the roster. Tap 'Activate student account'.";

/** Students may no longer self-register; they activate through the roster instead. */
export function assertSelfProvisioningAllowed(role: string): void {
  if (role === "student") throw new HttpsError("failed-precondition", STUDENT_SELF_PROVISIONING_BLOCKED);
}

export function canonicalStudentId(value: string): string {
  const id = value.trim().toUpperCase();
  if (!STUDENT_ID_PATTERN.test(id)) {
    throw new HttpsError("invalid-argument", "Enter a valid student ID from the approved list.");
  }
  return id;
}

export function validatedProfileInput(raw: unknown): Record<string, string> {
  const data = objectData(raw);
  const role = populationRole(data.populationRole);
  const firstName = requiredText(data, "firstName", "First name", 80);
  const lastName = requiredText(data, "lastName", "Last name", 80);
  const middleName = optionalText(data, "middleName", 80);
  const department = optionalText(data, "department");
  const course = optionalText(data, "course");
  const yearLevel = optionalText(data, "yearLevel", 40);
  const sector = optionalText(data, "sector");
  const position = optionalText(data, "position");
  const employeeId = optionalText(data, "employeeId", 40);
  const gender = requiredText(data, "gender", "Sex / gender", 40);
  if (!GENDERS.includes(gender as typeof GENDERS[number])) {
    throw new HttpsError("invalid-argument", "Choose a valid sex / gender option.");
  }
  const dateOfBirthText = requiredText(data, "dateOfBirth", "Date of birth", 40);
  const dateOfBirth = new Date(dateOfBirthText);
  const today = new Date();
  if (Number.isNaN(dateOfBirth.getTime()) || dateOfBirth > today || dateOfBirth.getUTCFullYear() < today.getUTCFullYear() - 120) {
    throw new HttpsError("invalid-argument", "Choose a valid date of birth.");
  }

  if (role === "student" && (!department || !course || !yearLevel)) {
    throw new HttpsError("invalid-argument", "Students must provide college, course, and year level.");
  }
  let normalizedEmployeeId = employeeId;
  let normalizedDepartment = department;
  let normalizedSector = sector;
  if (role === "teaching") {
    normalizedEmployeeId = canonicalEmployeeNo(employeeId);
    if (!normalizedDepartment || normalizedDepartment.toLowerCase() === NON_TEACHING_DEPARTMENT || !position) {
      throw new HttpsError(
        "invalid-argument",
        "Teaching employees must provide a valid Employee No., college or department, and position.",
      );
    }
  }
  if (role === "nonTeaching") {
    normalizedEmployeeId = canonicalEmployeeNo(employeeId);
    if ((!normalizedDepartment && !normalizedSector) || !position) {
      throw new HttpsError(
        "invalid-argument",
        "Non-Teaching employees must provide a valid Employee No., department, and position.",
      );
    }
    if (!normalizedSector && normalizedDepartment) {
      normalizedSector = normalizedDepartment;
    }
    if (!normalizedDepartment && normalizedSector) {
      normalizedDepartment = "Non-Teaching";
    }
  }
  return {
    firstName,
    middleName,
    lastName,
    populationRole: role,
    department: normalizedDepartment,
    course,
    yearLevel,
    sector: normalizedSector,
    position,
    employeeId: normalizedEmployeeId,
    gender,
    dateOfBirth: dateOfBirth.toISOString(),
  };
}

function legacyRole(role: PopulationRole): string {
  return role === "teaching" ? "faculty" : role === "nonTeaching" ? "staff" : "student";
}

function profileIsReady(profile: FirebaseFirestore.DocumentData): boolean {
  const role = profile.populationRole as PopulationRole;
  const present = (value: unknown) => typeof value === "string" && value.trim().length > 0;
  if (!present(profile.firstName) || !present(profile.lastName) || !present(profile.gender) || !POPULATION_ROLES.includes(role)) return false;
  if (role === "student") return present(profile.schoolId) && present(profile.department) && present(profile.course) && present(profile.yearLevel) && profile.dateOfBirth instanceof Timestamp;
  if (role === "teaching") return present(profile.employeeId) && present(profile.department) && present(profile.position);
  return present(profile.employeeId) && (present(profile.department) || present(profile.sector)) && present(profile.position);
}

const CANCELLATION_REASON = "wrong_email_registration_cancellation";

function cancellationError(message: string): HttpsError {
  return new HttpsError("failed-precondition", message);
}

function pendingStandardRegistration(profile: FirebaseFirestore.DocumentData): boolean {
  return profile.accessRole === "appUser" &&
    profile.staffAccountStatus == null &&
    profile.profileSetupCompleted === false &&
    profile.quickAssessmentCompleted === false &&
    (profile.populationRole === "student" ||
      profile.populationRole === "teaching" ||
      profile.populationRole === "nonTeaching");
}

function pendingStaffRegistration(profile: FirebaseFirestore.DocumentData): boolean {
  return profile.accessRole === "appUser" &&
    profile.staffAccountStatus === "pending" &&
    profile.registrationStatus === "email_verification_required" &&
    profile.populationRole === "nonTeaching";
}

export function cancellationRegistrationType(
  profile: FirebaseFirestore.DocumentData,
): "standard" | "staff" | null {
  if (pendingStandardRegistration(profile)) return "standard";
  if (pendingStaffRegistration(profile)) return "staff";
  return null;
}

export function isCancellationRetryMarker(
  marker: FirebaseFirestore.DocumentData | undefined,
  uid: string,
): boolean {
  return marker?.uid === uid && marker?.reason === CANCELLATION_REASON;
}

async function cancelPendingRegistrationHandler(request: CallableRequest) {
  const uid = requireUid(request);
  const auth = getAuth();
  let authUser;
  try {
    authUser = await auth.getUser(uid);
  } catch (error) {
    console.warn("pending_registration_cancel_auth_lookup_failed", {uid, code: safeErrorCode(error)});
    throw cancellationError("This pending registration can no longer be cancelled automatically.");
  }
  if (authUser.disabled || authUser.emailVerified) {
    throw cancellationError("Only unfinished, unverified registrations can be cancelled.");
  }

  const profileRef = db.collection("users").doc(uid);
  const markerRef = db.collection("pending_registration_cancellations").doc(uid);
  const profile = await profileRef.get();
  const marker = await markerRef.get();

  if (profile.exists) {
    const profileData = profile.data() ?? {};
    const registrationType = cancellationRegistrationType(profileData);
    if (registrationType == null) {
      throw cancellationError("This account has progressed and cannot be cancelled automatically.");
    }

    // Roster activations reserve by the roster key (canonicalLoginId), not the legacy signup allowlist.
    const rosterActivated = registrationType === "standard" && profileData.populationRole === "student" &&
      profileData.verifiedBy === "roster-activation";
    // Legacy students linked by a roster import also reserve by the roster key.
    const rosterLinkedLegacy = registrationType === "standard" && profileData.populationRole === "student" &&
      !rosterActivated && profileData.rosterLinked === true;
    const rosterKeyed = rosterActivated || rosterLinkedLegacy;
    const rosterKey = rosterKeyed ? canonicalLoginId(String(profileData.schoolId ?? "")) : "";
    const rosterRef = rosterKeyed ? db.collection("student_roster").doc(rosterKey) : null;
    const reservationRef = registrationType === "staff" ||
      profileData.populationRole === "teaching" ||
      profileData.populationRole === "nonTeaching"
      ? db.collection("employee_id_reservations").doc(legacyEmployeeReservationKey(String(profileData.employeeId ?? "")))
      : db.collection("student_id_reservations").doc(rosterKeyed
        ? rosterKey
        : canonicalStudentId(String(profileData.schoolId ?? "")));
    const accessRequestId = registrationType === "staff" ? String(profileData.accessRequestId ?? "").trim() : "";
    if (registrationType === "staff" && !accessRequestId) {
      throw cancellationError("This access request is incomplete and cannot be cancelled automatically.");
    }
    const requestRef = accessRequestId ? db.collection("staffAccessRequests").doc(accessRequestId) : null;

    await db.runTransaction(async (transaction) => {
      const currentProfile = await transaction.get(profileRef);
      if (!currentProfile.exists) {
        throw cancellationError("Registration state changed. Please try again.");
      }
      const currentData = currentProfile.data() ?? {};
      if (cancellationRegistrationType(currentData) !== registrationType) {
        throw cancellationError("This account has progressed and cannot be cancelled automatically.");
      }
      const reservation = await transaction.get(reservationRef);
      if (!reservation.exists || reservation.data()?.userId !== uid) {
        throw cancellationError("Registration ownership could not be verified.");
      }
      const roster = rosterRef ? await transaction.get(rosterRef) : null;
      // Student ID accounts hold server-only recovery records; release them so the address can be reused.
      const recoveryRecords = await readRecoveryRecords(transaction, uid);
      if (requestRef) {
        const accessRequest = await transaction.get(requestRef);
        if (!accessRequest.exists || accessRequest.data()?.applicantUserId !== uid) {
          throw cancellationError("Access-request ownership could not be verified.");
        }
        transaction.delete(requestRef);
      }
      if (rosterLinkedLegacy && rosterRef && roster?.exists && roster.data()?.userId === uid) {
        // No slip was ever issued for a linked legacy account; an admin reissues a code.
        transaction.update(rosterRef, {
          activated: false, userId: null, activationCode: null, updatedAt: FieldValue.serverTimestamp(),
        });
      } else if (rosterRef && roster?.exists && roster.data()?.userId === uid) {
        // Give the slip back so the student can activate again with the same code.
        const consumed = roster.data()?.consumedActivationCode;
        transaction.update(rosterRef, {
          activated: false, userId: null, consumedActivationCode: null,
          activationCode: consumed && typeof consumed.hash === "string"
            ? {hash: consumed.hash, salt: consumed.salt, issuedAt: consumed.issuedAt ?? null, expiresAt: consumed.expiresAt ?? null}
            : null,
          updatedAt: FieldValue.serverTimestamp(),
        });
      }
      transaction.delete(reservationRef);
      transaction.delete(profileRef);
      releaseRecoveryRecords(transaction, uid, recoveryRecords);
      transaction.set(markerRef, {
        uid,
        reason: CANCELLATION_REASON,
        registrationType,
        createdAt: FieldValue.serverTimestamp(),
      });
    });
  } else {
    // A missing profile can also be an interrupted signup. Only a marker that
    // this callable created authorizes the remaining Auth deletion step.
    if (!marker.exists || !isCancellationRetryMarker(marker.data(), uid)) {
      throw cancellationError("This incomplete signup must be recovered instead of cancelled. Please sign in and retry profile setup.");
    }
  }

  try {
    await auth.deleteUser(uid);
  } catch (error) {
    console.error("pending_registration_cancel_auth_delete_failed", {uid, code: safeErrorCode(error)});
    throw new HttpsError("unavailable", "Pending registration cleanup is incomplete. Please try again.");
  }
  try {
    await markerRef.delete();
  } catch (error) {
    console.warn("pending_registration_cancel_marker_delete_failed", {uid, code: safeErrorCode(error)});
  }
  return {ok: true};
}

export const cancelPendingRegistration = onCall(
  {enforceAppCheck: true},
  cancelPendingRegistrationHandler,
);
export const cancelPendingRegistrationDev = onCall(
  {enforceAppCheck: false},
  cancelPendingRegistrationHandler,
);

/** Default activity/assessment fields every newly created app-user profile starts with. */
export function defaultActivityFields(): Record<string, unknown> {
  return {
    dayStreak: 0, longestStreak: 0,
    lastActivityDateKey: "", activeDateKeys: [], avatarAssetName: "",
    quickAssessmentCompleted: false, quickAssessmentCompletedAt: null,
    profileSetupCompleted: false,
    lastActiveAt: FieldValue.serverTimestamp(), createdAt: FieldValue.serverTimestamp(),
    updatedAt: FieldValue.serverTimestamp(),
  };
}


function collegeDocumentId(name: string): string {
  return `college-${name.toLowerCase()
    .replace(/[^a-z0-9]+/g, "-")
    .replace(/^-|-$/g, "")}`;
}

const COLLEGE_ALIASES: Record<string, string> = {
  "college of criminology": "College of Criminal Justice Education",
  "college of information and technology education / college of computer studies":
    "College of Information and Technology Education",
};

async function findUniqueActiveCollegeId(department: string): Promise<string | null> {
  const registeredName = department.trim();
  if (!registeredName) return null;

  const officialName =
    COLLEGE_ALIASES[registeredName.toLowerCase()] ?? registeredName;

  // Resolve against the existing admin-managed academic directory.
  const snapshot = await db.collection("colleges")
    .where("normalizedName", "==", officialName.toLowerCase())
    .limit(3)
    .get();

  const matches = snapshot.docs.filter((doc) => {
    const data = doc.data();
    return data.name === officialName && data.active === true;
  });

  return matches.length === 1 ? matches[0].id : null;
}

async function resolveRegisteredCollege(
  department: string,
): Promise<string> {
  if (!department.trim()) {
    throw new HttpsError(
      "failed-precondition",
      "Your registered college is missing.",
    );
  }

  const collegeId = await findUniqueActiveCollegeId(department);
  if (!collegeId) {
    throw new HttpsError(
      "failed-precondition",
      "Your registered college is not uniquely configured in the active academic directory. Contact the administrator.",
    );
  }

  return collegeId;
}

export const repairMyStudentCollege = onCall(
  {enforceAppCheck: true},
  async (request) => {
    const uid = requireUid(request);
    const ref = db.collection("users").doc(uid);
    const profile = await ref.get();

    if (!profile.exists) {
      throw new HttpsError("not-found", "Student profile not found.");
    }

    const data = profile.data() ?? {};
    if (data.populationRole !== "student" ||
        data.verificationStatus !== "verified") {
      throw new HttpsError(
        "permission-denied",
        "Only verified student profiles can use this repair.",
      );
    }

    const collegeId = await resolveRegisteredCollege(
      String(data.department ?? ""),
    );

    await db.runTransaction(async (transaction) => {
      const [current, apptsSnap] = await Promise.all([
        transaction.get(ref),
        readStudentAppointmentsForScopeSyncInTransaction(transaction, uid),
      ]);
      const currentData = current.data() ?? {};

      if (!current.exists ||
          currentData.populationRole !== "student" ||
          currentData.verificationStatus !== "verified" ||
          currentData.department !== data.department) {
        throw new HttpsError(
          "failed-precondition",
          "Student profile changed. Please try again.",
        );
      }

      const existing = String(currentData.collegeId ?? "").trim();
      if (existing && existing !== collegeId) {
        throw new HttpsError(
          "failed-precondition",
          "An administrator must review the existing college assignment.",
        );
      }

      await applyStudentAppointmentsCollegeScopeInTransaction(transaction, apptsSnap, collegeId, "verified", {reservedWrites: 1});
      if (!existing) {
        transaction.update(ref, {
          collegeId,
          updatedAt: FieldValue.serverTimestamp(),
        });
      }
    });

    return {ok: true};
  },
);

export const repairMyStudentCollegeDev = onCall(
  {enforceAppCheck: false},
  async (request) => {
    const uid = requireUid(request);
    const ref = db.collection("users").doc(uid);
    const profile = await ref.get();
    const data = profile.data() ?? {};

    if (!profile.exists ||
        data.populationRole !== "student" ||
        data.verificationStatus !== "verified") {
      throw new HttpsError(
        "permission-denied",
        "A verified student profile is required.",
      );
    }

    const collegeId = await resolveRegisteredCollege(
      String(data.department ?? ""),
    );

    await db.runTransaction(async (transaction) => {
      const [current, apptsSnap] = await Promise.all([
        transaction.get(ref),
        readStudentAppointmentsForScopeSyncInTransaction(transaction, uid),
      ]);
      const currentData = current.data() ?? {};
      if (!current.exists ||
          currentData.populationRole !== "student" ||
          currentData.verificationStatus !== "verified" ||
          currentData.department !== data.department) {
        throw new HttpsError(
          "failed-precondition",
          "Student profile changed.",
        );
      }

      const existing = String(currentData.collegeId ?? "").trim();
      if (existing && existing !== collegeId) {
        throw new HttpsError(
          "failed-precondition",
          "Administrator review is required.",
        );
      }

      await applyStudentAppointmentsCollegeScopeInTransaction(transaction, apptsSnap, collegeId, "verified", {reservedWrites: 1});
      if (!existing) {
        transaction.update(ref, {
          collegeId,
          updatedAt: FieldValue.serverTimestamp(),
        });
      }
    });

    return {ok: true};
  },
);

async function provisionAppUserProfileHandler(request: CallableRequest) {
  const correlationId = randomUUID();
  const uid = requireUid(request);
  try {
    const authUser = await getAuth().getUser(uid);
    const input = validatedProfileInput(request.data);
    assertSelfProvisioningAllowed(input.populationRole);
    const email = assertValidEmployeeAuthEmail(authUser.email);
    const employeeNo = canonicalEmployeeNo(input.employeeId);
    const collegeId = input.populationRole === "teaching"
      ? (await findUniqueActiveCollegeId(input.department)) ?? ""
      : "";
    const profileRef = db.collection("users").doc(uid);
    const reservationRef = db.collection("employee_id_reservations").doc(employeeNo);

    let created = false;
    await db.runTransaction(async (transaction) => {
      const existing = await transaction.get(profileRef);
      if (existing.exists) {
        const existingRole = existing.data()?.populationRole ?? existing.data()?.declaredRole;
        if (existingRole && existingRole !== input.populationRole) {
          throw new HttpsError("already-exists", "An account profile already exists with a different role.");
        }
        return;
      }
      const reservation = await transaction.get(reservationRef);
      if (reservation.exists && reservation.data()?.userId !== uid) {
        throw new HttpsError(
          "already-exists",
          "That Employee No. is already registered.",
        );
      }
      if (!reservation.exists) {
        transaction.create(reservationRef, {
          userId: uid,
          employeeId: employeeNo,
          createdAt: FieldValue.serverTimestamp(),
        });
      }
      created = true;
      transaction.create(profileRef, {
        id: uid,
        email,
        emailVerified: authUser.emailVerified === true,
        schoolId: "",
        collegeId,
        ...input,
        employeeId: employeeNo,
        dateOfBirth: Timestamp.fromDate(new Date(input.dateOfBirth)),
        name: [input.firstName, input.middleName, input.lastName].filter(Boolean).join(" "),
        role: legacyRole(input.populationRole as PopulationRole),
        declaredRole: input.populationRole,
        accessRole: "appUser",
        verificationStatus: "verified",
        profileVersion: 3,
        verifiedAt: FieldValue.serverTimestamp(),
        verifiedBy: "automatic-registration",
        ...defaultActivityFields(),
      });
    });
    console.info("profile_provisioned", {correlationId, created});
    return {ok: true, created, profileReady: true, correlationId};
  } catch (error) {
    console.error("profile_provision_failed", {correlationId, code: safeErrorCode(error)});
    if (error instanceof HttpsError) throw error;
    throw new HttpsError("internal", "Profile setup could not be completed.", {correlationId});
  }
}

export const provisionAppUserProfile = onCall({enforceAppCheck: true}, provisionAppUserProfileHandler);
export const provisionAppUserProfileDev = onCall({enforceAppCheck: false}, provisionAppUserProfileHandler);

function isVerifiedQuick(data: FirebaseFirestore.DocumentData | undefined, uid: string): boolean {
  return data?.userId === uid && data?.type === "quick" &&
    data?.calculationAuthority === "server" && data?.verificationStatus === "verified";
}

async function getAssessmentStatusHandler(request: CallableRequest) {
  const correlationId = randomUUID();
  const uid = requireUid(request);
  try {
    const profileRef = db.collection("users").doc(uid);
    const deterministicRef = db.collection("assessments").doc(`quick_${uid}`);
    const [profile, deterministic] = await Promise.all([profileRef.get(), deterministicRef.get()]);
    if (!profile.exists) {
      throw new HttpsError("failed-precondition", "Your account profile needs to be recovered.", {reason: "profile-missing", correlationId});
    }

    let assessment = isVerifiedQuick(deterministic.data(), uid) ? deterministic : null;
    if (!assessment) {
      const legacy = await db.collection("assessments")
        .where("userId", "==", uid).where("type", "==", "quick").limit(10).get();
      assessment = legacy.docs.find((doc) => isVerifiedQuick(doc.data(), uid)) ?? null;
    }
    const completed = assessment !== null;
    const completedAt = assessment?.data()?.submittedAt ?? assessment?.data()?.createdAt ?? null;
    await db.runTransaction(async (transaction) => {
      const currentProfile = await transaction.get(profileRef);
      if (!currentProfile.exists) throw new HttpsError("failed-precondition", "Your account profile needs to be recovered.");
      transaction.update(profileRef, {
        quickAssessmentCompleted: completed,
        quickAssessmentCompletedAt: completed ? completedAt ?? FieldValue.serverTimestamp() : null,
        assessmentStatusCheckedAt: FieldValue.serverTimestamp(),
        updatedAt: FieldValue.serverTimestamp(),
      });
    });
    const data = assessment?.data() ?? {};
    return {completed, profileReady: profileIsReady(profile.data() ?? {}),
      assessmentId: assessment?.id ?? null,
      algorithmVersion: completed ? String(data.algorithmVersion ?? "legacy") : null,
      questionSetVersion: completed ? String(data.questionSetVersion ?? "legacy") : null,
      completedAt: completedAt instanceof Timestamp ? completedAt.toDate().toISOString() : null,
      correlationId};
  } catch (error) {
    console.error("assessment_status_failed", {correlationId, code: safeErrorCode(error)});
    if (error instanceof HttpsError) throw error;
    throw new HttpsError("unavailable", "Assessment status is temporarily unavailable.", {correlationId});
  }
}

export const getAssessmentStatus = onCall({enforceAppCheck: true}, getAssessmentStatusHandler);
export const getAssessmentStatusDev = onCall({enforceAppCheck: false}, getAssessmentStatusHandler);
