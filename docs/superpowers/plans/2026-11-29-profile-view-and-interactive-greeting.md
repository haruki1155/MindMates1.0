# View Profile + Interactive Home Greeting Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Turn the Profile "Edit Profile" sheet into a read-only "View Profile" sheet (no role correction, no editable identity fields), and replace the static home "Welcome, X!" / "How are you feeling today?" with a time-aware tappable greeting and an answerable daily thought question.

**Architecture:** Client-only Flutter change. The profile sheet stays a private widget in `profile_screen.dart` but drops its form; the photo picker uploads directly through the existing `UserProvider.uploadProfileImage`. The greeting/question logic lives in one new pure-Dart-plus-widget file under `lib/features/home/widgets/`, consumed by the existing `HomeWelcomeCard`, which receives `now` from `HomeScreen._nowProvider` (already used for day-boundary refresh).

**Tech Stack:** Flutter, Provider, flutter_test.

**Spec:** the user's request of 2026-11-29 (chat): "Remove Role Correction, make the College or Department field non-editable same with the Student ID, make this Edit Profile View Profile because we already have Student Information Screen. Add an interactive Greeting and interactive thought Question instead of just showing Welcome and How are you feeling today? Make it interactive to the User."

## Global Constraints

- Work in worktree `.worktrees/profile-view-greeting`, branch `feat/profile-view-greeting` (from `origin/main` e3ccad9b). Never touch the main checkout (it holds uncommitted Mind Aid / Secret Chat work).
- No backend, rules, Functions, or schema changes. `UserProvider.requestRoleCorrection` / repository method stay (UI entry removed only).
- No new dependencies.
- Respect reduced motion: `MediaQuery.disableAnimationsOf(context)` → no wave animation.
- Greeting time zone is Manila (UTC+8), matching `home_screen.dart:118-119`.
- Run `dart format` only on files you changed.
- Known pre-existing failure, not yours: `home_screen_test` "home uses the authenticated Teaching profile instead of a stale Student assessment selection".

## Review Focus

1. Empty first name → greeting must read "Good morning!" (no ", !"). Pinned in Task 2 unit test.
2. Manila midnight-to-5am → "Good evening", not "Good morning" from the device's UTC clock. Pinned in Task 2 unit test (UTC 20:00).
3. 360 px phone at 1.4× text with answer chips + response shown must not overflow. Pinned by extending the existing "welcome card fits a 360 px phone" test in Task 2.
4. Photo picked but upload fails → sheet stays open and shows the provider's error; no success snackbar. Pinned in Task 1.
5. Non-student (Teaching) profile must not show the Student Information shortcut (that screen is student-only, `profile_screen.dart:231-235`). Pinned in Task 1.

---

### Task 1: Edit Profile → read-only View Profile

**Files:**
- Modify: `lib/features/profile/screens/profile_screen.dart` (`_openEditProfile` ~496-516, tooltip ~752, `_EditProfileSheet` 1444-1817, `_EditProfilePhotoPicker` 1819-1865, `_EditField` 1867-1897)
- Test: `test/features/profile/profile_screen_test.dart` (replace test at ~170 "Edit Profile offers a photo upload action")

**Interfaces:**
- Consumes: `UserProvider.uploadProfileImage(String uid, Uint8List bytes, {required String contentType}) → Future<bool>`, `UserProvider.errorMessage`, `UserProvider.isSaving`, `UserModel.{firstName, middleName, lastName, schoolId, department, roleLabel, effectivePopulationRole, profilePhotoUrl}`, `StudentInformationScreen(mode: StudentInfoMode.edit)`.
- Produces: tooltip `'View profile'`; sheet title `'View Profile'`; button key `Key('view-profile-student-information')`.

- [ ] **Step 1: Replace the old test with these failing tests**

