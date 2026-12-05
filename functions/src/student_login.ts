import {randomUUID} from "node:crypto";
import {getApps, initializeApp} from "firebase-admin/app";
import {getAuth} from "firebase-admin/auth";
import {FieldValue, getFirestore} from "firebase-admin/firestore";
import {error as logError} from "firebase-functions/logger";
import {onDocumentCreated} from "firebase-functions/v2/firestore";
import {HttpsError, onCall} from "firebase-functions/v2/https";

import {canonicalLoginId, resolveStaffVerificationWebUrl, smtpAppPassword} from "./account_recovery";
import {requireAdmin, requireSuperAdmin, requireUid, roleOf} from "./access";
import {AUDIT_CATEGORIES, actorName, writeAudit, writeAuditBatch} from "./audit";
import {
  RecoveryDeps, assertDevEndpointAllowed, callerIp, consumeWindow, currentProjectId, defaultRecoveryDeps,
} from "./student_account_recovery";
import {authEmailTaken} from "./student_activation";
import {studentAuthAliasEmail} from "./student_auth_alias";
import {isAllowedPersonalEmail} from "./student_claim_domain";
import {
  FIRST_LOGIN_CLAIM, MAX_ISSUES_PER_DAY, TEMP_PASSWORD_TTL_MS, generateTemporaryPassword, hashPassword,
  isAlreadyActivatedRosterLogin, mayReissue, validatePermanentPassword,
} from "./student_login_domain";
import {rosterStudentProfile} from "./student_profile";
import {CREDENTIAL_DISPATCH} from "./student_roster";
import {RECOVERY_CONTACTS, RECOVERY_EMAILS, normalizeRecoveryContactEmail, recoveryEmailHash} from "./student_recovery_contacts";

if (!getApps().length) initializeApp();

/**
 * Student login by roster email. A student asks for a login by Student ID; if the ID is on the roster with a usable
 * email, the system creates the Student ID account (once) and emails the Student ID and a temporary password to that
 * roster address and nowhere else. PACC chose that mailbox, so no code or approval step is needed. The session that
 * signs in with the temporary password carries the `firstLoginPending` claim until the permanent password is set.
 * The response is the same for every outcome.
 */
const db = () => getFirestore();
export const ISSUANCE = "student_login_issuance";
export const CLAIM_METHOD = "roster-email-login";
const IP_LIMIT = 10;
const ID_LIMIT = 3;
const DAY_MS = 24 * 60 * 60 * 1000;
const LOCK_MS = 2 * 60 * 1000;

export type LoginDeps = {now: () => number; sendMail: RecoveryDeps["sendMail"]; minResponseMs: number};
export const defaultLoginDeps: LoginDeps = {now: () => Date.now(), sendMail: defaultRecoveryDeps.sendMail, minResponseMs: 700};
type Req = {data?: unknown; rawRequest?: {ip?: string; socket?: {remoteAddress?: string}}};

