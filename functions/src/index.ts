import {counselorStamp, handleAppointmentAgreement} from "./appointment_agreement";
export {saveAnnouncement, previewAnnouncementLink} from "./announcements_callable";
export {notifyOnAnnouncementPublished} from "./announcement_notifications";
export {acknowledgeInquiry, escalateInquiry, reassignInquiry, resolveInquiry, routeExistingInquiries, setInquiryStatus} from "./inquiry_routing_service";
import {routeInquiry, syncInquiryStatusProjection} from "./inquiry_routing_service";
export {replyToInquiry, setInquirySla, takeOverInquiry} from "./inquiry_sla_service";
export {
  submitTestingServiceInquiry,
  proposeTestingServiceSchedule,
  cancelTestingServiceSchedule,
  completeTestingServiceSchedule,
  acceptTestingServiceSchedule,
  requestTestingServiceReschedule,
  uploadTestingServiceDocument,
  downloadTestingServiceDocument,
} from "./testing_service";
export {
  backfillAppointmentCollegeScope,
  getAppointmentForApproval,
  listAppointmentApprovals,
} from "./appointment_approval_service";
import {
  appointmentPortalRecipients,
  applyStudentAppointmentsCollegeScopeInTransaction,
  approvalHistoryFields,
  approvalMetadata,
  authorizeAppointmentApproval,
  authorizeAppointmentApprovalInTransaction,
  readStudentAppointmentsForScopeSyncInTransaction,
  resolveApprovalScope,
  syncStudentAppointmentsCollegeScopeFromUserProfile,
} from "./appointment_approval_service";
export {requestFirestoreBackup, refreshFirestoreBackupStatus, scheduledFirestoreBackup} from "./backup_management";
export {exportFirestoreBackupPage} from "./backup_export";
export {
  reassignCollegeCounselor,
  setStaffCollegeAssignments,
} from "./college_assignments_callable";
export {getStudentCaseHistory} from "./student_case_history_callable";
export {getCaseRemarks, saveCaseRemarks} from "./case_remarks_callable";
import {getApps, initializeApp} from "firebase-admin/app";
import {FieldPath, FieldValue, getFirestore, Timestamp} from "firebase-admin/firestore";
import {getMessaging} from "firebase-admin/messaging";
import {getAuth} from "firebase-admin/auth";
import {getDownloadURL, getStorage} from "firebase-admin/storage";
import {onDocumentCreated, onDocumentDeleted, onDocumentUpdated, onDocumentWritten} from "firebase-functions/v2/firestore";
import {HttpsError, onCall} from "firebase-functions/v2/https";
import {onSchedule} from "firebase-functions/v2/scheduler";
export {
  submitQuickAssessment,
  submitQuickAssessmentDev,
  submitFullAssessment,
  submitFullAssessmentDev,
  previewAssessmentDomain,
  previewAssessmentDomainDev,
} from "./assessment/submissions";
export {createMoodEntry, createMoodEntryDev} from "./mood_entries";

export {
  provisionAppUserProfile,
  provisionAppUserProfileDev,
  repairMyStudentCollege,
  repairMyStudentCollegeDev,
  cancelPendingRegistration,
  cancelPendingRegistrationDev,
  getAssessmentStatus,
  getAssessmentStatusDev,
} from "./account_integrity";
export {
  resolveSchoolIdAuthEmail,
  resolveSchoolIdAuthEmailDev,
  requestAdminPasswordReset,
  requestAdminPasswordResetDev,
  requestStaffEmailVerification,
  requestStaffEmailVerificationDev,
} from "./account_recovery";
import {assertNotFirstLogin, configuredSuperAdminUid, requireStaff, requireSuperAdmin, requireUid as requireAuthenticatedUser} from "./access";
import {assertForumTextAllowed} from "./secret_chat_publish";
export {addSecretChatComment, checkSecretChatText, createSecretChatPost} from "./secret_chat_publish";
export {moderateSecretChatContent, reportSecretChatContent} from "./secret_chat_reports";
import {notifyForumComment, notifyForumReaction} from "./forum_notifications";
export {notifyOnForumPostCreated, updateForumNotificationPreference} from "./forum_notifications";
import {createHash, randomBytes} from "node:crypto";
import {ACTOR_SCOPED_AUDIT_ACTIONS, AUDIT_ACTIONS, AUDIT_CATEGORIES, actorName, auditLogOwnerField, writeAudit, writeAuditBatch} from "./audit";
import {
  AppointmentSchedulingValidationError,
  formatAppointmentTime,
  validateAppointmentTimestamp,
} from "./appointment_scheduling";
import {
  AppointmentAvailabilityValidationError,
  canManagePaccAvailability,
  normalizePaccAvailabilityForRead,
  PaccAvailabilityConfig,
  previewPaccScheduleConflicts,
  resolvePaccSchedule,
  validatePaccAppointmentAvailability,
  validatePaccAvailabilityPayload,
} from "./appointment_availability";
import {
  APPOINTMENT_ACTIVE_STATUSES,
  canTransitionAppointment,
  canonicalAppointmentStatus,
} from "./appointment_lifecycle";
import {
  isAppointmentReminderEnabled,
  isReminderEligibleAppointmentStatus,
  REMINDER_ELIGIBLE_APPOINTMENT_STATUSES,
} from "./appointment_reminders";
import {createSelfCareReminderIfDue} from "./self_care_reminders";
import {appointmentBookingPolicy, bookingPolicyViolation} from "./appointment_policy";
import {appointmentCounselorScope, hasAssignedColleges} from "./appointment_approval";
import {
  appointmentEmail,
  appointmentPhone,
  boundedText,
  resolveAppointmentCourse,
  resolveAppointmentDepartment,
} from "./appointment_intake";
import {canBookFollowUpFromParent, isEligibleFollowUpParentStatus, validateCompletionInput, validateFollowUpOfferInput, validateRescheduleReason} from "./appointment_follow_up";
import {
  downloadSessionEvidenceFile,
  parseSessionEvidenceUpload,
  storeSessionEvidenceFile,
  validateSessionEvidence,
  validateSessionEvidenceDownloadRequest,
  verifySessionEvidenceObjects,
} from "./appointment_session_evidence";
export {
  aggregateMindAidFeedback,
  sendMindAidMessage,
  sendMindAidMessageDev,
} from "./mind_aid";
export {
  acknowledgeMindAidEmergencyAlert,
  resolveMindAidEmergencyAlert,
} from "./mind_aid_emergency";
export {getReportAnalytics} from "./report_generation";
export {
  generateEmotionalActivityAiBrief,
  saveEmotionalCampusContext,
} from "./emotional_activity_ai";
export {getAssessmentParticipantDirectory} from "./assessment_participant_directory";
export {
  importWalkInAppointments,
  listWalkInImports,
  deleteWalkInImport,
  archiveWalkInImport,
} from "./walk_in_import";
export {
  getCounselingPopulation,
  saveCounselingPopulation,
  getAcademicYears,
  createAcademicYear,
  activateAcademicYear,
  closeAcademicYear,
  voidAcademicYear,
} from "./counseling_population";
export {
  getStudentAcademicCalendar,
  getStudentAcademicCalendarDev,
} from "./student_academic_calendar";

if (!getApps().length) initializeApp();

const db = getFirestore();
const posts = db.collection("secret_chats");
const stats = db.collection("secret_chat_profile_stats");
const events = db.collection("_secret_chat_events");
const analyticsEvents = db.collection("_analytics_events");
const secretChatProfiles = db.collection("secret_chat_profiles");
const secretChatAliases = db.collection("secret_chat_aliases");
const publicUserIds = db.collection("user_public_ids");
const publicUserIdReservations = db.collection("public_user_id_reservations");
const portalAppointmentQueue = db.collection("appointment_queue");

const SECRET_CHAT_ALIAS_PATTERN = /^[A-Za-z0-9]+(?: [A-Za-z0-9]+)*$/;
const SECRET_CHAT_PHOTO_PATTERN = /^secret_chat_profiles\/([^/]+)\/avatar_[0-9]+\.(jpg|png)$/;
const MAX_SECRET_CHAT_PHOTO_BYTES = 5 * 1024 * 1024;

export function normalizeSecretChatAlias(value: unknown): string {
  if (typeof value !== "string") {
    throw new HttpsError("invalid-argument", "A public name is required.");
  }
  const alias = value.trim().replace(/\s+/g, " ");
  if (alias.length < 1 || alias.length > 30 || !SECRET_CHAT_ALIAS_PATTERN.test(alias)) {
    throw new HttpsError(
      "invalid-argument",
      "Use 1 to 30 letters, numbers, and single spaces only.",
    );
  }
  return alias;
}

export function isValidSecretChatPhotoPath(userId: string, photoPath: string): boolean {
  const match = SECRET_CHAT_PHOTO_PATTERN.exec(photoPath);
  return match !== null && match[1] === userId;
}

function callableProfile(
  snapshot: FirebaseFirestore.DocumentSnapshot,
): Record<string, unknown> {
  const profile = snapshot.data() ?? {};
  const timestamp = profile.updatedAt;
  return {
    userId: snapshot.id,
    alias: String(profile.alias ?? "Anonymous"),
    aliasKey: String(profile.aliasKey ?? ""),
    notificationsEnabled: profile.notificationsEnabled !== false,
    ...(typeof profile.photoUrl === "string" ? {photoUrl: profile.photoUrl} : {}),
    ...(typeof profile.photoPath === "string" ? {photoPath: profile.photoPath} : {}),
    ...(timestamp instanceof Timestamp ? {updatedAt: timestamp.toDate().toISOString()} : {}),
  };
}

export const saveSecretChatProfile = onCall(async (request) => {
  const userId = requireAuthenticatedUser(request);
  const alias = normalizeSecretChatAlias(request.data?.alias);
  await assertForumTextAllowed(alias, {userId, kind: "alias"});
  const aliasKey = alias.toLowerCase();
  const profileRef = secretChatProfiles.doc(userId);
  const aliasRef = secretChatAliases.doc(aliasKey);

  await db.runTransaction(async (transaction) => {
    const profileSnapshot = await transaction.get(profileRef);
    const aliasSnapshot = await transaction.get(aliasRef);
    const previousKey = String(profileSnapshot.data()?.aliasKey ?? "");
    const previousAliasRef = previousKey && previousKey !== aliasKey ?
      secretChatAliases.doc(previousKey) : null;
    const previousAliasSnapshot = previousAliasRef ?
      await transaction.get(previousAliasRef) : null;

    if (aliasSnapshot.exists && aliasSnapshot.data()?.userId !== userId) {
      throw new HttpsError("already-exists", "That Forum name is already taken.");
    }

    transaction.set(aliasRef, {
      userId,
      alias,
      updatedAt: FieldValue.serverTimestamp(),
    });
    transaction.set(profileRef, {
      userId,
      alias,
      aliasKey,
      createdAt: profileSnapshot.data()?.createdAt instanceof Timestamp ?
        profileSnapshot.data()?.createdAt : FieldValue.serverTimestamp(),
      updatedAt: FieldValue.serverTimestamp(),
    }, {merge: true});
    if (previousAliasRef && previousAliasSnapshot?.data()?.userId === userId) {
      transaction.delete(previousAliasRef);
    }
  });

  return {profile: callableProfile(await profileRef.get())};
});

export const finalizeSecretChatProfilePhoto = onCall(async (request) => {
  const userId = requireAuthenticatedUser(request);
  const photoPath = typeof request.data?.photoPath === "string" ?
    request.data.photoPath : "";
  if (!isValidSecretChatPhotoPath(userId, photoPath)) {
    throw new HttpsError("invalid-argument", "The profile photo path is invalid.");
  }

  const file = getStorage().bucket().file(photoPath);
  const [exists] = await file.exists();
  if (!exists) throw new HttpsError("not-found", "The uploaded photo was not found.");
  const [metadata] = await file.getMetadata();
  const size = Number(metadata.size ?? 0);
  if (size < 1 || size > MAX_SECRET_CHAT_PHOTO_BYTES ||
      (metadata.contentType !== "image/jpeg" && metadata.contentType !== "image/png")) {
    throw new HttpsError("invalid-argument", "The uploaded photo is not a valid JPEG or PNG.");
  }

  const profileRef = secretChatProfiles.doc(userId);
  const before = await profileRef.get();
  const existingData = before.data() ?? {};
  const existingAlias = typeof existingData.alias === "string" && existingData.alias.trim()
    ? existingData.alias.trim()
    : "Anonymous";
  const existingAliasKey = typeof existingData.aliasKey === "string" ? existingData.aliasKey : "";
  const photoUrl = await getDownloadURL(file);
  await profileRef.set({
    userId,
    alias: existingAlias,
    aliasKey: existingAliasKey,
    photoUrl,
    photoPath,
    ...(before.exists ? {} : {createdAt: FieldValue.serverTimestamp(), notificationsEnabled: true}),
    updatedAt: FieldValue.serverTimestamp(),
  }, {merge: true});
  const previousPath = existingData.photoPath;
  if (typeof previousPath === "string" && previousPath !== photoPath) {
    await getStorage().bucket().file(previousPath).delete({ignoreNotFound: true}).catch(() => undefined);
  }
  return {profile: callableProfile(await profileRef.get())};
});

export const removeSecretChatProfilePhoto = onCall(async (request) => {
  const userId = requireAuthenticatedUser(request);
  const profileRef = secretChatProfiles.doc(userId);
  const before = await profileRef.get();
  if (!before.exists) {
    throw new HttpsError("not-found", "The Forum Profile was not found.");
  }
  await profileRef.set({
    photoUrl: FieldValue.delete(),
    photoPath: FieldValue.delete(),
    updatedAt: FieldValue.serverTimestamp(),
  }, {merge: true});
  const previousPath = before.data()?.photoPath;
  if (typeof previousPath === "string") {
    await getStorage().bucket().file(previousPath).delete({ignoreNotFound: true}).catch(() => undefined);
  }
  return {profile: callableProfile(await profileRef.get())};
});

export const deleteSecretChatPost = onCall(async (request) => {
  const userId = requireAuthenticatedUser(request);
  const postId = typeof request.data?.postId === "string" ? request.data.postId.trim() : "";
  if (!postId || postId.length > 150 || postId.includes("/")) {
    throw new HttpsError("invalid-argument", "The Forum post ID is invalid.");
  }

  const postRef = posts.doc(postId);
  await db.runTransaction(async (transaction) => {
    const snapshot = await transaction.get(postRef);
    if (!snapshot.exists) {
      throw new HttpsError("not-found", "This Forum post no longer exists.");
    }
    if (snapshot.data()?.authorId !== userId) {
      throw new HttpsError("permission-denied", "Only the post owner can delete it.");
    }
    transaction.update(postRef, {
      moderationStatus: "deleting",
      updatedAt: FieldValue.serverTimestamp(),
    });
  });

  const [commentsSnapshot, interactionsSnapshot] = await Promise.all([
    db.collection("secret_chat_comments").where("postId", "==", postId).get(),
    db.collection("secret_chat_interactions").where("postId", "==", postId).get(),
  ]);
  await postRef.delete();
  const writer = db.bulkWriter();
  for (const document of commentsSnapshot.docs) writer.delete(document.ref);
  for (const document of interactionsSnapshot.docs) writer.delete(document.ref);
  await writer.close();
  return {deleted: true, postId};
});

function manilaDateKey(date: Date): string {
  return new Intl.DateTimeFormat("en-CA", {
    timeZone: "Asia/Manila",
    year: "numeric",
    month: "2-digit",
    day: "2-digit",
  }).format(date);
}

async function requireClinicalAppointmentStaff(
  uid: string,
): Promise<FirebaseFirestore.DocumentData> {
  const staff = await requireStaff(uid);
  if (staff.accessRole === "admin") {
    throw new HttpsError(
      "permission-denied",
      "Administrators have read-only access to appointments. Only assigned counselors can modify appointments.",
      {reason: "admin_read_only"},
    );
  }
  if (staff.accessRole !== "counselor") {
    throw new HttpsError(
      "permission-denied",
      "Counselor access is required for clinical appointment actions.",
    );
  }
  return staff;
}

function normalizedEmployeeId(value: unknown): string {
  const employeeId = requiredText(value, "Employee ID", 3, 40).toUpperCase().replace(/[^A-Z0-9]/g, "");
  if (employeeId.length < 3) throw new HttpsError("invalid-argument", "Enter a valid employee ID.");
  return employeeId;
}

const STAFF_ACCESS_ROLES = ["portalStaff", "counselor"] as const;
const STAFF_ACCOUNT_STATUSES = ["pending", "approved", "rejected", "disabled"] as const;

export const registerStaffAccount = onCall(async (request) => {
  const userId = requireAuthenticatedUser(request);
  const authUser = await getAuth().getUser(userId);
  const email = String(authUser.email ?? "").trim().toLowerCase();
  if (!email) throw new HttpsError("failed-precondition", "An email address is required.");
  if (!/^[^@\s]+@[^@\s]+\.[^@\s]+$/.test(email)) {
    throw new HttpsError("invalid-argument", "Enter a valid email address.");
  }
  const employeeId = requiredText(request.data?.employeeId, "Employee ID", 3, 40);
  const employeeIdKey = normalizedEmployeeId(employeeId);
  const firstName = requiredText(request.data?.firstName, "First name", 1, 80);
  const lastName = requiredText(request.data?.lastName, "Last name", 1, 80);
  const position = requiredText(request.data?.position, "Position", 2, 100);
  const requestedRole = String(request.data?.requestedRole ?? "").trim();
  if (!STAFF_ACCESS_ROLES.includes(requestedRole as typeof STAFF_ACCESS_ROLES[number])) {
    throw new HttpsError("invalid-argument", "Choose PACC Staff or Counselor.");
  }
  const userRef = db.collection("users").doc(userId);
  const reservationRef = db.collection("employee_id_reservations").doc(employeeIdKey);
  const requestRef = db.collection("staffAccessRequests").doc();

  await db.runTransaction(async (transaction) => {
    const [existing, reservation] = await Promise.all([
      transaction.get(userRef), transaction.get(reservationRef),
    ]);
    if (existing.exists) throw new HttpsError("already-exists", "An account profile already exists.");
    if (reservation.exists && reservation.data()?.userId !== userId) {
      throw new HttpsError("already-exists", "That employee ID is already registered.");
    }
    transaction.create(reservationRef, {userId, employeeId, createdAt: FieldValue.serverTimestamp()});
    transaction.create(userRef, {
      id: userId, email, firstName, lastName, name: `${firstName} ${lastName}`,
      employeeId, employeeIdKey, position, office: "PACC / Guidance Office",
      populationRole: "nonTeaching", declaredRole: "nonTeaching", role: "staff",
      accessRole: "appUser", staffAccountStatus: "pending", verificationStatus: "pending",
      requestedRole, requestedAccessRole: requestedRole, approvedRole: null,
      accessRequestId: requestRef.id,
      registrationStatus: "email_verification_required", accountStatus: "pending",
      profileVersion: 3, createdAt: FieldValue.serverTimestamp(), updatedAt: FieldValue.serverTimestamp(),
    });
    transaction.create(requestRef, {
      requestId: requestRef.id, applicantUserId: userId, firstName, lastName,
      employeeId, email, position, office: "PACC / Guidance Office", requestedRole,
      registrationStatus: "email_verification_required", submittedAt: FieldValue.serverTimestamp(),
      createdAt: FieldValue.serverTimestamp(), updatedAt: FieldValue.serverTimestamp(),
    });
    writeAudit(transaction, db, {actorId: userId, actorNameSnapshot: `${firstName} ${lastName}`,
      actorRoleSnapshot: "appUser", action: "STAFF_ACCESS_REQUEST_SUBMITTED",
      category: AUDIT_CATEGORIES.userManagement, targetType: "staff", targetId: userId,
      metadata: {after: {registrationStatus: "email_verification_required", requestedRole}, targetLabel: email}});
  });
  return {ok: true, requestId: requestRef.id, reference: `REQ-${requestRef.id.slice(0, 8).toUpperCase()}`};
});

// Firebase Auth is the authority for email ownership.  The browser calls this
// after a verification link is opened (and again on sign-in), allowing the
// portal profile to advance to admin review without trusting client data.
export const syncStaffEmailVerification = onCall(async (request) => {
  const userId = requireAuthenticatedUser(request);
  const authUser = await getAuth().getUser(userId);
  const target = db.collection("users").doc(userId);
  const profile = await target.get();
  if (!profile.exists || profile.data()?.staffAccountStatus == null) {
    throw new HttpsError("not-found", "PACC access request not found.");
  }
  if (!authUser.emailVerified) {
    return {emailVerified: false, registrationStatus: "email_verification_required"};
  }
  let notify = false;
  let requestId = "";
  let applicantName = "";
  let requestedRole = "portalStaff";
  await db.runTransaction(async (transaction) => {
    const before = await transaction.get(target);
    const data = before.data() ?? {};
    requestId = String(data.accessRequestId ?? "");
    applicantName = String(data.name ?? `${data.firstName ?? ""} ${data.lastName ?? ""}`).trim();
    requestedRole = String(data.requestedRole ?? "portalStaff");
    const status = String(data.registrationStatus ?? "");
    if (status === "email_verification_required") {
      notify = true;
      transaction.update(target, {
        verificationStatus: "verified",
        emailVerifiedAt: FieldValue.serverTimestamp(),
        registrationStatus: "pending_admin_review",
        accountStatus: "pending",
        updatedAt: FieldValue.serverTimestamp(),
      });
      if (requestId) {
        transaction.set(db.collection("staffAccessRequests").doc(requestId), {
          emailVerifiedAt: FieldValue.serverTimestamp(),
          registrationStatus: "pending_admin_review",
          updatedAt: FieldValue.serverTimestamp(),
        }, {merge: true});
      }
      writeAudit(transaction, db, {actorId: userId, actorNameSnapshot: applicantName || "PACC applicant",
        actorRoleSnapshot: "appUser", action: "STAFF_EMAIL_VERIFIED",
        category: AUDIT_CATEGORIES.userManagement, targetType: "staff", targetId: userId,
        metadata: {after: {registrationStatus: "pending_admin_review"}}});
    }
  });
  if (notify && requestId) {
    try {
      await notifyAccessRequestAdmins(requestId, applicantName || "A PACC applicant", requestedRole);
    } catch (error) {
      console.warn("Email verification was saved but administrator notification delivery failed.", error);
    }
  }
  return {emailVerified: true, registrationStatus: notify ? "pending_admin_review" : String(profile.data()?.registrationStatus ?? "pending_admin_review")};
});