```dart
testWidgets('View Profile is read-only and has no role correction', (tester) async {
  // provider with student user: firstName Leonardo, lastName Molar,
  // schoolId '2026-0001', department 'Computer Science', populationRole student
  await tester.pumpWidget(_profileApp(provider));
  await tester.tap(find.byTooltip('View profile'));
  await tester.pumpAndSettle();
  expect(find.text('View Profile'), findsOneWidget);
  expect(find.text('Edit Profile'), findsNothing);
  expect(find.text('Request role correction'), findsNothing);
  expect(find.text('Save Profile'), findsNothing);
  expect(find.byType(TextFormField), findsNothing);
  expect(find.text('2026-0001'), findsOneWidget);
  expect(find.text('Computer Science'), findsOneWidget);
  expect(find.byKey(const Key('view-profile-student-information')), findsOneWidget);
});

testWidgets('View Profile uploads a picked photo immediately', (tester) async {
  // same setup as the old photo test with imagePicker returning imageBytes
  await tester.tap(find.byTooltip('View profile'));
  await tester.pumpAndSettle();
  await tester.tap(find.text('Upload photo'));
  await tester.pumpAndSettle();
  expect(repository.uploadedBytes, imageBytes);
  expect(provider.user?.profilePhotoUrl, 'https://example.com/profile.png');
  expect(find.text('Profile photo updated.'), findsOneWidget);
});

testWidgets('View Profile keeps the sheet open when upload fails', (tester) async {
  // _FakeUserRepository configured to fail upload (add a `failUpload` flag if absent)
  // ...tap 'View profile', tap 'Upload photo', pumpAndSettle
  expect(find.text('View Profile'), findsOneWidget);
  expect(find.text('Profile photo updated.'), findsNothing);
});

testWidgets('Teaching profile has no Student Information shortcut', (tester) async {
  // user with populationRole teaching
  // ...tap 'View profile', pumpAndSettle
  expect(find.byKey(const Key('view-profile-student-information')), findsNothing);
});
```

- [ ] **Step 2: Run and confirm failure**

Run: `flutter test test/features/profile/profile_screen_test.dart`
Expected: FAIL. No widget has the tooltip 'View profile'.

- [ ] **Step 3: Implement**

- Rename `_EditProfileSheet` → `_ViewProfileSheet` and `_openEditProfile` → `_openViewProfile`. Change the tooltip to `'View profile'` and the title to `'View Profile'`.
- Delete `_formKey`, all five controllers, `_required`, `_save`, `_requestRoleCorrection`, the `Form`, the "Request role correction" button, the "Save Profile" button and `_EditField`.
- Show each value as `InputDecorator(decoration: _editDecoration(label), child: Text(value))`, following the existing "Verified population role" row. Fields, in order: First name, Middle name, Last name, School ID, College or Department, Verified population role. An empty value shows `'—'`.
- Keep `_EditProfilePhotoPicker`. `_pickImage` now calls `uploadProfileImage(widget.user.id, bytes, contentType:)` right after its validation passes:
  - On success, show the snackbar `'Profile photo updated.'` and keep the sheet open. The avatar comes from the provider's updated user, so the sheet should `context.watch<UserProvider>().user?.profilePhotoUrl ?? widget.user.profilePhotoUrl`.
  - On failure, show `errorMessage ?? 'The photo could not be uploaded.'`.
  - Disable the picker while `isSaving`.
- When `effectivePopulationRole == PopulationRole.student`, add `OutlinedButton.icon(key: Key('view-profile-student-information'), icon: Icon(Icons.badge_outlined), label: Text('Update in Student Information'))`. It pops the sheet, then pushes `StudentInformationScreen(mode: StudentInfoMode.edit)`, the same route as `profile_screen.dart:240-248`.
- Below the fields, add one caption line: `'Your name, School ID and college come from your official record.'`

- [ ] **Step 4: Run the tests and confirm they pass**

Run: `flutter test test/features/profile/`
Expected: all pass.

- [ ] **Step 5: Analyze and commit**

```bash
flutter analyze lib/features/profile/screens/profile_screen.dart test/features/profile/profile_screen_test.dart
git add lib/features/profile/screens/profile_screen.dart test/features/profile/profile_screen_test.dart
git commit -m "feat(profile): make Edit Profile a read-only View Profile"
```

---

### Task 2: Interactive greeting + daily thought question

