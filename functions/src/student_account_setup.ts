import {getApps, initializeApp} from "firebase-admin/app";
import {getAuth} from "firebase-admin/auth";
import {FieldValue, Timestamp, getFirestore} from "firebase-admin/firestore";
import {HttpsError, onCall} from "firebase-functions/v2/https";

import {requireAdmin} from "./access";
import {AUDIT_CATEGORIES, writeAudit} from "./audit";
import {
  assertDevEndpointAllowed, callerIp, consumeWindow, currentProjectId,
} from "./student_account_recovery";
import {
  authEmailTaken, clearAttempts, createAliasUser, reserveAttempt,
} from "./student_activation";
import {studentAuthAliasEmail, isStudentAuthAlias} from "./student_auth_alias";
import {
  NormalizedIdentity, claimIdentityMatches, isAllowedPersonalEmail, readSetupPassword, readStudentClaimInput,
  storedIdentityMatches,
} from "./student_claim_domain";
import {rosterStudentProfile} from "./student_profile";
import {
  CLAIM_PENDING, RECOVERY_CONTACTS, RECOVERY_EMAILS, maskEmail, normalizeRecoveryContactEmail, readRecoveryRecords,
  recoveryEmailHash, releaseRecoveryRecords,
} from "./student_recovery_contacts";

if (!getApps().length) initializeApp();

/**
 * No-code student account setup. A student is found in the imported roster by Student Number + full name + date of
 * birth (knowledge, not secrets) and chooses a password. The verification code is emailed to the address PACC holds
 * for that student (student_account_recovery.ts); entering it proves the person is the student, and the record is
 * then claimed automatically. A record with no email on file falls back to an address the student supplies, and that
 * setup waits for a PACC administrator. Until the claim, nothing about the roster, the Student ID reservation or a
 * profile changes.
 */
const db = () => getFirestore();
const PENDING_WINDOW_MS = 15 * 60 * 1000;
const START_IP_LIMIT = 20;
const CLAIM_METHOD = "self-roster-match";
const APPROVAL_WINDOW_MS = 14 * 24 * 60 * 60 * 1000;
const AWAITING = "awaiting-approval";
const GENERIC = "We couldn't verify these details. Check them and try again.";

export type SetupDeps = {now: () => number};
export const defaultSetupDeps: SetupDeps = {now: () => Date.now()};
type Req = {auth?: {uid: string} | null; data?: unknown; rawRequest?: {ip?: string; socket?: {remoteAddress?: string}}};

const unavailableClaim = () => new HttpsError("failed-precondition", "This claim is no longer available.");
const mismatch = () => new HttpsError("not-found", GENERIC);
const emailUnusable = () => new HttpsError("already-exists", "That email address can't be used. Try a different one.");
const inProgress = () => new HttpsError("resource-exhausted", "Setup for this record is already in progress. Wait a few minutes and try again.");
const unavailableRecord = () => new HttpsError("already-exists", "This Student ID can't be set up right now. Contact the PACC office.");

function requireUid(request: Req): string {
  const uid = request.auth?.uid;
  if (!uid) throw new HttpsError("unauthenticated", "Sign in is required.");
  return uid;
}

function eligible(row: FirebaseFirestore.DocumentData | undefined): row is FirebaseFirestore.DocumentData {
  return !!row && row.status === "active" && row.activated !== true;
}

// ------------------------------------------------------------------ start

