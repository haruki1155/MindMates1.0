# Plan: Secret Chat (Forum) thread redesign + Sleep Quality v2

## Context
The user asked for two things. First, the Forum (called **Secret Chat** in the code) needs a better experience:
- a Threads-style redesign
- a working Comment button
- delete and report for posts and comments
- a better Secret Chat Profile screen

Second, **Sleep Quality** should become genuinely useful: easy logging, clear analytics, goals, and a calendar that also appears on the app's main calendar.

Decisions made in the brainstorm:
- "Thread style" means the Secret Chat thread.
- Reports are handled by a **server function**. An item is automatically hidden for admin review once **3 different people** report it.
- The look is **Threads-style** (flat items, avatar on the left, a line joining a post to its replies). The yellow/gold `SecretChatPalette` stays.
- Quick sleep log: **3 taps** (bed time, wake time, a 1–5 face rating), with the current full form under "Add details".
- Sleep goals: **hours per night, bedtime target, wake-time target**.
- Charts: **add `fl_chart`**. The user chose this over hand-drawing.

There are two independent projects, so there will be **two branches and two PRs**, both from `main`.

## Pre-step: protect the working tree
`feat/appointment-two-way-agreement` has uncommitted Secret Chat changes:
- `secret_chat_screen.dart`: opens the thread without waiting for the read to be recorded (the real root cause of the feed's Comment bug), and removes the old `_CommentsSheet`.
- `secret_chat_thread_screen.dart`: adds the Replies header and `mounted` guards.

It also has unrelated Mind Aid changes.
- Before starting, ask the user how to carry the two Secret Chat files onto the new branch, either a patch (`git diff -- <2 files>`, then apply) or a WIP commit. Leave the Mind Aid diffs untouched.
- No stash, reset or checkout of the user's changes without approval.
- Write the design doc to `docs/superpowers/specs/2026-11-29-secret-chat-and-sleep-design.md` as the first commit of each branch (or once, on the first branch).

---

## PR A — `feat/secret-chat-thread-redesign`

### A1. Comment button and stale counts (thread)
- `lib/features/secret_chat/screens/secret_chat_thread_screen.dart`:
  - Add a `FocusNode` to `_ReplyComposer`. Make `onComments` (currently `() {}`, line 83) call `_focusNode.requestFocus()` and scroll to the bottom.
  - Fix the stale counts: watch `SecretChatProvider` with `context.select`/`Consumer`, look the post up by id, and fall back to `widget.post`. Use the same `Provider` pattern as `secret_chat_page.dart`.
  - If the post disappears from the provider (deleted or hidden), pop the screen with a snackbar.

### A2. Threads-style redesign (feed + thread)
- Change `lib/features/secret_chat/widgets/secret_chat_post_card.dart` to a flat layout:
  - avatar column with an optional connector line (`showThreadLine` bool)
  - alias · relative time · `⋯` menu
  - body text
  - a row with ♡ like, 💬 reply and 🔖 save, plus counts
- Rewrite `_CommentBubble` in the thread screen in the same style, with a connector line between replies.
- Reuse `SecretChatAvatar`, `SecretChatPalette` and `SecretChatSafetyValidator`. Don't add a new theme.

### A3. Delete and report (`⋯` menu on posts and comments)
**Menu.** Own item → Delete, which reuses the existing confirm dialog. Someone else's item → Report: a bottom sheet with reasons (`bullying`, `self_harm_concern`, `personal_info`, `spam`, `other`) and optional details of up to 300 characters.

**Deleting a post.** Already works through the `deleteSecretChatPost` callable (`functions/src/index.ts:243`).

**Deleting a comment.**
- The rules already allow an author to delete their own comment (`allow delete: if isAdmin() || authorId == uid`), and the `syncSecretChatComment` trigger (`index.ts:1211`, `onDocumentWritten`) already decrements `commentCount` on delete. So no new function is needed.
- Add `SecretChatRepository.deleteComment(commentId)` and a provider method.
- The model already has `authorId`. Add `isMine` to `SecretChatComment`, using the same approach as `SecretChatModel` (`models/secret_chat_model.dart:125`).

**Reporting: new callable `reportSecretChatContent`** in `functions/src/index.ts`. Follow the shape of `deleteSecretChatPost`: `requireAuthenticatedUser`, strict input validation, then a transaction.
- **Input:** `{targetType: 'post'|'comment', targetId, reason, details?}`. Validate it at the boundary (enum, id format with no `/`, length limits, `boundedText`).
- The transaction:
  - checks the target exists and is `active`, and rejects self-reports
  - writes `secret_chat_reports/{targetType}_{targetId}_{reporterUid}` with `create` semantics (a repeat report is a no-op)
  - increments `reportCount` on the summary doc `secret_chat_report_summaries/{targetType}_{targetId}`, which stores the latest reasons
  - once `reportCount >= 3`, sets the target's `moderationStatus = 'under_review'`
- The existing rules already hide non-`active` items from non-admins, and the comment trigger already corrects `commentCount`.
- **Rules:** both new collections get read for `isAdmin()` only and no client writes. Add rules tests to `functions/src/firebase_secret_chat_rules.rules.ts`.
- **Client:**
  - `SecretChatRepository.reportContent(...)` calls the callable the same way `deletePost` does.
  - The provider hides the reported item for the reporter straight away. Keep a local set of hidden ids, persisted with `shared_preferences` (or whatever per-user local store the provider already uses).

**Admin review.**
- Add a "Secret Chat reports" section to `lib/features/admin/screens/admin_portal.dart`, using its existing section/nav pattern and `admin_theme.dart`.
- It lists summaries sorted by `reportCount`, showing the content preview, reasons, count and status.
- **Restore** sets `moderationStatus` back to `active`, and **Remove** sets it to `removed`. Both go through one admin callable, `moderateSecretChatContent`, which checks for admin on the server and resolves the summary.

### A4. Secret Chat Profile screen
`lib/features/secret_chat/screens/secret_chat_profile_screen.dart`:
- **Hero:** photo, alias, and one stats line ("12 posts · 48 reactions · 9 replies") built from the existing stats.
- **Edit profile:** the current `_AliasCard` and the photo actions move into a bottom sheet. Keep the "Protect your privacy" confirm, and keep saving through the existing `saveSecretChatProfile`/photo callables.
- **Tabs** Posts | Saved:
  - The Posts tab shows the user's posts in the new thread style.
  - The Saved tab is built from the provider's existing save interactions. If the provider doesn't expose saved posts yet, add a minimal query on `secret_chat_interactions` (type save, userId == me).

### A tests
- Widget tests:
  - tapping 💬 in the thread focuses the composer
  - the `⋯` menu shows Delete on own items and Report on others' items
  - a reported item disappears from the feed
- Model test for comment `isMine`.
- Rules tests: reports and summaries are admin-read-only with no client writes.
- Functions unit tests for `reportSecretChatContent`: validation, repeat no-op, the threshold of 3 hides the item, and self-report is rejected.
- Update the existing secret chat tests that the redesign breaks.

---

## PR B — `feat/sleep-quality-v2`

### B1. Dependency
- Add `fl_chart` to `pubspec.yaml` (the latest version compatible with the project's Flutter SDK).
- Run `flutter pub get`.

### B2. Quick log (Today tab)
- **Screen:** `lib/features/sleep/screens/sleep_quality_screen.dart` becomes a 4-tab layout (`DefaultTabController`): **Today · Trends · Goals · Calendar**.
- **Quick log card:**
  - bed and wake time pickers, pre-filled from the average of the last 7 entries (falling back to 11:00 PM and 7:00 AM)
  - live "7h 15m" duration
  - 5 face buttons and a Save button
- **Values it saves:**
  - `sleepOnsetAt = attemptedSleepAt` and `outOfBedAt = finalWakeAt`
  - awakenings and naps = 0
  - `perceivedQuality = restfulness = rating`
  - `daytimeSleepiness = null`, since the quick log doesn't ask about it (don't invent data)
- "Add details" opens the existing full form, pre-filled.
- **Nullable `daytimeSleepiness`:**
  - Model (`sleep_models.dart`): make it nullable and handle null in `fromJson`, the calculator and the summaries.
  - `firestore.rules` `validSleepEntry` (~line 386): accept `null` or an int from 1 to 5. This is an additive change.
  - Rules test in `functions/src/firestore_sleep_rules.rules.ts`.
  - Check that the current release's parser won't crash on null: older APKs reading synced entries.
- Saving reuses the existing `SleepProvider` save path. Local encrypted storage and the opt-in cloud sync stay unchanged.

### B3. Trends tab (fl_chart)
- 7d/30d toggle.
- `BarChart` of hours slept per night, with the hours goal as a horizontal `ExtraLinesData` line.
- Quality shown as a dot series or a colored bar per night.
- Stat tiles: average hours, quality, bedtime and wake time, plus % of nights that hit each goal.
- Reuse `SleepCalculator`/`SleepWindowSummary` and the existing "Possible patterns" section.
- Empty state below 2 entries.

### B4. Goals tab
- **New `SleepGoals` model:** `targetSleepMinutes?`, `targetBedtime?` (minutes after midnight), `targetWakeTime?`, `toleranceMinutes = 30`.
- **Storage:** persist it next to the consent and entries in the same local secure store through `SleepRepository`.
- **Cloud sync** only if the user consented: add an optional `goals` map to the `sleep_preferences` `hasOnly` list (`firestore.rules:414`), with shape validation. Additive, plus a rules test.
- **UI:** each goal has a toggle and a picker, a progress ring, and "4 of 7 nights this week".
- Goal evaluation is a pure function on `SleepEntry` plus `SleepGoals`, with unit tests (including bedtimes that cross midnight).

### B5. Sleep calendar and main calendar
- **Calendar tab:** a month grid where each `wakeDateKey` gets a colored quality dot. Tapping a day shows that entry, or "Log this night".
- **Main calendar** (`lib/features/home/screens/home_appointment_calendar_screen.dart`):
  - also watch `SleepProvider.entries`
  - build a `Map<String wakeDateKey, SleepEntry>`
  - pass a `hasSleep`/quality flag into `_CalendarDay` to draw a 🌙 marker next to the appointment marks
  - for the selected day, add a compact sleep summary card under the appointment list that opens `/sleep-quality`
- It reads local data, so it works without cloud sync. Keep the appointment logic untouched.

### B tests
- Unit tests:
  - quick-log entry building
  - goal evaluation, including bedtimes that cross midnight
  - nullable `daytimeSleepiness` (JSON round trip and summaries)
- Widget tests:
  - quick log saves with 3 taps
  - the main calendar shows the 🌙 marker for a day with an entry
- Rules tests for the nullable field and the `goals` map.

---

## Not in scope
- bedtime reminders and notifications
- sleep suggestions or AI coaching
- mood on the main calendar
- auto-moderation using text analysis beyond the existing validator

## Deploy notes (don't deploy unless the user asks)
- PR A needs the new callables (`reportSecretChatContent`, `moderateSecretChatContent`) and the rules.
- PR B needs only rules.
- When deploying to staging, deploy only the named functions. Never use `--force`. Callables are in us-central1.
- Staging runs ahead of `main`, so rules must be merged with the staging-deployed rules, not deployed from `main`.

## Verification
1. `flutter analyze` on the changed files.
2. `flutter test test/features/secret_chat test/models test/repositories` for A, and the sleep and home calendar tests for B.
3. `cd functions && npm run build && npm test`. Run the rules tests against the emulator (port 18080, the project convention).
4. Manual check on the device or emulator:
   - **Secret Chat:** open a thread from the feed (it opens immediately), tap 💬 (keyboard opens), post a reply (count updates), delete your own reply (count drops), report from 3 test accounts (the item hides), then restore it in the admin portal.
   - **Sleep:** quick log in 3 taps, then check the charts on Trends, set goals and see the rings, and see 🌙 on both the sleep calendar and the main calendar.