**Files:**
- Create: `lib/features/home/widgets/home_greeting.dart`
- Modify: `lib/features/home/widgets/home_dashboard_widgets.dart` (`HomeWelcomeCard` 341-436)
- Modify: `lib/features/home/screens/home_screen.dart` (~343, pass `now: widget._nowProvider()`)
- Test: create `test/features/home/home_greeting_test.dart`; modify `test/features/home/home_screen_test.dart` (~216-218, ~443-461)

**Interfaces:**
- Produces (in `home_greeting.dart`):
  - `String homeGreeting(DateTime now, String displayName)`: converts with `now.toUtc().add(const Duration(hours: 8))`. Hours 5–11 give `'Good morning'`, 12–17 give `'Good afternoon'`, and every other hour gives `'Good evening'`. Returns `'$part, $name!'`, or `'$part!'` when the trimmed name is empty.
  - `class HomeThoughtPrompt { final String question; final List<(String answer, String response)> answers; }` (const)
  - `const List<HomeThoughtPrompt> homeThoughtPrompts` (exact copy below)
  - `HomeThoughtPrompt homeThoughtPromptFor(DateTime now, int offset)`: takes the Manila date as above, then `index = (manilaDate.difference(DateTime.utc(2026)).inDays + offset) % homeThoughtPrompts.length`.
  - `class HomeGreeting extends StatefulWidget { const HomeGreeting({super.key, required this.now, required this.displayName}); }`. Text key `Key('home-greeting')`, followed by a 👋 that rotates through a short wave (about 600ms, ±0.12 turns) on each tap. No animation when `MediaQuery.disableAnimationsOf` is set. The whole thing is wrapped in `Semantics(button: true, label: greeting)`.
  - `class HomeThoughtCard extends StatefulWidget { const HomeThoughtCard({super.key, required this.now}); }`. It holds `_offset` and `_selected` (String?).
    - The question Text has key `Key('home-thought-question')`.
    - The answers are a `Wrap` of `ChoiceChip`s.
    - Picking one shows its response in an `AnimatedSwitcher` Text with key `Key('home-thought-response')`.
    - A `TextButton` with key `Key('home-thought-next')` and the label 'Ask me another' increments `_offset` and clears `_selected`.
    - State lasts only for the session; nothing is persisted.
- Consumes: `HomeScreen._nowProvider`.

Exact prompt copy:

| Question | Answer → Response |
|---|---|
| What gave you energy today? | People → "Connection matters. Who could you thank today?" · Rest → "Rest counts. Protect a little of it tonight." · Small wins → "Nice momentum. Celebrate one of them." |
| What's on your mind most right now? | School or work → "One step at a time. What's the next small task?" · Relationships → "People matter. A kind message can go a long way." · Myself → "Checking in with yourself is a good habit." |
| How is your body feeling? | Rested → "Great. Use that energy on something you enjoy." · Tense → "Try three slow breaths. Mind Aid can guide you." · Tired → "Be gentle with yourself. A short break may help." |
| What would make today a little better? | A break → "You deserve one. Even five minutes helps." · A talk → "Mind Aid is here anytime, and PACC counselors are a booking away." · A plan → "Write down one thing to do next. Start there." |
| What are you grateful for right now? | Someone → "Maybe let them know today." · Something → "Small things add up." · A moment → "Hold onto it for a second longer." |

- [ ] **Step 1: Write failing unit and widget tests in `home_greeting_test.dart`**

