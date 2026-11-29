import assert from "node:assert/strict";
import {beforeEach, test} from "node:test";

import {getApps, initializeApp} from "firebase-admin/app";
import {getFirestore, Timestamp} from "firebase-admin/firestore";

import {
  fileSecretChatReport,
  moderateSecretChatReport,
  parseModerationInput,
  parseReportInput,
  REPORT_SUMMARIES,
  REPORTS,
} from "./secret_chat_reports";

const emulated = Boolean(process.env.FIRESTORE_EMULATOR_HOST);
if (emulated && !getApps().length) initializeApp({projectId: "demo-secret-chat-reports"});

test("report input accepts only known targets, ids and reasons", () => {
  assert.deepEqual(
    parseReportInput({targetType: "post", targetId: "post_1", reason: "spam", details: "  ads  "}),
    {targetType: "post", targetId: "post_1", reason: "spam", details: "ads"},
  );
  assert.throws(() => parseReportInput({targetType: "user", targetId: "x", reason: "spam"}));
  assert.throws(() => parseReportInput({targetType: "post", targetId: "a/b", reason: "spam"}));
  assert.throws(() => parseReportInput({targetType: "post", targetId: "post_1", reason: "boring"}));
  assert.throws(() => parseReportInput({
    targetType: "comment", targetId: "c1", reason: "other", details: "x".repeat(301),
  }));
  assert.throws(() => parseReportInput(null));
});

test("moderation input accepts only restore or remove", () => {
  assert.deepEqual(
    parseModerationInput({targetType: "comment", targetId: "c1", action: "remove"}),
    {targetType: "comment", targetId: "c1", action: "remove"},
  );
  assert.throws(() => parseModerationInput({targetType: "comment", targetId: "c1", action: "delete"}));
});

async function seedPost(status = "active") {
  await getFirestore().doc("secret_chats/post_1").set({
    authorId: "author",
    message: "Exams are a lot this week.",
    moderationStatus: status,
    createdAt: Timestamp.now(),
  });
}

beforeEach(async () => {
  if (!emulated) return;
  const db = getFirestore();
  for (const name of ["secret_chats", REPORTS, REPORT_SUMMARIES]) {
    const docs = await db.collection(name).listDocuments();
    await Promise.all(docs.map((ref) => ref.delete()));
  }
});

const report = {targetType: "post", targetId: "post_1", reason: "bullying", details: ""} as const;

test("three different reporters hide a post; repeats do not count", {skip: !emulated}, async () => {
  const db = getFirestore();
  await seedPost();

  assert.deepEqual(await fileSecretChatReport(db, "r1", report), {duplicate: false, hidden: false});
  assert.deepEqual(await fileSecretChatReport(db, "r1", report), {duplicate: true, hidden: false});
  await fileSecretChatReport(db, "r2", report);
  assert.equal((await db.doc("secret_chats/post_1").get()).data()?.moderationStatus, "active");

  assert.deepEqual(await fileSecretChatReport(db, "r3", report), {duplicate: false, hidden: true});
  assert.equal((await db.doc("secret_chats/post_1").get()).data()?.moderationStatus, "under_review");
  const summary = (await db.doc(`${REPORT_SUMMARIES}/post_post_1`).get()).data();
  assert.equal(summary?.reportCount, 3);
  assert.equal(summary?.status, "under_review");
  assert.equal(summary?.resolved, false);
});

test("authors cannot report themselves and removed items cannot be reported", {skip: !emulated}, async () => {
  const db = getFirestore();
  await seedPost();
  await assert.rejects(fileSecretChatReport(db, "author", report), {code: "failed-precondition"});
  await seedPost("removed");
  await assert.rejects(fileSecretChatReport(db, "r1", report), {code: "not-found"});
});

test("restoring resets the count; removing keeps the item hidden", {skip: !emulated}, async () => {
  const db = getFirestore();
  await seedPost();
  for (const reporter of ["r1", "r2", "r3"]) await fileSecretChatReport(db, reporter, report);

  await moderateSecretChatReport(db, "staff", {targetType: "post", targetId: "post_1", action: "restore"});
  const restoredPost = (await db.doc("secret_chats/post_1").get()).data();
  assert.equal(restoredPost?.moderationStatus, "active");
  assert.ok(restoredPost?.restoredAt);
  const restored = (await db.doc(`${REPORT_SUMMARIES}/post_post_1`).get()).data();
  assert.equal(restored?.reportCount, 0);
  assert.equal(restored?.resolved, true);
  // Reporter docs are marked restored so the app unhides the restored post,
  // while keeping the doc so earlier reporters cannot re-hide it.
  const r1Doc = (await db.doc(`${REPORTS}/post_post_1_r1`).get()).data();
  assert.equal(r1Doc?.moderationOutcome, "restored");
  assert.ok(r1Doc?.restoredAt);
  assert.equal((await fileSecretChatReport(db, "r1", report)).duplicate, true);

  await moderateSecretChatReport(db, "staff", {targetType: "post", targetId: "post_1", action: "remove"});
  assert.equal((await db.doc("secret_chats/post_1").get()).data()?.moderationStatus, "removed");
});
