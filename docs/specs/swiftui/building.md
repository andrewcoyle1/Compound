# Building and testing the SwiftUI app

The traps met so far, most of them in September and October 2026, before the app was archived. `CLAUDE.md` has the
everyday commands.

## Where it runs

The owner's Mac mini, one build at a time (owner, 30 Dec 2026). Several sessions share it, so start every
`xcodebuild` through the lock, which waits for its turn:

```bash
scripts/with-build-lock.sh xcodebuild test -project Compound.xcodeproj -scheme 'Compound - Mock' …
```

Use a worktree, a simulator and a `-derivedDataPath` of your own, never the owner's checkout. Reuse them between
runs, because the first build is the slow one. Put what ran, its counts and the Xcode version in the pull request.

Measured there on 30 Dec 2026 (M4 Pro, 24 GB, Xcode 27.3, scheme `Compound - Mock`), with nothing else building:

| Run | Time |
|---|---|
| Clean build for testing | 3 min |
| Build for testing after a small change | 50 s |
| Release build for the simulator | 4 min |
| Full unit suite, 4,809 tests on one simulator | 8 min |
| One suite, already built | about 25 s |
| `swiftlint --strict` | 3 s |

With several sessions at work, the queue for the lock is the slow part: waits reached 15 minutes that day. So run the
full suite once per pull request, and one suite the rest of the time. A build folder takes about 12 GB: delete your own
when its pull request merges.

To show that nothing was saved, wait for the sign that the attempt ended (an event or a haptic), never for a save that
must not come. `TestManagers.eventually` waits its full 60 seconds for that, in every run.

A GitHub Mac does the same work when the pull request gets the label `on-a-mac` (`.github/workflows/swift.yml`).

## Tests

**Simulator clones.** A parallel test run clones the destination simulator several times into
`~/Library/Developer/XCTestDevices` and never removes the clones. On 29 Sep 2026 that had grown
to 109 clones and about 250 GB, which macOS reports as "System Data".

- Run `scripts/clean-simulators.sh` after a full-suite run, and before starting any fan-out. It
  refuses to run while a test is in progress.
- When several agents may be testing at once, each passes `-parallel-testing-enabled NO`, so it
  creates no clones and cannot lose them to another agent's clean-up. A single suite is quick
  enough serially.
- `du` counts a clone's shared data once per clone, so its totals can exceed the size of the
  disk. Judge by free space (`df -h /System/Volumes/Data`), and allow for deletion finishing in
  the background.

Read the counts from the result bundle:

```bash
xcrun xcresulttool get test-results summary \
  --path "$(ls -td ~/Library/Developer/Xcode/DerivedData/Compound-*/Logs/Test/*.xcresult | head -1)"
```

**iOS 26 beside iOS 27.** The app supports both, so run a suite on both when it touches shapes or dates. Seen on 26.5 and not
on 27.3 (31 Dec 2026): SwiftUI's `Path.contains` is wrong along whole rows of points though the path is painted right, so ask
`path.cgPath.contains`; and `.hour(.defaultDigits(amPM: .omitted))` writes "05:30" in US English.

The UI-test runner is flaky in the simulator: it either fails to launch
(`FBSOpenApplicationServiceErrorDomain Code=1`) or drops the connection mid-test (`Failed to get
matching snapshot: Lost connection to the application`). This **does** fail the run — the whole
invocation prints `** TEST FAILED **` on the strength of one UI test — so `** TEST SUCCEEDED **`
is not a reliable signal on its own. Check the unit bundle's own result instead:

```bash
B="$(ls -td ~/Library/Developer/Xcode/DerivedData/Compound-*/Logs/Test/*.xcresult | head -1)"
xcrun xcresulttool get test-results tests --path "$B" | python3 -c '
import json,sys
d=json.load(sys.stdin)
def walk(n):
    for c in n:
        if c.get("nodeType") in ("Unit test bundle", "UI test bundle"):
            print(c["nodeType"], "|", c.get("name"), "|", c.get("result"))
        walk(c.get("children", []))
walk(d.get("testNodes", []))'
```