```dart
test('greeting follows Manila time', () {
  expect(homeGreeting(DateTime.utc(2026, 11, 29, 0), 'MJ'), 'Good morning, MJ!');   // 08:00 PHT
  expect(homeGreeting(DateTime.utc(2026, 11, 29, 5), 'MJ'), 'Good afternoon, MJ!'); // 13:00
  expect(homeGreeting(DateTime.utc(2026, 11, 29, 11), 'MJ'), 'Good evening, MJ!');  // 19:00
  expect(homeGreeting(DateTime.utc(2026, 11, 29, 20), 'MJ'), 'Good evening, MJ!');  // 04:00
  expect(homeGreeting(DateTime.utc(2026, 11, 29, 0), '  '), 'Good morning!');
});

test('thought prompt is stable per day and rotates with offset and day', () {
  final d = DateTime.utc(2026, 11, 29, 2);
  expect(homeThoughtPromptFor(d, 0), same(homeThoughtPromptFor(d.add(const Duration(hours: 3)), 0)));
  expect(homeThoughtPromptFor(d, 1).question, isNot(homeThoughtPromptFor(d, 0).question));
  expect(homeThoughtPromptFor(d.add(const Duration(days: 1)), 0), same(homeThoughtPromptFor(d, 1)));
});

testWidgets('answering shows a response and Ask me another changes the question', (tester) async {
  final now = DateTime.utc(2026, 11, 29, 2);
  await tester.pumpWidget(MaterialApp(home: Scaffold(body: HomeThoughtCard(now: now))));
  final prompt = homeThoughtPromptFor(now, 0);
  expect(find.byKey(const Key('home-thought-response')), findsNothing);
  await tester.tap(find.text(prompt.answers.first.$1));
  await tester.pumpAndSettle();
  expect(find.text(prompt.answers.first.$2), findsOneWidget);
  await tester.tap(find.byKey(const Key('home-thought-next')));
  await tester.pumpAndSettle();
  expect(find.text(homeThoughtPromptFor(now, 1).question), findsOneWidget);
  expect(find.byKey(const Key('home-thought-response')), findsNothing);
});

testWidgets('greeting wave respects reduced motion', (tester) async {
  await tester.pumpWidget(MaterialApp(home: MediaQuery(
    data: const MediaQueryData(disableAnimations: true),
    child: Scaffold(body: HomeGreeting(now: DateTime.utc(2026, 11, 29, 0), displayName: 'MJ')))));
  await tester.tap(find.byKey(const Key('home-greeting')));
  await tester.pump();
  expect(tester.hasRunningAnimations, isFalse);
  expect(find.text('Good morning, MJ!'), findsOneWidget);
});
```

- [ ] **Step 2: Run and confirm failure**

Run: `flutter test test/features/home/home_greeting_test.dart`
Expected: FAIL (the file `home_greeting.dart` doesn't exist yet).

- [ ] **Step 3: Implement `home_greeting.dart`** following the Interfaces block. Style the greeting with the existing welcome text style (orange, 21, w800, single line with ellipsis) and the question with the old mutedGold 14 w800. Chips use `HomePalette` colours.

- [ ] **Step 4: Wire it into `HomeWelcomeCard`**
  - Add a required `final DateTime now;`.
  - Replace the `welcomeText` Text with `HomeGreeting(now: now, displayName: displayName)`.
  - Replace the 'How are you feeling today?' Text with `HomeThoughtCard(now: now)`.
  - In `home_screen.dart`, pass `now: widget._nowProvider()`.
  - Grep `HomeWelcomeCard(` in `lib/` and `test/`, and update every constructor call.

- [ ] **Step 5: Update `home_screen_test.dart`**
  - At ~216, replace `find.text('Welcome, Leonardo!')` with `find.textContaining('Leonardo!')`.
  - Replace every `find.text('How are you feeling today?')` with `find.byKey(const Key('home-thought-question'))`.
  - In the 360 px / 1.4× test, before the `takeException` assert, add a step that taps the first `ChoiceChip` and then calls `pumpAndSettle`. This is Review Focus #3.

- [ ] **Step 6: Run the tests and confirm they pass**

Run: `flutter test test/features/home/`
Expected: everything passes except the known Teaching-profile failure listed in Global Constraints.

- [ ] **Step 7: Analyze and commit**

```bash
flutter analyze lib/features/home test/features/home
git add lib/features/home test/features/home
git commit -m "feat(home): interactive greeting and daily thought question"
```

---

### Task 3: Device check

- [ ] Build: `flutter build apk --debug --flavor staging --dart-define=APP_ENV=staging`
- [ ] Install on the TECNO device (8126202000003235): `adb -s 8126202000003235 install -r build/app/outputs/flutter-apk/app-staging-debug.apk`. Then confirm with `adb shell dumpsys package com.example.mind_mates.staging | grep lastUpdateTime`.
- [ ] The user checks the result on the device. Commit or push only when they ask.