const sleep = (ms: number) => new Promise((resolve) => setTimeout(resolve, ms));
const escapeHtml = (v: string) => v.replace(/[&<>'"]/g, (c) => ({"&": "&amp;", "<": "&lt;", ">": "&gt;", "'": "&#39;", "\"": "&quot;"})[c] ?? c);

/** The school's registered email for the record, or null when the row has none (or an unusable one). */
export function rosterEmail(row: FirebaseFirestore.DocumentData | undefined): string | null {
  const email = normalizeRecoveryContactEmail(row?.contactEmail);
  return email && isAllowedPersonalEmail(email) ? email : null;
}

export async function requestLogin(request: Req, deps: LoginDeps = defaultLoginDeps) {
  const started = Date.now();
  const now = deps.now();
  // The per-caller limit may answer "too many requests"; the per-Student-ID limit never does, so nobody can use it
  // to probe an ID or to lock one out. Real and unknown IDs are counted identically.
  await consumeWindow("login_ip", callerIp(request), IP_LIMIT, now);
  let key: string | null = null;
  try {
    const raw = request.data && typeof request.data === "object" ? (request.data as {studentId?: unknown}).studentId : undefined;
    key = canonicalLoginId(raw);
  } catch {
    key = null;
  }
  let alreadyActivated = false;
  try {
    if (key) {
      if (await checkAlreadyActivated(key)) {
        alreadyActivated = true;
      } else if (await consumeWindow("login_id", key, ID_LIMIT, now, true)) {
        const result = await issueIfEligible(key, deps);
        if (result === "already_activated") alreadyActivated = true;
      }
    }
  } catch (error) {
    // A failure must not be distinguishable from "no such student", so it is logged, never returned.
    logError("Student login could not be issued", {
      correlationId: randomUUID(), error: error instanceof Error ? error.message : String(error),
    });
  }
  const wait = deps.minResponseMs - (Date.now() - started);
  if (wait > 0) await sleep(wait);
  if (alreadyActivated) return {accepted: false as const, alreadyActivated: true as const};
  return {accepted: true as const};
}

async function checkAlreadyActivated(key: string): Promise<boolean> {
  const row = (await db().collection("student_roster").doc(key).get()).data();
  if (!row) return false;
  let issuanceState: unknown;
  if (row.activated === true && row.claimMethod === CLAIM_METHOD) {
    issuanceState = (await db().collection(ISSUANCE).doc(key).get()).data()?.state;
  }
  return isAlreadyActivatedRosterLogin(
    {status: row.status, activated: row.activated, claimMethod: row.claimMethod, issuanceState},
    CLAIM_METHOD,
  );
}

type Plan =
  | {kind: "none"}
  | {kind: "already_activated"}
  | {kind: "create"; uid: string}
  | {kind: "reissue"; uid: string};

/** `staff`: a PACC staff resend, which skips the cooldown and daily cap that guard the anonymous request. */
export async function issueIfEligible(
  key: string, deps: LoginDeps, opts: {staff?: boolean} = {},
): Promise<"done" | "already_activated"> {
  const rosterRef = db().collection("student_roster").doc(key);
  const row = (await rosterRef.get()).data();
  const email = rosterEmail(row);
  // A row this flow already linked may be reissued while its first-login issuance is open; any other activated row
  // (old flow, administrator approval) is a finished account and is never touched.
  const ours = row?.activated === true && row.claimMethod === CLAIM_METHOD;
  if (!row || row.status !== "active" || (row.activated === true && !ours) || !email) {
    return row?.status === "active" && row.activated === true ? "already_activated" : "done";
  }
  // An address already used by some other account can never identify this student.
  if (await authEmailTaken(email)) return "done";

  const issuanceRef = db().collection(ISSUANCE).doc(key);
  const now = deps.now();
  // One transaction decides who may act, so concurrent requests cannot create two identities or send two emails.
  const plan = await db().runTransaction(async (transaction): Promise<Plan> => {
    const snap = await transaction.get(issuanceRef);
    const d = snap.data();
    if (!d) {
      if (row.activated === true) return {kind: "already_activated"};
      const uid = randomUUID();
      transaction.create(issuanceRef, {
        studentKey: key, uid, state: "creating", lockUntilMs: now + LOCK_MS, issuedInWindow: 0, windowStartMs: now,
        lastSentAtMs: 0, expiresAtMs: 0, createdAt: FieldValue.serverTimestamp(),
      });
      return {kind: "create", uid};
    }
    const uid = String(d.uid);
    if (d.state === "completed" || d.state === "completing") return {kind: "already_activated"};
    if (d.state === "creating") {
      if (Number(d.lockUntilMs ?? 0) > now) return {kind: "none"};
      transaction.update(issuanceRef, {lockUntilMs: now + LOCK_MS});
      return {kind: "create", uid};
    }
    if (d.state !== "issued" && d.state !== "send-failed") return {kind: "none"};
    const timing = {
      expiresAtMs: Number(d.expiresAtMs ?? 0), lastSentAtMs: Number(d.lastSentAtMs ?? 0), issuedInWindow: Number(d.issuedInWindow ?? 0),
    };
    if (d.state !== "send-failed" && !opts.staff && !mayReissue(timing, now)) return {kind: "none"};
    const freshWindow = now - Number(d.windowStartMs ?? 0) >= DAY_MS;
    transaction.update(issuanceRef, {
      lastSentAtMs: now, windowStartMs: freshWindow ? now : d.windowStartMs,
      issuedInWindow: freshWindow ? 1 : Math.min(timing.issuedInWindow + 1, MAX_ISSUES_PER_DAY),
    });
    return {kind: "reissue", uid};
  });
  if (plan.kind === "already_activated") return "already_activated";
  if (plan.kind === "none") return "done";

  const password = generateTemporaryPassword();
  const stored = hashPassword(password);
  const alias = studentAuthAliasEmail(key);
  try {
    if (plan.kind === "create") await createIdentity(key, plan.uid, alias, email, password, stored, now);
    else await rotatePassword(issuanceRef, plan.uid, alias, password, stored, now);
  } catch (error) {
    if (plan.kind === "create") {
      await getAuth().deleteUser(plan.uid).catch(() => undefined);
      await issuanceRef.delete().catch(() => undefined);
    } else {
      await issuanceRef.update({state: "send-failed"}).catch(() => undefined);
    }
    throw error;
  }
  try {
    await sendLoginMail(deps, email, String(row.studentNo ?? key), password);
  } catch (error) {
    await issuanceRef.update({state: "send-failed"}).catch(() => undefined);
    throw error;
  }
  return "done";
}

async function createIdentity(
  key: string, uid: string, alias: string, email: string, password: string, stored: {hash: string; salt: string}, now: number,
): Promise<void> {
  try {
    await getAuth().createUser({uid, email: alias, password, emailVerified: true, disabled: false});
  } catch (error) {
    // Resuming an interrupted creation of this same issuance: the account exists, so only set the password again.
    if ((error as {code?: string})?.code !== "auth/uid-already-exists") throw error;
    await getAuth().updateUser(uid, {password});
  }
  // Confined before anything is delivered: the password reaches nobody until the email is sent below.
  await getAuth().setCustomUserClaims(uid, {[FIRST_LOGIN_CLAIM]: true});
  const emailHash = recoveryEmailHash(email);
  const rosterRef = db().collection("student_roster").doc(key);
  const reservationRef = db().collection("student_id_reservations").doc(key);
  const emailRef = db().collection(RECOVERY_EMAILS).doc(emailHash);
  await db().runTransaction(async (transaction) => {
    const [roster, reservation, emailReservation] = await Promise.all([
      transaction.get(rosterRef), transaction.get(reservationRef), transaction.get(emailRef),
    ]);
    const live = roster.data();
    if (!live || live.status !== "active" || live.activated === true || rosterEmail(live) !== email) throw new Error("roster-changed");
    if (reservation.exists && reservation.data()?.userId !== uid) throw new Error("student-id-reserved");
    if (emailReservation.exists && emailReservation.data()?.uid !== uid) throw new Error("email-reserved");
    const studentNo = String(live.studentNo ?? key);
    transaction.set(db().collection("users").doc(uid), {
      ...rosterStudentProfile(live, {uid, email, studentNo, emailVerified: true, claimMethod: CLAIM_METHOD}),
      mustChangePassword: true,
    });
    transaction.set(reservationRef, {userId: uid, studentId: studentNo, createdAt: FieldValue.serverTimestamp()});
    transaction.set(emailRef, {uid, studentKey: key, createdAt: FieldValue.serverTimestamp()});
    transaction.set(db().collection(RECOVERY_CONTACTS).doc(uid), {
      uid, studentKey: key, email, emailHash, verifiedAt: FieldValue.serverTimestamp(),
      createdAt: FieldValue.serverTimestamp(), updatedAt: FieldValue.serverTimestamp(),
    });
    transaction.update(rosterRef, {
      activated: true, userId: uid, activationCode: null, claimMethod: CLAIM_METHOD,
      activatedAt: FieldValue.serverTimestamp(), updatedAt: FieldValue.serverTimestamp(),
    });
    transaction.update(db().collection(ISSUANCE).doc(key), {
      state: "issued", ...stored, expiresAtMs: now + TEMP_PASSWORD_TTL_MS, lastSentAtMs: now, issuedInWindow: 1, windowStartMs: now,
    });
    writeAudit(transaction, db(), {
      actorId: "system", actorNameSnapshot: "Student login by roster email", actorRoleSnapshot: "system",
      action: "STUDENT_LOGIN_ISSUED", category: AUDIT_CATEGORIES.userManagement, targetType: "student", targetId: key,
      metadata: {studentNo, userId: uid, claimMethod: CLAIM_METHOD},
    });
  });
}

async function rotatePassword(
  issuanceRef: FirebaseFirestore.DocumentReference, uid: string, alias: string, password: string,
  stored: {hash: string; salt: string}, now: number,
): Promise<void> {
  const user = await getAuth().getUser(uid);
  if (user.email !== alias || user.disabled) throw new Error("identity-mismatch");
  await getAuth().updateUser(uid, {password});
  await getAuth().setCustomUserClaims(uid, {[FIRST_LOGIN_CLAIM]: true});
  await issuanceRef.update({state: "issued", ...stored, expiresAtMs: now + TEMP_PASSWORD_TTL_MS});
}

/** The web page where the student sets a permanent password, or null when this project has no portal URL. */
function setPasswordLink(studentNo: string): string | null {
  try {
    return `${resolveStaffVerificationWebUrl()}/student/set-password?id=${encodeURIComponent(studentNo)}`;
  } catch {
    return null;
  }
}

async function sendLoginMail(deps: LoginDeps, to: string, studentNo: string, password: string): Promise<void> {
  const link = setPasswordLink(studentNo);
  const howTo = link
    ? "Open the link, enter your Student ID and temporary password, then choose your new password."
    : "Sign in with these, then choose your own password.";
  const lines = [
    "Your MindMate login", "",
    `Student ID: ${studentNo}`, `Temporary password: ${password}`, "",
    ...(link ? [`Set your password: ${link}`, ""] : []),
    `${howTo} The temporary password works for 24 hours.`,
    "If it expires, ask the PACC office to send you a new one.",
  ];
  await deps.sendMail({
    to, subject: "Your MindMate login", text: lines.join("\n"),
    html: `<div style="font-family:Arial,Helvetica,sans-serif;color:#242424"><h2>Your MindMate login</h2>`
      + `<p>Student ID: <strong>${escapeHtml(studentNo)}</strong><br>Temporary password: <strong style="font-family:monospace">${escapeHtml(password)}</strong></p>`
      + (link ? `<p><a href="${escapeHtml(link)}">Set your password</a></p>` : "")
      + `<p>${howTo} The temporary password works for 24 hours.</p>`
      + `<p style="color:#77736d;font-size:12px">If it expires, ask the PACC office to send you a new one.</p></div>`,
  });
}

// ------------------------------------------------------------------ import dispatch

/**
 * Sends the login of one student queued by the roster import. Never throws: a trigger retry could send a second
 * email, and a failed send is already recorded on the issuance (`send-failed`), which a staff resend recovers.
 */
export async function processCredentialDispatch(key: string, deps: LoginDeps = defaultLoginDeps): Promise<void> {
  const ref = db().collection(CREDENTIAL_DISPATCH).doc(key);
  let sent = false;
  const tracked: LoginDeps = {...deps, sendMail: async (mail) => {
    await deps.sendMail(mail);
    sent = true;
  }};
  let state: "sent" | "skipped" | "failed";
  try {
    await issueIfEligible(key, tracked);
    // Skipped: no longer eligible (deactivated, already activated, or the email belongs to another account).
    state = sent ? "sent" : "skipped";
  } catch (error) {
    state = "failed";
    logError("Imported student login could not be sent", {
      correlationId: randomUUID(), error: error instanceof Error ? error.message : String(error),
    });
  }
  const importId = String((await ref.get().catch(() => null))?.data()?.importId ?? "");
  await ref.update({state, processedAt: FieldValue.serverTimestamp()}).catch(() => undefined);
  // Shown per import in Import history, so the registrar sees which emails did not go out.
  if (importId) {
    await db().collection("student_roster_imports").doc(importId)
      .update({[`emails.${state}`]: FieldValue.increment(1)}).catch(() => undefined);
  }
}

// ------------------------------------------------------------------ staff resend

export type ResendOutcome = "sent" | "already_activated" | "no_email" | "inactive" | "not_sent";

/**
 * The super administrator re-sends a student's login (lost or expired email). Unlike the old student request it says
 * why nothing was sent, because the caller is trusted staff looking at the roster anyway.
 */
export async function resendLogin(
  request: {auth?: {uid: string} | null; data?: unknown}, deps: LoginDeps = defaultLoginDeps,
): Promise<{outcome: ResendOutcome}> {
  const actorId = requireUid(request);
  const actor = await requireAdmin(actorId);
  const raw = request.data && typeof request.data === "object" ? (request.data as {studentNo?: unknown}).studentNo : undefined;
  let key: string | null = null;
  try {
    key = canonicalLoginId(raw);
  } catch {
    key = null;
  }
  if (!key) throw new HttpsError("invalid-argument", "Enter a valid Student No.");
  const row = (await db().collection("student_roster").doc(key).get()).data();
  if (!row) throw new HttpsError("not-found", "No roster record has this Student No.");

  let outcome: ResendOutcome;
  if (row.status !== "active") outcome = "inactive";
  else if (!rosterEmail(row)) outcome = "no_email";
  else {
    let sent = false;
    const tracked: LoginDeps = {...deps, minResponseMs: 0, sendMail: async (mail) => {
      await deps.sendMail(mail);
      sent = true;
    }};
    try {
      const result = await issueIfEligible(key, tracked, {staff: true});
      outcome = sent ? "sent" : result === "already_activated" ? "already_activated" : "not_sent";
    } catch (error) {
      logError("Staff login resend failed", {
        correlationId: randomUUID(), error: error instanceof Error ? error.message : String(error),
      });
      throw new HttpsError("unavailable", "The login email could not be sent. Try again in a few minutes.");
    }
  }
  const batch = db().batch();
  writeAuditBatch(batch, db(), {
    actorId, actorNameSnapshot: actorName(actor), actorRoleSnapshot: roleOf(actor) || "admin",
    action: "STUDENT_LOGIN_RESENT", category: AUDIT_CATEGORIES.userManagement,
    targetType: "student_roster", targetId: key, metadata: {studentKey: key, outcome},
  });
  await batch.commit();
  return {outcome};
}

export const resendStudentLogin = onCall({secrets: [smtpAppPassword]}, (request) => resendLogin(request));

// One at a time, so a large import does not burst past the SMTP account's sending rate.
export const sendImportedStudentCredentials = onDocumentCreated(
  {document: `${CREDENTIAL_DISPATCH}/{studentKey}`, secrets: [smtpAppPassword], maxInstances: 1, concurrency: 1},
  (event) => processCredentialDispatch(event.params.studentKey),
);

// ------------------------------------------------------------------ permanent password

const RECENT_LOGIN_SECONDS = 5 * 60;
const precondition = (message: string, reason: string) => new HttpsError("failed-precondition", message, {reason});

export type PasswordChangeRequest = {
  auth?: {uid: string; token: {auth_time?: number; firstLoginPending?: boolean}} | null;
  data?: unknown;
};
export type PasswordChangeDeps = {now: () => number; afterAuthUpdate?: () => Promise<void>};

/**
 * The only way out of the first-login restriction. The permanent password is set here, on the server, so the temporary
 * one cannot be reused and the gate is never cleared on the client's word. Order: validate, mark the issuance
 * `completing`, set the Auth password, then (second half) clear the profile flag and the claim. If the process stops
 * between the halves, the student signs in with the new password and the next call finishes the second half alone.
 */
export async function completePasswordChange(request: PasswordChangeRequest, deps: PasswordChangeDeps = {now: () => Date.now()}) {
  const uid = request.auth?.uid;
  if (!uid) throw new HttpsError("unauthenticated", "Sign in is required.");
  if (request.auth?.token.firstLoginPending !== true) throw precondition("No password change is pending.", "not-pending");
  const authTimeMs = Number(request.auth?.token.auth_time ?? 0) * 1000;
  const now = deps.now();

  const [user, profile] = await Promise.all([getAuth().getUser(uid), db().collection("users").doc(uid).get()]);
  let key: string;
  try {
    key = canonicalLoginId(profile.data()?.schoolId);
  } catch {
    throw precondition("No password change is pending.", "not-pending");
  }
  if (user.email !== studentAuthAliasEmail(key) || user.disabled || profile.data()?.rosterLinked !== true) {
    throw precondition("No password change is pending.", "not-pending");
  }
  const issuanceRef = db().collection(ISSUANCE).doc(key);
  const rosterRef = db().collection("student_roster").doc(key);
  const [issuanceSnap, rosterSnap] = await Promise.all([issuanceRef.get(), rosterRef.get()]);
  const issuance = issuanceSnap.data();
  if (!issuance || issuance.uid !== uid || rosterSnap.data()?.userId !== uid) throw precondition("No password change is pending.", "not-pending");

  if (issuance.state === "completed") {
    // Everything is done; only a stale claim is left (a previous call stopped before clearing it).
    await getAuth().setCustomUserClaims(uid, {});
    return {ok: true as const};
  }
  if (issuance.state === "completing") {
    if (authTimeMs < Number(issuance.completingAtMs ?? Infinity)) {
      throw precondition("Sign in again with your new password.", "sign-in-again");
    }
  } else if (issuance.state === "issued") {
    if (Number(issuance.expiresAtMs ?? 0) <= now) throw precondition("This temporary password has expired. Ask the PACC office to send you a new login.", "expired");
    if (now / 1000 - authTimeMs / 1000 > RECENT_LOGIN_SECONDS) throw precondition("Sign in again to change your password.", "recent-login-required");
    const raw = request.data && typeof request.data === "object" ? (request.data as {newPassword?: unknown}).newPassword : undefined;
    validatePermanentPassword(raw, {studentKey: key, temporary: {hash: String(issuance.hash), salt: String(issuance.salt)}});
    await db().runTransaction(async (transaction) => {
      const live = (await transaction.get(issuanceRef)).data();
      if (live?.state !== "issued") throw precondition("No password change is pending.", "not-pending");
      transaction.update(issuanceRef, {state: "completing", completingAtMs: now});
    });
    await getAuth().updateUser(uid, {password: raw as string});
    if (deps.afterAuthUpdate) await deps.afterAuthUpdate();
  } else {
    throw precondition("No password change is pending.", "not-pending");
  }

  await db().runTransaction(async (transaction) => {
    transaction.update(db().collection("users").doc(uid), {
      mustChangePassword: false, passwordChangedAt: FieldValue.serverTimestamp(), updatedAt: FieldValue.serverTimestamp(),
    });
    transaction.update(issuanceRef, {state: "completed", completedAt: FieldValue.serverTimestamp(), hash: FieldValue.delete(), salt: FieldValue.delete()});
    writeAudit(transaction, db(), {
      actorId: uid, actorNameSnapshot: "Student", actorRoleSnapshot: "student",
      action: "STUDENT_PASSWORD_SET", category: AUDIT_CATEGORIES.authentication, targetType: "student", targetId: key,
      metadata: {userId: uid},
    });
  });
  await getAuth().setCustomUserClaims(uid, {});
  return {ok: true as const};
}

// ------------------------------------------------------------------ callables

export const requestStudentLogin = onCall(
  {enforceAppCheck: true, secrets: [smtpAppPassword]}, (request) => requestLogin(request));
export const requestStudentLoginDev = onCall(
  {enforceAppCheck: false, secrets: [smtpAppPassword]}, (request) => {
    assertDevEndpointAllowed(currentProjectId());
    return requestLogin(request);
  });
export const completeStudentPasswordChange = onCall((request) => completePasswordChange(request));

function isoOrNull(value: unknown): string | null {
  if (typeof value === "number" && Number.isFinite(value) && value > 0) {
    return new Date(value).toISOString();
  }
  if (value && typeof (value as {toDate?: unknown}).toDate === "function") {
    return ((value as {toDate: () => Date}).toDate()).toISOString();
  }
  if (value instanceof Date && !Number.isNaN(value.getTime())) {
    return value.toISOString();
  }
  return null;
}

/**
 * View-only activity log of student login credential requests (`student_login_issuance`)
 * enriched with registrar roster identity. Super-administrator only; never exposes password hashes/salts.
 */
export const listStudentCredentialRequests = onCall(async (request) => {
  const actorId = requireUid(request);
  await requireSuperAdmin(actorId);
  const snap = await db().collection(ISSUANCE).orderBy("lastSentAtMs", "desc").limit(200).get();
  if (snap.empty) return {requests: []};
  const rosterRefs = snap.docs.map((doc) => db().collection("student_roster").doc(doc.id));
  const rosterSnaps = await db().getAll(...rosterRefs);
  const rosterById = new Map(rosterSnaps.filter((s) => s.exists).map((s) => [s.id, s.data() ?? {}]));
  const requests = snap.docs.map((doc) => {
    const data = doc.data();
    const roster = rosterById.get(doc.id);
    const surname = String(roster?.surname ?? "").trim();
    const firstName = String(roster?.firstName ?? "").trim();
    const middleName = String(roster?.middleName ?? "").trim();
    const given = [firstName, middleName].filter(Boolean).join(" ");
    const formattedName = surname && given ? `${surname}, ${given}` : String(roster?.name ?? "").trim();
    const studentNo = String(roster?.studentNo ?? doc.id);
    return {
      studentKey: doc.id,
      studentNo,
      name: formattedName || studentNo,
      college: String(roster?.college ?? ""),
      course: String(roster?.course ?? ""),
      yearLevel: String(roster?.yearLevel ?? ""),
      email: String(roster?.contactEmail ?? ""),
      state: String(data.state ?? "issued"),
      issuedCount: Number(data.issuedInWindow ?? 1),
      requestedAt: isoOrNull(data.lastSentAtMs) ?? isoOrNull(data.createdAt),
      completedAt: isoOrNull(data.completedAt),
      expiresAt: isoOrNull(data.expiresAtMs),
    };
  });
  return {requests};
});