export async function startAccountSetup(request: Req, deps: SetupDeps = defaultSetupDeps) {
  const raw = request.data;
  const input = readStudentClaimInput(raw);
  const fields = raw as Record<string, unknown>;
  const password = readSetupPassword(fields.password);
  const now = deps.now();

  await consumeWindow("setup_ip", callerIp(request), START_IP_LIMIT, now);
  // Every attempt is counted against the Student ID before any identity check; five failures lock it for a while.
  if (!(await reserveAttempt(input.studentKey))) throw mismatch();
  const rosterRef = db().collection("student_roster").doc(input.studentKey);
  const row = (await rosterRef.get()).data();
  if (!eligible(row) || !claimIdentityMatches(input, row)) throw mismatch();
  await clearAttempts(input.studentKey);

  // The verification code goes to the email PACC holds for this student, never to an address the requester typed:
  // that is what proves the person completing setup is the student on the record. Only a record with no email on file
  // uses the address the student supplies, and that setup is then approved by a PACC administrator instead.
  const onFile = rosterEmail(row);
  let email = onFile;
  if (!email) {
    email = normalizeRecoveryContactEmail(fields.email);
    if (fields.email === undefined || fields.email === null || fields.email === "") {
      throw new HttpsError("failed-precondition", "Enter your personal email address.", {reason: "email-required"});
    }
    if (!email || !isAllowedPersonalEmail(email)) {
      throw new HttpsError("invalid-argument", "Enter a valid personal email address.");
    }
  }
  if (await authEmailTaken(email)) throw emailUnusable();

  const alias = studentAuthAliasEmail(input.studentKey);
  const uid = await createSetupUser(alias, password, row, input.studentKey, now);
  const identity: NormalizedIdentity = {
    firstName: input.firstName, middleName: input.middleName, lastName: input.lastName, dateOfBirthKey: input.dateOfBirthKey,
  };
  const emailHash = recoveryEmailHash(email);
  try {
    await db().runTransaction(async (transaction) => {
      const [live, emailReservation, existingPending] = await Promise.all([
        transaction.get(rosterRef),
        transaction.get(db().collection(RECOVERY_EMAILS).doc(emailHash)),
        transaction.get(db().collection(CLAIM_PENDING).where("studentKey", "==", input.studentKey).limit(1)),
      ]);
      if (!eligible(live.data()) || !claimIdentityMatches(input, live.data()!)) throw mismatch();
      if (emailReservation.exists && emailReservation.data()?.uid !== uid) throw emailUnusable();
      const activeConflict = existingPending.docs.find((doc) => {
        if (doc.id === uid) return false;
        const exp = doc.data()?.expiresAt instanceof Timestamp ? doc.data().expiresAt.toMillis() : 0;
        return exp > now;
      });
      if (activeConflict) throw inProgress();
      transaction.create(db().collection(CLAIM_PENDING).doc(uid), {
        uid, studentKey: input.studentKey, identity, createdAt: FieldValue.serverTimestamp(),
        expiresAt: Timestamp.fromMillis(now + PENDING_WINDOW_MS),
      });
      transaction.create(db().collection(RECOVERY_CONTACTS).doc(uid), {
        uid, studentKey: input.studentKey, email, emailHash, verifiedAt: null,
        createdAt: FieldValue.serverTimestamp(), updatedAt: FieldValue.serverTimestamp(),
      });
      transaction.create(db().collection(RECOVERY_EMAILS).doc(emailHash), {uid, studentKey: input.studentKey, createdAt: FieldValue.serverTimestamp()});
    });
  } catch (error) {
    await getAuth().deleteUser(uid).catch(() => undefined);
    throw error;
  }
  // A roster address is shown masked: the requester only knows a name and a birth date.
  return {ok: true, authEmail: alias, email: onFile ? maskEmail(email) : email, emailOnFile: !!onFile};
}

/** The school's registered email for the record, or null when the row has none (or an unusable one). */
function rosterEmail(row: FirebaseFirestore.DocumentData | undefined): string | null {
  const email = normalizeRecoveryContactEmail(row?.contactEmail);
  return email && isAllowedPersonalEmail(email) ? email : null;
}

/**
 * Creates the Student ID login. If the alias is already held, the holder is only ever replaced when it is the
 * system's own pending setup for this same Student ID that has expired unclaimed (no profile, no reservation).
 * Any other holder is an unrelated account and is left untouched.
 */