export const reviewStaffRegistration = onCall(async (request) => {
  const actorId = requireAuthenticatedUser(request);
  const actor = await requireSuperAdmin(actorId);
  const targetUserId = requiredText(request.data?.userId, "User ID", 1, 128);
  const decision = String(request.data?.decision ?? (request.data?.approve === true ? "approve" : "reject"));
  const approve = decision === "approve";
  const moreInfo = decision === "more_information";
  const accessRole = String(request.data?.accessRole ?? "portalStaff");
  const reason = requiredText(request.data?.reason, "Reason", 3, 500);
  if (targetUserId === actorId) throw new HttpsError("permission-denied", "You cannot review yourself.");
  if ((approve || moreInfo) && !STAFF_ACCESS_ROLES.includes(accessRole as typeof STAFF_ACCESS_ROLES[number])) {
    throw new HttpsError("invalid-argument", "Choose Portal Staff or Counselor.");
  }
  const target = db.collection("users").doc(targetUserId);
  await db.runTransaction(async (transaction) => {
    const before = await transaction.get(target);
    if (!before.exists || !["pending_admin_review", "more_information_required"].includes(String(before.data()?.registrationStatus ?? "email_verification_required"))) {
      throw new HttpsError("failed-precondition", "This registration is no longer pending.");
    }
    if (approve) {
      const authUser = await getAuth().getUser(targetUserId);
      if (!authUser.emailVerified || before.data()?.emailVerifiedAt == null) {
        throw new HttpsError("failed-precondition", "The applicant must verify their email before approval.");
      }
    }
    const status = approve ? "approved" : moreInfo ? "more_information_required" : "rejected";
    transaction.update(target, {
      staffAccountStatus: approve ? "approved" : moreInfo ? "pending" : "rejected",
      accessRole: approve ? accessRole : "appUser", approvedRole: approve ? accessRole : null,
      registrationStatus: status, accountStatus: approve ? "active" : moreInfo ? "pending" : "disabled",
      verificationStatus: before.data()?.verificationStatus ?? "pending",
      approvedBy: approve ? actorId : null,
      approvedAt: approve ? FieldValue.serverTimestamp() : null,
      moreInformationReason: moreInfo ? reason : null, reviewReason: reason,
      updatedAt: FieldValue.serverTimestamp()});
    const requestId = String(before.data()?.accessRequestId ?? "");
    if (requestId) {
      transaction.set(db.collection("staffAccessRequests").doc(requestId), {
        registrationStatus: status, reviewedAt: FieldValue.serverTimestamp(), reviewedBy: actorId,
        approvedRole: approve ? accessRole : null, moreInformationReason: moreInfo ? reason : null,
        reviewReason: reason, updatedAt: FieldValue.serverTimestamp(),
      }, {merge: true});
    }
    writeAudit(transaction, db, {actorId, actorNameSnapshot: actorName(actor), actorRoleSnapshot: actor.accessRole,
      action: approve ? "STAFF_ACCESS_REQUEST_APPROVED" : moreInfo ? "STAFF_ACCESS_REQUEST_MORE_INFO_REQUIRED" : "STAFF_REGISTRATION_REJECTED",
      category: AUDIT_CATEGORIES.userManagement, targetType: "staff", targetId: targetUserId,
      metadata: {before: {registrationStatus: before.data()?.registrationStatus ?? "pending_review", accessRole: "appUser"}, after: {registrationStatus: status, approvedRole: approve ? accessRole : null}, reason}});
    if (approve) {
      writeAudit(transaction, db, {actorId, actorNameSnapshot: actorName(actor), actorRoleSnapshot: actor.accessRole,
        action: "STAFF_ROLE_ASSIGNED", category: AUDIT_CATEGORIES.userManagement, targetType: "staff", targetId: targetUserId,
        metadata: {requestedRole: before.data()?.requestedRole ?? "", approvedRole: accessRole, reason}});
      writeAudit(transaction, db, {actorId, actorNameSnapshot: actorName(actor), actorRoleSnapshot: actor.accessRole,
        action: "STAFF_ACCOUNT_ACTIVATED", category: AUDIT_CATEGORIES.userManagement, targetType: "staff", targetId: targetUserId,
        metadata: {approvedRole: accessRole, reason}});
    }
  });
  if (!approve) await getAuth().revokeRefreshTokens(targetUserId);
  if (approve || moreInfo) {
    const targetProfile = await target.get();
    const targetData = targetProfile.data() ?? {};
    try {
      await notifyAccessRequestApplicant(targetUserId, targetData, approve, moreInfo, accessRole, reason);
    } catch (error) {
      console.warn('Access decision was saved but applicant notification delivery failed.', error);
    }
  }
  return {ok: true};
});

export const setStaffAccountEnabled = onCall(async (request) => {
  const actorId = requireAuthenticatedUser(request);
  const actor = await requireSuperAdmin(actorId);
  const targetUserId = requiredText(request.data?.userId, "User ID", 1, 128);
  const enabled = request.data?.enabled === true;
  const reason = requiredText(request.data?.reason, "Reason", 3, 500);
  if (targetUserId === actorId || targetUserId === configuredSuperAdminUid()) {
    throw new HttpsError("permission-denied", "The super-administrator cannot be modified.");
  }
  const target = db.collection("users").doc(targetUserId);
  await db.runTransaction(async (transaction) => {
    const before = await transaction.get(target);
    if (!before.exists) throw new HttpsError("not-found", "Staff profile not found.");
    const previous = String(before.data()?.staffAccountStatus ?? "pending");
    if (!STAFF_ACCOUNT_STATUSES.includes(previous as typeof STAFF_ACCOUNT_STATUSES[number])) {
      throw new HttpsError("failed-precondition", "This is not a staff account.");
    }
    const status = enabled ? "approved" : "disabled";
    transaction.update(target, {staffAccountStatus: status, accessRole: enabled ? before.data()?.previousAccessRole ?? "portalStaff" : "appUser",
      previousAccessRole: enabled ? FieldValue.delete() : before.data()?.accessRole ?? "portalStaff", updatedAt: FieldValue.serverTimestamp()});
    writeAudit(transaction, db, {actorId, actorNameSnapshot: actorName(actor), actorRoleSnapshot: actor.accessRole,
      action: enabled ? "STAFF_ACCOUNT_REACTIVATED" : "STAFF_ACCOUNT_SUSPENDED",
      category: AUDIT_CATEGORIES.userManagement, targetType: "staff", targetId: targetUserId,
      metadata: {before: {staffAccountStatus: previous, accessRole: before.data()?.accessRole}, after: {staffAccountStatus: status}, reason}});
  });
  await getAuth().updateUser(targetUserId, {disabled: !enabled});
  if (!enabled) await getAuth().revokeRefreshTokens(targetUserId);
  return {ok: true};
});

export const bulkManageStaffAccounts = onCall(async (request) => {
  const actorId = requireAuthenticatedUser(request);
  const actor = await requireSuperAdmin(actorId);
  const rawIds = Array.isArray(request.data?.userIds) ? request.data.userIds : [];
  const userIds: string[] = Array.from(new Set<string>(rawIds.filter((value: unknown): value is string => typeof value === "string" && value.trim().length > 0)));
  const action = String(request.data?.action ?? "");
  const reason = requiredText(request.data?.reason, "Reason", 3, 500);
  if (userIds.length < 1 || userIds.length > 200) throw new HttpsError("invalid-argument", "Select between 1 and 200 staff accounts.");
  if (!["suspend", "reactivate"].includes(action)) throw new HttpsError("invalid-argument", "Choose a valid account action.");
  if (userIds.includes(actorId) || userIds.includes(configuredSuperAdminUid())) throw new HttpsError("permission-denied", "The super-administrator cannot be modified.");
  const refs = userIds.map((id) => db.collection("users").doc(id));
  await db.runTransaction(async (transaction) => {
    const snapshots = await Promise.all(refs.map((ref) => transaction.get(ref)));
    for (let index = 0; index < snapshots.length; index++) {
      const before = snapshots[index];
      if (!before.exists) throw new HttpsError("not-found", "One or more staff accounts could not be found.");
      const data = (before.data() ?? {}) as Record<string, unknown>;
      const previous = String(data.staffAccountStatus ?? "pending");
      if (!STAFF_ACCOUNT_STATUSES.includes(previous as typeof STAFF_ACCOUNT_STATUSES[number])) throw new HttpsError("failed-precondition", "Only staff accounts can be changed.");
      if (action === "suspend" && previous !== "approved") throw new HttpsError("failed-precondition", "Only active staff accounts can be suspended.");
      if (action === "reactivate" && previous !== "disabled") throw new HttpsError("failed-precondition", "Only suspended staff accounts can be reactivated.");
      const enabled = action === "reactivate";
      transaction.update(before.ref, {
        staffAccountStatus: enabled ? "approved" : "disabled",
        accessRole: enabled ? String(data.previousAccessRole ?? "portalStaff") : "appUser",
        previousAccessRole: enabled ? FieldValue.delete() : String(data.accessRole ?? "portalStaff"),
        accountStatus: enabled ? "active" : "suspended",
        updatedAt: FieldValue.serverTimestamp(),
      });
      writeAudit(transaction, db, {
        actorId, actorNameSnapshot: actorName(actor), actorRoleSnapshot: actor.accessRole,
        action: enabled ? "STAFF_ACCOUNT_REACTIVATED" : "STAFF_ACCOUNT_SUSPENDED",
        category: AUDIT_CATEGORIES.userManagement, targetType: "staff", targetId: before.id,
        metadata: {bulk: true, before: {staffAccountStatus: previous}, after: {staffAccountStatus: enabled ? "approved" : "disabled"}, reason},
      });
    }
  });
  await Promise.all(userIds.map((id) => action === "reactivate"
    ? getAuth().updateUser(id, {disabled: false})
    : getAuth().updateUser(id, {disabled: true}).then(() => getAuth().revokeRefreshTokens(id))));
  return {ok: true, affected: userIds.length};
});

function authMetadataTimestamp(value: string | undefined): Timestamp | null {
  if (!value) return null;
  const date = new Date(value);
  return Number.isNaN(date.getTime()) ? null : Timestamp.fromDate(date);
}

// The Admin SDK is the source of truth for sign-in metadata. This deliberately
// writes into the existing user profile, so the real-time User Management
// stream remains the single data source for the UI.
export const recordPortalSessionActivity = onCall(async (request) => {
  const userId = requireAuthenticatedUser(request);
  await requireStaff(userId);
  const authUser = await getAuth().getUser(userId);
  const lastSignInAt = authMetadataTimestamp(authUser.metadata.lastSignInTime);
  const profileRef = db.collection("users").doc(userId);
  await db.runTransaction(async (transaction) => {
    const profile = await transaction.get(profileRef);
    if (!profile.exists) return;
    const currentActive = profile.data()?.lastActiveAt;
    const activeMillis = currentActive instanceof Timestamp ? currentActive.toMillis() : 0;
    const values: Record<string, FirebaseFirestore.FieldValue | Timestamp> = {
      updatedAt: FieldValue.serverTimestamp(),
    };
    if (lastSignInAt) values.lastSignInAt = lastSignInAt;
    // Refresh application activity at most once per fifteen minutes. This
    // represents portal use, not merely Firebase credential authentication.
    if (Date.now() - activeMillis >= 15 * 60 * 1000) {
      values.lastActiveAt = FieldValue.serverTimestamp();
    }
    transaction.update(profileRef, values);
  });
  return {ok: true};
});

// One safe, idempotent migration for accounts created before portal activity
// tracking existed. It imports only Firebase Auth metadata and never invents a
// "last active" time for older accounts.
export const backfillStaffAccountAuthMetadata = onCall(async (request) => {
  const actorId = requireAuthenticatedUser(request);
  await requireSuperAdmin(actorId);
  const profiles = await db.collection("users").get();
  const staff = profiles.docs.filter((profile) => {
    const data = profile.data();
    return data.staffAccountStatus != null || ["portalStaff", "counselor", "admin"].includes(String(data.accessRole ?? ""));
  });
  let updated = 0;
  for (let start = 0; start < staff.length; start += 100) {
    const slice = staff.slice(start, start + 100);
    const result = await getAuth().getUsers(slice.map((profile) => ({uid: profile.id})));
    const authByUid = new Map(result.users.map((user) => [user.uid, user]));
    const batch = db.batch();
    let batchUpdates = 0;
    for (const profile of slice) {
      const authUser = authByUid.get(profile.id);
      const lastSignInAt = authMetadataTimestamp(authUser?.metadata.lastSignInTime);
      if (!lastSignInAt) continue;
      const current = profile.data().lastSignInAt;
      const currentMillis = current instanceof Timestamp ? current.toMillis() : 0;
      if (currentMillis === lastSignInAt.toMillis()) continue;
      batch.update(profile.ref, {lastSignInAt, updatedAt: FieldValue.serverTimestamp()});
      updated++;
      batchUpdates++;
    }
    if (batchUpdates > 0) await batch.commit();
  }
  return {ok: true, updated, scanned: staff.length};
});

const POPULATION_ROLES = ["student", "teaching", "nonTeaching"] as const;
const ACCESS_ROLES = ["appUser", "portalStaff", "counselor", "admin"] as const;
export type AccessRoleValue = typeof ACCESS_ROLES[number];
export const canReviewVerification = (role: string): boolean =>
  ["portalStaff", "counselor", "admin"].includes(role);
export const canAccessClinicalData = (role: string): boolean =>
  role === "counselor" || role === "admin";
export const canManageAccess = (role: string): boolean => role === "admin";

function requiredText(value: unknown, label: string, min: number, max: number): string {
  const text = typeof value === "string" ? value.trim() : "";
  if (text.length < min || text.length > max) {
    throw new HttpsError("invalid-argument", `${label} must be ${min}-${max} characters.`);
  }
  return text;
}

export function newPublicUserId(): string {
  const alphabet = "ABCDEFGHJKLMNPQRSTUVWXYZ23456789";
  const bytes = randomBytes(6);
  return `USR-${Array.from(bytes, (byte) => alphabet[byte % alphabet.length]).join("")}`;
}

async function ensurePublicUserId(userId: string): Promise<string> {
  const mappingRef = publicUserIds.doc(userId);
  const existing = await mappingRef.get();
  if (existing.exists) return String(existing.data()?.publicUserId ?? "");
  for (let attempt = 0; attempt < 12; attempt++) {
    const publicUserId = newPublicUserId();
    const reservationRef = publicUserIdReservations.doc(publicUserId);
    try {
      await db.runTransaction(async (transaction) => {
        const [mapping, reservation] = await Promise.all([
          transaction.get(mappingRef), transaction.get(reservationRef),
        ]);
        if (mapping.exists) return;
        if (reservation.exists) throw new Error("PUBLIC_ID_COLLISION");
        transaction.create(reservationRef, {userId, createdAt: FieldValue.serverTimestamp()});
        transaction.create(mappingRef, {publicUserId, createdAt: FieldValue.serverTimestamp()});
      });
      const saved = await mappingRef.get();
      if (saved.exists) return String(saved.data()?.publicUserId ?? publicUserId);
    } catch (error) {
      if (!(error instanceof Error) || error.message !== "PUBLIC_ID_COLLISION") throw error;
    }
  }
  throw new HttpsError("resource-exhausted", "Unable to allocate a public user ID.");
}

export const assignPublicIdOnUserCreate = onDocumentCreated("users/{userId}", async (event) => {
  const data = event.data?.data();
  if (!data || data.staffAccountStatus != null || data.accessRole === "admin") return;
  await ensurePublicUserId(event.params.userId);
});

export const listPublicAppUsers = onCall(async (request) => {
  const actorId = requireAuthenticatedUser(request);
  await requireSuperAdmin(actorId);
  const snapshots = await db.collection("users").get();
  const appUsers = snapshots.docs.filter((doc) => {
    const data = doc.data();
    return data.staffAccountStatus == null && data.accessRole !== "admin";
  });
  return {users: await Promise.all(appUsers.map(async (doc) => {
    const data = doc.data();
    const createdAt = data.createdAt instanceof Timestamp
      ? data.createdAt.toDate().toISOString()
      : typeof data.createdAt === "string" ? data.createdAt : null;
    return {
      userId: doc.id,
      publicUserId: await ensurePublicUserId(doc.id),
      populationRole: String(data.populationRole ?? data.declaredRole ?? data.role ?? ""),
      department: String(data.department ?? data.sector ?? ""),
      createdAt,
    };
  }))};
});

export const backfillPublicAppUserIds = onCall(async (request) => {
  const actorId = requireAuthenticatedUser(request);
  await requireSuperAdmin(actorId);
  const snapshots = await db.collection("users").get();
  const appUsers = snapshots.docs.filter((doc) => {
    const data = doc.data();
    return data.staffAccountStatus == null && data.accessRole !== "admin";
  });
  await Promise.all(appUsers.map((doc) => ensurePublicUserId(doc.id)));
  return {ok: true, processed: appUsers.length};
});

export const confirmSuperAdmin = onCall(async (request) => {
  const actorId = requireAuthenticatedUser(request);
  await requireSuperAdmin(actorId);
  return {isSuperAdmin: true};
});

export const completeAdminPasswordChange = onCall(async (request) => {
  const actorId = requireAuthenticatedUser(request);
  const actor = await requireStaff(actorId);
  const target = db.collection("users").doc(actorId);
  const audit = db.collection("admin_audit_logs").doc();
  await db.runTransaction(async (transaction) => {
    const profile = await transaction.get(target);
    if (!profile.exists) throw new HttpsError("not-found", "Portal account profile not found.");
    transaction.update(target, {mustChangePassword: false, passwordChangedAt: FieldValue.serverTimestamp(), updatedAt: FieldValue.serverTimestamp()});
    transaction.create(audit, {actorId, actorAccessRole: actor.accessRole, targetUserId: actorId,
      action: actor.accessRole === "admin" ? "initialAdminPasswordChanged" : "initialStaffPasswordChanged",
      reason: "Mandatory initial password change completed",
      before: {mustChangePassword: profile.data()?.mustChangePassword === true},
      after: {mustChangePassword: false}, createdAt: FieldValue.serverTimestamp()});
  });
  return {ok: true};
});

export const requestRoleCorrection = onCall(async (request) => {
  const userId = requireAuthenticatedUser(request);
  const requestedRole = String(request.data?.requestedRole ?? "");
  if (!POPULATION_ROLES.includes(requestedRole as typeof POPULATION_ROLES[number])) {
    throw new HttpsError("invalid-argument", "Choose a valid population role.");
  }
  const reason = requiredText(request.data?.reason, "Reason", 10, 500);
  const userRef = db.collection("users").doc(userId);
  const requestRef = db.collection("role_correction_requests").doc();
  await db.runTransaction(async (transaction) => {
    const user = await transaction.get(userRef);
    if (!user.exists) throw new HttpsError("not-found", "User profile not found.");
    const currentRole = String(user.data()?.populationRole ?? user.data()?.declaredRole ?? "");
    if (currentRole === requestedRole) {
      throw new HttpsError("failed-precondition", "This is already your current role.");
    }
    transaction.create(requestRef, {
      userId,
      currentRole,
      requestedRole,
      reason,
      status: "pending",
      createdAt: FieldValue.serverTimestamp(),
      updatedAt: FieldValue.serverTimestamp(),
    });
  });
  return {ok: true, requestId: requestRef.id};
});

export const reviewProfileVerification = onCall(async (request) => {
  const actorId = requireAuthenticatedUser(request);
  const actor = await requireStaff(actorId);
  const targetUserId = requiredText(request.data?.userId, "User ID", 1, 128);
  const decision = String(request.data?.decision ?? "");
  const reason = requiredText(request.data?.reason, "Reason", 3, 500);
  if (!["verified", "rejected", "needsReview"].includes(decision)) {
    throw new HttpsError("invalid-argument", "Choose a valid verification decision.");
  }
  if (actorId === targetUserId) {
    throw new HttpsError("permission-denied", "You cannot verify your own profile.");
  }
  const target = db.collection("users").doc(targetUserId);
  const audit = db.collection("role_audit_logs").doc();
  await db.runTransaction(async (transaction) => {
    const [before, apptsSnap] = await Promise.all([
      transaction.get(target),
      readStudentAppointmentsForScopeSyncInTransaction(transaction, targetUserId),
    ]);
    if (!before.exists) throw new HttpsError("not-found", "User profile not found.");
    const collegeId = String(before.data()?.collegeId ?? "");
    await applyStudentAppointmentsCollegeScopeInTransaction(transaction, apptsSnap, collegeId, decision, {reservedWrites: 2});
    transaction.update(target, {
      verificationStatus: decision,
      verifiedAt: decision === "verified" ? FieldValue.serverTimestamp() : null,
      verifiedBy: decision === "verified" ? actorId : "",
      profileVersion: 2,
      updatedAt: FieldValue.serverTimestamp(),
    });
    transaction.create(audit, {
      targetUserId,
      actorId,
      actorAccessRole: actor.accessRole,
      action: "verificationReviewed",
      reason,
      before: {verificationStatus: before.data()?.verificationStatus ?? "needsReview"},
      after: {verificationStatus: decision},
      createdAt: FieldValue.serverTimestamp(),
    });
  });
  return {ok: true};
});