`Unit test bundle | CompoundUnitTests | Passed` is what matters. The summary's top-level
`failedTests` counts both bundles together, so it reads 1 on a clean unit run that hit the flake.

Managers take sync engines rather than a services struct, so tests build them through
**`CompoundUnitTests/Support/TestManagers.swift`**, which wires them the way `Dependencies` does
for `.mock` but with `enableLocalPersistence: false` — otherwise each engine opens SwiftData
storage under its `managerKey`, shared between tests and left behind after them.

A sync engine applies a write when its listener next emits, on its own task, so
`currentCollection` and `currentUser` are not up to date the instant `saveDocument` or `signIn`
returns. Assert through `TestManagers.eventually { … }` rather than reading straight after the
call or sleeping for a fixed time. For the same reason a manager holds nothing until it has
signed in, even when its mock remote is already populated.

`UserModel.mock` and the other model mocks are computed properties built from `Date()`, so two
reads of one are never equal — capture the value once and compare against that.

If a build fails with `build.db is locked`, Xcode is building the same DerivedData
concurrently — wait and retry rather than changing anything.

**The unit runner hangs when started straight after a UI run on the same simulator** ("The
test runner hung before establishing connection", seen five times on 6 Oct 2026, never on a
fresh device). Run unit suites first and the UI suite last, or `xcrun simctl shutdown` then
`boot` the device between them and wait ~10 s after `bootstatus -b` before launching. Shutting
a simulator also kills every test host on it, so when several agents test at once, each uses
its own device name and never touches another's.

**An unsigned app bundle means the build failed, not that signing is broken.** When
`build-for-testing` fails in the test target, the host `Compound.app` is left without its
signature (`codesign -dv` says "not signed at all"), and every later `test-without-building`
fails with `Simulator device failed to launch … No such process`, for unit and UI tests alike.
Erasing the simulator or restarting CoreSimulatorService does not help. Always check
`xcodebuild`'s own exit status (in zsh a pipeline's is `${pipestatus[1]}`, lower-case) before
reading test results; on 6 Oct 2026 an unchecked status hid a test-target compile error for an
afternoon.

**Known unit flakes under a full-bundle run**, each passing alone: the Live Activity suites fail as a block of
about eight with `ActivityAuthorizationError.visibility` or "the app has pushed nothing"
(seen twice on 7 Oct 2026, both on a simulator that had just been erased or cycled). Rerun the
suite alone before blaming a change. (The HealthKit import suites used to time out here too. That was a real
fault, fixed on 30 Dec 2026: the managers read Health before they started listening for changes.) The Live Activity suites are nested in a serialized parent,
so select them by its path: `-only-testing:CompoundUnitTests/WorkoutRestSharedStateTests`
(`…/LiveActivityManagerTests` alone selects nothing and reports "Executed 0 tests"). Simulator
names are not unique either — there are two "iPhone 17" and two "iPhone 17e" — so pass a UDID
(`-destination 'platform=iOS Simulator,id=…'`).

The **contract and parity suites** (`FirestoreContractTests` and the five `*ParityTests`) are long computations. On a
slow machine they starve the tests that wait on a clock, so GitHub's job runs them on their own afterwards.

## A month of use

`MonthOfUseTests` (`CompoundUnitTests/Month/`) lives seven weeks as one made-up person in a few seconds: meals, weigh-ins and
workouts through the app's own managers, with missed days, a clock change, a trip, days offline, a new phone, and a plan and a
goal that end. Each morning it compares Today left open overnight with Today opened afresh. It needs a clock it can move, so
the ordinary test run skips it. Run it after changing what depends on the day: Today, the check-in, streaks or programs.

```bash
scripts/month-of-use.sh <simulator udid>
```

- It prints a diary of what each morning and evening showed. Read it: the checks catch only what they were told to look for.
- `scripts/fake-clock/` is the clock. It moves what the time is, not how long a sleep or a timer takes.
- The cloud is a store in memory (`Cloud`), not Firestore. It says nothing about the security rules or Firestore's own cache.

## Code health

The Development and Mock schemes and the `WorkoutSessionActivityExtension` scheme built with **zero warnings**
under Xcode 26.6, and `swiftlint --strict` reports **zero violations**, including the design-system custom rules.