async function createSetupUser(
  alias: string, password: string, row: FirebaseFirestore.DocumentData, key: string, now: number,
): Promise<string> {
  try {
    return await createAliasUser(alias, password, row);
  } catch (error) {
    if ((error as {code?: string})?.code !== "auth/email-already-exists") throw error;
  }
  const occupant = await getAuth().getUserByEmail(alias).catch(() => null);
  if (!occupant) throw unavailableRecord();
  const pendingRef = db().collection(CLAIM_PENDING).doc(occupant.uid);
  const contactRef = db().collection(RECOVERY_CONTACTS).doc(occupant.uid);
  const profileRef = db().collection("users").doc(occupant.uid);
  const reservationRef = db().collection("student_id_reservations").doc(key);

  // Read all four documents in a single transaction so a concurrent setup's
  // atomic commit can never be observed in a torn state (e.g. missing
  // CLAIM_PENDING while seeing RECOVERY_CONTACTS).
  await db().runTransaction(async (transaction) => {
    const [pendingSnap, contactSnap, profile, reservation] = await transaction.getAll(
      pendingRef, contactRef, profileRef, reservationRef,
    );
    const pending = pendingSnap.data();
    // The system's own setup for this Student ID is recognised by its pending record, or, once the TTL policy has
    // removed that record, by the recovery contact created with it. Anything else is an unrelated account.
    const ownSetup = pending ? pending.studentKey === key : contactSnap.data()?.studentKey === key;
    if (!ownSetup) throw unavailableRecord();
    const expiresAt = pending?.expiresAt instanceof Timestamp ? pending.expiresAt.toMillis() : 0;
    if (expiresAt > now) throw inProgress();
    if (profile.exists || reservation.data()?.userId === occupant.uid) throw unavailableRecord();
  });

  // Free the alias first (so a failure can never leave it stuck), then release the abandoned setup's records.
  await getAuth().deleteUser(occupant.uid).catch((e) => {
    if ((e as {code?: string})?.code !== "auth/user-not-found") throw e;
  });
  await db().runTransaction(async (transaction) => {
    const records = await readRecoveryRecords(transaction, occupant.uid);
    releaseRecoveryRecords(transaction, occupant.uid, records);
    transaction.delete(pendingRef);
  });
  try {
    return await createAliasUser(alias, password, row);
  } catch (error) {
    if ((error as {code?: string})?.code === "auth/email-already-exists") throw inProgress();
    throw error;
  }
}

// ------------------------------------------------------------------ complete (submit for approval)

/**
 * Called after the email was verified. Controlling a mailbox only proves identity when PACC chose that mailbox, so:
 * - the email came from the roster record (and still matches it): the claim is approved here, with no administrator;
 * - the email was typed by the student: this only submits the setup for approval by a PACC administrator.
 * Either way the claim becomes active only in {@link approveAccountClaim}.
 */
export async function completeAccountSetup(request: Req, deps: SetupDeps = defaultSetupDeps) {
  const uid = requireUid(request);
  const now = deps.now();
  const user = await getAuth().getUser(uid);
  if (!isStudentAuthAlias(user.email)) {
    throw new HttpsError("failed-precondition", "No account setup is in progress.");
  }
  const profileRef = db().collection("users").doc(uid);
  const existing = (await profileRef.get()).data();
  if (existing?.rosterLinked === true && typeof existing.schoolId === "string") {
    return {ok: true, alreadyComplete: true, status: "approved"};
  }
  const pendingRef = db().collection(CLAIM_PENDING).doc(uid);
  const contactRef = db().collection(RECOVERY_CONTACTS).doc(uid);
  const [pendingSnap, contactSnap] = await Promise.all([pendingRef.get(), contactRef.get()]);
  const pending = pendingSnap.data();
  const contact = contactSnap.data();
  if (!pending || !contact) throw new HttpsError("failed-precondition", "No account setup is in progress.");
  const expiresAt = pending.expiresAt instanceof Timestamp ? pending.expiresAt.toMillis() : 0;
  if (expiresAt <= now) throw new HttpsError("failed-precondition", "This setup has expired. Start again.");
  // Email ownership must be proven, on both the recovery contact and the Firebase account.
  if (!contact.verifiedAt || !user.emailVerified) {
    throw new HttpsError("failed-precondition", "Verify your email address first.");
  }
  if (user.email !== studentAuthAliasEmail(String(pending.studentKey))) throw unavailableClaim();
  const live = (await db().collection("student_roster").doc(String(pending.studentKey)).get()).data();
  if (!eligible(live) || !storedIdentityMatches(pending.identity, live)) throw mismatch();

  await db().runTransaction(async (transaction) => {
    const snap = await transaction.get(pendingRef);
    if (!snap.exists) throw new HttpsError("failed-precondition", "No account setup is in progress.");
    if (snap.data()?.status === AWAITING) return;
    transaction.update(pendingRef, {
      status: AWAITING, submittedAt: FieldValue.serverTimestamp(), expiresAt: Timestamp.fromMillis(now + APPROVAL_WINDOW_MS),
    });
  });

  // The code was delivered to the email PACC has on file for this record and the student proved they can read it, so
  // there is nothing left for an administrator to check. Any other setup (an address the student supplied) waits for
  // review. If the automatic approval cannot finish, the request simply stays in the review queue.
  if (rosterEmail(live) !== null && rosterEmail(live) === normalizeRecoveryContactEmail(contact.email)) {
    try {
      await approveAccountClaim(AUTO_REVIEWER, uid, deps, ROSTER_EMAIL_BASIS);
      return {ok: true, alreadyComplete: false, status: "approved"};
    } catch (error) {
      if (!(error instanceof HttpsError)) throw error;
    }
  }
  return {ok: true, alreadyComplete: false, status: "awaiting-approval"};
}