export const reviewRoleCorrection = onCall(async (request) => {
  const actorId = requireAuthenticatedUser(request);
  const actor = await requireStaff(actorId);
  if (actor.accessRole !== "admin") {
    throw new HttpsError("permission-denied", "Administrator access is required.");
  }
  const requestId = requiredText(request.data?.requestId, "Request ID", 1, 128);
  const approve = request.data?.approve === true;
  const reason = requiredText(request.data?.reason, "Reason", 3, 500);
  const requestRef = db.collection("role_correction_requests").doc(requestId);
  const audit = db.collection("role_audit_logs").doc();
  await db.runTransaction(async (transaction) => {
    const correction = await transaction.get(requestRef);
    if (!correction.exists || correction.data()?.status !== "pending") {
      throw new HttpsError("failed-precondition", "This request is no longer pending.");
    }
    const targetUserId = String(correction.data()?.userId ?? "");
    if (targetUserId === actorId) {
      throw new HttpsError("permission-denied", "You cannot approve your own role change.");
    }
    const target = db.collection("users").doc(targetUserId);
    const [before, apptsSnap] = await Promise.all([
      transaction.get(target),
      approve ? readStudentAppointmentsForScopeSyncInTransaction(transaction, targetUserId) : Promise.resolve(null),
    ]);
    if (!before.exists) throw new HttpsError("not-found", "User profile not found.");
    const requestedRole = String(correction.data()?.requestedRole ?? "");
    if (approve) {
      await applyStudentAppointmentsCollegeScopeInTransaction(
        transaction,
        apptsSnap,
        String(before.data()?.collegeId ?? ""),
        "verified",
        {reservedWrites: 3},
      );
      transaction.update(target, {
        populationRole: requestedRole,
        declaredRole: requestedRole,
        verificationStatus: "verified",
        verifiedAt: FieldValue.serverTimestamp(),
        verifiedBy: actorId,
        profileVersion: 2,
        updatedAt: FieldValue.serverTimestamp(),
      });
    }
    transaction.update(requestRef, {
      status: approve ? "approved" : "rejected",
      reviewReason: reason,
      reviewedBy: actorId,
      reviewedAt: FieldValue.serverTimestamp(),
      updatedAt: FieldValue.serverTimestamp(),
    });
    transaction.create(audit, {
      targetUserId,
      actorId,
      actorAccessRole: actor.accessRole,
      action: approve ? "roleCorrectionApproved" : "roleCorrectionRejected",
      reason,
      requestId,
      before: {populationRole: before.data()?.populationRole ?? before.data()?.role ?? ""},
      after: {populationRole: approve ? requestedRole : before.data()?.populationRole ?? ""},
      createdAt: FieldValue.serverTimestamp(),
    });
  });
  return {ok: true};
});

export const assignAccessRole = onCall(async (request) => {
  const actorId = requireAuthenticatedUser(request);
  const actor = await requireSuperAdmin(actorId);
  const targetUserId = requiredText(request.data?.userId, "User ID", 1, 128);
  const accessRole = String(request.data?.accessRole ?? "");
  const reason = requiredText(request.data?.reason, "Reason", 3, 500);
  if (![...STAFF_ACCESS_ROLES, "appUser"].includes(accessRole as "portalStaff" | "counselor" | "appUser")) {
    throw new HttpsError("invalid-argument", "Choose Portal Staff, Counselor, or revoke access.");
  }
  if (targetUserId === actorId || targetUserId === configuredSuperAdminUid()) {
    throw new HttpsError("permission-denied", "The super-administrator cannot be modified.");
  }
  const target = db.collection("users").doc(targetUserId);
  await db.runTransaction(async (transaction) => {
    const before = await transaction.get(target);
    if (!before.exists) throw new HttpsError("not-found", "User profile not found.");
    transaction.update(target, {accessRole, profileVersion: 2, updatedAt: FieldValue.serverTimestamp()});
    writeAudit(transaction, db, {actorId, actorNameSnapshot: actorName(actor), actorRoleSnapshot: actor.accessRole,
      action: accessRole === "appUser" ? "STAFF_ACCESS_REVOKED" : "STAFF_ROLE_CHANGED",
      category: AUDIT_CATEGORIES.userManagement, targetType: "staff", targetId: targetUserId,
      metadata: {before: {accessRole: before.data()?.accessRole ?? "appUser"}, after: {accessRole}, reason}});
  });
  return {ok: true};
});

const AUDIT_CATEGORY_VALUES = Object.values(AUDIT_CATEGORIES);
const AUDIT_METADATA_KEYS = new Set([
  "before", "after", "reason", "format", "reportType", "academicYearId",
  "selectedDepartment", "dateRange", "targetLabel", "status",
]);

function safeAuditMetadata(value: unknown): Record<string, unknown> {
  if (!value || typeof value !== "object" || Array.isArray(value)) return {};
  const result: Record<string, unknown> = {};
  for (const [key, item] of Object.entries(value as Record<string, unknown>)) {
    if (!AUDIT_METADATA_KEYS.has(key)) continue;
    if (typeof item === "string" || typeof item === "number" || typeof item === "boolean") {
      result[key] = item;
    } else if (item && typeof item === "object" && !Array.isArray(item)) {
      const values: Record<string, unknown> = {};
      for (const [nestedKey, nestedValue] of Object.entries(item as Record<string, unknown>)) {
        if ((typeof nestedValue === "string" || typeof nestedValue === "number" || typeof nestedValue === "boolean") && nestedKey.length <= 50) values[nestedKey] = nestedValue;
      }
      result[key] = values;
    }
  }
  return result;
}

export const recordAuditEvent = onCall(async (request) => {
  const actorId = requireAuthenticatedUser(request);
  const actor = await requireStaff(actorId);
  const action = String(request.data?.action ?? "") as typeof AUDIT_ACTIONS[number];
  const category = String(request.data?.category ?? "");
  if (!AUDIT_ACTIONS.includes(action) || ACTOR_SCOPED_AUDIT_ACTIONS.includes(action)) {
    throw new HttpsError("invalid-argument", "Choose a valid audit action.");
  }
  if (!AUDIT_CATEGORY_VALUES.includes(category as typeof AUDIT_CATEGORY_VALUES[number])) throw new HttpsError("invalid-argument", "Choose a valid audit category.");
  const targetType = typeof request.data?.targetType === "string" ? request.data.targetType.trim().slice(0, 60) : undefined;
  const targetId = typeof request.data?.targetId === "string" ? request.data.targetId.trim().slice(0, 160) : undefined;
  const audit = db.collection("admin_audit_logs").doc();
  await audit.create({actorId, actorNameSnapshot: actorName(actor), actorRoleSnapshot: actor.accessRole,
    action, category, targetType: targetType || null, targetId: targetId || null,
    metadata: safeAuditMetadata(request.data?.metadata), sessionId: null,
    timestamp: FieldValue.serverTimestamp(), createdAt: FieldValue.serverTimestamp(),
    targetUserId: targetType === "staff" ? targetId : null});
  return {ok: true};
});


const AUDIT_FEED_ACTION_LABELS: Record<string, string> = {
  STAFF_SIGNED_IN: "Staff signed in",
  STAFF_SIGNED_OUT: "Staff signed out",
  PASSWORD_CHANGED: "Password changed",
  SESSION_REVOKED: "Session revoked",
  STAFF_ACCOUNT_VIEWED: "Staff account viewed",
  STAFF_ROLE_CHANGED: "Staff role changed",
  accessRoleAssigned: "Staff role changed",
  STAFF_ROLE_ASSIGNED: "Staff role assigned",
  STAFF_ACCESS_REVOKED: "Portal access revoked",
  STAFF_ACCOUNT_SUSPENDED: "Staff account suspended",
  staffAccountDisabled: "Staff account suspended",
  STAFF_ACCOUNT_REACTIVATED: "Staff account reactivated",
  staffAccountEnabled: "Staff account reactivated",
  STAFF_ACCOUNT_ACTIVATED: "Staff account activated",
  STAFF_REGISTRATION_APPROVED: "Staff registration approved",
  staffRegistrationApproved: "Staff registration approved",
  STAFF_REGISTRATION_REJECTED: "Staff registration rejected",
  staffRegistrationRejected: "Staff registration rejected",
  STAFF_ACCESS_REQUEST_SUBMITTED: "Staff access request submitted",
  STAFF_ACCESS_REQUEST_VIEWED: "Staff access request viewed",
  STAFF_ACCESS_REQUEST_MORE_INFO_REQUIRED: "More info requested on staff registration",
  STAFF_ACCESS_REQUEST_APPROVED: "Staff access request approved",
  STAFF_COLLEGE_ASSIGNMENTS_UPDATED: "Counselor college assignments updated",
  COLLEGE_COUNSELOR_TRANSFERRED: "College counselor transferred",
  staffOrganizationUpdated: "Staff organization assignment updated",
  STUDENT_PROFILE_VIEWED: "Student profile viewed",
  STUDENT_PERSONAL_INFO_VIEWED: "Student personal information viewed",
  COUNSELING_HISTORY_VIEWED: "Counseling case history viewed",
  CASE_REMARKS_VIEWED: "Clinical case remarks viewed",
  CASE_REMARKS_UPDATED: "Clinical case remarks updated",
  CLINICAL_ATTACHMENT_DOWNLOADED: "Clinical session attachment downloaded",
  ASSESSMENT_SUMMARY_VIEWED: "Assessment summary viewed",
  ASSESSMENT_HISTORY_VIEWED: "Assessment history viewed",
  APPOINTMENT_VIEWED: "Appointment viewed",
  APPOINTMENT_ADJUSTMENT_REQUESTED: "Appointment adjustment requested",
  APPOINTMENT_SCHEDULE_PROPOSED: "Appointment schedule proposed",
  APPOINTMENT_SCHEDULE_AGREED: "Appointment schedule agreed",
  APPOINTMENT_CONFIRMED: "Appointment confirmed",
  APPOINTMENT_RESCHEDULED: "Appointment rescheduled",
  APPOINTMENT_COMPLETED: "Appointment completed",
  APPOINTMENT_MARKED_NO_SHOW: "Appointment marked no-show",
  APPOINTMENT_CANCELLED: "Appointment cancelled",
  APPOINTMENTS_ARCHIVED: "Appointments archived",
  SCHEDULE_CREATED: "Counseling schedule created",
  SCHEDULE_UPDATED: "Counseling schedule updated",
  SCHEDULE_SLOT_CREATED: "Schedule slot created",
  SCHEDULE_SLOT_UPDATED: "Schedule slot updated",
  SCHEDULE_SLOT_REMOVED: "Schedule slot removed",
  COUNSELOR_AVAILABILITY_CHANGED: "Counselor availability changed",
  INQUIRY_VIEWED: "Inquiry viewed",
  INQUIRY_RESPONDED: "Inquiry reply sent",
  INQUIRY_STATUS_CHANGED: "Inquiry status updated",
  INQUIRY_RESOLVED: "Inquiry resolved",
  INQUIRY_ROUTED: "Inquiry routed",
  INQUIRY_ACKNOWLEDGED: "Inquiry acknowledged",
  INQUIRY_REASSIGNED: "Inquiry reassigned",
  INQUIRY_ESCALATED: "Inquiry escalated to counselor",
  INQUIRY_TAKEN_OVER: "Inquiry taken over",
  INQUIRY_SLA_UPDATED: "Inquiry SLA updated",
  REPORT_VIEWED: "Report viewed",
  REPORT_GENERATED: "Report generated",
  REPORT_EXPORTED_PDF: "Report exported (PDF)",
  REPORT_EXPORTED_CSV: "Report exported (CSV)",
  REPORT_EXPORTED_XLSX: "Report exported (Excel)",
  REPORT_PRINTED: "Report print requested",
  ACADEMIC_YEAR_CREATED: "Academic year created",
  ACADEMIC_YEAR_CLOSED: "Academic year closed",
  ACADEMIC_YEAR_CHANGED: "Active academic year changed",
  ACADEMIC_YEAR_VOIDED: "Academic year voided",
  ACADEMIC_YEAR_REINSTATED: "Academic year reinstated",
  POPULATION_SNAPSHOT_CREATED: "Population snapshot created",
  POPULATION_SNAPSHOT_UPDATED: "Population snapshot updated",
  STUDENT_ROSTER_IMPORTED: "Student roster imported",
  STUDENT_REQUIREMENT_ITEMS_SAVED: "Student requirement list saved",
  STUDENT_REQUIREMENT_MARKED: "Student requirement marked",
  STUDENT_REQUIREMENT_FILE_UPLOADED: "Student requirement file uploaded",
  STUDENT_REQUIREMENT_TRACK_SET: "Student requirement list changed",
  STUDENT_ACCOUNT_ACTIVATED: "Student account activated",
  STUDENT_CORRECTION_APPROVED: "Student correction request approved",
  STUDENT_CORRECTION_REJECTED: "Student correction request rejected",
  STUDENT_ROSTER_RECORD_UPDATED: "Student roster record updated",
  STUDENT_ROSTER_STATUS_CHANGED: "Student roster status changed",
  STUDENT_ACTIVATION_LOCK_RESET: "Student activation lock reset",
  STUDENT_LOGIN_RESENT: "Student login email resent",
  STUDENT_ACTIVATION_CODES_ISSUED: "Student activation codes issued",
  STUDENT_ACTIVATION_REVOKED: "Student activation revoked",
  STUDENT_INFO_REQUIREMENT_BACKFILLED: "Student info requirement backfilled",
  ACADEMIC_CATALOGUE_IMPORTED: "Academic catalogue imported",
  ACADEMIC_STRUCTURE_INITIALIZED: "Academic structure initialized",
  COLLEGE_CREATED: "College created",
  COLLEGE_UPDATED: "College updated",
  COLLEGE_ARCHIVED: "College archived",
  COLLEGE_RESTORED: "College restored",
  DEPARTMENT_CREATED: "Department created",
  DEPARTMENT_UPDATED: "Department updated",
  DEPARTMENT_ARCHIVED: "Department archived",
  DEPARTMENT_RESTORED: "Department restored",
  COURSE_CREATED: "Course created",
  COURSE_UPDATED: "Course updated",
  COURSE_ARCHIVED: "Course archived",
  COURSE_RESTORED: "Course restored",
  BACKUP_REQUESTED: "Database backup requested",
  BACKUP_COMPLETED: "Database backup completed",
  BACKUP_FAILED: "Database backup failed",
  BACKUP_SKIPPED: "Database backup skipped",
  BACKUP_EXPORT_STARTED: "Backup export started",
  BACKUP_EXPORT_COMPLETED: "Backup export completed",
  WALK_IN_APPOINTMENTS_IMPORTED: "Walk-in appointments imported",
  WALK_IN_IMPORT_DELETED: "Walk-in import deleted",
  WALK_IN_IMPORT_ARCHIVED: "Walk-in import archived",
  EMERGENCY_ALERT_ACKNOWLEDGED: "Emergency alert acknowledged",
  EMERGENCY_ALERT_RESOLVED: "Emergency alert resolved",
};

const AUDIT_FEED_CATEGORY_LABELS: Record<string, string> = {
  AUTHENTICATION: "Authentication",
  USER_MANAGEMENT: "User Management",
  PROFILING: "Profiling & Roster",
  APPOINTMENTS: "Appointments",
  SCHEDULE: "Schedule & Availability",
  INQUIRIES: "Inquiries",
  REPORTS: "Reports",
  SYSTEM: "System & Backups",
  SECURITY: "Security & Clinical Access",
};

function humanizeAuditFeedAction(action: string): string {
  const known = AUDIT_FEED_ACTION_LABELS[action];
  if (known) return known;
  return action
    .replace(/([a-z0-9])([A-Z])/g, "$1 $2")
    .replace(/[_\s-]+/g, " ")
    .trim();
}

function normalizeStaffAuditRole(rawRole: unknown): "admin" | "counselor" | "portalStaff" | "other" {
  const key = String(rawRole ?? "").trim().toLowerCase();
  if (!key) return "admin";
  if (key === "admin" || key === "super_admin" || key === "administrator") return "admin";
  if (key === "counselor" || key === "counsellor") return "counselor";
  if (key === "portalstaff" || key === "portal_staff" || key === "staff" || key === "pacc_staff" || key === "paacc_staff") return "portalStaff";
  return "other";
}

const AUDIT_FEED_PUBLIC_TARGETS = new Set(["staff", "colleges", "departments", "courses", "announcement"]);
const AUDIT_FEED_STATUS = /^[A-Za-z][A-Za-z0-9_-]{0,39}$/;

function sanitizeAuditMetadataForFeed(raw: unknown, targetType: string | null): Record<string, unknown> {
  if (!raw || typeof raw !== "object" || Array.isArray(raw)) return {};
  const data = raw as Record<string, unknown>;
  const clean: Record<string, unknown> = {};
  for (const key of ["status", "resolutionDisposition", "assignedRole"]) {
    const value = data[key];
    if (typeof value === "string" && AUDIT_FEED_STATUS.test(value)) clean[key] = value;
  }
  for (const key of ["size", "revision", "count"]) {
    const value = data[key];
    if (typeof value === "number" && Number.isSafeInteger(value) && value >= 0) clean[key] = value;
  }
  if (typeof data.active === "boolean") clean.active = data.active;
  if (["colleges", "departments", "courses"].includes(targetType ?? "") &&
      typeof data.code === "string" && /^[A-Z0-9_-]{1,30}$/.test(data.code)) clean.code = data.code;
  if (typeof data.attachmentPathHash === "string" && /^[a-f0-9]{16}$/.test(data.attachmentPathHash)) {
    clean.attachmentPathHash = data.attachmentPathHash;
  }
  for (const key of ["before", "after"]) {
    const value = data[key] as {active?: unknown; status?: unknown} | null | undefined;
    if (typeof value?.active === "boolean") clean[key] = {active: value.active};
    else if (typeof value?.status === "string" && AUDIT_FEED_STATUS.test(value.status)) {
      clean[key] = {status: value.status};
    }
  }
  return clean;
}

function redactAuditTargetId(targetType: string | null, targetId: unknown): string | null {
  const id = typeof targetId === "string" ? targetId.trim() : "";
  if (!id) return null;
  if (targetType && AUDIT_FEED_PUBLIC_TARGETS.has(targetType)) return id;
  if (targetType === "student" || targetType === "student_personal_info" || targetType === "student_roster") {
    return "student••••" + (id.length > 4 ? id.slice(-4) : "");
  }
  return null;
}

function auditFeedCursor(raw: unknown): [Timestamp, string] {
  try {
    if (typeof raw !== "string" || raw.length > 1600) throw new Error();
    const parsed: unknown = JSON.parse(raw);
    if (!Array.isArray(parsed) || parsed.length !== 3) throw new Error();
    const [seconds, nanoseconds, id] = parsed;
    if (!Number.isInteger(seconds) || !Number.isInteger(nanoseconds) ||
        typeof id !== "string" || !id || id.includes("/") || id === "." || id === "..") throw new Error();
    return [new Timestamp(seconds, nanoseconds), id];
  } catch {
    throw new HttpsError("invalid-argument", "Invalid activity log cursor.");
  }
}

export const getAuditLogPage = onCall(async (request) => {
  const actorId = requireAuthenticatedUser(request);
  if (actorId !== configuredSuperAdminUid() || (await requireStaff(actorId)).accessRole !== "admin") {
    throw new HttpsError("permission-denied", "Super-administrator access is required.");
  }
  const category = typeof request.data?.category === "string" ? request.data.category.trim() : "";
  const action = typeof request.data?.action === "string" ? request.data.action.trim() : "";
  const afterMillis = typeof request.data?.afterMillis === "number" ? request.data.afterMillis : null;
  const requestedPageSize = Number(request.data?.pageSize ?? 25);
  const pageSize = Number.isFinite(requestedPageSize) ? Math.min(Math.max(Math.trunc(requestedPageSize), 1), 50) : 25;

  if (Object.prototype.hasOwnProperty.call(request.data ?? {}, "targetUserId")) {
    const targetUserId = requiredText(request.data.targetUserId, "Target user", 1, 128);
    let query: FirebaseFirestore.Query = db.collection("admin_audit_logs")
      .where(auditLogOwnerField(action), "==", targetUserId).orderBy("createdAt", "desc").limit(pageSize);
    if (category) query = query.where("category", "==", category);
    if (action) query = query.where("action", "==", action);
    if (afterMillis != null) query = query.where("createdAt", ">=", Timestamp.fromMillis(afterMillis));
    if (typeof request.data?.beforeMillis === "number") query = query.startAfter(Timestamp.fromMillis(request.data.beforeMillis));
    const snapshot = await query.get();
    return {events: snapshot.docs.map((doc) => {
      const data = doc.data();
      const timestamp = data.timestamp instanceof Timestamp ? data.timestamp.toDate().toISOString() : data.createdAt instanceof Timestamp ? data.createdAt.toDate().toISOString() : null;
      return {id: doc.id, ...data, timestamp, createdAt: timestamp};
    }), hasMore: snapshot.size === pageSize};
  }

  // Admin-wide Activity Logs feed (monitoring Administrator, Counselor, and PACC Staff actions).
  const actorRoleFilter = typeof request.data?.actorRole === "string" ? request.data.actorRole.trim() : "";
  const filterActorId = typeof request.data?.filterActorId === "string" ? request.data.filterActorId.trim() : "";
  const search = typeof request.data?.search === "string" ? request.data.search.trim().toLowerCase() : "";
  const beforeMillis = typeof request.data?.beforeMillis === "number" ? request.data.beforeMillis : null;
  const parsedCursor = request.data?.cursor != null ? auditFeedCursor(request.data.cursor) : null;
  const batchLimit = Math.min(Math.max(pageSize * 6, 120), 400);

  let snapshot: FirebaseFirestore.QuerySnapshot;
  try {
    let query: FirebaseFirestore.Query = db.collection("admin_audit_logs")
      .orderBy("createdAt", "desc").orderBy(FieldPath.documentId(), "desc");
    if (afterMillis != null) query = query.where("createdAt", ">=", Timestamp.fromMillis(afterMillis));
    if (beforeMillis != null) query = query.where("createdAt", "<", Timestamp.fromMillis(beforeMillis + 1));
    if (parsedCursor != null) query = query.startAfter(...parsedCursor);
    snapshot = await query.limit(batchLimit).get();
  } catch (err: unknown) {
    const code = typeof err === "object" && err !== null && "code" in err ? (err as {code?: unknown}).code : undefined;
    const msg = err instanceof Error ? err.message : String(err ?? "");
    if (code !== 9 && code !== "failed-precondition" && !msg.toLowerCase().includes("index")) {
      throw err;
    }
    // Real Cloud Firestore single-field automatic indexes use (createdAt DESC, __name__ ASC)
    // unless a composite index on (createdAt DESC, __name__ DESC) is deployed. Fall back to
    // single-field orderBy("createdAt", "desc") with DocumentSnapshot cursor tie-breaking.
    let fallbackQuery: FirebaseFirestore.Query = db.collection("admin_audit_logs").orderBy("createdAt", "desc");
    if (afterMillis != null) fallbackQuery = fallbackQuery.where("createdAt", ">=", Timestamp.fromMillis(afterMillis));
    if (beforeMillis != null) fallbackQuery = fallbackQuery.where("createdAt", "<", Timestamp.fromMillis(beforeMillis + 1));
    if (parsedCursor != null) {
      const [cursorTs, cursorDocId] = parsedCursor;
      const cursorSnap = await db.collection("admin_audit_logs").doc(cursorDocId).get();
      fallbackQuery = cursorSnap.exists ? fallbackQuery.startAfter(cursorSnap) : fallbackQuery.startAfter(cursorTs);
    }
    snapshot = await fallbackQuery.limit(batchLimit).get();
  }
  const matched: Array<Record<string, unknown>> = [];
  let scanned = 0;

  for (const doc of snapshot.docs) {
    scanned++;
    const data = doc.data();
    const rawRole = data.actorRoleSnapshot ?? data.actorAccessRole ?? "";
    const normalizedRole = normalizeStaffAuditRole(rawRole);
    // Exclude non-staff (student/appUser) actors from the staff/counselor/admin audit feed.
    if (normalizedRole === "other") continue;
    if (actorRoleFilter && normalizedRole !== actorRoleFilter) continue;
    if (filterActorId && String(data.actorId ?? "") !== filterActorId) continue;
    const docCategory = String(data.category ?? "").trim() || "USER_MANAGEMENT";
    if (category && docCategory !== category) continue;
    const docAction = String(data.action ?? "").trim();
    if (action && docAction !== action) continue;

    const targetType = typeof data.targetType === "string" ? data.targetType.trim().toLowerCase() : null;
    const redactedTargetId = redactAuditTargetId(targetType, data.targetId ?? data.targetUserId);
    const roleLabel = normalizedRole === "admin" ? "Administrator" : normalizedRole === "counselor" ? "Counselor" : "PACC Staff";
    const actorNameVal = String(data.actorNameSnapshot ?? "").trim() || roleLabel;

    if (search) {
      const actionLabel = humanizeAuditFeedAction(docAction);
      const categoryLabel = AUDIT_FEED_CATEGORY_LABELS[docCategory.toUpperCase()] ?? docCategory;
      const haystack = `${actorNameVal} ${normalizedRole} ${roleLabel} ${docAction} ${actionLabel} ${docCategory} ${categoryLabel} ${data.targetType ?? ""} ${redactedTargetId ?? ""}`.toLowerCase();
      if (!haystack.includes(search)) continue;
    }

    const ts = data.createdAt instanceof Timestamp ? data.createdAt.toDate().toISOString() : data.timestamp instanceof Timestamp ? data.timestamp.toDate().toISOString() : null;
    matched.push({
      id: doc.id,
      actorId: String(data.actorId ?? ""),
      actorNameSnapshot: actorNameVal,
      actorRoleSnapshot: normalizedRole,
      action: docAction,
      category: docCategory,
      targetType,
      targetId: redactedTargetId,
      targetUserId: targetType === "staff" ? redactedTargetId : null,
      metadata: sanitizeAuditMetadataForFeed(data.metadata, targetType),
      timestamp: ts,
      createdAt: ts,
    });
    if (matched.length === pageSize) break;
  }

  const hasMore = snapshot.size === batchLimit || scanned < snapshot.size;
  const lastScanned = hasMore ? snapshot.docs[scanned - 1] : undefined;
  const time = lastScanned?.get("createdAt") as Timestamp | undefined;
  const nextCursor = lastScanned && time ? JSON.stringify([time.seconds, time.nanoseconds, lastScanned.id]) : null;
  return {events: matched, hasMore, nextCursor};
});

