import assert from "node:assert/strict";
import {test} from "node:test";

import {
  buildForumNotificationRecord,
  isEligibleForumPostRecipient,
  openForumTopicLabel,
  trimForumPreview,
} from "./forum_notifications";
import {
  OPEN_FORUM_TOPICS,
  parseForumSpaceInput,
} from "./secret_chat_publish";

test("OPEN_FORUM_TOPICS enforces strictly 3 curated topic categories", () => {
  assert.equal(OPEN_FORUM_TOPICS.length, 3);
  assert.deepEqual(
    [...OPEN_FORUM_TOPICS],
    ["academic_stress", "mental_wellness", "peer_support"],
  );
  assert.equal(openForumTopicLabel("academic_stress"), "Academic & Stress");
  assert.equal(openForumTopicLabel("mental_wellness"), "Mental Wellness & Coping");
  assert.equal(openForumTopicLabel("peer_support"), "Peer Support & Positivity");
  assert.equal(openForumTopicLabel("unknown_topic"), null);
});

test("parseForumSpaceInput validates General Forum and 3-category Open Forum spaces", () => {
  assert.deepEqual(parseForumSpaceInput({}), {
    forumSpace: "general",
    openForumTopic: null,
  });
  assert.deepEqual(parseForumSpaceInput({forumSpace: "general"}), {
    forumSpace: "general",
    openForumTopic: null,
  });
  assert.deepEqual(
    parseForumSpaceInput({forumSpace: "open_forum", openForumTopic: "academic_stress"}),
    {forumSpace: "open_forum", openForumTopic: "academic_stress"},
  );
  assert.throws(() => parseForumSpaceInput({forumSpace: "open_forum"}));
  assert.throws(() =>
    parseForumSpaceInput({forumSpace: "open_forum", openForumTopic: "fourth_topic"}),
  );
  assert.throws(() =>
    parseForumSpaceInput({forumSpace: "general", openForumTopic: "academic_stress"}),
  );
  assert.throws(() => parseForumSpaceInput({forumSpace: "invalid_space"}));
});

test("isEligibleForumPostRecipient excludes author, staff, inactive, and muted users", () => {
  const muted = new Set(["stu-muted"]);
  assert.equal(
    isEligibleForumPostRecipient("stu-1", {accessRole: "appUser", accountStatus: "active"}, "author-1", muted),
    true,
  );
  assert.equal(
    isEligibleForumPostRecipient("stu-legacy", {role: "student"}, "author-1", muted),
    true,
  );
  assert.equal(
    isEligibleForumPostRecipient("author-1", {accessRole: "appUser"}, "author-1", muted),
    false,
  );
  assert.equal(
    isEligibleForumPostRecipient("stu-muted", {accessRole: "appUser"}, "author-1", muted),
    false,
  );
  assert.equal(
    isEligibleForumPostRecipient("counselor-1", {accessRole: "counselor"}, "author-1", muted),
    false,
  );
  assert.equal(
    isEligibleForumPostRecipient("admin-1", {role: "admin"}, "author-1", muted),
    false,
  );
  assert.equal(
    isEligibleForumPostRecipient("staff-1", {accessRole: "appUser", staffAccountStatus: "approved"}, "author-1", muted),
    false,
  );
  assert.equal(
    isEligibleForumPostRecipient("inactive-1", {accessRole: "appUser", accountStatus: "disabled"}, "author-1", muted),
    false,
  );
});

test("buildForumNotificationRecord formats reaction, comment, and post payloads with pseudonym only", () => {
  const nowMs = Date.parse("2026-11-30T00:00:00Z");

  const reaction = buildForumNotificationRecord({
    userId: "author-1",
    type: "forum_reaction",
    postId: "post-1",
    actorAlias: "Calm Owl",
    preview: "Finals week is tough but we can get through it.",
    nowMs,
  });
  assert.equal(reaction.userId, "author-1");
  assert.equal(reaction.type, "forum_reaction");
  assert.equal(reaction.title, "New reaction on your Forum post");
  assert.match(String(reaction.body), /^Calm Owl reacted to your post:/);
  assert.equal(reaction.postId, "post-1");
  assert.equal(reaction.readAt, null);

  const comment = buildForumNotificationRecord({
    userId: "author-1",
    type: "forum_comment",
    postId: "post-1",
    actorAlias: "Gentle Star",
    preview: "Sending encouragement!",
    nowMs,
  });
  assert.equal(comment.title, "New reply on your Forum post");
  assert.equal(comment.body, 'Gentle Star replied: "Sending encouragement!"');

  const openForumPost = buildForumNotificationRecord({
    userId: "stu-2",
    type: "forum_post",
    postId: "post-2",
    forumTopic: "peer_support",
    actorAlias: "Anonymous",
    preview: "Grateful for everyone helping each other today!",
    nowMs,
  });
  assert.equal(openForumPost.title, "New post in Open Forum · Peer Support & Positivity");
  assert.equal(openForumPost.forumTopic, "peer_support");
  assert.equal(
    trimForumPreview("   Multiple   spaces   here   ", 15),
    "Multiple space…",
  );
});