// ------------------------------------------------------------------ administrator review

/** Pending submissions an administrator can review: who asked, for which record, with which email. */
export async function listAccountClaims() {
  const snap = await db().collection(CLAIM_PENDING).where("status", "==", AWAITING).limit(200).get();
  const items = await Promise.all(snap.docs.map(async (doc) => {
    const pending = doc.data();
    const [contact, roster] = await Promise.all([
      db().collection(RECOVERY_CONTACTS).doc(doc.id).get(), db().collection("student_roster").doc(String(pending.studentKey)).get(),
    ]);
    const row = roster.data() ?? {};
    const toIso = (v: unknown) => (v instanceof Timestamp ? v.toDate().toISOString() : "");
    return {
      uid: doc.id, studentNo: String(row.studentNo ?? pending.studentKey),
      name: [row.firstName, row.middleName, row.surname].map((v) => String(v ?? "")).filter(Boolean).join(" "),
      college: String(row.college ?? ""), course: String(row.course ?? ""), yearLevel: String(row.yearLevel ?? ""),
      email: String(contact.data()?.email ?? ""), submittedAt: toIso(pending.submittedAt),
      rosterAlreadyClaimed: row.activated === true,
    };
  }));
  items.sort((a, b) => a.submittedAt.localeCompare(b.submittedAt));
  return {claims: items};
}

type Reviewer = {id: string; name: string; role: string};
const ROSTER_EMAIL_BASIS = "roster-email";
const AUTO_REVIEWER: Reviewer = {id: "system", name: "Automatic approval (roster email)", role: "system"};

/**
 * `identityVerified` is the administrator's explicit statement that they confirmed, independently of what the student
 * typed, that this person is the student on the record. Approval is refused without it and it is kept in the audit log.
 */