const DEFAULT_ACADEMIC_STRUCTURE: Record<string, string[]> = {
  "College of Accountancy and Business Administration": ["BS Accountancy", "BS Business Administration", "BS Management"],
  "College of Arts and Sciences / College of Arts and Languages": ["BA Communication / Mass Communication", "BA English", "BA Filipino", "BA Political Science", "BA Psychology"],
  "College of Information and Technology Education / College of Computer Studies": ["BS Information Technology", "Bachelor of Library and Information Science", "Associate in Computer Technology"],
  "College of Criminology": ["BS Criminology"],
  "College of Education / College of Teacher Education": ["Bachelor of Elementary Education - Preschool Ed, Primary Ed", "Bachelor of Secondary Education - English, Filipino, Mathematics, Science, Social Studies", "Bachelor in Physical Education", "Bachelor in Music", "Bachelor in Fine Arts"],
  "College of Engineering and Architecture": ["BS Architecture", "BS Civil Engineering", "BS Computer Engineering", "BS Electrical Engineering / Electronic Engineering", "BS Mechanical Engineering"],
  "College of Law": ["Juris Doctor"],
  "College of Nursing": ["BS Nursing"],
  "College of Pharmacy": ["BS Pharmacy"],
  "College of Science and Mathematics": ["BS Mathematics", "BS Biology / Natural Sciences"],
  "College of Social Work": ["BS Social Work"],
  "Graduate School / Institute of Graduate and Advanced Studies": ["Doctor of Education", "Master of Arts in Education - all major fields", "Master in Business Administration", "Master of Arts in Nursing"],
  "School of Hotel and Restaurant Services and Tourism Management": ["BS Hotel and Restaurant Management", "BS Tourism Management"],
  "School of Midwifery": ["Midwifery Program"],
};

export const initializeAcademicStructure = onCall(async (request) => {
  const actorId = requireAuthenticatedUser(request);
  const actor = await requireSuperAdmin(actorId);
  const colleges = await db.collection("colleges").limit(1).get();
  if (!colleges.empty) return {created: false, message: "Academic structure is already configured."};
  const batch = db.batch();
  for (const [collegeName, courseNames] of Object.entries(DEFAULT_ACADEMIC_STRUCTURE)) {
    const collegeId = `college-${collegeName.toLowerCase().replace(/[^a-z0-9]+/g, "-").replace(/^-|-$/g, "")}`;
    const departmentId = `${collegeId}-programs`;
    const collegeRef = db.collection("colleges").doc(collegeId);
    const departmentRef = db.collection("departments").doc(departmentId);
    batch.set(collegeRef, {name: collegeName, code: collegeId.replace("college-", "").slice(0, 12).toUpperCase(), normalizedName: collegeName.toLowerCase(), normalizedCode: collegeId, active: true, status: "ACTIVE", createdBy: actorId, updatedBy: actorId, createdAt: FieldValue.serverTimestamp(), updatedAt: FieldValue.serverTimestamp()});
    batch.set(departmentRef, {name: "Academic Programs", code: "PROGRAMS", collegeId, normalizedName: `${collegeName.toLowerCase()} academic programs`, normalizedCode: `${collegeId}-programs`, active: true, status: "ACTIVE", createdBy: actorId, updatedBy: actorId, createdAt: FieldValue.serverTimestamp(), updatedAt: FieldValue.serverTimestamp()});
    for (const courseName of courseNames) {
      const courseId = `${departmentId}-${courseName.toLowerCase().replace(/[^a-z0-9]+/g, "-").replace(/^-|-$/g, "")}`;
      batch.set(db.collection("courses").doc(courseId), {name: courseName, code: courseName.replace(/[^A-Za-z0-9]/g, "").slice(0, 12).toUpperCase(), normalizedName: courseName.toLowerCase(), normalizedCode: courseId, collegeId, departmentId, active: true, status: "ACTIVE", createdBy: actorId, updatedBy: actorId, createdAt: FieldValue.serverTimestamp(), updatedAt: FieldValue.serverTimestamp()});
    }
  }
  const collegeCount = Object.keys(DEFAULT_ACADEMIC_STRUCTURE).length;
  batch.create(db.collection("admin_audit_logs").doc(), {
    actorId,
    actorNameSnapshot: actorName(actor),
    actorRoleSnapshot: actor.accessRole,
    action: "ACADEMIC_STRUCTURE_INITIALIZED",
    category: AUDIT_CATEGORIES.system,
    targetType: "colleges",
    targetId: "default_catalogue",
    metadata: {colleges: collegeCount},
    sessionId: null,
    timestamp: FieldValue.serverTimestamp(),
    createdAt: FieldValue.serverTimestamp(),
    targetUserId: null,
  });
  await batch.commit();
  return {created: true, colleges: collegeCount};
});

export const saveOrganizationRecord = onCall(async (request) => {
  const actorId = requireAuthenticatedUser(request);
  const actor = await requireSuperAdmin(actorId);
  const kind = String(request.data?.kind ?? "");
  const collection = ({college: "colleges", department: "departments", course: "courses"} as const)[kind as "college" | "department" | "course"];
  if (!collection) throw new HttpsError("invalid-argument", "Choose a valid directory type.");
  const isUpdate = typeof request.data?.id === "string" && request.data.id.trim().length > 0;
  const recordId = isUpdate ? request.data.id.trim() : db.collection(collection).doc().id;
  const name = requiredText(request.data?.name, "Name", 2, 120);
  const code = requiredText(request.data?.code, "Code", 1, 30).toUpperCase();
  const active = request.data?.active !== false;
  const collegeId = kind !== "college" ? requiredText(request.data?.collegeId, "College", 1, 128) : "";
  const departmentId = kind === "course" ? requiredText(request.data?.departmentId, "Department", 1, 128) : "";
  if (kind !== "college") {
    const college = await db.collection("colleges").doc(collegeId).get();
    if (!college.exists || college.data()?.active !== true) {
      throw new HttpsError("failed-precondition", "Choose an active college.");
    }
  }
  if (kind === "course") {
    const department = await db.collection("departments").doc(departmentId).get();
    if (!department.exists || department.data()?.active !== true || department.data()?.collegeId !== collegeId) {
      throw new HttpsError("failed-precondition", "Choose a department under the selected college.");
    }
  }
  // Colleges are global, a department is unique within its college, and a COURSE is unique within its
  // college too — the roster import resolves a course inside a college, so two same-named courses in one
  // college could not be told apart, whatever departments they sit under. Codes stay collection-wide
  // unique because the roster import resolves a college or course by name OR code.
  let nameQuery = db.collection(collection).where("normalizedName", "==", name.toLowerCase());
  if (kind !== "college") nameQuery = nameQuery.where("collegeId", "==", collegeId);
  const duplicate = await nameQuery.limit(10).get();
  const duplicateCode = await db.collection(collection).where("normalizedCode", "==", code.toLowerCase()).limit(10).get();
  if (duplicate.docs.some((doc) => doc.id !== recordId) || duplicateCode.docs.some((doc) => doc.id !== recordId)) {
    throw new HttpsError("already-exists", `A ${kind} with that name already exists.`);
  }
  const batch = db.batch();
  batch.set(db.collection(collection).doc(recordId), {name, code, normalizedName: name.toLowerCase(), normalizedCode: code.toLowerCase(), active, status: active ? "ACTIVE" : "INACTIVE",
    ...(kind !== "college" ? {collegeId} : {}), ...(kind === "course" ? {departmentId} : {}), updatedBy: actorId, updatedAt: FieldValue.serverTimestamp(),
    ...(isUpdate ? {} : {createdBy: actorId, createdAt: FieldValue.serverTimestamp()})}, {merge: true});
  writeAuditBatch(batch, db, {
    actorId,
    actorNameSnapshot: actorName(actor),
    actorRoleSnapshot: actor.accessRole,
    action: `${kind.toUpperCase()}_${isUpdate ? "UPDATED" : "CREATED"}`,
    category: AUDIT_CATEGORIES.system,
    targetType: collection,
    targetId: recordId,
    metadata: {code, active, ...(collegeId ? {collegeId} : {}), ...(departmentId ? {departmentId} : {})},
  });
  await batch.commit();
  return {ok: true, id: recordId};
});

export const archiveOrganizationRecord = onCall(async (request) => {
  const actorId = requireAuthenticatedUser(request);
  const actor = await requireSuperAdmin(actorId);
  const kind = String(request.data?.kind ?? "");
  const collection = ({college: "colleges", department: "departments", course: "courses"} as const)[kind as "college" | "department" | "course"];
  const id = requiredText(request.data?.id, "Record", 1, 128);
  const archived = request.data?.archived === true;
  if (!collection) throw new HttpsError("invalid-argument", "Choose a valid academic structure type.");
  const ref = db.collection(collection).doc(id);
  const snapshot = await ref.get();
  if (!snapshot.exists) throw new HttpsError("not-found", "Academic structure record not found.");
  const data = snapshot.data() ?? {};
  if (archived && collection === "colleges") {
    const [departments, courses] = await Promise.all([
      db.collection("departments").where("collegeId", "==", id).where("active", "==", true).limit(1).get(),
      db.collection("courses").where("collegeId", "==", id).where("active", "==", true).limit(1).get(),
    ]);
    if (!departments.empty || !courses.empty) throw new HttpsError("failed-precondition", "Archive its active departments and courses first.");
  }
  if (archived && collection === "departments") {
    const courses = await db.collection("courses").where("departmentId", "==", id).where("active", "==", true).limit(1).get();
    if (!courses.empty) throw new HttpsError("failed-precondition", "Archive its active courses first.");
  }
  const batch = db.batch();
  batch.update(ref, {active: !archived, status: archived ? "ARCHIVED" : "ACTIVE", updatedBy: actorId, updatedAt: FieldValue.serverTimestamp()});
  writeAuditBatch(batch, db, {
    actorId,
    actorNameSnapshot: actorName(actor),
    actorRoleSnapshot: actor.accessRole,
    action: `${kind.toUpperCase()}_${archived ? "ARCHIVED" : "RESTORED"}`,
    category: AUDIT_CATEGORIES.userManagement,
    targetType: collection,
    targetId: id,
    metadata: {before: {active: data.active === true}, after: {active: !archived}},
  });
  await batch.commit();
  return {ok: true};
});

export const updateStaffOrganization = onCall(async (request) => {
  const actorId = requireAuthenticatedUser(request);
  const actor = await requireSuperAdmin(actorId);
  const targetUserId = requiredText(request.data?.userId, "User ID", 1, 128);
  const departmentId = requiredText(request.data?.departmentId, "Department", 1, 128);
  const collegeId = typeof request.data?.collegeId === "string" ? request.data.collegeId.trim() : "";
  const courseId = typeof request.data?.courseId === "string" ? request.data.courseId.trim() : "";
  const reason = requiredText(request.data?.reason, "Reason", 3, 500);
  const [department, course, target] = await Promise.all([
    db.collection("departments").doc(departmentId).get(),
    courseId ? db.collection("courses").doc(courseId).get() : Promise.resolve(null),
    db.collection("users").doc(targetUserId).get(),
  ]);
  if (!target.exists || !("staffAccountStatus" in (target.data() ?? {}))) throw new HttpsError("failed-precondition", "Only staff accounts can be updated.");
  if (!department.exists || department.data()?.active !== true) throw new HttpsError("failed-precondition", "Choose an active department.");
  if (course && (!course.exists || course.data()?.active !== true || course.data()?.collegeId !== collegeId)) {
    throw new HttpsError("failed-precondition", "Choose a course belonging to the selected college.");
  }
  await db.runTransaction(async (transaction) => {
    transaction.update(target.ref, {departmentId, collegeId, courseId, updatedAt: FieldValue.serverTimestamp()});
    transaction.create(db.collection("admin_audit_logs").doc(), {
      actorId,
      actorNameSnapshot: actorName(actor),
      actorRoleSnapshot: actor.accessRole,
      actorAccessRole: actor.accessRole,
      targetUserId,
      targetType: "staff",
      targetId: targetUserId,
      category: AUDIT_CATEGORIES.userManagement,
      action: "staffOrganizationUpdated",
      reason,
      before: {departmentId: target.data()?.departmentId ?? "", collegeId: target.data()?.collegeId ?? "", courseId: target.data()?.courseId ?? ""},
      after: {departmentId, collegeId, courseId},
      timestamp: FieldValue.serverTimestamp(),
      createdAt: FieldValue.serverTimestamp(),
    });
  });
  return {ok: true};
});

export function reactionDelta(before: unknown, after: unknown): number {
  return Number(after === true) - Number(before === true);
}

export function activeCommentDelta(before: unknown, after: unknown): number {
  return Number(after === "active") - Number(before === "active");
}

export const rebuildMySecretChatStats = onCall(async (request) => {
  assertNotFirstLogin(request);
  const userId = request.auth?.uid;
  if (!userId) throw new HttpsError("unauthenticated", "Sign in is required.");
  const statsRef = stats.doc(userId);
  if ((await statsRef.get()).exists) return {rebuilt: false};
  const snapshot = await posts.where("authorId", "==", userId).get();
  const totals = snapshot.docs.reduce((value, document) => {
    const post = document.data();
    value.reads += Number(post.readCount ?? 0);
    value.reactions += Number(post.likeCount ?? 0);
    value.comments += Number(post.commentCount ?? 0);
    return value;
  }, {reads: 0, reactions: 0, comments: 0});
  await db.runTransaction(async (transaction) => {
    if ((await transaction.get(statsRef)).exists) return;
    transaction.create(statsRef, {
      userId,
      ...totals,
      updatedAt: FieldValue.serverTimestamp(),
    });
  });
  return {rebuilt: true};
});

async function once(eventId: string, apply: (
  transaction: FirebaseFirestore.Transaction,
  marker: FirebaseFirestore.DocumentReference,
) => Promise<void>): Promise<void> {
  const marker = events.doc(eventId);
  await db.runTransaction(async (transaction) => {
    if ((await transaction.get(marker)).exists) return;
    await apply(transaction, marker);
    transaction.create(marker, {processedAt: FieldValue.serverTimestamp()});
  });
}

export const syncSecretChatInteraction = onDocumentWritten(
  {document: "secret_chat_interactions/{interactionId}", retry: true},
  async (event) => {
    if (!event.data) return;
    const before = event.data.before.data();
    const after = event.data.after.data();
    const postId = String(after?.postId ?? before?.postId ?? "");
    if (!postId) return;
    const reactionChange = reactionDelta(before?.liked, after?.liked);
    const firstRead = !(before?.readAt instanceof Timestamp) && after?.readAt instanceof Timestamp;
    if (reactionChange === 0 && !firstRead) return;

    let reactionNotifyTarget: {authorId: string; preview: string; forumTopic: string | null} | null = null;
    await once(`interaction_${event.id}`, async (transaction, marker) => {
      const postRef = posts.doc(postId);
      const postSnapshot = await transaction.get(postRef);
      if (!postSnapshot.exists) return;
      const post = postSnapshot.data()!;
      const authorId = String(post.authorId ?? "");
      if (!authorId) return;
      const statsRef = stats.doc(authorId);
      await transaction.get(statsRef);
      const readerId = String(after?.userId ?? "");
      const readDelta = firstRead && readerId !== authorId ? 1 : 0;
      if (reactionChange === 1 && readerId && readerId !== authorId) {
        reactionNotifyTarget = {
          authorId,
          preview: String(post.message ?? ""),
          forumTopic: typeof post.openForumTopic === "string" ? post.openForumTopic : null,
        };
      }
      transaction.set(postRef, {
        likeCount: FieldValue.increment(reactionChange),
        readCount: FieldValue.increment(readDelta),
        updatedAt: FieldValue.serverTimestamp(),
      }, {merge: true});
      transaction.set(statsRef, {
        userId: authorId,
        reactions: FieldValue.increment(reactionChange),
        reads: FieldValue.increment(readDelta),
        comments: FieldValue.increment(0),
        updatedAt: FieldValue.serverTimestamp(),
      }, {merge: true});
    });

    const actorId = String(after?.userId ?? "");
    const notifyTarget = reactionNotifyTarget as {
      authorId: string;
      preview: string;
      forumTopic: string | null;
    } | null;
    if (notifyTarget && actorId) {
      await notifyForumReaction({
        db,
        postId,
        postAuthorId: notifyTarget.authorId,
        postPreview: notifyTarget.preview,
        actorId,
        forumTopic: notifyTarget.forumTopic,
      }).catch((error) => console.warn("Forum reaction notification failed.", error));
    }
  },
);

export const syncSecretChatComment = onDocumentWritten(
  {document: "secret_chat_comments/{commentId}", retry: true},
  async (event) => {
    if (!event.data) return;
    const before = event.data.before.data();
    const after = event.data.after.data();
    const wasActive = before?.moderationStatus === "active";
    const isActive = after?.moderationStatus === "active";
    const delta = activeCommentDelta(
      wasActive ? "active" : undefined,
      isActive ? "active" : undefined,
    );
    const postId = String(after?.postId ?? before?.postId ?? "");
    if (!postId || delta === 0) return;

    let commentNotifyTarget: {authorId: string; forumTopic: string | null} | null = null;
    await once(`comment_${event.id}`, async (transaction, marker) => {
      const postRef = posts.doc(postId);
      const postSnapshot = await transaction.get(postRef);
      if (!postSnapshot.exists) return;
      const postData = postSnapshot.data()!;
      const authorId = String(postData.authorId ?? "");
      if (!authorId) return;
      const statsRef = stats.doc(authorId);
      await transaction.get(statsRef);
      if (!before && isActive) {
        commentNotifyTarget = {
          authorId,
          forumTopic: typeof postData.openForumTopic === "string" ? postData.openForumTopic : null,
        };
      }
      transaction.set(postRef, {
        commentCount: FieldValue.increment(delta),
        updatedAt: FieldValue.serverTimestamp(),
      }, {merge: true});
      transaction.set(statsRef, {
        userId: authorId,
        comments: FieldValue.increment(delta),
        reactions: FieldValue.increment(0),
        reads: FieldValue.increment(0),
        updatedAt: FieldValue.serverTimestamp(),
      }, {merge: true});
    });

    const commentAuthorId = String(after?.authorId ?? "");
    const notifyCommentTarget = commentNotifyTarget as {
      authorId: string;
      forumTopic: string | null;
    } | null;
    if (notifyCommentTarget && commentAuthorId && commentAuthorId !== notifyCommentTarget.authorId) {
      await notifyForumComment({
        db,
        postId,
        commentId: event.params.commentId,
        postAuthorId: notifyCommentTarget.authorId,
        commentPreview: String(after?.message ?? ""),
        actorId: commentAuthorId,
        forumTopic: notifyCommentTarget.forumTopic,
      }).catch((error) => console.warn("Forum comment notification failed.", error));
    }
  },
);

export const removeDeletedPostStats = onDocumentDeleted(
  {document: "secret_chats/{postId}", retry: true},
  async (event) => {
    const post = event.data?.data();
    const authorId = String(post?.authorId ?? "");
    if (!authorId) return;
    await once(`post_delete_${event.id}`, async (transaction, marker) => {
      const statsRef = stats.doc(authorId);
      await transaction.get(statsRef);
      transaction.set(statsRef, {
        userId: authorId,
        reactions: FieldValue.increment(-Number(post?.likeCount ?? 0)),
        comments: FieldValue.increment(-Number(post?.commentCount ?? 0)),
        reads: FieldValue.increment(-Number(post?.readCount ?? 0)),
        updatedAt: FieldValue.serverTimestamp(),
      }, {merge: true});
    });
  },
);

