# A saved training plan that adapts (stage 4 design)

The owner read this design on 1 Jan 2027 and said "This all looks good", which accepts the six recommendations in
[Decisions for the owner](#decisions-for-the-owner). The generator it builds on is in `training-plan.md`.

**Built so far:** prompt 1 (`planCheck`, `PLAN_GENERATOR` and the fixture) and prompt 2 (the three collections, their rules and
`TrainingPlanManager`, switched off), and prompt 3 (the Swift copy, held to the fixture by `PlanParityTests`) and prompt 4
(swims in Past Workouts, and `PlanMatches`) and prompt 5 (every screen, from the boards the owner approved on 1 Jan 2027,
still switched off: see [What the screens settled](#what-the-screens-settled)). Where the build had to settle something this
design left open, `training-plan.md`, "When the plan is written again", is the rule.

## Summary

Stage 4 saves the answers behind a plan and what was actually done, never the plan’s weeks. The phone works the weeks out again from the answers each time, with the generator that is already in `maths/` (PR 469). When training falls behind, or an illness or injury stops it, the app proposes a new plan from today and the person accepts it or keeps the old one.

It is the first stage that changes stored data and the server’s rules. It adds three collections that only their owner can read, three rules blocks, no Cloud Function and no index. Nothing existing is renamed, retyped or removed.

It is written so that another session can build it from the last section without this conversation.

**Six decisions are the owner’s before the build starts.** The main ones are saving swims, rides and runs to the server, whether they count toward the weekly goal, that a new plan is always proposed and never silent, and that the screens wait for approved artboards. All six are listed at the end with a recommendation each.

## What gets saved

Three collections under `users/{uid}`. Every field name is snake\_case, every field not marked required is optional, and dates of a day are `YYYY-MM-DD` strings in the person’s own calendar, as the generator takes them.

| Collection | One document is | Written when |
| --- | --- | --- |
| `race_plans/{plan_id}` | One plan from one day onward: the answers, the profile, the thresholds | A plan is made, its thresholds change, or it ends |
| `cardio_sessions/{session_id}` | One swim, ride or run that was done | A session is marked done by hand or matched from Apple Health |
| `plan_weeks/{plan_id}_{monday}` | How one week went: sore spots, illness, days off, sessions moved or skipped | The person answers “How are you this week?” or moves a session |

Plans are in `race_plans` because `users/{uid}/training_plans` is taken: it holds copies of macrocycles from before they were renamed, which `functions/scripts/migrateMesocycleNames.js --delete-old` deletes.

**A plan is never edited into a different plan.** Changing the answers, or accepting a proposed new plan, makes a new document whose `replaces_plan_id` names the old one, and the old one gets `status: replaced` and `ended_on`. Weeks before a plan’s `from` are read from the plan it replaced. This is how weight goals already work (`GoalManager`), and it keeps the past from being rewritten when the answers change.

### `race_plans/{plan_id}`

| Field | Type | Notes |
| --- | --- | --- |
| `plan_id`, `user_id`, `created_at` | string, string, timestamp | Required. Frozen by the rules. |
| `from` | day | Required. Frozen. The generator’s `from`. |
| `generator` | int | Required. Frozen. Starts at 1. See below. |
| `status` | `active`, `replaced`, `finished`, `abandoned` | Required. One active plan at a time. |
| `races` | array of `{day, distance, priority}` | Required. `SeasonRace` as it is. Empty in a plan without a race. |
| `answers` | map | Required. The rest of `TrainingSeasonInput`: `usual_minutes`, `most_minutes`, `longest`, `usual_by_sport`, `long_ride_day`, `long_run_day`, `pool_days`, `lift_days`, `rest_days`, `goal`, `raced_before`, `careful`, `after_break`, `weak_sport`, `fixed`, `cross_train`, `sports`. `sports` is the plan's own when `races` is empty (2 Jan 2027). |
| `profile` | `standard`, `gentle`, `littleTime` | Required. |
| `settings` | map of number | Only the settings changed from the profile, by their `PLAN_LIMITS` path. |
| `thresholds` | map | `run_pace_s`, `ftp_w`, `swim_pace_s`, `heart_rest`, `heart_max`. The only part of a plan that is edited in place. |
| `threshold_tests` | array of `{day, kind, value}` | Each test result that set a threshold. |
| `replaces_plan_id`, `ended_on`, `reason` | string, day, string | `reason` is `answers`, `behind`, `break`, `race` or `generator`. |

**`generator`** is a whole number that `maths/` exports as `PLAN_GENERATOR` and raises whenever a rule change would alter the weeks of an existing plan. An app whose generator is newer than a plan’s keeps showing the weeks already past from `plan_weeks` and `cardio_sessions`, and proposes a new plan from today with reason `generator`. An app whose generator is older than a plan’s shows the plan read-only with “Update Compound to change this plan”. Without this, a rule fix would silently reshuffle someone’s past weeks.

### `cardio_sessions/{session_id}`

| Field | Type | Notes |
| --- | --- | --- |
| `session_id`, `user_id`, `created_at` | string, string, timestamp | Required. Frozen. |
| `day` | day | Required. |
| `kind` | `swim`, `ride`, `run` | Required. |
| `minutes` | int | Required. |
| `distance_m`, `climbed_m`, `heart_rate` | number | From Apple Health where it has them. |
| `effort` | int, 1 to 10 | How hard it felt. Asked once, after the session. |
| `source` | `health`, `manual` | Required. |
| `health_id` | string | The Apple Health workout’s UUID, so the same workout is never saved twice. |
| `plan_id`, `planned_index` | string, int | The planned session it stands for, if any: its place among its week’s sessions, as `moved` and `skipped` count. |
| `test_result` | number | A threshold test’s result: the 20 minutes’ average watts for a ride, or the threshold pace in seconds that \`thresholdPace\` gives for a run or swim. |

It holds no route, no lap data and no heart-rate trace. The document is what the plan needs to adapt and nothing more.

### `plan_weeks/{plan_id}_{monday}`

| Field | Type | Notes |
| --- | --- | --- |
| `plan_id`, `user_id`, `monday` | string, string, day | Required. Frozen. |
| `sore` | array of `{area, pain, is_worse}` | `SoreSpot` as it is. |
| `illness` | `headCold`, `feverOrChest` |  |
| `days_off` | int |  |
| `moved` | array of `{index, to_day}` | A planned session done on another day of the same week. |
| `skipped` | array of int | Planned sessions the person said they will not do. |
| `declined_on` | day | The last day a new plan was proposed and turned down, so it isn’t proposed again at once. |

This model must adopt `ReplacesClearedFields`: getting better clears `sore` and `illness`, and a merged save would never send that.

## Server rules and the contract

**Rules.** Three blocks in `firestore.rules` inside `match /users/{user_id}`, written like the `goals` block that is there now:

- read, create, update and delete only by the owner (`isAuthed() && request.auth.uid == user_id`);
- create only when `request.resource.data.user_id == user_id`;
- update may not touch the frozen fields: `plan_id`, `user_id`, `created_at`, `from` and `generator` on a plan; `session_id`, `user_id` and `created_at` on a session; `plan_id`, `user_id` and `monday` on a week.

Each block gets cases in `functions/rules.test.js` (`npm run test:rules`, which needs Java): the owner can, another signed-in user cannot, signed out cannot, and a frozen field cannot change.

**Nothing else on the server changes.** No Cloud Function, no index (every read is one person’s whole collection), no public profile field, no coach tool, no Strava. `onUserDeleted` already removes everything under `users/{uid}` with `recursiveDelete` (`functions/index.js`), so account deletion covers the new collections with no change. The build should still add a line for them to the deletion test.

**Contract.** Three folders in `contracts/firestore/`: `training_plan`, `cardio_session` and `plan_week`, each with `full.json` and `minimal.json`. They join `FirestoreContractTests` in `CompoundUnitTests/Contracts/`, and **the Swift models write nothing until those pass.** The React Native test (`mobile/src/models/contract.test.ts`) lists every contract folder, so it needs either a minimal model for each or an entry in whatever it uses to skip a folder: the build session must read that test and say which it did. The Dart copy is frozen and is not touched.

**Release.** The rules deploy to production only through the release workflow, with the owner’s approval, like every rules change. The app’s new screens stay behind a switch until then (see Screens), so an app build that reaches a phone before the rules do writes nothing to the new collections.

**Privacy.** Swims, rides, runs, pain and illness are health data. They fall under the yes that `DataPermissionManager` already asks for, and anything that saves them must check `mayKeepData`. The Privacy Policy draft lists what is kept, so it needs a line for training sessions and for injuries and illness: that is a change to a legal document and is the owner’s to approve.

## How the plan adapts

The plan adapts in two ways, and both are rules in `maths/`, written and tested there first.

**Within a week**, `adjustWeek` (built, PR 469) changes the week shown from that week’s `plan_weeks` document. Nothing is proposed and nothing else moves.

**Across weeks**, a new function `planCheck` in a new file `maths/src/planProgress.ts` looks at the finished weeks and returns at most one proposal. Accepting it makes a new plan from the coming Monday. Declining it keeps the plan, and the same proposal is not made again for 14 days.

| What `planCheck` sees | What it proposes |
| --- | --- |
| The last two finished weeks each had under 70% of their planned minutes done, with no illness or sore spot recorded. Easier weeks, race weeks and recovery weeks are not counted. | A plan whose `usual_minutes` is the average done in those two weeks and whose `longest` is the longest of each sport done in the last four weeks. Reason `behind`. |
| No session for 28 days, or two weeks in a row with no training for illness. | The same, with `after_break` set. Reason `break`. |
| One sport stopped by `adjustWeek` two weeks in a row. | The same answers with that sport in `careful`, which holds it where it is and keeps it easy. Reason `break`. |
| More done than planned. | Nothing. The plan never grows because someone did extra. They can change their answers themselves. |
| A threshold test was done. | Nothing. The result is saved to the plan’s `thresholds` and every later workout uses it. |
| The new plan would warn `raceTooSoon`. | The proposal still shows, with the warning, and keeping the current plan is the first choice. |

Rules that hold throughout:

- **A missed session is never made up.** It can be moved to another day of the same week, and that is all.
- **A done session stands for a planned one** when it is the same sport on the same day, or on the day the planned one was moved to. Its length does not have to match. Anything else done is extra: it counts toward the week’s minutes and stands for nothing.
- **A new plan is proposed, never applied.** The person sees what changes (weeks, biggest week, longest ride and run, before and after) and picks.
- `planCheck` takes today’s date as an argument, like everything in `maths/`.

**Every number here is Compound’s own choice**: 70%, two weeks, 28 days, 14 days, and not growing the plan for extra work. None has a study behind it, and the spec must say so. The one sourced rule they lean on is already in the generator: the long run and weekly running grow from what was really done in the last four weeks.

**Fixture.** The Swift app keeps its own copy of the maths, held to shared figures. So the build adds `contracts/fixtures/plan-parity.json`, recorded from `maths/`: about 40 cases of answers with their `trainingSeason` weeks, `weekWorkouts`, `adjustWeek` results and `planCheck` proposals. A Swift `PlanParityTests` suite reads it. Never re-record it to make Swift pass.

## Where done sessions come from

| Source | What it gives | State |
| --- | --- | --- |
| Apple Health | Runs and rides with minutes, distance, climb and average heart rate. A Garmin watch writes them there through Garmin Connect. | Read today by `HealthKitService+Activities` into `HealthActivity`, shown in Past Workouts, never saved. `HealthActivity.Kind` has `run`, `ride` and `lift` only. |
| Apple Health, swims | Minutes, distance and average heart rate for pool and open-water swims. | Read since prompt 4, in Past Workouts beside runs and rides. Someone who connected Health before isn’t asked again for swimming distance, so a swim can come without one. |
| By hand | Sport, minutes and how hard it felt. | New: “Mark as Done” on a planned session. |
| Garmin’s own API | Laps, power, and sending workouts to the watch. | Stage 5. It needs Garmin’s approval of the owner’s application. Nothing in stage 4 depends on it. |
| Strava | Nothing. | Compound only posts to Strava (owner, 30 Dec 2026). |

**Matching.** When the plan’s screen opens, the app reads Apple Health for the plan’s current week and the one before. A run, ride or swim there with no `cardio_sessions` document of the same `health_id` is offered as done: “Tuesday’s ride, 1 h 02. Count it?” One tap saves it and asks how hard it felt. Nothing is saved without that tap, because a walk to the shop recorded as a run should not move a plan.

**Power.** I have not checked whether a Garmin ride’s average power reaches Apple Health, so the design assumes it does not and a ride test’s result is typed in. A run test’s two distances and a swim test’s two distances are typed in too, unless Health has the distance for a session of exactly that length.

**The lifting row.** Past Workouts still shows a watch’s lift as its own row beside the workout logged in Compound. That fault is separate from stage 4 and is not fixed by it.

## Screens and Swift structure

**No screen is built before its artboard is approved.** The twenty `Car-*` boards on the page “Swim, bike, run and lift” were drawn before the generator existed and the owner has not judged them. The screens below are what the data and rules need. Their look is not designed here.

| Screen | What it does | Reads and writes |
| --- | --- | --- |
| Make a plan | The 14 answers, then the plan in summary with its warnings, then Save. | Writes `race_plans`. |
| The plan | Every week as a bar, the phases, the races, this week marked. | Reads the active plan and the ones it replaced. |
| A week | Each day’s sessions, done or not, with “How are you this week?”. | Reads all three collections. Writes `plan_weeks`. |
| A session | The workout’s steps with a pace, power or heart rate each, and Mark as Done. | Writes `cardio_sessions`. |
| A test result | The numbers from a threshold test, and the threshold they give. | Writes `thresholds` on the plan. |
| A new plan is proposed | Before and after, with Use the New Plan and Keep Mine. | Writes a new plan, or the decline on `plan_weeks`. |
| Today | Today’s planned session as a plate, beside the lift. | Reads only. |

`plan_weeks` gains one more optional field for the decline: `declined_on`, a day.

**Lifting.** The plan only says which days are lifting days and whether a lift is full or light. What the lift is still comes from the program’s queue (`MesocycleSchedule`), unchanged. A light day makes the queue’s next workout lighter, by the one rule in `LightDay`. The plan never reorders or skips the queue.

**Structure**, following the app’s rules (View, Presenter, Interactor, Manager):

- `Compound/Managers/Training/Plan/`: the models `TrainingPlanRecord`, `CardioSession` and `PlanWeekRecord` (`Codable`, `Sendable`, `CodingKeys` to snake\_case), and `TrainingPlanManager` with a `CollectionSyncEngine` for each collection, mock and production services, registered in `Dependencies.swift` and resolved in `CoreInteractor`. It joins the sign-in and sign-out steps because it holds a user’s data.
- `Compound/Managers/Training/Plan/Maths/`: the Swift copy of `trainingPlan.ts`, `planWorkout.ts`, `planHealth.ts` and `planProgress.ts`, as pure functions with the same names, held to `plan-parity.json`.
- `Compound/Core/Training/Plan/`: one module per screen above, each with previews on mock data, made with the `creating-screen` skill.
- `Compound/Components/Science/`: a `MethodInfo` for the plan, for zones and tests, and for the health rules, with the citations from `docs/specs/training-plan.md`, and a `MethodInfoButton` wherever a figure from them shows.
- A switch, `TrainingPlanAccess.isReleased`, like `CoachAccess.isReleased`: off, no screen is reachable and nothing writes. It turns on only on the owner’s word.
- Strings in `Localizable.xcstrings`, US spelling, every one in Spanish.

**Offline.** Saves go to the phone first and never wait for the server, as everywhere else. The weeks are computed on the phone, so the plan opens with no connection.

## Build order and task prompts

Five pull requests into `development`, each cut from `development` after PR 469 is merged. None starts before the release in PR 463 is in `main` and the owner has answered the decisions below. Swift builds and tests run on the owner’s Mac mini through `scripts/with-build-lock.sh`, one at a time, and a cloud session cannot build Swift.

| # | Pull request | Depends on | Touches the server |
| --- | --- | --- | --- |
| 1 | `planCheck`, `PLAN_GENERATOR` and the parity fixture, in `maths/` | PR 469 | No |
| 2 | Contract files, rules, Swift models and `TrainingPlanManager` | 1 | Yes: `firestore.rules` |
| 3 | The Swift copy of the plan maths, held to the fixture | 1 | No |
| 4 | Swims from Apple Health, and matching | 2 | No |
| 5 | The screens, behind the switch | 2, 3, 4 and approved artboards | No |

Each prompt below is complete by itself. Every pull request’s description carries **What changed**, **Decisions** and **Checks** sections, and says what ran on the Mac mini and its result.

### Prompt 1: the adapting rules

> **Goal.** Add the rules that decide when a training plan should be written again, and the figures the Swift app will be held to. Work only in `maths/`, `contracts/fixtures/`, `docs/specs/training-plan.md` and the `CLAUDE.md` calculations table.
>
> **Read first.** `docs/specs/training-plan.md`, `maths/src/trainingPlan.ts`, `maths/src/planWorkout.ts`, `maths/src/planHealth.ts`, their tests, and the design “Stage 4 design: a saved plan that adapts”, section “How the plan adapts”.
>
> **Create.** `maths/src/planProgress.ts` with `planCheck(weeks, done, weekStates, today, settings)` returning at most one proposal `{ reason, changes }`, where `changes` are the answers to write the plan again with; `PLAN_PROGRESS` holding every number (70%, 2 weeks, 28 days, 14 days); and `PLAN_GENERATOR = 1` exported from `trainingPlan.ts`. Export from `maths/src/index.ts`. `maths/test/planProgress.test.ts`, including a random check that a proposal never has a bigger `usual_minutes` than the plan it replaces. A script `maths/scripts/plan-parity.mjs` that writes `contracts/fixtures/plan-parity.json`: about 40 cases across all seven distances and three profiles, each with its `trainingSeason` weeks, the `weekWorkouts` of three of its weeks, four `adjustWeek` results and two `planCheck` results. A test that the committed fixture matches what the script writes.
>
> **Rules.** Time is passed in. A calculation cites a source or is listed as Compound’s own choice in the spec: every number in this file is Compound’s own choice, and the spec must say so. Use made-up answers in tests and fixtures, never a real person’s.
>
> **Tests.** In `maths/`: `npm run typecheck`, `npm test` (100% of lines and functions), `npm run check` (`functions/coach-maths.js` unchanged).
>
> **Branch.** From `development`. **Done** when the three commands pass, the spec has a section “When the plan is written again”, and the pull request is open with its Decisions.

### Prompt 2: what is saved

> **Goal.** Add the three collections a saved training plan needs, their rules, their contract files, their Swift models and the manager. No screen. Nothing reachable writes yet.
>
> **Read first.** The design’s sections “What gets saved” and “Server rules and the contract”. `firestore.rules` (the `goals` block), `functions/rules.test.js`, `contracts/README.md`, `docs/specs/flutter/firestore-contract.md`, `Compound/Managers/Goal/`, `Compound/Managers/DataManagers/ReplacesClearedFields.swift`, `CompoundUnitTests/Contracts/`, `mobile/src/models/contract.test.ts`, and the `creating-model` and `creating-manager` skills.
>
> **Create.** `contracts/firestore/{training_plan,cardio_session,plan_week}/{full,minimal}.json`. Three rules blocks and their cases. `Compound/Managers/Training/Plan/Models/` with `TrainingPlanRecord`, `CardioSession`, `PlanWeekRecord` (`PlanWeekRecord` adopts `ReplacesClearedFields`). `TrainingPlanManager` with mock and production services, registered in `Dependencies.swift`, resolved in `CoreInteractor`, joined to sign-in and sign-out, and checking `mayKeepData` before any save. `TrainingPlanAccess.isReleased = false`. Contract tests, and manager tests with `TestManagers.collectionEngine(…, firestoreSaves: true)` that clearing `sore` and `illness` reaches the saved document.
>
> **Rules.** Shapes are frozen once shipped: required fields are only those the design marks required. A changed plan is a new document, never an edit, except `thresholds`, `threshold_tests`, `status`, `ended_on` and `reason`. Saves never wait for the server. Say in the pull request how the React Native contract test was kept passing. Do not deploy rules anywhere: production is deployed only by the release.
>
> **Tests.** In `functions/`: `npm test` and `npm run test:rules`. On the Mac mini: `FirestoreContractTests` and the new manager suite, then the full unit suite once. `swiftlint --strict`.
>
> **Branch.** From `development`. **Done** when those pass and nothing in the app can reach the manager’s saves while the switch is off.

### Prompt 3: the maths in Swift

> **Goal.** A Swift copy of `maths/src/trainingPlan.ts`, `planWorkout.ts`, `planHealth.ts` and `planProgress.ts` in `Compound/Managers/Training/Plan/Maths/`, giving the same results as `contracts/fixtures/plan-parity.json`.
>
> **Read first.** Those four files and their tests, `docs/specs/training-plan.md`, and an existing parity suite in `CompoundUnitTests/` with the Swift code it checks.
>
> **Create.** Pure Swift, `Sendable` value types, the same names as the TypeScript where Swift allows, no Foundation calendar that reads the device’s time zone: days are passed in and counted as the TypeScript counts them. `PlanParityTests` in Swift Testing, reading the fixture.
>
> **Rules.** `maths/` is the reference. If Swift disagrees with the fixture, Swift is wrong. Never re-record the fixture. If a case shows the TypeScript is wrong, stop and say so: that fix is its own change in `maths/`. Rounding is where copies drift: match `Math.round`, `Math.floor` and `Math.ceil` exactly, including for halves.
>
> **Tests.** On the Mac mini: `PlanParityTests`, then the full unit suite once. `swiftlint --strict`.
>
> **Branch.** From `development`. **Done** when every case of the fixture passes.

### Prompt 4: swims, and matching

> **Goal.** Read swims from Apple Health beside runs and rides, and work out which Health workouts stand for which planned sessions. No new screen.
>
> **Read first.** `Compound/Managers/HealthKitManager/Activity/`, `PastRunsPresenter`, the design’s section “Where done sessions come from”.
>
> **Create.** `swim` in `HealthActivity.Kind` and in the kinds the service asks for, shown in Past Workouts like a run. A pure function `PlanMatches` that takes a week’s planned sessions, its `plan_weeks` record, the saved `cardio_sessions` and the Health activities, and returns which planned sessions are done and which Health activities are offered. Tests for: same sport same day, a moved session, two of one sport on a day, an activity already saved by `health_id`, and extra work.
>
> **Rules.** Nothing is saved without the person’s tap. Nothing is read from Strava. Check on a real device whether a Garmin ride’s average power reaches Apple Health, and write the answer in the pull request.
>
> **Tests.** On the Mac mini: the new suite and the Past Workouts suites, then the full unit suite once.
>
> **Branch.** From `development`.

### Prompt 5: the screens

> **Goal.** Build the plan’s screens exactly as the approved artboards show, on the manager, maths and matching from prompts 2 to 4, behind `TrainingPlanAccess.isReleased`.
>
> **Before starting.** Confirm with the owner which artboards are approved. If none is, stop: drawing them is a separate task.
>
> **Read first.** The approved boards, `docs/specs/ui-framework/CONTRACT.md`, the design’s section “Screens and Swift structure”, `Compound/Core/Training/Programs/` for a recent set of modules, and the `creating-screen` skill. Check the Human Interface Guidelines with the `apple-hig` skill for `entering-data`, `pickers`, `workouts`, `charting-data`, `lists-and-tables` and `accessibility`.
>
> **Create.** One module per screen in `Compound/Core/Training/Plan/`, the Today plate, the method notes in `Compound/Components/Science/`, and every string in English and Spanish. Each presenter has tests, and each screen has previews on mock data.
>
> **Rules.** Tokens only. Lifting stays the program’s queue: the plan marks the day and whether it is light. A proposed plan is shown with before and after and is never applied without a tap. Every figure worked out has its ⓘ. A sore spot’s advice always carries “have it looked at” where `adjustWeek` says so, and no screen calls anything a diagnosis.
>
> **Tests.** On the Mac mini: the new suites, then the full unit suite once. Pictures of each screen in light, dark and the largest text size in the pull request. `swiftlint --strict`.
>
> **Branch.** From `development`. **Done** when each screen matches its board, works with no connection, and the switch is still off.

## What the screens settled

The boards are on the page "The training plan's screens". What they and this design left open, and what the build does:

- **Today** opens on the planned swim, ride or run. On a day with no lift in the plan, the program's next workout stays on
  the ribbon, last, and the day doesn't open on it. It can still be done. A session done counts toward no checklist and no
  weekly goal yet. A race on the day itself has no stage of its own: the week shows it.
- **A light lifting day really is lighter.** The program's next workout is cut that day as an easy round is: half the working
  sets, 90% of the weight (`TrainingPlanManager.lightWorkouts`). It is worked out and never saved. An easy round, "Make it
  lighter" and the plan never add up: a workout is cut once. Its page has "Do All of It", which holds for that day, and "Not
  Feeling It?" still has ten minutes, another day and skipping. A lift left out of the week changes nothing in the program.
- **"Not Today"** opens the days left in the week. Leaving a session out altogether is on the session's own page.
- **Training** has one row above the library: to make a plan, or to see it. No board shows it.
- **Changing the answers** starts "training now" from the last four weeks when at least four sessions were marked done in
  them. Fewer is taken to mean that they weren't marked here, not that they weren't done.
- **One thing at a time** in "How are you this week?": a sore spot, an illness or days off. `plan_weeks` can hold more.
- **Weeks are numbered** by their place among all the weeks trained, those of the plans before this one included.
- **A session from Apple Health** is counted with one tap. It does not ask how hard it felt, as this design first had it:
  `effort` stays empty, and nothing reads it yet.
- **A plan without a race** (owner, 2 Jan 2027) has no board. The first step asks for a race or none. With none it asks for the
  sports, and whether to build up or stay. The plan page then opens on this week's hours instead of the weeks to go, and the
  chart has the year's first and last day where the races were. The plan ends, and can be made again, after its 52 weeks.
- **Sharing a week** (owner, 2 Jan 2027: "Lets add all of them and let the user choose"). A week with something done in it has
  Share at its top. It opens three cards to swipe between: the sessions as plates on a bar, the plan's weeks up to the race,
  and the hours by sport. Each is a 1080 by 1350 picture in the appearance the phone is in. They say only what was done, lifts
  from the program included, and never what was missed, a sore spot, an illness, a target time or a name. The weeks to go are
  counted from the end of the shared week, so week 12 of 27 has 15, where the plan's page counts this week too and has 16.
  In race week they say that, and without a race they say the week of the year. The cards are in `Core/Social/ShareCard/`.
- **Not on a board:** the sheet for one race, what was done and not planned, the offers from Apple Health, no plan yet, and
  a plan that a newer Compound wrote.

## Decisions for the owner

| # | Decision | Recommendation | What it trades off |
| --- | --- | --- | --- |
| 1 | Save done swims, rides and runs to the server as `cardio_sessions`? | Yes | Without it the plan cannot adapt, and history is lost with the phone. With it, Compound stores health data it did not store before, and the Privacy Policy draft needs a line. |
| 2 | Does a swim, ride or run count toward the weekly goal and the streak? | Not in stage 4 | Counting them changes `weeklyStreak` and the streak reminder on the server, which is a second backend change. It can follow once the plan is in use. |
| 3 | Is a new plan always proposed, never applied silently? | Yes | One more tap when training slips. A plan that changes under someone without asking is harder to trust. |
| 4 | Do the screens wait for approved artboards? | Yes | Prompts 1 to 4 can be built first. The screens cannot start until the `Car-*` boards are judged or redrawn for what the generator now does. |
| 5 | Does a physiotherapist or sports doctor read the pain and illness table before the switch turns on? | Yes | It costs time and perhaps a fee. The bands are Compound’s own choices resting on a few small studies, and the app will tell people when to stop training. |
| 6 | Are done sessions private to their owner? | Yes, for now | Friends would not see a run in the feed. Sharing them means rules like `workout_sessions` has, and is its own piece of work. |

## What this design leaves out

- Sending a workout to a Garmin watch, and reading laps or power from Garmin (stage 5).
- Race-day pacing and fueling (stage 6).
- Calories or carbohydrate that follow the day’s training.
- Recording a session with the phone’s GPS.
- A training load or injury-risk score. The research found for the generator did not support one.