The Production scheme builds at the default `-O`. Its test action has
`shouldAutocreateTestPlan = "NO"`, and that is load-bearing under **Xcode 27.0**:

- Xcode 27's auto-created test plan turns code coverage on, and the scheme applies that to every
  build through it, not only to tests. Production was being compiled with `-profile-generate
  -profile-coverage-mapping`.
- Coverage instrumentation plus `-O` crashes the Swift 6.4 compiler: an LLVM verifier failure,
  "Instruction does not dominate all uses", which Xcode shows as "Command SwiftCompile failed
  with a nonzero exit code". The function is the optimiser's specialised copy of
  `WeeklyReviewPresenter.init`, where `self.week` is assigned from a ternary. Without coverage
  the same source compiles.
- The crash is reported against whichever file is first in the target, because specialised code
  is emitted into the first file's unit. Do not chase the named file.
- A target-level `CLANG_COVERAGE_MAPPING = NO` does not help; the scheme overrides it. Check what
  a scheme resolves to with `xcodebuild -showBuildSettings -scheme … | grep CLANG_COVERAGE_MAPPING`.
- Editing the scheme in Xcode may write `shouldAutocreateTestPlan` back to `YES`. If Production
  stops compiling, look there first.

The Development and Mock schemes still auto-create a plan, so their builds are instrumented. They
compile at `-Onone`, where it is harmless.

Treat any new warning as something to
fix rather than accumulate.

Building a scheme does not compile the test target, so a warning in `CompoundUnitTests` shows up
only under `xcodebuild test`. Check the test run's log for `warning:` as well as the three builds
before claiming the baseline holds.

Two file-wide suppressions exist, each documented at the site:
- `Dependencies.swift` disables `type_body_length`/`file_length` — it is one long DI root whose
  switch arms bind ~32 locals that a shared registration block consumes.
- `StravaManager.swift` scopes an iOS 26 deprecation on `presentationAnchor(for:)` with
  `@available(iOS, deprecated: 26.0)` — not a SwiftLint rule — because every spelling of a
  scene-less `UIWindow` is deprecated and Swift has no per-call suppression.

`DesignSystem/Spacing.swift` disables `identifier_name` so `Spacing.s`, `Radius.m` and the
rest can be one letter.

`Components/Science/Citations.swift`, `Citations+R56.swift` and the five `MethodInfo+*.swift` files
disable `line_length`:
they hold full references and user-facing prose, which read worse broken across lines.

Ten single-line `swiftlint:disable:next` comments also exist:
- `function_body_length` in `DevPreview.swift`, `CoreInteractor.swift` and
  `WorkoutSessionModel.swift`; in `Dependencies.swift` it also covers `cyclomatic_complexity`.
- `large_tuple` in `PushManager.swift` and `NutritionOverviewPresenter.swift`.
- `function_parameter_count` in `AddMealView.swift` and `ExpenditureEngine.swift`.
- `cyclomatic_complexity` in `WeightStepper.swift`.
- `no_rgb_color_literal` in `SignInWithGoogleButtonView.swift`, for the dark fill Google's
  branding guidelines fix.

## Tests against the development Firebase

`CompoundUnitTests/Live/` saves with no connection against `compound-development` and its deployed rules. Every other
run skips it. It needs the real development `GoogleService-Info-Dev.plist` in the worktree, and refuses to run against
any other project. It signs in as two new anonymous people and deletes them and their documents when it passes. Their
comments can only be marked deleted, because the rules allow nothing else.

```bash
# One launch: saves offline then reconnects, and writes the server refuses.
TEST_RUNNER_LIVE_FIRESTORE=1 scripts/with-build-lock.sh xcodebuild test -project Compound.xcodeproj \
  -scheme 'Compound - Development' -destination 'platform=iOS Simulator,id=<udid>' \
  -parallel-testing-enabled NO -only-testing:CompoundUnitTests/LiveFirestoreTests

# Two launches: saves offline and closes, then opens and sends. Same command, in this order.
TEST_RUNNER_LIVE_FIRESTORE=queue …
TEST_RUNNER_LIVE_FIRESTORE=send …
```