export const aggregateUserActivity = onDocumentCreated(
  {document: "user_activities/{activityId}", retry: true},
  async (event) => {
    const activity = event.data?.data();
    const userId = String(activity?.userId ?? "");
    const type = String(activity?.type ?? "unknown").replace(/[^A-Za-z0-9_]/g, "_");
    if (!userId) return;
    const occurred = activity?.createdAt instanceof Timestamp ? activity.createdAt.toDate() : new Date();
    const dateKey = manilaDateKey(occurred);
    const marker = analyticsEvents.doc(event.params.activityId);
    const day = db.collection("analytics_daily").doc(dateKey);
    const dailyUser = day.collection("users").doc(userId);

    await db.runTransaction(async (transaction) => {
      if ((await transaction.get(marker)).exists) return;
      const isNewDailyUser = !(await transaction.get(dailyUser)).exists;
      transaction.set(day, {
        dateKey,
        eventCount: FieldValue.increment(1),
        activeUserCount: FieldValue.increment(isNewDailyUser ? 1 : 0),
        [`activityCounts.${type}`]: FieldValue.increment(1),
        updatedAt: FieldValue.serverTimestamp(),
      }, {merge: true});
      transaction.set(dailyUser, {
        userId,
        lastActivityType: type,
        lastActiveAt: activity?.createdAt ?? FieldValue.serverTimestamp(),
        updatedAt: FieldValue.serverTimestamp(),
      }, {merge: true});
      transaction.create(marker, {
        activityId: event.params.activityId,
        userId,
        dateKey,
        processedAt: FieldValue.serverTimestamp(),
      });
    });
  },
);

type PortalNotificationKind = "appointment" | "inquiry";

const NOTIFICATION_ARCHIVE_AFTER_DAYS = 30;
const NOTIFICATION_DELETE_AFTER_DAYS = 90;
const DAY_MILLIS = 24 * 60 * 60 * 1000;

export function notificationArchiveAtMillis(readAtMillis: number): number {
  return readAtMillis + NOTIFICATION_ARCHIVE_AFTER_DAYS * DAY_MILLIS;
}

export function notificationDeleteAtMillis(archivedAtMillis: number): number {
  return archivedAtMillis + NOTIFICATION_DELETE_AFTER_DAYS * DAY_MILLIS;
}

export function isNormalNotificationType(type: unknown): boolean {
  return type === "appointment" || type === "inquiry";
}

export const managePortalNotification = onCall(async (request) => {
  assertNotFirstLogin(request);
  const uid = request.auth?.uid;
  if (!uid) throw new HttpsError("unauthenticated", "Sign in is required.");
  const rawIds = Array.isArray(request.data?.notificationIds)
    ? request.data.notificationIds
    : [request.data?.notificationId];
  const notificationIds: string[] = Array.from(
    new Set<string>(rawIds.map((id: unknown) => String(id ?? "").trim())),
  );
  const action = String(request.data?.action ?? "");
  if (notificationIds.length < 1 || notificationIds.length > 200 || notificationIds.some((id) => id.length > 180 || id.includes("/"))) {
    throw new HttpsError("invalid-argument", "Choose a valid notification.");
  }
  if (!["archive", "restore", "delete"].includes(action)) {
    throw new HttpsError("invalid-argument", "Choose a valid notification action.");
  }
  const refs = notificationIds.map((id) => db.collection("notifications").doc(id));
  await db.runTransaction(async (transaction) => {
    const snapshots = await Promise.all(refs.map((ref) => transaction.get(ref)));
    for (const [index, snapshot] of snapshots.entries()) {
      if (!snapshot.exists) throw new HttpsError("not-found", "A notification no longer exists.");
      const data = snapshot.data() ?? {};
      if (data.userId !== uid || data.audience !== "portal") {
        throw new HttpsError("permission-denied", "You cannot manage this notification.");
      }
      if (data.type === "mind_aid_emergency") {
        const alertId = String(data.emergencyAlertId ?? "");
        const alert = alertId ? await transaction.get(db.collection("mind_aid_emergency_alerts").doc(alertId)) : null;
        if (!alert || !alert.exists || alert.data()?.status !== "resolved") {
          throw new HttpsError("failed-precondition", "Open emergency alerts cannot be archived or deleted.");
        }
      }
      const ref = refs[index];
      if (action === "restore") {
        if (data.archivedAt) transaction.update(ref, {
          archivedAt: null,
          expiresAt: null,
          archiveEligibleAt: null,
        });
      } else {
        if (!data.readAt && !data.resolvedAt) {
          throw new HttpsError("failed-precondition", "Open notifications before clearing them.");
        }
        if (action === "delete") {
          transaction.delete(ref);
        } else if (!data.archivedAt) {
          const archivedAt = Timestamp.now();
          transaction.update(ref, {
            archivedAt,
            archiveEligibleAt: null,
            expiresAt: Timestamp.fromMillis(notificationDeleteAtMillis(archivedAt.toMillis())),
          });
        }
      }
    }
  });
  return {success: true, affected: notificationIds.length};
});

export function portalNotificationPayload(
  kind: PortalNotificationKind,
  recipientId: string,
  recordId: string,
): Record<string, unknown> {
  const isAppointment = kind === "appointment";
  return {
    userId: recipientId,
    type: kind,
    audience: "portal",
    title: isAppointment ? "New counseling appointment" : "New inquiry",
    body: isAppointment ?
      "A new counseling appointment is ready for review." :
      "A new inquiry is ready for review.",
    ...(isAppointment ? {appointmentId: recordId} : {inquiryId: recordId}),
    createdAt: FieldValue.serverTimestamp(),
    readAt: null,
    resolvedAt: null,
    archiveEligibleAt: null,
    archivedAt: null,
    expiresAt: null,
  };
}

async function notifyClinicalStaff(
  kind: PortalNotificationKind,
  recordId: string,
): Promise<void> {
  let recipientIds: string[];
  if (kind === "appointment") {
    const appt = await db.doc(`appointments/${recordId}`).get();
    if (!appt.exists) return;
    recipientIds = await appointmentPortalRecipients(String(appt.data()?.userId ?? ""));
  } else {
    const staff = await db.collection("users")
      .where("accessRole", "in", ["portalStaff", "counselor", "admin"])
      .get();
    recipientIds = staff.docs.map((recipient) => recipient.id);
  }
  await Promise.all(recipientIds.map(async (recipientId) => {
    const notificationId = `portal_${kind}_${recordId}_${recipientId}`;
    try {
      await db.collection("notifications").doc(notificationId).create(
        portalNotificationPayload(kind, recipientId, recordId),
      );
    } catch (error: unknown) {
      const code = typeof error === "object" && error !== null && "code" in error ?
        String((error as {code?: unknown}).code) : "";
      if (code !== "6" && code !== "already-exists") throw error;
    }
  }));
}

async function notifyAccessRequestAdmins(
  requestId: string,
  applicantName: string,
  requestedRole: string,
): Promise<void> {
  const admins = await db.collection("users").where("accessRole", "==", "admin").get();
  await Promise.all(admins.docs.map(async (admin) => {
    const notificationId = `access_request_${requestId}_${admin.id}`;
    try {
      await db.collection("notifications").doc(notificationId).create({
        userId: admin.id,
        audience: "portal",
        type: "access_request",
        title: "New PACC access request",
        body: `${applicantName} requested ${requestedRole === "counselor" ? "Counselor" : "PACC Staff"} access.`,
        accessRequestId: requestId,
        createdAt: FieldValue.serverTimestamp(),
        readAt: null,
        resolvedAt: null,
        archiveEligibleAt: null,
        archivedAt: null,
        expiresAt: null,
      });
    } catch (error: unknown) {
      const code = typeof error === "object" && error !== null && "code" in error ?
        String((error as {code?: unknown}).code) : "";
      if (code !== "6" && code !== "already-exists") throw error;
    }
  }));
}

async function notifyAccessRequestApplicant(
  userId: string,
  profile: FirebaseFirestore.DocumentData,
  approved: boolean,
  moreInfo: boolean,
  approvedRole: string,
  reason: string,
): Promise<void> {
  const requestId = String(profile.accessRequestId ?? userId);
  const roleLabel = approvedRole === "counselor" ? "Counselor" : "PACC Staff";
  await db.collection("notifications").doc(`access_request_status_${requestId}_${profile.registrationStatus ?? "updated"}`).set({
    userId,
    audience: "portal",
    type: "access_request",
    title: approved ? "PACC portal access approved" : "More information is required",
    body: approved
      ? `Your PACC portal access is active. Approved role: ${roleLabel}.`
      : `Please review your PACC access request. ${reason}`,
    accessRequestId: requestId,
    createdAt: FieldValue.serverTimestamp(),
    readAt: null,
    resolvedAt: null,
    archiveEligibleAt: null,
    archivedAt: null,
    expiresAt: null,
    status: approved ? "approved" : moreInfo ? "more_information_required" : "pending_review",
  });
}

export const notifyPortalOfAppointment = onDocumentCreated(
  {document: "appointments/{appointmentId}", retry: true},
  async (event) => notifyClinicalStaff("appointment", event.params.appointmentId),
);

// Keep the non-clinical PACC queue current without granting portal staff a
// direct read of sensitive appointment documents.
export const syncPortalAppointmentQueue = onDocumentWritten(
  {document: "appointments/{appointmentId}", retry: true},
  async (event) => {
    await projectCurrentAppointment(event.params.appointmentId);
  },
);

// Eventual-consistency fallback for authorized out-of-band `users/{userId}` edits.
// Callable-driven profile/roster updates sync appointment projections atomically
// inside the same transaction; this async trigger reconciles from the live
// `users/{userId}` document inside a transaction so delayed or out-of-order
// events can never overwrite newer profile or revocation state.
export const syncStudentAppointmentCollegeScope = onDocumentWritten(
  {document: "users/{userId}", retry: true},
  async (event) => {
    const before = event.data?.before.data();
    const after = event.data?.after.data();
    if (!after) return;
    const beforeCollege = typeof before?.collegeId === "string" ? before.collegeId.trim() : "";
    const afterCollege = typeof after.collegeId === "string" ? after.collegeId.trim() : "";
    const beforeStatus = typeof before?.verificationStatus === "string" ? before.verificationStatus.trim() : "";
    const afterStatus = typeof after.verificationStatus === "string" ? after.verificationStatus.trim() : "";
    if (before && beforeCollege === afterCollege && beforeStatus === afterStatus) return;
    await syncStudentAppointmentsCollegeScopeFromUserProfile(event.params.userId);
  },
);

export const notifyPortalOfStudentAppointmentAction = onDocumentUpdated(
  {document: "appointments/{appointmentId}", retry: true},
  async (event) => {
    const before = event.data?.before.data() ?? {};
    const after = event.data?.after.data() ?? {};
    // New agreement transactions already persist their notification intents.
    if (typeof after.agreementRequestId === "string" && after.agreementRequestId !== before.agreementRequestId) return;
    const beforeStatus = canonicalAppointmentStatus(before.status);
    const afterStatus = canonicalAppointmentStatus(after.status);
    const isStudentProposal = afterStatus === "reschedule_proposed" && after.proposedBy === "student";
    const isStudentCancellation = afterStatus === "cancelled" && after.cancelledBy === after.userId;
    const isStudentScheduleEdit = afterStatus === "requested" && typeof after.studentScheduleRequestId === "string" && after.studentScheduleRequestId !== before.studentScheduleRequestId;
    const acceptedCounselorProposal = beforeStatus === "reschedule_proposed" && before.proposedBy === "counselor" && afterStatus === "confirmed";
    if (!isStudentProposal && !isStudentCancellation && !acceptedCounselorProposal && !isStudentScheduleEdit) return;
    const label = isStudentProposal || isStudentScheduleEdit ? "Schedule change requested" : isStudentCancellation ? "Appointment cancelled by student" : "Schedule change accepted";
    const recipientIds = await appointmentPortalRecipients(String(after.userId ?? ""));
    await Promise.all(recipientIds.map(async (recipientId) => {
      const ref = db.collection("notifications").doc(`portal_appointment_action_${event.params.appointmentId}_${isStudentScheduleEdit ? after.studentScheduleRequestId : afterStatus}_${recipientId}`);
      await db.runTransaction(async (tx) => {
        const current = await tx.get(db.doc(`appointments/${event.params.appointmentId}`));
        const existing = await tx.get(ref);
        const data = current.data();
        if (!data || existing.exists || canonicalAppointmentStatus(data.status) !== afterStatus ||
            data.scheduleRevision !== after.scheduleRevision ||
            data.studentScheduleRequestId !== after.studentScheduleRequestId ||
            !(data.scheduledAt instanceof Timestamp) || !(after.scheduledAt instanceof Timestamp) ||
            !data.scheduledAt.isEqual(after.scheduledAt)) return;
        tx.create(ref, {userId: recipientId, audience: "portal", type: "appointment", appointmentId: current.id,
          title: label, body: "An appointment schedule was updated. Open the current appointment to review its latest status.",
          scheduleRevision: data.scheduleRevision ?? null, scheduledAt: data.scheduledAt,
          expectedStatus: afterStatus, studentScheduleRequestId: data.studentScheduleRequestId ?? null,
          createdAt: FieldValue.serverTimestamp(), readAt: null});
      });
    }));
  },
);

// New inquiries are routed to the staff assigned to the student's verified
// college (or to super-admin triage) instead of notifying every portal
// account. The export name is kept so the deployed trigger is replaced in place.
export const notifyPortalOfInquiry = onDocumentCreated(
  {document: "inquiries/{inquiryId}", region: "asia-east1", retry: true},
  async (event) => {
    await routeInquiry(event.params.inquiryId);
  },
);

export const syncInquiryStatusOnWrite = onDocumentWritten(
  {document: "inquiries/{inquiryId}", region: "asia-east1", retry: true},
  async (event) => {
    await syncInquiryStatusProjection(event.params.inquiryId);
    await projectCurrentTestingInquiry(event.params.inquiryId);
  },
);

export const scheduleReadNotificationArchive = onDocumentUpdated(
  {document: "notifications/{notificationId}", retry: true},
  async (event) => {
    const change = event.data;
    if (!change) return;
    const before = change.before.data();
    const after = change.after.data();
    if (!after || !isNormalNotificationType(after.type) || after.archivedAt) return;
    if (before?.readAt || !(after.readAt instanceof Timestamp) || after.archiveEligibleAt) return;
    await event.data?.after.ref.update({
      archiveEligibleAt: Timestamp.fromMillis(notificationArchiveAtMillis(after.readAt.toMillis())),
    });
  },
);

async function archiveResolvedPortalNotifications(
  kind: PortalNotificationKind,
  recordId: string,
): Promise<void> {
  const idField = kind === "appointment" ? "appointmentId" : "inquiryId";
  const notifications = await db.collection("notifications").where(idField, "==", recordId).get();
  if (notifications.empty) return;
  const archivedAt = Timestamp.now();
  const expiresAt = Timestamp.fromMillis(notificationDeleteAtMillis(archivedAt.toMillis()));
  const batch = db.batch();
  let updates = 0;
  for (const notification of notifications.docs) {
    const data = notification.data();
    if (
      data.audience !== "portal" ||
      data.archivedAt ||
      notification.id.startsWith("inquiry_resolved_admin_")
    ) {
      continue;
    }
    batch.update(notification.ref, {
      resolvedAt: archivedAt,
      archivedAt,
      expiresAt,
      archiveEligibleAt: null,
    });
    updates += 1;
  }
  if (updates > 0) await batch.commit();
}

export const resolvePortalAppointmentNotifications = onDocumentUpdated(
  {document: "appointments/{appointmentId}", retry: true},
  async (event) => {
    const before = String(event.data?.before.data()?.status ?? "").toLowerCase();
    const after = String(event.data?.after.data()?.status ?? "").toLowerCase();
    const terminal = new Set(["completed", "complete", "declined", "cancelled", "canceled", "no_show", "noshow", "expired"]);
    if (terminal.has(after) && !terminal.has(before)) {
      await archiveResolvedPortalNotifications("appointment", event.params.appointmentId);
    }
  },
);

export const resolvePortalInquiryNotifications = onDocumentUpdated(
  {document: "inquiries/{inquiryId}", retry: true},
  async (event) => {
    const before = String(event.data?.before.data()?.status ?? "").toLowerCase();
    const after = String(event.data?.after.data()?.status ?? "").toLowerCase();
    if (after === "resolved" && before !== "resolved") {
      await archiveResolvedPortalNotifications("inquiry", event.params.inquiryId);
    }
  },
);

export const archiveReadNotifications = onSchedule(
  {
    schedule: "every day 02:00",
    timeZone: "Asia/Manila",
    region: "asia-east1",
    timeoutSeconds: 300,
  },
  async () => {
    const now = Timestamp.now();
    const expiresAt = Timestamp.fromMillis(notificationDeleteAtMillis(now.toMillis()));
    for (let page = 0; page < 10; page += 1) {
      const eligible = await db.collection("notifications")
        .where("archiveEligibleAt", "<=", now)
        .limit(400)
        .get();
      if (eligible.empty) break;
      const batch = db.batch();
      for (const notification of eligible.docs) {
        batch.update(notification.ref, {
          archivedAt: now,
          expiresAt,
          archiveEligibleAt: null,
        });
      }
      await batch.commit();
      if (eligible.size < 400) break;
    }

    // Cursor through notifications read before lifecycle tracking existed.
    // The cursor prevents archived records from being rescanned every day.
    const stateRef = db.collection("_notification_lifecycle").doc("read_backfill");
    for (let page = 0; page < 10; page += 1) {
      const state = await stateRef.get();
      const cursorReadAt = state.data()?.cursorReadAt;
      const cursorId = String(state.data()?.cursorId ?? "");
      const readCutoff = Timestamp.fromMillis(
        now.toMillis() - NOTIFICATION_ARCHIVE_AFTER_DAYS * DAY_MILLIS,
      );
      let query = db.collection("notifications")
        .where("readAt", "<=", readCutoff)
        .orderBy("readAt")
        .orderBy(FieldPath.documentId())
        .limit(400);
      if (cursorReadAt instanceof Timestamp && cursorId) {
        query = query.startAfter(cursorReadAt, cursorId);
      }
      const legacy = await query.get();
      if (legacy.empty) break;
      const batch = db.batch();
      for (const notification of legacy.docs) {
        const data = notification.data();
        if (isNormalNotificationType(data.type) && !data.archivedAt) {
          batch.update(notification.ref, {
            archivedAt: now,
            expiresAt,
            archiveEligibleAt: null,
          });
        }
      }
      const last = legacy.docs.at(-1)!;
      batch.set(stateRef, {
        cursorReadAt: last.data().readAt,
        cursorId: last.id,
        updatedAt: now,
      }, {merge: true});
      await batch.commit();
      if (legacy.size < 400) break;
    }
  },
);

export function appointmentSlotId(timestamp: Pick<Timestamp, "toMillis">, staffId = "pacc"): string {
  return `${staffId}_${timestamp.toMillis()}`;
}

function createAppointmentEvent(transaction: FirebaseFirestore.Transaction, appointment: FirebaseFirestore.DocumentReference, type: string, actorId: string, previousStatus: string, newStatus: string, metadata: Record<string, unknown> = {}) {
  transaction.create(appointment.collection("history").doc(), {
    type, performedBy: actorId, performedByRole: "system", previousStatus,
    newStatus, metadata, timestamp: FieldValue.serverTimestamp(), createdAt: FieldValue.serverTimestamp(),
  });
}

/**
 * Fields intentionally safe for the general PACC scheduling queue. Keep this
 * separate from the clinical appointment record: portal staff must never need
 * a concern, contact information, demographics, or counseling history to run
 * the front-desk schedule.
 */
export function portalAppointmentQueueProjection(
  appointmentId: string,
  appointment: FirebaseFirestore.DocumentData,
  collegeId = "",
): FirebaseFirestore.DocumentData {
  return {
    appointmentId,
    kind: "counseling",
    // Derived from the student's verified user profile, never from arbitrary
    // client appointment fields. No student UID or care details are exposed.
    collegeId,
    studentDisplayName: String(appointment.fullName ?? "").trim(),
    scheduledAt: appointment.scheduledAt ?? Timestamp.now(),
    scheduledTime: String(appointment.scheduledTime ?? "").trim(),
    status: String(appointment.status ?? "requested").trim().toLowerCase(),
    scheduleRevision: appointment.scheduleRevision ?? null,
    proposalRevision: appointment.proposalRevision ?? 0,
    proposalStatus: appointment.proposalStatus ?? null,
    proposedBy: appointment.proposedBy ?? null,
    proposedScheduledAt: appointment.proposedScheduledAt ?? null,
    proposedScheduledTime: appointment.proposedScheduledTime ?? null,
    assignedCounselor: String(appointment.counselorName ?? "").trim(),
    isArchived: appointment.archivedAt != null,
    sourceUpdatedAt: appointment.updatedAt ?? appointment.createdAt ?? Timestamp.now(),
    projectedAt: FieldValue.serverTimestamp(),
  };
}

/**
 * Staff-safe scheduling projection for Testing Service inquiries so the Staff
 * dashboard calendar plots both counseling and testing schedules with time and
 * assigned counselor, without exposing messages, emails, or uploaded documents.
 */
export function portalTestingQueueProjection(
  inquiryId: string,
  inquiry: FirebaseFirestore.DocumentData,
  collegeId = "",
): FirebaseFirestore.DocumentData | null {
  if (String(inquiry.formType ?? "").trim() !== "testing_service") return null;
  const schedule = inquiry.testingSchedule && typeof inquiry.testingSchedule === "object"
    ? inquiry.testingSchedule as Record<string, unknown>
    : null;
  if (!schedule || !(schedule.scheduledAt instanceof Timestamp)) return null;
  const rawStatus = String(schedule.status ?? "").trim().toLowerCase();
  const status = rawStatus === "proposed"
    ? "requested"
    : rawStatus === "confirmed" || rawStatus === "completed" || rawStatus === "cancelled"
      ? rawStatus
      : "requested";
  const assigneeLabels = inquiry.assigneeLabels && typeof inquiry.assigneeLabels === "object"
    ? inquiry.assigneeLabels as Record<string, unknown>
    : {};
  const ownerId = typeof inquiry.ownerId === "string" ? inquiry.ownerId.trim() : "";
  const firstAssigneeLabel = Object.values(assigneeLabels)
    .map((v) => String(v ?? "").trim())
    .find(Boolean) ?? "";
  const assignedCounselor =
    String(schedule.confirmedByName ?? "").trim() ||
    String(schedule.proposedByName ?? "").trim() ||
    (ownerId ? String(assigneeLabels[ownerId] ?? "").trim() : "") ||
    firstAssigneeLabel;
  const resolvedCollege = collegeId ||
    (typeof inquiry.collegeId === "string" && /^[A-Za-z0-9_-]{1,128}$/.test(inquiry.collegeId.trim())
      ? inquiry.collegeId.trim()
      : "");
  return {
    appointmentId: `testing_${inquiryId}`,
    kind: "testing",
    collegeId: resolvedCollege,
    studentDisplayName: String(inquiry.name ?? "").trim(),
    scheduledAt: schedule.scheduledAt,
    scheduledTime: String(schedule.scheduledTime ?? "").trim(),
    status,
    assignedCounselor,
    isArchived: rawStatus === "cancelled",
    sourceUpdatedAt: inquiry.updatedAt ?? inquiry.createdAt ?? Timestamp.now(),
    projectedAt: FieldValue.serverTimestamp(),
  };
}

