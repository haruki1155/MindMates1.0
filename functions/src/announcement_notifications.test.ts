import assert from "node:assert/strict";
import {test} from "node:test";
import {deleteApp, initializeApp} from "firebase-admin/app";
import {getFirestore} from "firebase-admin/firestore";

import {
  ANNOUNCEMENT_PUBLISHED_NOTIFICATION_TYPE,
  buildAnnouncementNotificationRecord,
  isEligibleAnnouncementRecipient,
  notifyPublishedAnnouncement,
  resolveAnnouncementRecipientRole,
  shouldNotifyAnnouncementTransition,
} from "./announcement_notifications";

test("shouldNotifyAnnouncementTransition fires only when transitioning into published", () => {
  assert.equal(shouldNotifyAnnouncementTransition(null, {status: "published"}), true);
  assert.equal(shouldNotifyAnnouncementTransition({status: "draft"}, {status: "published"}), true);
  assert.equal(shouldNotifyAnnouncementTransition(null, {status: "draft"}), false);
  assert.equal(shouldNotifyAnnouncementTransition({status: "published"}, {status: "published"}), false);
  assert.equal(shouldNotifyAnnouncementTransition({status: "published"}, {status: "archived"}), false);
  assert.equal(shouldNotifyAnnouncementTransition({status: "published"}, null), false);
});

test("resolveAnnouncementRecipientRole matches app-user audiences and excludes portal/inactive accounts", () => {
  assert.equal(resolveAnnouncementRecipientRole({populationRole: "student", accountStatus: "active"}), "student");
  assert.equal(resolveAnnouncementRecipientRole({declaredRole: "teaching"}), "teaching");
  assert.equal(resolveAnnouncementRecipientRole({role: "faculty", accessRole: "appUser"}), "teaching");
  assert.equal(resolveAnnouncementRecipientRole({role: "staff", accessRole: "appUser"}), "nonTeaching");
  assert.equal(resolveAnnouncementRecipientRole({role: "student"}), "student");

  // Excluded: suspended, staff applications, portal staff, counselors, admins.
  assert.equal(resolveAnnouncementRecipientRole({populationRole: "student", accountStatus: "suspended"}), null);
  assert.equal(resolveAnnouncementRecipientRole({populationRole: "nonTeaching", staffAccountStatus: "pending"}), null);
  assert.equal(resolveAnnouncementRecipientRole({populationRole: "nonTeaching", staffAccountStatus: "approved"}), null);
  assert.equal(resolveAnnouncementRecipientRole({populationRole: "nonTeaching", accessRole: "admin"}), null);
  assert.equal(resolveAnnouncementRecipientRole({populationRole: "student", accessRole: "counselor"}), null);
  assert.equal(resolveAnnouncementRecipientRole({role: "portalStaff"}), null);

  const studentOnly = new Set<"student" | "teaching" | "nonTeaching">(["student"]);
  assert.equal(isEligibleAnnouncementRecipient("u1", {populationRole: "student"}, studentOnly), true);
  assert.equal(isEligibleAnnouncementRecipient("u2", {populationRole: "teaching"}, studentOnly), false);
});

test("buildAnnouncementNotificationRecord formats standard, information, and title-only Facebook embed posts", () => {
  const announcement = buildAnnouncementNotificationRecord({
    userId: "u1",
    announcementId: "ann-1",
    postType: "announcement",
    title: "Wellness Fair 2026",
    body: "Join us at the UCU Auditorium this Friday at 9 AM.",
    nowMs: 1_700_000_000_000,
  });
  assert.equal(announcement.type, ANNOUNCEMENT_PUBLISHED_NOTIFICATION_TYPE);
  assert.equal(announcement.title, "New PACC Announcement");
  assert.equal(announcement.body, "Wellness Fair 2026 — Join us at the UCU Auditorium this Friday at 9 AM.");
  assert.equal(announcement.announcementId, "ann-1");
  assert.equal(announcement.readAt, null);

  const fbEmbedOnly = buildAnnouncementNotificationRecord({
    userId: "u1",
    announcementId: "ann-2",
    postType: "information",
    title: "UCU PACC Facebook Update",
    body: "",
  });
  assert.equal(fbEmbedOnly.title, "New PACC Information");
  assert.equal(fbEmbedOnly.body, "UCU PACC Facebook Update");
});

test("notifyPublishedAnnouncement fans out only to matching active audiences and is retry-idempotent", {skip: !process.env.FIRESTORE_EMULATOR_HOST}, async () => {
  const app = initializeApp({projectId: "demo-announcement-notifications"}, "announcement-notif-test");
  const db = getFirestore(app);
  try {
    await Promise.all([
      db.doc("users/student-active").set({populationRole: "student", accessRole: "appUser", accountStatus: "active"}),
      db.doc("users/teaching-active").set({populationRole: "teaching", accessRole: "appUser", accountStatus: "active"}),
      db.doc("users/student-suspended").set({populationRole: "student", accessRole: "appUser", accountStatus: "suspended"}),
      db.doc("users/portal-staff").set({populationRole: "nonTeaching", accessRole: "portalStaff", staffAccountStatus: "approved", accountStatus: "active"}),
    ]);

    const first = await notifyPublishedAnnouncement({
      db,
      announcementId: "ann-100",
      data: {
        status: "published",
        postType: "announcement",
        audienceRoles: ["student"],
        title: "Exam Break Reminder",
        body: "Take care of yourself this finals week.",
      },
    });
    assert.equal(first, 1);

    const studentNotif = await db.doc("notifications/announcement_ann-100_student-active").get();
    assert.equal(studentNotif.exists, true);
    assert.equal(studentNotif.data()?.type, ANNOUNCEMENT_PUBLISHED_NOTIFICATION_TYPE);
    assert.equal(studentNotif.data()?.announcementId, "ann-100");
    assert.equal((await db.doc("notifications/announcement_ann-100_teaching-active").get()).exists, false);
    assert.equal((await db.doc("notifications/announcement_ann-100_student-suspended").get()).exists, false);
    assert.equal((await db.doc("notifications/announcement_ann-100_portal-staff").get()).exists, false);

    // Retry must not duplicate or reset readAt.
    await studentNotif.ref.update({readAt: "already-read"});
    const second = await notifyPublishedAnnouncement({
      db,
      announcementId: "ann-100",
      data: {
        status: "published",
        postType: "announcement",
        audienceRoles: ["student"],
        title: "Exam Break Reminder",
        body: "Take care of yourself this finals week.",
      },
    });
    assert.equal(second, 0);
    assert.equal((await studentNotif.ref.get()).data()?.readAt, "already-read");
  } finally {
    await deleteApp(app);
  }
});