export async function approveAccountClaim(
  reviewer: Reviewer, rawUid: unknown, deps: SetupDeps = defaultSetupDeps, identityVerified: boolean | "roster-email" = false,
) {
  const byRosterEmail = identityVerified === ROSTER_EMAIL_BASIS;
  if (identityVerified !== true && !byRosterEmail) {
    throw new HttpsError("failed-precondition", "Confirm the student's identity before approving.");
  }
  const uid = typeof rawUid === "string" ? rawUid.trim() : "";
  if (!uid || uid.length > 128) throw new HttpsError("invalid-argument", "A claim to approve is required.");
  const now = deps.now();
  const user = await getAuth().getUser(uid).catch(() => null);
  if (!user || !isStudentAuthAlias(user.email)) throw new HttpsError("failed-precondition", "This claim is no longer available.");
  const profileRef = db().collection("users").doc(uid);
  const pendingRef = db().collection(CLAIM_PENDING).doc(uid);
  const contactRef = db().collection(RECOVERY_CONTACTS).doc(uid);

  await db().runTransaction(async (transaction) => {
    const [profile, pendingSnap, contactSnap] = await Promise.all([
      transaction.get(profileRef), transaction.get(pendingRef), transaction.get(contactRef),
    ]);
    const pending = pendingSnap.data();
    const contact = contactSnap.data();
    if (profile.exists || !pending || !contact || pending.status !== AWAITING) {
      throw new HttpsError("failed-precondition", "This claim is no longer available.");
    }
    const expiresAt = pending.expiresAt instanceof Timestamp ? pending.expiresAt.toMillis() : 0;
    if (expiresAt <= now) throw new HttpsError("failed-precondition", "This request has expired. The student must start again.");
    // Both halves of email ownership are still required at approval time.
    if (!contact.verifiedAt || !user.emailVerified) throw new HttpsError("failed-precondition", "The student's email is not verified.");
    // The login must still be the alias of the record being claimed (a changed Auth email would claim another ID).
    if (user.email !== studentAuthAliasEmail(String(pending.studentKey))) throw unavailableClaim();

    const key = String(pending.studentKey);
    const rosterRef = db().collection("student_roster").doc(key);
    const reservationRef = db().collection("student_id_reservations").doc(key);
    const [roster, reservation] = await Promise.all([transaction.get(rosterRef), transaction.get(reservationRef)]);
    const live = roster.data();
    // Re-evaluate the identity captured at the start against the current roster, so a stale request cannot claim.
    if (!eligible(live) || live.studentKey !== key || !storedIdentityMatches(pending.identity, live)) {
      throw new HttpsError("failed-precondition", "This record can no longer be claimed. Reject the request.");
    }
    if (reservation.exists && reservation.data()?.userId !== uid) {
      throw new HttpsError("failed-precondition", "This Student ID is already claimed. Reject the request.");
    }
    // Automatic approval is only ever justified by the verified email being the one PACC has on file right now.
    if (byRosterEmail && (rosterEmail(live) === null || rosterEmail(live) !== normalizeRecoveryContactEmail(contact.email))) {
      throw unavailableClaim();
    }

    const studentNo = String(live.studentNo ?? key);
    transaction.create(profileRef, rosterStudentProfile(live, {
      uid, email: String(contact.email), studentNo, emailVerified: true, claimMethod: CLAIM_METHOD,
    }));
    if (!reservation.exists) {
      transaction.create(reservationRef, {userId: uid, studentId: studentNo, createdAt: FieldValue.serverTimestamp()});
    }
    transaction.update(rosterRef, {
      activated: true, userId: uid, activationCode: null, claimMethod: CLAIM_METHOD,
      activatedAt: FieldValue.serverTimestamp(), updatedAt: FieldValue.serverTimestamp(),
    });
    transaction.delete(pendingRef);
    writeAudit(transaction, db(), {
      actorId: reviewer.id, actorNameSnapshot: reviewer.name, actorRoleSnapshot: reviewer.role,
      action: "STUDENT_ACCOUNT_CLAIMED", category: AUDIT_CATEGORIES.userManagement,
      targetType: "student", targetId: key, metadata: {studentNo, userId: uid, claimMethod: CLAIM_METHOD, approvedBy: reviewer.id,
        ...(byRosterEmail ? {autoApproved: true, basis: ROSTER_EMAIL_BASIS} : {identityVerifiedByAdmin: true})},
    });
  });
  return {ok: true};
}