async function projectCurrentTestingInquiry(inquiryId: string): Promise<void> {
  const queueDoc = portalAppointmentQueue.doc(`testing_${inquiryId}`);
  const snap = await db.doc(`inquiries/${inquiryId}`).get();
  const data = snap.data();
  if (!data || String(data.formType ?? "").trim() !== "testing_service") {
    await queueDoc.delete();
    return;
  }
  let collegeId = typeof data.collegeId === "string" &&
      /^[A-Za-z0-9_-]{1,128}$/.test(data.collegeId.trim())
    ? data.collegeId.trim()
    : "";
  if (!collegeId) {
    const userId = typeof data.userId === "string" ? data.userId.trim() : "";
    if (/^[A-Za-z0-9_-]{1,128}$/.test(userId)) {
      const profile = await db.collection("users").doc(userId).get();
      const userCollege = profile.data()?.collegeId;
      if (typeof userCollege === "string" && /^[A-Za-z0-9_-]{1,128}$/.test(userCollege.trim())) {
        collegeId = userCollege.trim();
      }
    }
  }
  const projection = portalTestingQueueProjection(inquiryId, data, collegeId);
  if (projection) await queueDoc.set(projection);
  else await queueDoc.delete();
}

async function projectCurrentAppointment(id: string): Promise<void> {
  await db.runTransaction(async (tx) => {
    const appointment = await tx.get(db.doc(`appointments/${id}`));
    const notifications = await tx.get(db.collection("notifications").where("appointmentId", "==", id));
    const data = appointment.data();
    // Refresh the staff-safe college key from the authoritative user profile.
    // All reads precede writes in this transaction. Unknown colleges remain
    // unassigned, rather than being guessed from a course or department name.
    const userId = typeof data?.userId === "string" ? data.userId.trim() : "";
    const profile = data && /^[A-Za-z0-9_-]{1,128}$/.test(userId)
      ? await tx.get(db.collection("users").doc(userId))
      : null;
    const userCollege = profile?.data()?.collegeId;
    const collegeId = typeof userCollege === "string" &&
      /^[A-Za-z0-9_-]{1,128}$/.test(userCollege.trim()) ? userCollege.trim() : "";
    if (data) tx.set(portalAppointmentQueue.doc(id), portalAppointmentQueueProjection(id, data, collegeId));
    else tx.delete(portalAppointmentQueue.doc(id));
    for (const notification of notifications.docs) {
      const note = notification.data();
      if (!note.archivedAt && (note.type === "appointment_reminder" || note.expectedStatus) &&
          !appointmentNotificationIsCurrent(note, data)) {
        tx.update(notification.ref, {archivedAt: FieldValue.serverTimestamp(), resolvedAt: FieldValue.serverTimestamp()});
      }
    }
  });
}

// Compare status as well as revision: confirmation does not change the schedule.
export function appointmentNotificationIsCurrent(note: FirebaseFirestore.DocumentData, data?: FirebaseFirestore.DocumentData): boolean {
  if (note.proposalRevision != null && note.proposalRevision !== (data?.proposalRevision ?? 0)) return false;
  if (!data || (data.archivedAt && note.expectedStatus !== "cancelled") || !(data.scheduledAt instanceof Timestamp)) return false;
  if (note.scheduleRevision == null) {
    // Legacy reminder IDs are valid only for a legacy/baseline schedule, never
    // for a later revision returning to the same wall-clock time.
    if (data.scheduleRevision !== undefined && data.scheduleRevision !== 0) return false;
  } else if (note.scheduleRevision !== data.scheduleRevision) return false;
  if (note.scheduledAt instanceof Timestamp && !note.scheduledAt.isEqual(data.scheduledAt)) return false;
  if (note.type === "appointment_reminder") return isReminderEligibleAppointmentStatus(data.status);
  return canonicalAppointmentStatus(data.status) === note.expectedStatus &&
    (data.studentScheduleRequestId ?? null) === (note.studentScheduleRequestId ?? null);
}

export const refreshPortalAppointmentQueue = onCall(async (request) => {
  const staffId = requireAuthenticatedUser(request);
  const staff = await requireStaff(staffId);
  if (staff.accessRole !== "portalStaff") {
    throw new HttpsError("permission-denied", "PACC staff access is required.");
  }

  const [appointments, testingInquiries] = await Promise.all([
    db.collection("appointments").get(),
    db.collection("inquiries").where("formType", "==", "testing_service").get(),
  ]);
  await Promise.all([
    ...appointments.docs.map((appointment) => projectCurrentAppointment(appointment.id)),
    ...testingInquiries.docs.map((inquiry) => projectCurrentTestingInquiry(inquiry.id)),
  ]);
  return {refreshed: appointments.size + testingInquiries.size};
});

export const savePaccAvailability = onCall(async (request) => {
  const actorId = requireAuthenticatedUser(request);
  const actor = await requireStaff(actorId);
  if (!canManagePaccAvailability(actor.accessRole)) {
    throw new HttpsError("permission-denied", "Counselor or administrator access is required.");
  }
  const input = (request.data ?? {}) as Record<string, unknown>;
  const expectedRevision = input.expectedRevision;
  const confirmConflicts = input.confirmConflicts;
  const incoming = input.availability;
  if (!Number.isInteger(expectedRevision) || (expectedRevision as number) < 0 || typeof confirmConflicts !== "boolean" || !incoming || typeof incoming !== "object" || Array.isArray(incoming)) {
    throw new HttpsError("invalid-argument", "Provide availability, expectedRevision, and confirmConflicts.");
  }
  const incomingData = incoming as Record<string, unknown>;
  const incomingIsV2 = incomingData.schemaVersion === 2;
  let candidate: PaccAvailabilityConfig;
  try {
    candidate = incomingIsV2 ? validatePaccAvailabilityPayload(incoming) : normalizePaccAvailabilityForRead(incoming);
  } catch (error: unknown) {
    if (error instanceof AppointmentAvailabilityValidationError) {
      throw new HttpsError("invalid-argument", error.message);
    }
    throw error;
  }
  const current = db.collection("pacc_availability").doc("current");
  const activeScheduleStatuses = ["requested", "confirmed", "reschedule_proposed", "pending", "upcoming", "reschedule_required"];
  const result = await db.runTransaction(async (transaction) => {
    const before = await transaction.get(current);
    const stored = before.exists ? before.data() ?? {} : {};
    const storedIsV2 = stored.schemaVersion === 2;
    const currentRevision = Number.isInteger(stored.revision) && Number(stored.revision) >= 0 ? Number(stored.revision) : 0;
    if (expectedRevision !== currentRevision) throw new HttpsError("failed-precondition", "The PACC schedule was updated by another user. Reload the latest schedule before saving.");
    if (storedIsV2 && !incomingIsV2) throw new HttpsError("failed-precondition", "This PACC schedule is already V2 and cannot be replaced by a legacy client.");
    const appointments = await transaction.get(db.collection("appointments").where("status", "in", activeScheduleStatuses));
    const conflicts = previewPaccScheduleConflicts(candidate, appointments.docs.map((snapshot) => ({id: snapshot.id, ...snapshot.data()})));
    if (conflicts.length > 0 && !confirmConflicts) throw new HttpsError("failed-precondition", `${conflicts.length} upcoming appointments conflict with the proposed schedule.`);
    const beforeNormalized = before.exists ? normalizePaccAvailabilityForRead(stored) : null;
    const changedWeekdays = beforeNormalized == null ? [1, 2, 3, 4, 5, 6, 7] : [1, 2, 3, 4, 5, 6, 7].filter((day) => JSON.stringify(beforeNormalized.weekdays[day]) !== JSON.stringify(candidate.weekdays[day]));
    const previousOverrides = new Map((beforeNormalized?.overrides ?? []).map((item) => [item.date, item]));
    const nextOverrides = new Map(candidate.overrides.map((item) => [item.date, item]));
    const overridesAdded = [...nextOverrides.keys()].filter((date) => !previousOverrides.has(date)).length;
    const overridesRemoved = [...previousOverrides.keys()].filter((date) => !nextOverrides.has(date)).length;
    const overridesUpdated = [...nextOverrides.entries()].filter(([date, value]) => previousOverrides.has(date) && JSON.stringify(previousOverrides.get(date)) !== JSON.stringify(value)).length;
    const newRevision = currentRevision + 1;
    const nextDocument = incomingIsV2 ? {...candidate, revision: newRevision, updatedAt: FieldValue.serverTimestamp()} : {...incomingData, revision: newRevision, updatedAt: FieldValue.serverTimestamp()};
    transaction.set(current, nextDocument);
    writeAudit(transaction, db, {
      actorId,
      actorNameSnapshot: actorName(actor),
      actorRoleSnapshot: actor.accessRole,
      action: "SCHEDULE_UPDATED",
      category: AUDIT_CATEGORIES.schedule,
      targetType: "pacc_availability",
      targetId: "current",
      metadata: {
        schemaVersion: incomingIsV2 ? 2 : 1,
        previousRevision: currentRevision,
        newRevision,
        changedWeekdays,
        overridesAdded,
        overridesUpdated,
        overridesRemoved,
        conflictCount: conflicts.length,
        conflictsConfirmed: confirmConflicts,
      },
    });
    const studentByAppointment = new Map(appointments.docs.map((snapshot) => [snapshot.id, String(snapshot.data().userId ?? "")]));
    return {ok: true as const, revision: newRevision, conflicts, studentByAppointment};
  });
  let visibleConflicts = result.conflicts;
  if (actor.accessRole === "counselor" && visibleConflicts.length > 0) {
    const served = Array.isArray(actor.assignedCollegeIds) ? actor.assignedCollegeIds as string[] : [];
    const scopeCache = new Map<string, ReturnType<typeof resolveApprovalScope>>();
    const collegeCache = new Map();
    const checks = await Promise.all(visibleConflicts.map(async (conflict) => {
      const studentId = result.studentByAppointment.get(conflict.appointmentId) ?? "";
      if (!scopeCache.has(studentId)) scopeCache.set(studentId, resolveApprovalScope(studentId, collegeCache));
      const scope = await scopeCache.get(studentId)!;
      return (scope.scope === "college" && served.includes(scope.collegeId)) ||
        (scope.scope === "employee" && hasAssignedColleges(served));
    }));
    visibleConflicts = visibleConflicts.filter((_, idx) => checks[idx]);
  }
  return {ok: true, revision: result.revision, conflicts: visibleConflicts};
});

function manilaSlotMillis(date: string, minutes: number): number {
  const match = /^(\d{4})-(\d{2})-(\d{2})$/.exec(date);
  if (!match) throw new HttpsError("invalid-argument", "Choose a valid appointment date.");
  const year = Number(match[1]);
  const month = Number(match[2]);
  const day = Number(match[3]);
  const local = new Date(Date.UTC(year, month - 1, day, 0, minutes));
  if (local.getUTCFullYear() !== year || local.getUTCMonth() !== month - 1 || local.getUTCDate() !== day) {
    throw new HttpsError("invalid-argument", "Choose a valid appointment date.");
  }
  // Asia/Manila is UTC+08:00; scheduling already uses this canonical zone.
  return local.getTime() - 8 * 60 * 60 * 1000;
}

function staffProposalTimestamp(input: Record<string, unknown>): {millis: number; scheduledTime: string} {
  const date = typeof input.proposedScheduledDate === "string" ? input.proposedScheduledDate.trim() : "";
  if (!date) return validateAppointmentTimestamp(input.proposedScheduledAt);

  const match = /^(\d{1,2}):([0-5]\d)\s*([AaPp][Mm])$/.exec(String(input.proposedScheduledTime ?? "").trim());
  if (!match) throw new AppointmentSchedulingValidationError("Choose a valid proposed appointment time.");
  const hour = Number(match[1]);
  const minute = Number(match[2]);
  if (hour < 1 || hour > 12) throw new AppointmentSchedulingValidationError("Choose a valid proposed appointment time.");
  const minutes = (hour % 12 + (match[3].toLowerCase() === "pm" ? 12 : 0)) * 60 + minute;
  return validateAppointmentTimestamp(manilaSlotMillis(date, minutes));
}

export const getAvailableAppointmentSlots = onCall(async (request) => {
  requireAuthenticatedUser(request);
  const input = (request.data ?? {}) as Record<string, unknown>;
  const date = String(input.date ?? "").trim();
  const dayStart = manilaSlotMillis(date, 0);
  const dayEnd = dayStart + 24 * 60 * 60 * 1000;
  const [availabilitySnapshot, policySnapshot, sameDayAppointments] = await Promise.all([
    db.collection("pacc_availability").doc("current").get(),
    db.collection("appointment_policy").doc("current").get(),
    db.collection("appointments")
      .where("scheduledAt", ">=", Timestamp.fromMillis(dayStart))
      .where("scheduledAt", "<", Timestamp.fromMillis(dayEnd))
      .get(),
  ]);
  const occupiedByAppointment = new Set<number>();
  for (const doc of sameDayAppointments.docs) {
    const data = doc.data();
    if (data.archivedAt) continue;
    if (!APPOINTMENT_ACTIVE_STATUSES.has(canonicalAppointmentStatus(data.status))) continue;
    if (data.scheduledAt instanceof Timestamp) {
      occupiedByAppointment.add(data.scheduledAt.toMillis());
    }
  }
  const policy = appointmentBookingPolicy(policySnapshot.exists ? policySnapshot.data() : null);
  const slots: Array<{start: number; label: string}> = [];
  for (let minutes = 0; minutes < 24 * 60; minutes += 60) {
    const start = manilaSlotMillis(date, minutes);
    try {
      validateAppointmentTimestamp(start);
      validatePaccAppointmentAvailability(start, availabilitySnapshot.exists ? availabilitySnapshot.data() : null);
      if (bookingPolicyViolation(policy, start)) continue;
    } catch (error) {
      if (error instanceof AppointmentSchedulingValidationError || error instanceof AppointmentAvailabilityValidationError) continue;
      throw error;
    }
    if (occupiedByAppointment.has(start)) continue;
    const occupied = await db.collection("appointment_slots").doc(appointmentSlotId(Timestamp.fromMillis(start))).get();
    if (!occupied.exists) slots.push({start, label: formatAppointmentTime(start)});
  }
  if (slots.length > 0) return {date, slots, availability: {status: "available"}};
  const resolved = resolvePaccSchedule(manilaSlotMillis(date, 12 * 60), availabilitySnapshot.exists ? availabilitySnapshot.data() : null);
  const status = !resolved.enabled ? "office_closed" : resolved.presence !== "in_office" ? "counselor_unavailable" : !resolved.appointmentsEnabled ? "appointments_disabled" : "fully_booked";
  const message = status === "office_closed" ? "PACC is closed on this date. Please choose another date." : status === "counselor_unavailable" ? "The counselor is unavailable on this date. Please choose another available date." : status === "appointments_disabled" ? "Appointments are not available on this date." : "No appointment times are available for this date. Please choose another date.";
  return {date, slots, availability: {status, message}};
});

export const createAppointmentRequest = onCall(async (request) => {
  const userId = requireAuthenticatedUser(request);
  const input = (request.data ?? {}) as Record<string, unknown>;
  const requestIdValue = input.requestId;
  const requestId = requestIdValue == null
    ? ""
    : boundedText(requestIdValue, "Booking request ID", 100);
  if (requestId && !/^[A-Za-z0-9_-]{8,100}$/.test(requestId)) {
    throw new HttpsError("invalid-argument", "A valid booking request ID is required.");
  }
  const concern = boundedText(input.concern, "Concern", 2_000, {required: true});
  let schedule: {millis: number; scheduledTime: string};
  try {
    schedule = validateAppointmentTimestamp(input.scheduledAt);
  } catch (error: unknown) {
    if (error instanceof AppointmentSchedulingValidationError) {
      throw new HttpsError("invalid-argument", error.message);
    }
    throw error;
  }
  const scheduledAt = Timestamp.fromMillis(schedule.millis);
  const appointment = db.collection("appointments").doc();
  const parentAppointmentId = boundedText(input.parentAppointmentId, "Parent appointment", 128);
  const slot = db.collection("appointment_slots").doc(appointmentSlotId(scheduledAt));
  const availability = db.collection("pacc_availability").doc("current");
  const policyDocument = db.collection("appointment_policy").doc("current");
  const rateLimit = db.collection("_appointment_rate_limits").doc(userId);
  const activeAppointmentLock = db.collection("appointment_user_locks").doc(userId);
  const bookingRequest = requestId
    ? db.collection("appointment_booking_requests").doc(`${userId}_${requestId}`)
    : null;
  let appointmentId = appointment.id;
  let idempotentReplay = false;
  await db.runTransaction(async (transaction) => {
    const parent = parentAppointmentId ? db.collection("appointments").doc(parentAppointmentId) : null;
    const [profile, occupied, sameSlotAppointments, availabilitySnapshot, policySnapshot, existingAppointments, rateLimitSnapshot, activeLockSnapshot, parentSnapshot, bookingRequestSnapshot] = await Promise.all([
      transaction.get(db.collection("users").doc(userId)),
      transaction.get(slot),
      transaction.get(db.collection("appointments").where("scheduledAt", "==", scheduledAt)),
      transaction.get(availability),
      transaction.get(policyDocument),
      transaction.get(db.collection("appointments").where("userId", "==", userId)),
      transaction.get(rateLimit),
      transaction.get(activeAppointmentLock),
      parent ? transaction.get(parent) : Promise.resolve(null),
      bookingRequest ? transaction.get(bookingRequest) : Promise.resolve(null),
    ]);
    if (bookingRequestSnapshot?.exists) {
      const existingRequest = bookingRequestSnapshot.data();
      const existingAppointmentId = String(existingRequest?.appointmentId ?? "").trim();
      if (String(existingRequest?.userId ?? "") !== userId || !existingAppointmentId) {
        throw new HttpsError("failed-precondition", "This booking request cannot be replayed.");
      }
      appointmentId = existingAppointmentId;
      idempotentReplay = true;
      return;
    }
    if (activeLockSnapshot.exists) {
      throw new HttpsError(
        "resource-exhausted",
        "You already have an active appointment. Please complete your current appointment before booking another one.",
      );
    }
    if (parentSnapshot) {
      const parentData = parentSnapshot.data();
      if (!parentData || String(parentData.userId ?? "") !== userId ||
          !canBookFollowUpFromParent({
            ...parentData,
            status: canonicalAppointmentStatus(parentData.status),
          })) {
        throw new HttpsError("permission-denied", "This follow-up appointment is unavailable.");
      }
    }
    const policy = appointmentBookingPolicy(policySnapshot.exists ? policySnapshot.data() : null);
    const policyError = bookingPolicyViolation(policy, schedule.millis);
    if (policyError) throw new HttpsError("failed-precondition", policyError);
    const statuses = existingAppointments.docs.map((item) => canonicalAppointmentStatus(item.data().status));
    if (statuses.some((status) => APPOINTMENT_ACTIVE_STATUSES.has(status))) {
      throw new HttpsError(
        "resource-exhausted",
        "You already have an active appointment. Please complete your current appointment before booking another one.",
      );
    }
    if (policy.maxPendingAppointments !== null && statuses.filter((status) => status === "requested").length >= policy.maxPendingAppointments) {
      throw new HttpsError("resource-exhausted", "You have reached the pending appointment limit.");
    }
    if (policy.rateLimitWindowMinutes !== null && policy.rateLimitCount !== null) {
      const now = Timestamp.now();
      const started = rateLimitSnapshot.data()?.windowStartedAt as Timestamp | undefined;
      const withinWindow = started && now.toMillis() - started.toMillis() < policy.rateLimitWindowMinutes * 60_000;
      const count = withinWindow ? Number(rateLimitSnapshot.data()?.count ?? 0) : 0;
      if (count >= policy.rateLimitCount) throw new HttpsError("resource-exhausted", "Too many appointment requests. Please try again later.");
      transaction.set(rateLimit, {windowStartedAt: withinWindow ? started : now, count: count + 1, updatedAt: FieldValue.serverTimestamp()});
    }
    const slotHasActiveAppointment = sameSlotAppointments.docs.some((doc) =>
      !doc.data().archivedAt &&
      APPOINTMENT_ACTIVE_STATUSES.has(canonicalAppointmentStatus(doc.data().status)),
    );
    if (occupied.exists || slotHasActiveAppointment) throw new HttpsError("already-exists", "This time is no longer available. Please choose another schedule.");
    try {
      validatePaccAppointmentAvailability(
        schedule.millis,
        availabilitySnapshot.exists ? availabilitySnapshot.data() : null,
      );
    } catch (error: unknown) {
      if (error instanceof AppointmentAvailabilityValidationError) {
        throw new HttpsError("failed-precondition", error.message);
      }
      throw error;
    }
    const source = profile.data() ?? {};
    const profileName = String(
      source.name ??
          [source.firstName, source.middleName, source.lastName]
            .filter((part) => typeof part === "string" && part.trim())
            .join(" "),
    ).trim();
    transaction.create(slot, {appointmentId: appointment.id, scheduledAt, createdAt: FieldValue.serverTimestamp()});
    transaction.create(activeAppointmentLock, {
      appointmentId: appointment.id,
      createdAt: FieldValue.serverTimestamp(),
      updatedAt: FieldValue.serverTimestamp(),
    });
    if (bookingRequest) {
      transaction.create(bookingRequest, {
        userId,
        appointmentId: appointment.id,
        createdAt: FieldValue.serverTimestamp(),
      });
    }
    const studentCollegeId = typeof source.collegeId === "string" ? source.collegeId.trim() : "";
    const studentVerificationStatus = typeof source.verificationStatus === "string" ? source.verificationStatus.trim() : "";
    const counselorScope = appointmentCounselorScope(source, studentCollegeId, studentVerificationStatus);
    transaction.create(appointment, {
      // Profile-derived identity wins over client payloads. Contact fields stay
      // editable by design, with a profile value only as the initial fallback.
      userId, fullName: boundedText(profileName || input.fullName, "Full name", 160),
      collegeId: studentCollegeId,
      studentVerificationStatus,
      counselorScope,
      contactNumber: appointmentPhone(input.contactNumber ?? source.phone), email: appointmentEmail(source.email ?? input.email),
      preferredContactMethod: boundedText(input.preferredContactMethod, "Preferred contact method", 64), concern,
      bestTime: boundedText(input.bestTime, "Preferred time", 120), location: boundedText(input.location ?? "PACC Office, 2nd Floor, Main Building", "Location", 200),
      scheduledAt, scheduledTime: schedule.scheduledTime, scheduleRevision: 0, status: "requested", createdAt: FieldValue.serverTimestamp(), updatedAt: FieldValue.serverTimestamp(),
      department: resolveAppointmentDepartment(source, input.department), academicYearId: boundedText(input.academicYearId, "Academic year", 80),
      ...(parentAppointmentId ? {parentAppointmentId} : {}),
      age: input.age ?? null, address: boundedText(input.address, "Address", 300), facebook: boundedText(input.facebook, "Social contact", 120), sex: boundedText(input.sex, "Sex", 32), course: resolveAppointmentCourse(source, input.course), yearLevel: boundedText(input.yearLevel, "Year level", 64), therapyBefore: boundedText(input.therapyBefore, "Counseling history", 500),
    });
    if (parent) {
      transaction.update(parent, {
        followUpStatus: "booked",
        followUpAppointmentId: appointment.id,
        updatedAt: FieldValue.serverTimestamp(),
      });
    }
    createAppointmentEvent(transaction, appointment, "appointment_requested", userId, "", "requested");
  });
  return {ok: true, appointmentId, idempotentReplay};
});

export const initializeAppointmentScheduleRevision = onCall(async (request) => {
  assertNotFirstLogin(request);
  const staffId = request.auth?.uid;
  if (!staffId) throw new HttpsError("unauthenticated", "Sign in is required.");
  await requireClinicalAppointmentStaff(staffId);
  const input = (request.data ?? {}) as Record<string, unknown>;
  const id = String(input.appointmentId ?? "").trim();
  if (!/^[A-Za-z0-9_-]{1,128}$/.test(id) || !Number.isSafeInteger(input.expectedScheduledAt) || typeof input.expectedStatus !== "string") throw new HttpsError("invalid-argument", "Refresh the appointment before initialization.");
  const ref = db.collection("appointments").doc(id);
  const target = await ref.get();
  if (!target.exists) throw new HttpsError("failed-precondition", "The appointment is unavailable or changed. Refresh it.");
  await authorizeAppointmentApproval(staffId, target.data()!, input.exceptionReason);
  await db.runTransaction(async (tx) => {
    const snap = await tx.get(ref);
    const data = snap.data();
    if (!data || data.archivedAt || !(data.scheduledAt instanceof Timestamp) || data.scheduledAt.toMillis() !== input.expectedScheduledAt || canonicalAppointmentStatus(data.status) !== input.expectedStatus || !["requested", "confirmed"].includes(canonicalAppointmentStatus(data.status))) throw new HttpsError("failed-precondition", "The appointment is unavailable or changed. Refresh it.");
    if (data.scheduleRevision !== undefined) throw new HttpsError("failed-precondition", "The appointment already has a revision. Refresh it.");
    const uid = String(data.userId ?? "");
    if (!uid) throw new HttpsError("failed-precondition", "Appointment owner unavailable.");
    const [slot, lock] = await Promise.all([tx.get(db.collection("appointment_slots").doc(appointmentSlotId(data.scheduledAt))), tx.get(db.collection("appointment_user_locks").doc(uid))]);
    if (slot.data()?.appointmentId !== id || lock.data()?.appointmentId !== id) throw new HttpsError("failed-precondition", "Appointment reservation requires review.");
    const verifiedStaff = await authorizeAppointmentApprovalInTransaction(tx, staffId, uid, input.exceptionReason);
    tx.update(ref, {scheduleRevision: 0, updatedAt: FieldValue.serverTimestamp()});
    writeAudit(tx, db, {
      actorId: staffId,
      actorNameSnapshot: actorName(verifiedStaff),
      actorRoleSnapshot: verifiedStaff.accessRole,
      action: "APPOINTMENT_SCHEDULE_REVISION_INITIALIZED",
      category: AUDIT_CATEGORIES.appointments,
      targetType: "appointment",
      targetId: id,
      metadata: {
        before: {status: canonicalAppointmentStatus(data.status), scheduleRevision: null},
        after: {status: canonicalAppointmentStatus(data.status), scheduleRevision: 0},
        ...approvalMetadata(verifiedStaff.approvalAuthority),
      },
    });
  });
  return {ok: true, refreshRequired: true};
});

const authorizeAgreementStaff = (uid: string, appointment: FirebaseFirestore.DocumentData, input: Record<string, unknown>) =>
  authorizeAppointmentApproval(uid, appointment, input.exceptionReason);

const authorizeAgreementStaffInTx = (
  tx: FirebaseFirestore.Transaction,
  uid: string,
  appointment: FirebaseFirestore.DocumentData,
  input: Record<string, unknown>,
) => authorizeAppointmentApprovalInTransaction(tx, uid, String(appointment.userId ?? ""), input.exceptionReason);

export const changeAppointmentAgreement = onCall(async (request) => handleAppointmentAgreement(
  requireAuthenticatedUser(request), (request.data ?? {}) as Record<string, unknown>, authorizeAgreementStaff, authorizeAgreementStaffInTx,
));

export const rescheduleStudentAppointment = onCall(async (request) => handleAppointmentAgreement(
  requireAuthenticatedUser(request), {...(request.data ?? {}), action: "propose"}, authorizeAgreementStaff, authorizeAgreementStaffInTx,
));

export const respondToAppointment = onCall(async (request) => handleAppointmentAgreement(
  requireAuthenticatedUser(request), {...(request.data ?? {}), action: request.data?.action === "accept_reschedule" ? "accept" : request.data?.action}, authorizeAgreementStaff, authorizeAgreementStaffInTx,
));

export const reviewAppointment = onCall(async (request) => {
  assertNotFirstLogin(request);
  const staffId = request.auth?.uid;
  if (!staffId) throw new HttpsError("unauthenticated", "Sign in is required.");
  await requireClinicalAppointmentStaff(staffId);
  const reviewedId = String((request.data as Record<string, unknown> | undefined)?.appointmentId ?? "").trim();
  const reviewed = /^[A-Za-z0-9_-]{1,128}$/.test(reviewedId) ? await db.collection("appointments").doc(reviewedId).get() : null;
  if (!reviewed?.exists) throw new HttpsError("not-found", "Appointment not found.");
  // College-scoped approval: only a counselor serving the student's verified
  // college, or the super-admin for exceptions / reasoned overrides.
  await authorizeAppointmentApproval(staffId, reviewed.data()!, (request.data as Record<string, unknown>).exceptionReason);
  if (request.data?.action === "rescheduled") {
    const input = request.data as Record<string, unknown>;
    const schedule = staffProposalTimestamp(input);
    return handleAppointmentAgreement(staffId, {...input, action: "propose", scheduledAt: schedule.millis, requestId: input.requestId ?? `staff_${createHash("sha256").update(JSON.stringify([staffId, input.appointmentId, input.expectedScheduledAt, input.expectedScheduleRevision, input.expectedProposalRevision ?? 0, schedule.millis])).digest("hex")}`}, authorizeAgreementStaff, authorizeAgreementStaffInTx);
  }

  const input = request.data as Record<string, unknown>;
  const appointmentId = String(input.appointmentId ?? "").trim();
  const action = String(input.action ?? "").trim();
  const reply = boundedText(input.reply, "Reply", 1_000, {required: true});
  let proposal: {millis: number; scheduledTime: string} | null = null;
  let completion: ReturnType<typeof validateCompletionInput> | null = null;
  let sessionEvidence: ReturnType<typeof validateSessionEvidence> | null = null;
  if (!appointmentId || !["confirmed", "rescheduled", "completed", "no_show"].includes(action)) {
    throw new HttpsError("invalid-argument", "A valid appointment decision is required.");
  }
  if (action === "rescheduled") {
    const rescheduleReason = validateRescheduleReason(input.rescheduleReason);
    input.rescheduleReason = rescheduleReason;
    try {
      proposal = staffProposalTimestamp(input);
    } catch (error: unknown) {
      if (error instanceof AppointmentSchedulingValidationError) throw new HttpsError("invalid-argument", error.message);
      throw error;
    }
  }
  if (action === "completed") {
    completion = validateCompletionInput({
      summary: input.sessionSummary,
      offerFollowUp: input.offerFollowUp,
      followUpMessage: input.followUpMessage,
    });
    sessionEvidence = validateSessionEvidence(input, appointmentId, staffId);
    await verifySessionEvidenceObjects(sessionEvidence, appointmentId, staffId);
  } else if (["interviewQuestions", "requirementsChecked", "materialsUsed", "attachments"].some((field) => input[field] != null)) {
    throw new HttpsError("invalid-argument", "Private clinical documentation is permitted only when completing a session.");
  }

  const appointment = db.collection("appointments").doc(appointmentId);
  const notification = db.collection("notifications").doc();
  const history = appointment.collection("history").doc();
  const clinicalNote = appointment.collection("clinical_notes").doc("session");
  const availabilityDocument = db.collection("pacc_availability").doc("current");
  await db.runTransaction(async (transaction) => {
    const [current, availabilitySnapshot] = await Promise.all([
      transaction.get(appointment),
      transaction.get(availabilityDocument),
    ]);
    if (!current.exists) throw new HttpsError("not-found", "Appointment not found.");
    const data = current.data()!;
    const before = canonicalAppointmentStatus(data.status);
    const revision = data.scheduleRevision;
    if (!Number.isSafeInteger(revision) || revision < 0 || !Number.isSafeInteger(input.expectedScheduleRevision) || input.expectedScheduleRevision !== revision || !(data.scheduledAt instanceof Timestamp) || input.expectedScheduledAt !== data.scheduledAt.toMillis() || input.expectedStatus !== before) {
      throw new HttpsError("aborted", "The appointment schedule changed. Refresh and review the current time.");
    }
    if (action === "confirmed" && data.proposalStatus === "pending") throw new HttpsError("failed-precondition", "Resolve the current schedule proposal before confirming.");
    const nextStatus = action === "rescheduled" ? "confirmed" : action;
    if (before === "reschedule_proposed" && action !== "rescheduled") {
      throw new HttpsError("failed-precondition", "Use Re-schedule appointment to finalize this legacy schedule update.");
    }
    const isStaffReschedule = action === "rescheduled" &&
      (before === "confirmed" || before === "reschedule_proposed");
    if (!APPOINTMENT_ACTIVE_STATUSES.has(before) ||
        (!isStaffReschedule && !canTransitionAppointment(before, "staff", nextStatus))) {
      throw new HttpsError("failed-precondition", "This appointment has already been finalized.");
    }
    const userId = String(data.userId ?? "");
    if (!userId) throw new HttpsError("failed-precondition", "Appointment has no student.");
    const verifiedStaff = await authorizeAppointmentApprovalInTransaction(transaction, staffId, userId, input.exceptionReason);
    const userActiveAppointmentLock = db.collection("appointment_user_locks").doc(userId);
    const scheduledAt = data.scheduledAt as Timestamp;
    const currentSlotRef = db.collection("appointment_slots").doc(appointmentSlotId(scheduledAt));
    const [activeLockSnapshot, currentSlotSnapshot, sameSlotAppointments] = await Promise.all([
      transaction.get(userActiveAppointmentLock),
      action === "confirmed" ? transaction.get(currentSlotRef) : Promise.resolve(null),
      action === "confirmed"
        ? transaction.get(db.collection("appointments").where("scheduledAt", "==", scheduledAt))
        : Promise.resolve(null),
    ]);
    const staffName = String(verifiedStaff.name ?? verifiedStaff.email ?? "Counseling staff");
    if (action === "confirmed") {
      const conflictingConfirmed = sameSlotAppointments!.docs.find((doc) =>
        doc.id !== appointmentId &&
        !doc.data().archivedAt &&
        canonicalAppointmentStatus(doc.data().status) === "confirmed",
      );
      if (conflictingConfirmed) {
        throw new HttpsError(
          "already-exists",
          "This time slot is already confirmed for another student. Please reschedule this appointment to another available time.",
        );
      }
      const slotOwner = String(currentSlotSnapshot!.data()?.appointmentId ?? "").trim();
      if (currentSlotSnapshot!.exists && slotOwner !== appointmentId) {
        throw new HttpsError(
          "already-exists",
          "This time slot is already reserved for another student. Please reschedule this appointment to another available time.",
        );
      }
      if (!currentSlotSnapshot!.exists) {
        transaction.create(currentSlotRef, {
          appointmentId,
          scheduledAt,
          createdAt: FieldValue.serverTimestamp(),
        });
      }
    }
    if (proposal) {
      try {
        validatePaccAppointmentAvailability(
          proposal.millis,
          availabilitySnapshot.exists ? availabilitySnapshot.data() : null,
        );
      } catch (error: unknown) {
        if (error instanceof AppointmentAvailabilityValidationError) {
          throw new HttpsError("failed-precondition", error.message);
        }
        throw error;
      }
    }
    if (action === "rescheduled") {
      const targetScheduledAt = Timestamp.fromMillis(proposal!.millis);
      const newSlot = db.collection("appointment_slots").doc(appointmentSlotId(targetScheduledAt));
      const [occupied, targetAppointments] = await Promise.all([
        transaction.get(newSlot),
        transaction.get(db.collection("appointments").where("scheduledAt", "==", targetScheduledAt)),
      ]);
      const targetHasActiveAppointment = targetAppointments.docs.some((doc) =>
        doc.id !== appointmentId &&
        !doc.data().archivedAt &&
        APPOINTMENT_ACTIVE_STATUSES.has(canonicalAppointmentStatus(doc.data().status)),
      );
      if (occupied.exists || targetHasActiveAppointment) {
        throw new HttpsError("already-exists", "This time is no longer available. Please choose another schedule.");
      }
      transaction.delete(db.collection("appointment_slots").doc(appointmentSlotId(data.scheduledAt as Timestamp)));
      transaction.create(newSlot, {appointmentId, scheduledAt: targetScheduledAt, createdAt: FieldValue.serverTimestamp()});
    }
    const patch: Record<string, unknown> = {
      ...(["completed", "no_show"].includes(action) ? {proposalStatus: "closed", proposalRevision: (data.proposalRevision ?? 0) + 1} : {}),
      scheduleRevision: action === "rescheduled" && proposal!.millis !== (data.scheduledAt as Timestamp).toMillis() ? revision + 1 : revision,
      status: action === "rescheduled" ? "confirmed" : action,
      // Review activity and case ownership are distinct. A clinician may
      // manage the organization-wide queue without silently reassigning it.
      actionBy: staffId,
      actionByName: staffName,
      ...(["confirmed", "rescheduled", "completed"].includes(action) ? counselorStamp(data, staffId, verifiedStaff) : {}),
      staffReply: reply,
      reviewedAt: FieldValue.serverTimestamp(),
      updatedAt: FieldValue.serverTimestamp(),
      scheduledAt: action === "rescheduled" ? Timestamp.fromMillis(proposal!.millis) : data.scheduledAt,
      scheduledTime: action === "rescheduled" ? proposal!.scheduledTime : data.scheduledTime,
      // The reason belongs to immutable history/audit, not the canonical record.
      rescheduleReason: FieldValue.delete(),
      rescheduledAt: action === "rescheduled" ? FieldValue.serverTimestamp() : FieldValue.delete(),
      rescheduledBy: action === "rescheduled" ? staffId : FieldValue.delete(),
      proposedScheduledAt: FieldValue.delete(),
      proposedScheduledTime: FieldValue.delete(),
      proposedBy: FieldValue.delete(),
      proposalStatus: FieldValue.delete(),
      ...(action === "rescheduled" ? {reminders: {}} : {}),
      completedAt: action === "completed" ? FieldValue.serverTimestamp() : null,
      noShowAt: action === "no_show" ? FieldValue.serverTimestamp() : null,
      ...(completion == null ? {} : {
        followUpRecommended: completion.offerFollowUp,
        followUpMessage: completion.offerFollowUp ? completion.followUpMessage : "",
        followUpRecommendedAt: FieldValue.serverTimestamp(),
        followUpRecommendedBy: staffId,
        followUpRecommendedByName: staffName,
        followUpStatus: completion.offerFollowUp ? "offered" : "none",
      }),
    };
    transaction.update(appointment, patch);
    if (action === "rescheduled") {
      createAppointmentEvent(transaction, appointment, "appointment_rescheduled", staffId, before, "confirmed", {
        previousScheduledAt: data.scheduledAt,
        previousScheduledTime: data.scheduledTime ?? "",
        scheduledAt: Timestamp.fromMillis(proposal!.millis),
        scheduledTime: proposal!.scheduledTime,
        rescheduleReason: String(input.rescheduleReason),
      });
    }
    if (completion != null) {
      transaction.set(clinicalNote, {
        appointmentId,
        summary: completion.summary,
        attachments: sessionEvidence!.attachments,
        authorId: staffId,
        authorNameSnapshot: staffName,
        authorRoleSnapshot: verifiedStaff.accessRole,
        createdAt: FieldValue.serverTimestamp(),
        updatedAt: FieldValue.serverTimestamp(),
      });
    }
    if (["completed", "no_show"].includes(action) &&
        String(activeLockSnapshot.data()?.appointmentId ?? "") === appointmentId) {
      transaction.delete(userActiveAppointmentLock);
    }
    transaction.create(history, {
      previousStatus: before,
      status: action,
      reply,
      ...(action === "rescheduled" ? {rescheduleReason: String(input.rescheduleReason), previousScheduledAt: data.scheduledAt, previousScheduledTime: data.scheduledTime} : {}),
      ...(action === "rescheduled" ? {
        scheduledAt: Timestamp.fromMillis(proposal!.millis),
        scheduledTime: proposal!.scheduledTime,
      } : {}),
      staffId,
      staffName,
      ...approvalHistoryFields(verifiedStaff.approvalAuthority),
      createdAt: FieldValue.serverTimestamp(),
    });
    const title = action === "rescheduled" ? "Appointment rescheduled" : action === "confirmed" ? "PACC Appointment Confirmed" : action === "completed" ? "Appointment completed" : action === "no_show" ? "Appointment marked as Did Not Attend" : "Appointment update";
    transaction.create(notification, {
      userId,
      appointmentId,
      type: completion?.offerFollowUp === true ? "appointment_follow_up_offer" : action === "rescheduled" ? "appointment_rescheduled" : action === "confirmed" ? "appointment_confirmed" : action === "completed" ? "appointment_completed" : action === "no_show" ? "appointment_did_not_attend" : "appointment_update",
      title: completion?.offerFollowUp === true ? "Follow-up session offered" : title,
      body: completion?.offerFollowUp === true ? completion.followUpMessage : action === "no_show" ? "Your appointment was marked as Did Not Attend." : action === "rescheduled" ? `PACC rescheduled your appointment: ${proposal!.scheduledTime}. ${String(input.rescheduleReason)}` : reply,
      createdAt: FieldValue.serverTimestamp(),
      readAt: null,
    });
    const auditAction = action === "confirmed" ? "APPOINTMENT_CONFIRMED"
      : action === "completed" ? "APPOINTMENT_COMPLETED"
        : action === "no_show" ? "APPOINTMENT_MARKED_DID_NOT_ATTEND"
          : "APPOINTMENT_RESCHEDULED";
    writeAudit(transaction, db, {
      actorId: staffId,
      actorNameSnapshot: actorName(verifiedStaff),
      actorRoleSnapshot: verifiedStaff.accessRole,
      action: auditAction,
      category: AUDIT_CATEGORIES.appointments,
      targetType: "appointment",
      targetId: appointmentId,
      metadata: {
        before: {status: before},
        after: {
          status: nextStatus,
          ...(action === "rescheduled" ? {
            date: new Date(proposal!.millis).toISOString().slice(0, 10),
            time: proposal!.scheduledTime,
          } : {}),
        },
        ...approvalMetadata(verifiedStaff.approvalAuthority),
      },
    });
  });
  return {ok: true};
});