export async function rejectAccountClaim(reviewer: Reviewer, rawUid: unknown) {
  const uid = typeof rawUid === "string" ? rawUid.trim() : "";
  if (!uid || uid.length > 128) throw new HttpsError("invalid-argument", "A claim to reject is required.");
  const pendingRef = db().collection(CLAIM_PENDING).doc(uid);
  const [pending, profile] = await Promise.all([pendingRef.get(), db().collection("users").doc(uid).get()]);
  // Only the system's own unapproved setup can be rejected: never an approved account or an unrelated one.
  if (!pending.exists || profile.exists) throw new HttpsError("failed-precondition", "This claim is no longer available.");
  const studentKey = String(pending.data()?.studentKey ?? "");
  await getAuth().deleteUser(uid).catch((e) => {
    if ((e as {code?: string})?.code !== "auth/user-not-found") throw e;
  });
  await db().runTransaction(async (transaction) => {
    const records = await readRecoveryRecords(transaction, uid);
    releaseRecoveryRecords(transaction, uid, records);
    transaction.delete(pendingRef);
    writeAudit(transaction, db(), {
      actorId: reviewer.id, actorNameSnapshot: reviewer.name, actorRoleSnapshot: reviewer.role,
      action: "STUDENT_ACCOUNT_CLAIM_REJECTED", category: AUDIT_CATEGORIES.userManagement,
      targetType: "student", targetId: studentKey, metadata: {userId: uid, rejectedBy: reviewer.id},
    });
  });
  return {ok: true};
}

// ------------------------------------------------------------------ cancel

/** Abandons an unfinished setup (for example to correct a mistyped email) so the student can start again. */
export async function cancelAccountSetup(request: Req) {
  const uid = requireUid(request);
  const pendingRef = db().collection(CLAIM_PENDING).doc(uid);
  const [pending, profile] = await Promise.all([pendingRef.get(), db().collection("users").doc(uid).get()]);
  if (!pending.exists || profile.exists) {
    throw new HttpsError("failed-precondition", "There is no unfinished account setup to cancel.");
  }
  // Free the login first so a failure can never leave the Student ID's alias held by a dead setup.
  await getAuth().deleteUser(uid).catch((e) => {
    if ((e as {code?: string})?.code !== "auth/user-not-found") throw e;
  });
  await db().runTransaction(async (transaction) => {
    const records = await readRecoveryRecords(transaction, uid);
    releaseRecoveryRecords(transaction, uid, records);
    transaction.delete(pendingRef);
  });
  return {ok: true};
}

// ------------------------------------------------------------------ callables

export const startStudentAccountSetup = onCall({enforceAppCheck: true}, (request) => startAccountSetup(request));
export const startStudentAccountSetupDev = onCall({enforceAppCheck: false}, (request) => {
  assertDevEndpointAllowed(currentProjectId());
  return startAccountSetup(request);
});
export const completeStudentAccountSetup = onCall({enforceAppCheck: true}, (request) => completeAccountSetup(request));
export const completeStudentAccountSetupDev = onCall({enforceAppCheck: false}, (request) => {
  assertDevEndpointAllowed(currentProjectId());
  return completeAccountSetup(request);
});
export const cancelStudentAccountSetup = onCall({enforceAppCheck: true}, (request) => cancelAccountSetup(request));
export const cancelStudentAccountSetupDev = onCall({enforceAppCheck: false}, (request) => {
  assertDevEndpointAllowed(currentProjectId());
  return cancelAccountSetup(request);
});

async function reviewerOf(request: Req): Promise<Reviewer> {
  const id = requireUid(request);
  const actor = await requireAdmin(id);
  const name = [actor.firstName, actor.lastName].map((v) => String(v ?? "")).filter(Boolean).join(" ") || String(actor.displayName ?? "");
  return {id, name: name || "PACC administrator", role: String(actor.accessRole ?? "admin")};
}

export const listStudentAccountClaims = onCall(async (request) => {
  await reviewerOf(request);
  return listAccountClaims();
});
export const approveStudentAccountClaim = onCall(async (request) => {
  const data = (request.data ?? {}) as {uid?: unknown; identityVerified?: unknown};
  return approveAccountClaim(await reviewerOf(request), data.uid, defaultSetupDeps, data.identityVerified === true);
});
export const rejectStudentAccountClaim = onCall(async (request) =>
  rejectAccountClaim(await reviewerOf(request), (request.data as {uid?: unknown} | undefined)?.uid));