export const offerAppointmentFollowUp = onCall(async (request) => {
  assertNotFirstLogin(request);
  const staffId = request.auth?.uid;
  if (!staffId) throw new HttpsError("unauthenticated", "Sign in is required.");
  await requireClinicalAppointmentStaff(staffId);
  const input = (request.data ?? {}) as Record<string, unknown>;
  const appointmentId = String(input.appointmentId ?? "").trim();
  if (!/^[A-Za-z0-9_-]{1,128}$/.test(appointmentId)) {
    throw new HttpsError("invalid-argument", "A valid appointment ID is required.");
  }
  const validated = validateFollowUpOfferInput({
    followUpMessage: input.followUpMessage,
    followUpSuggestedAt: input.followUpSuggestedAt,
  });

  const appointmentRef = db.collection("appointments").doc(appointmentId);
  const existing = await appointmentRef.get();
  if (!existing.exists) throw new HttpsError("not-found", "Appointment not found.");
  await authorizeAppointmentApproval(staffId, existing.data()!, input.exceptionReason);

  const availabilityDoc = db.collection("pacc_availability").doc("current");
  const notificationRef = db.collection("notifications").doc();
  const historyRef = appointmentRef.collection("history").doc();

  await db.runTransaction(async (transaction) => {
    const [current, availabilitySnapshot] = await Promise.all([
      transaction.get(appointmentRef),
      transaction.get(availabilityDoc),
    ]);
    if (!current.exists) throw new HttpsError("not-found", "Appointment not found.");
    const data = current.data()!;
    if (!isEligibleFollowUpParentStatus(data.status)) {
      throw new HttpsError("failed-precondition", "Follow-ups can only be offered for completed counseling sessions.");
    }
    if (String(data.followUpAppointmentId ?? "").trim()) {
      throw new HttpsError("failed-precondition", "A follow-up appointment has already been booked for this session.");
    }
    const userId = String(data.userId ?? "").trim();
    if (!userId) throw new HttpsError("failed-precondition", "Appointment has no student.");
    const verifiedStaff = await authorizeAppointmentApprovalInTransaction(transaction, staffId, userId, input.exceptionReason);
    const staffName = String(verifiedStaff.name ?? verifiedStaff.email ?? "Counseling staff");

    try {
      validatePaccAppointmentAvailability(
        validated.scheduledMillis,
        availabilitySnapshot.exists ? availabilitySnapshot.data() : null,
      );
    } catch (error: unknown) {
      if (error instanceof AppointmentAvailabilityValidationError) {
        throw new HttpsError("failed-precondition", error.message);
      }
      throw error;
    }

    const suggestedTimestamp = Timestamp.fromMillis(validated.scheduledMillis);
    transaction.update(appointmentRef, {
      followUpRecommended: true,
      followUpStatus: "offered",
      followUpMessage: validated.followUpMessage,
      followUpSuggestedAt: suggestedTimestamp,
      followUpSuggestedTime: validated.scheduledTime,
      followUpRecommendedAt: FieldValue.serverTimestamp(),
      followUpRecommendedBy: staffId,
      followUpRecommendedByName: staffName,
      updatedAt: FieldValue.serverTimestamp(),
    });

    transaction.create(historyRef, {
      type: "appointment_follow_up_offered",
      performedBy: staffId,
      performedByRole: "staff",
      previousStatus: canonicalAppointmentStatus(data.status),
      newStatus: canonicalAppointmentStatus(data.status),
      followUpMessage: validated.followUpMessage,
      followUpSuggestedAt: suggestedTimestamp,
      followUpSuggestedTime: validated.scheduledTime,
      createdAt: FieldValue.serverTimestamp(),
    });

    writeAudit(transaction, db, {
      actorId: staffId,
      actorNameSnapshot: staffName,
      actorRoleSnapshot: String(verifiedStaff.accessRole ?? "counselor"),
      action: "APPOINTMENT_FOLLOW_UP_OFFERED",
      category: AUDIT_CATEGORIES.appointments,
      targetType: "appointment",
      targetId: appointmentId,
      metadata: {
        followUpSuggestedAt: suggestedTimestamp.toDate().toISOString(),
        followUpSuggestedTime: validated.scheduledTime,
      },
    });

    const formattedDate = new Intl.DateTimeFormat("en-US", {
      timeZone: "Asia/Manila",
      month: "short",
      day: "numeric",
      year: "numeric",
    }).format(new Date(validated.scheduledMillis));
    transaction.create(notificationRef, {
      userId,
      appointmentId,
      audience: "app",
      type: "appointment_follow_up_offered",
      title: "Follow-up session offered",
      body: `Your counselor offered a follow-up session for ${formattedDate} at ${validated.scheduledTime} PHT.`,
      scheduledAt: suggestedTimestamp,
      createdAt: FieldValue.serverTimestamp(),
      readAt: null,
    });
  });

  return {
    ok: true,
    followUpSuggestedAt: validated.scheduledMillis,
    followUpSuggestedTime: validated.scheduledTime,
  };
});

export const uploadClinicalSessionEvidence = onCall({concurrency: 4, memory: "512MiB"}, async (request) => {
  const actorId = requireAuthenticatedUser(request);
  await requireClinicalAppointmentStaff(actorId);
  const appointmentId = requiredText(request.data?.appointmentId, "Appointment", 1, 120);
  const {attachment, bytes} = parseSessionEvidenceUpload(request.data, appointmentId, actorId);
  const snapshot = await db.collection("appointments").doc(appointmentId).get();
  const appointment = snapshot.data();
  if (!appointment) throw new HttpsError("permission-denied", "Counselor access is required.");
  await authorizeAppointmentApproval(actorId, appointment);
  if (appointment.status !== "confirmed") {
    throw new HttpsError("failed-precondition", "Only confirmed sessions can accept attachments.");
  }
  await storeSessionEvidenceFile(attachment, bytes, appointmentId, actorId);
  return {path: attachment.path};
});

export const downloadClinicalSessionEvidence = onCall({concurrency: 4, memory: "512MiB"}, async (request) => {
  const actorId = requireAuthenticatedUser(request);
  const {appointmentId, path} = validateSessionEvidenceDownloadRequest(request.data);
  return downloadSessionEvidenceFile({actorId, appointmentId, path});
});

export const archiveAppointments = onCall(async (request) => {
  const actorId = requireAuthenticatedUser(request);
  await requireClinicalAppointmentStaff(actorId);
  const rawIds = Array.isArray(request.data?.appointmentIds) ? request.data.appointmentIds : [];
  const appointmentIds: string[] = Array.from(new Set<string>(rawIds.filter((value: unknown): value is string => typeof value === "string").map((value: string) => value.trim()).filter((value: string) => value.length > 0)));
  const archived = request.data?.archived === true;
  if (appointmentIds.length < 1 || appointmentIds.length > 200) throw new HttpsError("invalid-argument", "Select between 1 and 200 appointments.");
  if (appointmentIds.some((id) => !/^[A-Za-z0-9_-]{1,128}$/.test(id))) {
    throw new HttpsError("invalid-argument", "One or more appointment IDs are invalid.");
  }
  const exceptionReason = (request.data as Record<string, unknown> | undefined)?.exceptionReason;
  const refs = appointmentIds.map((id) => db.collection("appointments").doc(id));
  await db.runTransaction(async (transaction) => {
    const snapshots = await Promise.all(refs.map((ref) => transaction.get(ref)));
    const prepared: Array<{snapshot: FirebaseFirestore.DocumentSnapshot; studentId: string; status: string}> = [];
    for (const snapshot of snapshots) {
      if (!snapshot.exists) throw new HttpsError("not-found", "One or more appointments could not be found.");
      const data = snapshot.data() ?? {};
      const status = String(data.status ?? "").toLowerCase().trim();
      const terminal = ["completed", "complete", "declined", "cancelled", "canceled", "no_show", "noshow", "expired"].includes(status);
      if (!archived && !data.archivedAt) throw new HttpsError("failed-precondition", "Only archived appointments can be restored.");
      if (archived && !terminal) throw new HttpsError("failed-precondition", "Only finished appointments can be moved to history.");
      prepared.push({snapshot, studentId: String(data.userId ?? ""), status});
    }
    const authByStudent = new Map<string, Awaited<ReturnType<typeof authorizeAppointmentApprovalInTransaction>>>();
    for (const studentId of new Set(prepared.map((item) => item.studentId))) {
      authByStudent.set(studentId, await authorizeAppointmentApprovalInTransaction(transaction, actorId, studentId, exceptionReason));
    }
    for (const {snapshot, studentId, status} of prepared) {
      const verifiedStaff = authByStudent.get(studentId)!;
      transaction.update(snapshot.ref, {archivedAt: archived ? FieldValue.serverTimestamp() : FieldValue.delete(), archivedBy: archived ? actorId : FieldValue.delete(), updatedAt: FieldValue.serverTimestamp()});
      writeAudit(transaction, db, {
        actorId,
        actorNameSnapshot: actorName(verifiedStaff),
        actorRoleSnapshot: verifiedStaff.accessRole,
        action: archived ? "APPOINTMENT_MOVED_TO_HISTORY" : "APPOINTMENT_RESTORED_FROM_HISTORY",
        category: AUDIT_CATEGORIES.appointments,
        targetType: "appointment",
        targetId: snapshot.id,
        metadata: {status, bulk: appointmentIds.length > 1, ...approvalMetadata(verifiedStaff.approvalAuthority)},
      });
    }
  });
  return {ok: true, affected: appointmentIds.length};
});

// Keep the active queue operational: once an appointment reaches a terminal
// outcome, preserve it in History automatically.
export const archiveTerminalAppointment = onDocumentUpdated(
  {document: "appointments/{appointmentId}", retry: true},
  async (event) => {
    const change = event.data;
    if (!change) return;
    const before = change.before.data();
    const after = change.after.data();
    if (!after || after.archivedAt) return;
    const status = String(after.status ?? "").toLowerCase().trim();
    const terminal = ["completed", "complete", "declined", "cancelled", "canceled", "no_show", "noshow", "expired"].includes(status);
    if (!terminal || String(before?.status ?? "").toLowerCase().trim() === status) return;
    await change.after.ref.update({archivedAt: FieldValue.serverTimestamp(), archivedBy: "system", updatedAt: FieldValue.serverTimestamp()});
  },
);

/** FCM is outside Firestore: a crash after send can still cause redelivery.
 * The lease serializes workers; the durable marker prevents completed retries.
 */
function appointmentNotificationWithinDeliveryWindow(note: FirebaseFirestore.DocumentData, appointment?: FirebaseFirestore.DocumentData): boolean {
  if (note.type !== "appointment_reminder") return true;
  const window = REMINDER_WINDOWS.find(({key}) => key === note.reminderStage);
  if (!window || !(appointment?.scheduledAt instanceof Timestamp)) return false;
  const target = appointment.scheduledAt.toMillis() - window.minutes * 60000;
  const now = Timestamp.now().toMillis();
  return now >= target && now <= target + 15 * 60000;
}

async function deliverCurrentAppointmentNotification(ref: FirebaseFirestore.DocumentReference): Promise<void> {
  const lease = randomBytes(16).toString("hex");
  const note = await db.runTransaction(async (tx) => {
    const snapshot = await tx.get(ref);
    const data = snapshot.data();
    if (!data || data.pushDeliveredAt || data.archivedAt) return null;
    const appointment = await tx.get(db.doc(`appointments/${data.appointmentId}`));
    if (!appointmentNotificationIsCurrent(data, appointment.data()) || !appointmentNotificationWithinDeliveryWindow(data, appointment.data())) {
      tx.update(ref, {archivedAt: FieldValue.serverTimestamp(), resolvedAt: FieldValue.serverTimestamp()});
      return null;
    }
    if (data.pushLeaseUntil instanceof Timestamp && data.pushLeaseUntil.toMillis() > Date.now()) {
      throw new Error("Appointment notification delivery is already in progress; retry later.");
    }
    tx.update(ref, {pushLease: lease, pushLeaseUntil: Timestamp.fromMillis(Date.now() + 5 * 60000)});
    return data;
  });
  if (!note) return;
  try {
    const tokens = await db.collection("user_devices").doc(String(note.userId)).collection("tokens").get();
    const tokenIdentity = (token: string) => createHash("sha256").update(token).digest("hex");
    const delivered = new Set<string>(note.pushDeliveredRecipients ?? []);
    const values = [...new Set(tokens.docs.map((doc) => String(doc.data().token ?? "")).filter(Boolean))]
      .filter((token) => !delivered.has(tokenIdentity(token)));
    // Recheck after device lookup; a queued push may outlive its schedule.
    const current = await db.doc(`appointments/${note.appointmentId}`).get();
    if (appointmentNotificationIsCurrent(note, current.data()) && appointmentNotificationWithinDeliveryWindow(note, current.data()) && values.length) {
      const result = await getMessaging().sendEachForMulticast({
        tokens: values,
        notification: {title: String(note.title ?? "PACC appointment update"), body: String(note.body ?? "Open your appointment for its current details.")},
        data: {type: String(note.type), appointmentId: String(note.appointmentId)},
      });
      const successful = result.responses.flatMap((response, i) => response.success ? [tokenIdentity(values[i])] : []);
      if (successful.length) {
        await db.runTransaction(async (tx) => {
          const latest = await tx.get(ref);
          if (latest.data()?.pushLease === lease) tx.update(ref, {pushDeliveredRecipients: FieldValue.arrayUnion(...successful)});
        });
      }
      const permanent = new Set(["messaging/registration-token-not-registered", "messaging/invalid-registration-token"]);
      await Promise.all(result.responses.map((response, i) => !response.success && permanent.has(response.error?.code ?? "")
        ? tokens.docs.find((doc) => doc.data().token === values[i])?.ref.delete() : undefined));
      if (result.responses.some((response) => !response.success && !permanent.has(response.error?.code ?? ""))) {
        throw new Error("Temporary appointment notification delivery failure.");
      }
    }
    await db.runTransaction(async (tx) => {
      const latest = await tx.get(ref);
      if (latest.data()?.pushLease === lease) tx.update(ref, {
        pushDeliveredAt: FieldValue.serverTimestamp(), pushLease: FieldValue.delete(), pushLeaseUntil: FieldValue.delete(),
      });
    });
  } catch (error) {
    await db.runTransaction(async (tx) => {
      const latest = await tx.get(ref);
      if (latest.data()?.pushLease === lease) tx.update(ref, {pushLease: FieldValue.delete(), pushLeaseUntil: FieldValue.delete()});
    });
    throw error;
  }
}

export const sendAppointmentNotification = onDocumentCreated(
  {
    document: "notifications/{notificationId}",
    retry: true,
    // This trigger is already deployed in asia-east1. Keep its source
    // definition explicit so a targeted deploy updates it in place.
    region: "asia-east1",
  },
  async (event) => {
    const notification = event.data?.data();
    const notificationType = String(notification?.type ?? "");
    if (!notification || !(notificationType === "inquiry" || notificationType.startsWith("appointment") || notificationType.startsWith("reschedule") || notificationType === "mind_aid_emergency" || notificationType === "mood_reminder" || notificationType === "breathing_reminder" || notificationType.startsWith("forum_") || notificationType.startsWith("announcement_"))) return;
    if (notificationType === "appointment_reminder" || notification.expectedStatus) {
      await deliverCurrentAppointmentNotification(event.data!.ref);
      return;
    }
    const userId = String(notification.userId ?? "");
    if (!userId) return;
    const tokens = await db.collection("user_devices").doc(userId).collection("tokens").get();
    const values = tokens.docs.map((document) => String(document.data().token ?? "")).filter(Boolean);
    if (!values.length) return;
    const result = await getMessaging().sendEachForMulticast({
      tokens: values,
      notification: {
        title: String(notification.title ?? "MindMate"),
        // Emergency push previews intentionally contain no user-entered text.
        body: notificationType === "mind_aid_emergency" ? "A MindAid safety alert requires counselor review." : String(notification.body ?? ""),
      },
      data: {
        type: String(notification.type),
        appointmentId: String(notification.appointmentId ?? ""),
        inquiryId: String(notification.inquiryId ?? ""),
        emergencyAlertId: String(notification.emergencyAlertId ?? ""),
        postId: String(notification.postId ?? ""),
        forumTopic: String(notification.forumTopic ?? ""),
        announcementId: String(notification.announcementId ?? ""),
      },
    });
    const invalid = result.responses
      .map((response, index) => !response.success ? values[index] : "")
      .filter(Boolean);
    await Promise.all(invalid.map((token) => db.collection("user_devices").doc(userId).collection("tokens").doc(token).delete()));
  },
);

const REMINDER_WINDOWS: Array<{key: "twentyFourHour" | "oneHour"; minutes: number}> = [
  {key: "twentyFourHour", minutes: 24 * 60},
  {key: "oneHour", minutes: 60},
];

/** Runs independently of Flutter so reminders are durable across devices. */
export const sendAppointmentReminders = onSchedule(
  {schedule: "every 10 minutes", timeZone: "Asia/Manila", retryCount: 3},
  async () => {
    const now = Timestamp.now();
    const lower = Timestamp.fromMillis(now.toMillis() + 45 * 60 * 1000);
    const upper = Timestamp.fromMillis(now.toMillis() + (24 * 60 + 15) * 60 * 1000);
    const candidateSnapshots = await Promise.all(
      REMINDER_ELIGIBLE_APPOINTMENT_STATUSES.map((status) => db.collection("appointments")
        .where("status", "==", status)
        .where("scheduledAt", ">=", lower)
        .where("scheduledAt", "<=", upper)
        .get()),
    );
    await Promise.all(candidateSnapshots.flatMap((snapshot) => snapshot.docs).flatMap((appointment) => REMINDER_WINDOWS.map(async ({key, minutes}) => {
      const data = appointment.data();
      const scheduledAt = data.scheduledAt;
      if (!(scheduledAt instanceof Timestamp)) return;
      const target = scheduledAt.toMillis() - minutes * 60 * 1000;
      // The scheduler may run late; only deliver within a bounded window.
      if (now.toMillis() < target || now.toMillis() > target + 15 * 60 * 1000) return;
      const notificationId = Number.isSafeInteger(data.scheduleRevision) && data.scheduleRevision > 0
        ? `appointment_reminder_${key}_${appointment.id}_revision_${data.scheduleRevision}`
        : `appointment_reminder_${key}_${appointment.id}`;
      const notification = db.collection("notifications").doc(notificationId);
      try {
        await db.runTransaction(async (transaction) => {
          const fresh = await transaction.get(appointment.ref);
          const current = fresh.data() ?? {};
          if (!isReminderEligibleAppointmentStatus(current.status) || current.reminders?.[key] || !(current.scheduledAt instanceof Timestamp) || current.scheduledAt.toMillis() !== scheduledAt.toMillis() || current.scheduleRevision !== data.scheduleRevision || current.archivedAt) return;
          const recipientId = String(current.userId ?? "");
          if (!recipientId) return;
          const preferencesRef = db.collection("reminder_preferences").doc(recipientId);
          const preferences = await transaction.get(preferencesRef);
          if (!isAppointmentReminderEnabled(preferences.data(), key)) return;
          transaction.create(notification, {
            userId: recipientId, appointmentId: appointment.id,
            type: "appointment_reminder", title: "PACC Appointment Reminder",
            body: minutes === 60 ? "You have a PACC appointment in about an hour." : "You have a PACC appointment tomorrow.",
            scheduleRevision: current.scheduleRevision ?? null, scheduledAt,
            reminderStage: key, createdAt: FieldValue.serverTimestamp(), readAt: null,
          });
          transaction.update(appointment.ref, {[`reminders.${key}`]: FieldValue.serverTimestamp(), updatedAt: FieldValue.serverTimestamp()});
        });
      } catch (error: unknown) {
        const code = typeof error === "object" && error !== null && "code" in error ? String((error as {code?: unknown}).code) : "";
        if (code !== "6" && code !== "already-exists") throw error;
      }
    })));

    const [moodPreferences, breathingPreferences] = await Promise.all([
      db.collection("reminder_preferences").where("moodDailyEnabled", "==", true).get(),
      db.collection("reminder_preferences").where("breathingDailyEnabled", "==", true).get(),
    ]);
    await Promise.all([
      ...moodPreferences.docs.map((preference) =>
        createSelfCareReminderIfDue(db, preference.id, "mood", now.toDate()),
      ),
      ...breathingPreferences.docs.map((preference) =>
        createSelfCareReminderIfDue(db, preference.id, "breathing", now.toDate()),
      ),
    ]);
  },
);

/** Expires only configured, still-unreviewed requests and releases their slot. */
export const expireStaleAppointmentRequests = onSchedule(
  {schedule: "every 60 minutes", timeZone: "Asia/Manila", retryCount: 3},
  async () => {
    const policySnapshot = await db.collection("appointment_policy").doc("current").get();
    const hours = appointmentBookingPolicy(policySnapshot.exists ? policySnapshot.data() : null).staleRequestExpiryHours;
    if (hours === null) return;
    const cutoff = Timestamp.fromMillis(Date.now() - hours * 60 * 60 * 1000);
    const candidates = await db.collection("appointments")
      .where("status", "==", "requested")
      .where("createdAt", "<=", cutoff)
      .limit(400)
      .get();
    await Promise.all(candidates.docs.map(async (appointment) => {
      await db.runTransaction(async (transaction) => {
        const current = await transaction.get(appointment.ref);
        const data = current.data();
        if (!data || canonicalAppointmentStatus(data.status) !== "requested" ||
            !(data.createdAt instanceof Timestamp) || data.createdAt.toMillis() > cutoff.toMillis()) return;
        const userId = String(data.userId ?? "");
        const activeAppointmentLock = db.collection("appointment_user_locks").doc(userId);
        const activeLock = await transaction.get(activeAppointmentLock);
        transaction.update(appointment.ref, {
          proposalStatus: "expired", proposalRevision: (data.proposalRevision ?? 0) + 1,
          status: "expired", expiredAt: FieldValue.serverTimestamp(),
          expiryReason: "Request expired before PACC review", updatedAt: FieldValue.serverTimestamp(),
        });
        if (data.scheduledAt instanceof Timestamp) {
          transaction.delete(db.collection("appointment_slots").doc(appointmentSlotId(data.scheduledAt)));
        }
        if (String(activeLock.data()?.appointmentId ?? "") === appointment.id) {
          transaction.delete(activeAppointmentLock);
        }
        createAppointmentEvent(transaction, appointment.ref, "appointment_expired", "system", "requested", "expired");
        if (userId) transaction.create(db.collection("notifications").doc(), {
          userId, appointmentId: appointment.id, type: "appointment_expired",
          title: "Appointment request expired", body: "Your PACC appointment request was not reviewed in time. Please book a new appointment.",
          createdAt: FieldValue.serverTimestamp(), readAt: null,
        });
      });
    }));
  },
);

export {
  backfillStudentInfoRequirement, importStudentRoster, issueStudentActivationCodes, listLegacyStudentsNotInRoster,
  listStudentRoster, listStudentRosterImports, previewStudentRosterImport, resetStudentActivationLock,
  revokeStudentActivation, setStudentRosterStatus, updateStudentRosterRecord,
} from "./student_roster";
export {importAcademicCatalog, previewAcademicCatalogImport} from "./academic_import";
export {
  downloadStudentRequirementFile, getStudentRequirementSummary, listStudentRequirements, setStudentRequirementMark,
  removeStudentRequirementFile, setStudentRequirementTrack, uploadStudentRequirementFile,
} from "./student_requirements";
export {activateStudentAccount, activateStudentAccountDev} from "./student_activation";
export {
  startStudentAccountSetup, startStudentAccountSetupDev, completeStudentAccountSetup, completeStudentAccountSetupDev,
  cancelStudentAccountSetup, cancelStudentAccountSetupDev, listStudentAccountClaims, approveStudentAccountClaim,
  rejectStudentAccountClaim,
} from "./student_account_setup";
export {
  requestStudentRecoveryEmailCode, requestStudentRecoveryEmailCodeDev,
  confirmStudentRecoveryEmailCode, confirmStudentRecoveryEmailCodeDev,
  requestStudentPasswordReset, requestStudentPasswordResetDev,
} from "./student_account_recovery";
export {
  requestStudentLogin,
  requestStudentLoginDev,
  resendStudentLogin,
  completeStudentPasswordChange,
  listStudentCredentialRequests,
  sendImportedStudentCredentials,
} from "./student_login";
export {
  getMyStudentInformation, getStudentPersonalInfo, listStudentCorrectionRequests, requestStudentCorrection,
  reviewStudentCorrection, saveStudentPersonalInfo,
} from "./student_personal_info";
export {createStaffAccountByAdmin} from "./staff_account_provisioning";
