# CLAUDE.md

This file provides guidance to Claude Code (claude.ai/code) when working with code in this repository.

Compound is a training, nutrition and body-composition app for iPhone and iPad. **It is being brought back to
SwiftUI** (owner, 29 Dec 2026). Its backend is Firebase, with Cloud Functions in `functions/`. The clients:

- the **SwiftUI** app in `Compound/`, where all new client work goes and what `main` ships. The plan and decisions are in
  `docs/specs/swiftui/`;
- the **React Native** app in `mobile/`, which is the reference for behavior. It gets fixes only;
- the **Flutter** app in `app/`, which is **deprecated** and stays as a reference.

Delete nothing from `mobile/`, `app/` or `maths/`, and start no Android work, unless the owner asks.

## Repository layout

```
Compound/                 # the SwiftUI app: Core (screens), Components, Managers, Root, Extensions,
                          #   Utilities, SupportingFiles
Compound.xcodeproj        # open this; Xcode fetches the Swift packages
WorkoutSessionActivity/   # its Live Activity, Dynamic Island and Home Screen widget extension
Shared/                   # code in both the app and the extension
CompoundUnitTests/        # its unit tests (productName DialedInTests)
CompoundUITests/          # its UI tests
mobile/                   # the React Native app
app/                      # the deprecated Flutter app
contracts/                # data shared by the apps and functions/: the Firestore contract, parity
                          #   fixtures and the bundled exercise catalogue (see contracts/README.md)
maths/                    # the calculations in TypeScript: used by mobile/, and generates
                          #   functions/coach-maths.js
functions/                # Firebase Cloud Functions (Node, Genkit/Vertex AI)
hosting/                  # Firebase Hosting public folder
scripts/                  # Swift: swift-example-config.sh, with-build-lock.sh, codebase-map.py,
                          #   screenshots.sh, clean-simulators.sh. The rest serve mobile/, app/ and the release
docs/                     # specs (docs/specs/swiftui/ for the app), research, reviews, privacy
firestore.rules, storage.rules, firestore.indexes.json, firebase.json, .firebaserc (the photo buckets)
```

The exercise library's pictures and moving reps are Compound's own, drawn by `scripts/exercise-art/` (its README says how
to add one). Never add a bought or traced picture.

The SwiftUI app's icon is drawn by `scripts/app-icon.py`, which writes `Compound/SupportingFiles/AppIcon.icon` and
the Development and Mock schemes' `AppIcon-dev.icon`. Change the script, not the files. The React Native app's icons
are in `mobile/assets/`. The old exercise source art (`AppIcons/`) and `Dialed.icon` are only in tag `swift-final`.

## The SwiftUI app

Swift 6, SwiftUI and Observation, iOS 26. Packages come through Swift Package Manager only. It began as
[SwiftfulStarterProject](https://github.com/SwiftfulThinking/SwiftfulStarterProject), with a VIPER + RIBs
architecture. Where Compound's rules differ from the starter's, Compound's win.

- **Behavior** follows the React Native app and `docs/specs/react-native/parity.md`, which lists the faults it
  repaired. **Looks** follow the artboards the owner approved. **Structure** follows this app.
- **Finding a file:** run `python3 scripts/codebase-map.py`, then read `docs/codebase-map.md`. It says how to
  predict a path from a name and lists every screen, manager, model and test. It is gitignored: never commit it.
- **Work in parallel** on two or three pieces at most. `Localizable.xcstrings`, `CoreInteractor.swift` and
  `Dependencies.swift` are where branches collide.

### Build and test

| Scheme | Configuration | Backend | Bundle id |
|---|---|---|---|
| `Compound - Mock` | Mock | Mock services, no Firebase | `com.andrewcoyle.compound.mock` |
| `Compound - Development` | Debug | `compound-development` | `com.andrewcoyle.compound.dev` |
| `Compound` | Release | `dialed-c3cb5` | `com.andrewcoyle.compound` |

The development id is also the React Native development build's, so installing one replaces the other.

**First time:** `scripts/swift-example-config.sh` copies the example `Keys.swift`, `Info.plist` and Firebase
plists into place. They are gitignored because the repo is public. The examples are enough for the Mock scheme
and the unit tests; Firebase and sign-in need real ones. Never change a `*ManagerKey` in `Keys.swift`: it names
data already saved on phones.

```bash
xcodebuild test -project Compound.xcodeproj -scheme 'Compound - Mock' \
  -destination 'platform=iOS Simulator,id=<udid>' -skip-testing:CompoundUITests
# One suite: add -only-testing:CompoundUnitTests/<Suite>
```

- **The owner's Mac mini builds and tests, not GitHub's Macs.** Run one build at a time there, and put what
  ran and its result in the pull request's description. Start each `xcodebuild` there through
  `scripts/with-build-lock.sh`, which waits for its turn. A cloud session cannot build Swift: say so, and get the
  mini to do it.
- Run the narrowest suite that could fail. Run the full unit suite once, before the pull request.
- Always skip `CompoundUITests` unless the UI tests are the point: they are slow and their runner is flaky.
- Read [building.md](docs/specs/swiftui/building.md) before chasing a failed run: it lists the known flakes,
  the simulator traps and how to read the results.
- `.mcp.json` offers Xcode's own tools and XcodeBuildMCP on a Mac. They build outside the lock, so on the shared mini use
  them to look at a running simulator, not to build.
- **Lint:** `swiftlint --strict` with SwiftLint 0.59.1, the version CI pins. Keep the two in step. The app
  builds with no warnings and lints with no violations: fix a new one, do not add to it or suppress it.

### Rules for its code

The details are in `.claude/rules/`, which load with the files they cover, and `.claude/skills/` has a recipe for a new
screen, manager, component, model and test, and for renaming a screen. In short:

- **Data flow:** View → Presenter → Interactor → Manager. Never skip a layer.
- **Models** are `Codable`, `Sendable` structs with a `CodingKeys` enum that maps Swift names to snake_case
  fields. Existing models keep the exact names and types they store. **A new or changed model writes nothing
  until `FirestoreContractTests` passes.**
- **Firestore writes never wait for the server.** A save means "saved on this device", and a later refusal goes
  to the error reporter.
- **Concurrency:** Swift 6 patterns with async/await. No `Task.detached`, `DispatchQueue` or
  `@unchecked Sendable` as a shortcut. Log through `LogManager`, never `print()`.
- **Controls** are native SwiftUI ones. Show alerts through the router.
- **Search** over a list on the phone goes through `FuzzySearch.narrow` or `.search`, never `contains`.
- **Tests** are new in Swift Testing. Every screen and component has previews on mock data.
- **Don't restructure** old code while catching up on features. A small new screen can skip a layer that adds
  nothing.
- **What's New:** every pull request that changes the app adds its line, in English and Spanish, to
  `Compound/SupportingFiles/Resources/WhatsNew.json` (owner, 2 Jan 2027). Write what people can do now, not what the code does. When
  nobody could notice, write `What's New: none, <why>` in the description. [whats-new.md](docs/specs/swiftui/whats-new.md) has the fields
  and how to start a new version. CI checks it.
- **Maths:** `maths/` is the reference, and a change to a calculation starts there. Swift keeps its own copy, which
  must agree with `contracts/fixtures/`, which the `*ParityTests` suites check. Never re-record a fixture
  (`RECORD_PARITY`) to make Swift pass.

### Architecture

The app uses a **custom VIPER-like pattern** where `CoreInteractor` is a single global struct that exposes all managers, and each screen defines its own interactor protocol as an extension on `CoreInteractor`.

#### The Four Components Per Screen

**1. Interactor (protocol + CoreInteractor extension)**
Defines the data/operations a screen needs. Never instantiated separately — the screen just receives a `CoreInteractor` typed as its specific protocol:
```swift
@MainActor
protocol BodyMetricsInteractor: GlobalInteractor {
    var measurementHistory: [BodyMeasurementEntry] { get }
    func readAllLocalWeightEntries() throws -> [BodyMeasurementEntry]
}

extension CoreInteractor: BodyMetricsInteractor { }
```

**2. Presenter (`@Observable @MainActor class`)**
Holds the interactor and router. Transforms data for the view. All user actions and lifecycle events are methods here:
```swift
@Observable
@MainActor
class BodyMetricsPresenter {
    private let interactor: BodyMetricsInteractor
    private let router: BodyMetricsRouter

    func onViewAppear() { interactor.trackScreenEvent(event: Event.onAppear) }
    func onSomethingPressed() { router.showSomeView(...) }
}
```
Events are defined as a nested `enum Event: LoggableEvent` on the presenter.

**3. View (SwiftUI View)**
Holds the presenter as `@State`. Calls presenter methods for all interactions:
```swift
struct BodyMetricsView: View {
    @State var presenter: BodyMetricsPresenter

    var body: some View {
        // reads presenter properties, calls presenter methods on actions
    }
}
```

**4. Router (protocol extending `GlobalRouter`)**
Declares navigation methods. The actual implementation uses `SwiftfulRouting`'s `AnyRouter`. `GlobalRouter` provides `dismissScreen()`, `showAlert(...)`, `showLoadingModal()`, etc. for free.

#### Dependency Flow

```
CompoundApp
  └── Dependencies(config:)        ← creates all managers based on BuildConfiguration
        └── DependencyContainer    ← service locator, registered by type
              └── CoreInteractor   ← resolves all managers from container
                    └── CoreBuilder / screen builders
```

**Build configurations** (`BuildConfiguration` enum):
- `.mock(isSignedIn:)` — all mock services, no Firebase. Used for unit tests and previews.
- `.dev` — Firebase dev project, `LocalABTestService`, RevenueCat
- `.prod` — Firebase prod project, `FirebaseABTestService`, RevenueCat

#### SwiftUI Previews

Use `DevPreview.shared` to get a pre-configured mock container:
```swift
#Preview {
    let container = DevPreview.shared.container()
    let interactor = CoreInteractor(container: container)
    let presenter = SomePresenter(interactor: interactor, router: MockRouter())
    return SomeView(presenter: presenter)
}
```

#### GlobalInteractor

`GlobalInteractor` protocol provides every interactor with:
- `trackEvent(event:)` / `trackScreenEvent(event:)` — analytics
- `playHaptic(option:)` — haptics

All event tracking uses types conforming to `LoggableEvent` (eventName, parameters, LogType).

### Package-Provided Infrastructure

Most of the infrastructure layer is **not in this repo**. It comes from the `Swiftful*` SPM
packages and is surfaced through `*+Alias.swift` typealias files so app code never imports the
packages directly:

| Alias file | Provides |
|---|---|
| `Managers/Auth/SwiftfulAuthenticating+Alias.swift` | `AuthManager`, `UserAuthInfo`, `SignInOption`, `MockAuthService` |
| `Managers/Logs/SwiftfulLogging+Alias.swift` | `LogManager`, `LoggableEvent`, `LogType`, the analytics services |
| `Managers/Purchases/SwiftfulPurchasing+Alias.swift` | `PurchaseManager`, `AnyProduct`, `PurchasedEntitlement` |
| `Managers/Routing/SwiftfulRouting+Alias.swift` | `AnyRouter`, `RouterView`, `ResizableSheetConfig` |
| `Managers/DataManagers/SwiftfulDataManagers+Alias.swift` | `CollectionSyncEngine`, `DocumentSyncEngine`, `DataSyncModelProtocol`, the persistence types |
| `Managers/Haptics`, `Managers/SoundEffects`, `Utilities/SwiftfulUtilities+Alias.swift` | `HapticManager`, `SoundEffectManager`, `Utilities` |
| `Components/Views/Charts/QuickCharts+Alias.swift` | `TimeSeries`, `TimeSeriesDatapoint`, `ChartScreen`, `LineChart`, `BarChart`, `StackedBarChart`, `ComboChart`, `ChartConfiguration`, `ContributionChart` and its pieces (`ContributionGrid`, `ContributionGridView`, `ContributionLegend`, `ContributionStyle`, `ContributionLayout`, `ContributionCell`) (from `andrewcoyle1/QuickCharts`) |

So when a symbol like `AuthManager` or `CollectionSyncEngine` cannot be found in this
repository, it is a package type — look in the alias file, then the package source. Editing its
behaviour means changing the package, not the app.

**Several of these packages are forks under `andrewcoyle1/`** rather than upstream
`SwiftfulThinking/`: SwiftfulAuthenticating (+Firebase), SwiftfulGamification (+Firebase),
SwiftfulDataManagers (+Firebase), SwiftfulRouting. The forks carry changes the app depends on,
and each `*Firebase` wrapper fork must point its dependency at the matching fork or SwiftPM
reports a conflicting-identity warning for that package.

### Key Managers

App-owned managers live in `Compound/Managers/` and are accessed through `CoreInteractor`.
Those marked *(package)* are aliases from the section above, not code in this repo:

| Manager | Purpose |
|---|---|
| `AuthManager` *(package)* | Firebase auth (Apple, Google, anonymous) |
| `UserManager` | Firestore user profile |
| `WorkoutSessionManager` | Logging and syncing workout sessions |
| `WorkoutTemplateManager` | Workout template CRUD + prebuilt seeding |
| `ExerciseModelManager` | Exercise library (local SwiftData + Firestore) + prebuilt seeding |
| `ExerciseUnitPreferenceManager` | Per-exercise weight/distance unit preferences |
| `MesocycleManager` | Mesocycles (a program of day plans run for N microcycles) with local/remote sync |
| `MacrocycleManager` | Macrocycles: ordered mesocycles, the current mesocycle's start and skips. On screen a macrocycle is a **program** and a mesocycle a **block**: `Program` is what the screens read, and `CoreInteractor+Programs` saves a change with its Undo. `MesocycleSchedule` derives today's workout and microcycle progress from it (a queue, not a calendar) |
| `GymProfileManager` | Available equipment per gym |
| `NutritionManager` / `MealLogManager` | Food logging and nutrition targets |
| `FoodManager` / `RecipeTemplateManager` | Food and recipe library |
| `BodyMeasurementsManager` | Body measurements and scale weight |
| `StepsManager` | Daily step history |
| `ChallengeManager` / `GroupManager` | Challenges (a race, or one target together) and named groups. People are asked, never added. Spec: `docs/specs/swiftui/social-additions.md` |
| `GoalManager` | The weight goal. Each goal is its own document in `users/{uid}/goals` (`goal_id`), and the user's `currentGoalId` names the running one; documents from before goal ids sit under the user id. The rules freeze where a goal started (`starting_weight_kg`, `created_at`), so editing changes only objective, target and rate, and a fresh start is a new goal with the old one marked abandoned (`WeightGoalChoices`) |
| `TrainingPlanManager` (`Managers/Training/Plan`) | The saved training plan: its answers in `users/{uid}/race_plans`, never its weeks; done swims, rides and runs in `cardio_sessions`; how each week went in `plan_weeks`. Other answers are a new plan. `RacePlan` is the weeks worked out, and the screens are in `Core/Training/Plan/`, with a session on Today (`TodayCardio`) and a way in on Training. A light lifting day makes the program's next workout lighter (`LightDay`, `PlanLightLifts`). **Switched off** by `TrainingPlanAccess.isReleased`: nothing is read, saved or shown until then. To see it, open a `RacePlanMoment`. Spec: `docs/specs/training-plan-saved.md` |
| `WeeklyStreak` (`Core/Social/CircleGoals`) | The one streak: consecutive weeks meeting the weekly session goal (`CircleWeek.goal`). Every fourth met week earns a spare week, two at most, which fills a week that came up short; `maths/src/weeklyStreak.ts` is the reference, and spares are counted, never stored. Stamped on sessions as `week_streak_count`, and copied to `users/{uid}/private/settings` (`week_streak`, `week_sessions`, `week_goal`, `week_ends_at`, `last_trained_at`, `week_spares`) for the streak reminder. SwiftfulGamification (+Firebase) is still linked in the project but nothing imports it; remove it from the project when convenient |
| `TrainingHabit` (`Managers/Training/Habit`) | The days and the moment someone picked to train at, in private settings; picking days sets the weekly goal. `TrainingHabitAgenda` works out what waits today and when to remind. Ten-minute workouts (`is_short`) count toward the week and never toward weights or usual figures. Spec: `docs/specs/swiftui/training-habit.md` |
| `CoachManager` | The AI coach (see Backend and `docs/specs/ai-coach.md`): streams answers from `coachChat`, reads the saved chats in `users/{uid}/coach_chats` (the function writes them; the app only reads and deletes), and holds consent in private settings (`coach_consent`, written `false` on withdrawal because saves merge). The coach screen checks premium, then consent, itself, so every way in behaves the same. A screen offers it by adopting `AskCoachRouter` and passing a `CoachContext`, from `AskCoachToolbarItem` or inside a `CoachEntry`, which show only to someone who consented and hasn't switched it off (`coach_enabled`). **Hidden for everyone since 31 Dec 2026 (owner)** by `CoachAccess.isReleased`. There is one chat a day: `CoachConversation` holds the screen's rules, and `CoachDrawing` reads what the coach draws |
| `HealthKitManager` / `HKWorkoutManager` | HealthKit read/write |
| `LiveActivityManager` | Dynamic Island / Lock Screen workout tracking |
| `StravaManager` | Strava, with the tokens on the server (see Backend). Each finished workout is queued and uploaded with its sets (JSON strength format, so Strava draws its muscle map) and a set summary in its description; the queue is kept per account and sent at sign-in and after each finish, like a sync engine's pending writes, and past workouts can be queued from Integrations. The activity id is stamped on the session as `strava_activity_id`. It only posts: connecting asks for `activity:write` alone and nothing is read from Strava. Built-in exercises map to Strava types in `StravaExerciseType`; add a line there for each new one |
| `DataPermissionManager` | The yes to keeping health data, and the statistics switch (see Onboarding Flow) |
| `WhatsNewManager` / `AppTips` | What changed since somebody last updated: a banner on Today, its sheet, and every version in Settings. Three TipKit tips, which nothing tracks. Spec: `docs/specs/swiftui/whats-new.md` |
| `PurchaseManager` *(package)* | RevenueCat in dev and prod, each with its own SDK key; StoreKit config files for local testing |
| `LogManager` *(package)* | Multi-service analytics (Console, Firebase, Mixpanel, Crashlytics) |
| `ABTestManager` | A/B tests via Firebase Remote Config (prod) or local (dev) |
| `AIManager` | Food photo, meal description and label analysis, and image generation, via Cloud Functions |
| `PushManager` / `ImageUploadManager` / `ReportManager` | Notifications, image upload, reporting |
| `WorkoutSettingsManager` / `ExerciseSettingsManager` / `FoodLogSettingsManager` | User-facing settings |
| `LittleWin` (`Managers/Rewards`) | Every moment worth a sound: its sound, its taps and, in `Plates/RewardMotion.swift`, its motion. A presenter calls `interactor.celebrate(.someWin)` and never plays a file itself. Nothing plays for eating less, calories or a lower weight. Settings has a Sounds and a Vibration switch (`FeedbackSwitches`, on the phone), so a view uses `.vibrates`, never `.sensoryFeedback`. The sounds are made by `scripts/reward-sounds/make.py`. Spec: `docs/specs/swiftui/little-wins.md` |
| `HapticManager` / `SoundEffectManager` *(package)* | Feedback |

The full registration list is in `Dependencies.init(config:)`; `CoreInteractor` resolves each one
from the container by type.

Each manager has `Mock*Services` and `Production*Services` implementations selected in `Dependencies.swift`.

### Data Sync Pattern

Each manager owns one or more `CollectionSyncEngine` / `DocumentSyncEngine` instances (from
SwiftfulDataManagers) that listen to Firestore and mirror into local persistence, so screens read
the manager's in-memory collection rather than fetching.

`CoreInteractor.syncAllRemoteDataIfLoggedIn()` no longer performs a sync itself — the listeners
already keep data current, so it only posts `Constants.remoteDataSyncDidComplete` via
`NotificationCenter` for screens that want to refresh derived state. Treat it as "tell everyone
to re-read", not "go fetch".

**Saves merge unless the model says otherwise.** The package saves with `setData(merge: true)`,
which skips a nil field and merges a map key by key, so clearing a value or removing a map key
never reaches Firestore. A model that adopts `ReplacesClearedFields`
(`Managers/DataManagers/ReplacesClearedFields.swift`; its `CodingKeys` must be `CaseIterable`) is
saved with each declared key as a merge field instead: nil fields are deleted, maps replaced,
undeclared fields kept. Adopt it for any model whose save can clear something, unless another
writer (likes, counts, a server field) shares one of its declared fields. Test such a save with
`TestManagers.collectionEngine(…, firestoreSaves: true)`; the plain mocks replace the whole
document and cannot show the bug.

### Live Activities

`WorkoutSessionActivityExtension` target provides the Dynamic Island / Lock Screen UI during workouts. Uses `ActivityKit` guarded with `#if canImport(ActivityKit) && !targetEnvironment(macCatalyst)` throughout.

### Home Screen widgets

`WorkoutSessionActivity/` also holds the Home Screen and Lock Screen widgets. They read two snapshots from the App Group:
`WidgetSnapshot` (training) and `DaySnapshot` (the What's Next widget: weigh-in, meals and what is left). The app writes both as
it goes to the background. Something that saves without the app coming forward (a widget's button, Siri) changes the
`DaySnapshot` itself, because nothing listens to Firestore then. Fill a widget's button with `.widgetButton`, never a solid
color of its own: a tinted Home Screen paints both the button and its words white.

### Onboarding Flow

One screen comes before everything else (owner, 1 Jan 2027): `Core/Onboarding/DataPermission` asks for 18 or over and
for a yes to keeping health data, with an optional statistics switch. `AppView` shows nothing else until the yes, and
**until then the app makes no account, saves nothing, asks for no push token and sends no statistics**. Nothing else has
to be answered before logging. The first screen (`Core/Onboarding/0 - WelcomeView`) asks what to log first and goes
straight in on an anonymous account: `AppState.firstLog` carries the pick, and Today opens it once.

- **The permission** is `DataPermissionManager`, kept on the phone and copied to the profile's
  `accepted_health_privacy_policy_*` fields after sign-in. Raising `UserModel.currentHealthPrivacyPolicyVersion` asks
  everyone again. Signing out or deleting the account forgets it. Anything new that saves, signs in or sends without a
  screen (an App Intent, a widget, a launch task) must check `mayKeepData` first.

- **Setting up** is five plates on Today (`Core/Onboarding/SetUp/`): `SetUpProgress` reads which are on from
  what is saved, `TodayPresenter+SetUp` opens their screens, and `didCompleteOnboarding` is written once all
  five are.
- **Gates:** a screen that works out a number is built inside `CoreBuilder.afterHealthNotice` (the health
  notice), or `afterAboutYou` where it needs the five answers too. Suggested weights stay off until the
  notice is accepted. Logging never waits for either.
- **An account** is offered on Today once there is something to lose. Linking keeps the profile; signing in to
  another account offers to copy what is on the phone (`PhoneLogs`).
- Notifications, Apple Health and Strava are each offered where they are first used.
- `UserModel.inferredOnboardingStep` is left from the older flow and routes nothing.

### Body Measurements

The eighteen circumference measurements (neck, waist, left bicep, …) are **one** VIPER module,
not eighteen. `BodyMeasurementKind`
(`Core/Analytics/Subviews/BodyMetrics/LogMeasurement/BodyMeasurementKind.swift`) is a table with
one line per measurement carrying everything that differs: display name, cm and inch picker
ranges, the two defaults, the `KeyPath` that reads it off `BodyMeasurementEntry`, and the
`CircumferenceUpdate` that writes it back. `LogMeasurementView` and its presenter are driven by
that kind, and `BodyMetricsRouter` exposes a single `showLogMeasurementView(kind:)`.

To add a measurement: add a field to `BodyMeasurementEntry` with its `CircumferenceUpdate` and
`ClearedField` cases, then add one line to the `BodyMeasurementKind` table. Do not copy a module.

The detail screens behind those loggers are collapsed the same way:
`MeasurementDetails/BodyMeasurementDetail.swift` holds one `MetricDetailPresenter` for all
eighteen, reached by `showBodyMeasurementDetailView(kind:themeColor:)`. `BodyRatioMetric` and
`VisualBodyFatMetric` are genuinely different and stay as their own files.

`BodyMeasurementKind` is the **only** table for these eighteen. `BodyMetricType` (which also
covers `scaleWeight` and `visualBodyFat`, so it cannot simply be replaced) maps into it via
`measurementKind`, and its `value(from:)` and `displayTitle` defer to that rather than keeping
their own keypath and title dictionaries.

### Design System

**Use a token or primitive, never a literal.** The approved artboards decide the look; these are the tokens that carry
it, and they change in their own pull request, not inside a screen's. Everything lives in
`Compound/Components/DesignSystem/`, one file per concern, app target only:

| File | Provides |
|---|---|
| `Spacing.swift` | `Spacing.xxs…xxl`, `Radius.s…xl` (always `style: .continuous`), `ControlSize`, `ChartHeight`, `ContentWidth.readable` (the 700 pt column every routed screen centres on iPad and Mac, via the SwiftfulRouting fork's `readableContentWidth`, set once in `CompoundApp`) |
| `Palette.swift` | `surface`, `canvas`, `tintedSurface(_:)`, `action` (the one main button), `doneArea/doneMark`, the macro colours, `success/warning/danger`, `warmup/superset/personalRecord`, `Color.Metric.*`. `onAccent` is generated from the `OnAccent` asset. |
| `Typography.swift` | `Font.display/metricLarge/metric/metricSmall/sectionTitle/rowTitle/rowDetail/label`, and `.iconSize(_:)` for symbols. All Dynamic Type. |
| `Motion.swift` | `Animation.quick/standard/emphasis/progress`, applied only through `withReducedMotionAnimation` / `reducedMotionAnimation` |
| `Symbols.swift` | `Symbol.*`: one SF Symbol per concept |
| `Format.swift` | `Format.kcal/grams/weight/reps/sets/repRange/duration/distance/percent/placeholder` for every displayed quantity |
| `Presentation.swift` | Sheet presets `.compact/.half/.full` |
| `Dashboard.swift` | `Dashboard { Section… }`: a tab root's sections as a `List` on a phone and two card columns from `ContentWidth.twoColumns` up. Today uses it; Progress instead widens via `preferredReadableContentWidth` and lets `AnalyticsCardGrid` add columns (2–4). |
| `Card.swift`, `Stat.swift`, `Chip.swift`, `ListRow.swift`, `NumberField.swift`, `BottomCTA.swift`, `InlineMessage.swift`, `OnboardingStepScaffold.swift` | The primitives: `.cardSurface`, `Stat`, `Chip` (+ `.chipTapTarget()`), `ListRow`/`ListRowButton`/`ListRowToggle`/`SelectableRow`, `NumberField`, `.bottomCTA`, `InlineMessage`, `OnboardingStepScaffold` |

`docs/specs/ui-framework/CONTRACT.md` is the contract: every name above, the accent rules
(`.tint`/`Color.accentColor`, never `.primary` or `labelColor` standing in for it; the orange main button is `.action`, never the accent), and the
screen patterns (close/confirm roles, one `CallToActionButton` via `.bottomCTA`, inline titles,
`ContentUnavailableView` empty states, haptics after every save). The accent is two assets,
`AccentColor` and `OnAccent`, and stays black (white in dark) because it is the app's tint.

User-facing strings use US spelling and go through `Localizable.xcstrings`, which is kept 100%
Spanish-complete. Counts use the catalog's plural variations (`"\(n) sets"`) or `Format.sets`,
never a hand-written "s". Reuse a translation that exists (here, or in `mobile/src/l10n/`); do not retranslate it.

Nine `custom_rules` in `.swiftlint.yml` enforce this at **error** severity, and CI runs
`swiftlint --strict`: `no_corner_radius_modifier`, `no_foreground_color`, `no_fixed_font_size`,
`no_rgb_color_literal`, `no_bare_with_animation`, `no_bare_sensory_feedback`, `accent_spelling`, `no_color_scheme_surfaces`
and `no_drawn_close_button`. They skip comments. Share cards
(`Core/Social/ShareCard/`, `WeeklyReviewShareCardView.swift`) render to fixed-size images and
the widget (`WorkoutSessionActivity/`) has no design system, so both are exempt where a rule
cannot apply. If a rule fires, use the token; do not suppress it.

## Shared data (`contracts/`)

`contracts/README.md` is the reference. In short:

- `contracts/firestore/` is the **Firestore contract**: every model's `full`, `minimal` and
  `legacy-*` documents, which must round-trip through the Swift models
  (`CompoundUnitTests/Contracts/`), the React Native ones (`mobile/src/models/contract.test.ts`) and the Dart ones (`compound_models/test/contract_test.dart`).
  No client may write to a collection whose model fails it. A client silently drops a document it
  cannot decode, so the shapes stay **frozen**: new fields optional, nothing renamed or retyped. `docs/specs/flutter/firestore-contract.md` has the rules.
- `contracts/fixtures/` holds the parity fixtures the Swift app recorded (`coach`, `nutrition`,
  `progression`, `tracker`, `program`, and `progress` and `plan` from `maths/`) and the program-import samples. `maths/` is the source of
  truth: change an expected value only with a deliberate change to a calculation. The Swift tests read these files. The Dart packages
  test against their own frozen copies in `test/fixtures/`.
- `contracts/catalogue/` holds the bundled `Prebuilt*.json`. The SwiftUI app's copies in
  `Compound/SupportingFiles/Resources/` must match them. They are embedded byte for byte by
  `training_library_repository` (regenerate with the commands in its README).
  `functions/data/PrebuiltExercises.json` must stay an exact copy of
  `contracts/catalogue/PrebuiltExercises.json`; `functions/coach.test.js` checks it.

## Shared maths (`maths/`)

The TypeScript copy of `compound_maths` and `training_rules`, with no dependencies
(`docs/specs/react-native/shared-maths.md`). Time and time zones are always passed in.

- `functions/coach-maths.js` is **generated** from `maths/src/coach.ts`. Never edit it: change the
  TypeScript, then run `npm run build` in `maths/`. CI fails when it is out of date.
- `npm test` there runs the `coach`, `nutrition` and `progression` parity fixtures and holds the
  code to 100% of lines and functions.
- **A calculation is changed here and nowhere else** (owner, 29 Dec 2026). The Dart copy is frozen, so
  Flutter's figures may drift from the app's. The Swift copy follows `maths/` and its fixtures.

## Calculations and their sources

Every figure the app works out for the user, rather than reads back from their logs, rests on a
published source and says so. The research behind each choice, with the full reference list, is
`docs/research/algorithms-evidence.md`; how each DOI and number was checked is
`docs/research/citation-verification-checklist.md`.

- **SwiftUI:** `Compound/Components/Science/` holds the catalogue (`Citations.swift`) and a `MethodInfo` for each
  calculation. `MethodInfoButton(.someMethod)` is the ⓘ, and `MethodInfoHeader(title:info:)` puts it at a section
  header's trailing edge. Settings › Methods & Sources lists every method.
- **React Native:** `mobile/src/science/` holds the catalogue of citations (`citations.ts`, named after the first
  author and year) and the method note for each calculation (`methods.ts`): a plain summary, the
  formula exactly as the code computes it, its limits, the constants that are Compound's own choices
  (`ownChoices`), and the citations. Cite only from it. Never present a design choice as a finding.
- `MethodInfoButton` is the ⓘ beside the figure and `MethodInfoHeader` puts it at a section
  header's trailing edge (`mobile/src/science/MethodInfoButton.ios.tsx`).
- The Flutter app's copy, `app/lib/science/method_info.dart`, is frozen with its maths.
- **A new or changed calculation needs its method note updated in the same change**, and a button
  wherever it is shown.

The maths live in `maths/`, for the React Native app and the functions. The SwiftUI app has its own copy in
`Compound/Managers/`, held to the same fixtures (owner, 30 Dec 2026). The frozen Dart copy is in
`app/packages/compound_maths` (energy, nutrition, volume) and `app/packages/training_rules`
(progression, tracker), whose READMEs map them to their specs:

| Area | Method | Spec |
|---|---|---|
| Resting energy | Mifflin-St Jeor (default), revised Harris-Benedict, Cunningham 1980 when body fat is known (stored raw value `katchMcArdle`) | `docs/specs/adaptive-expenditure.md` |
| Formula expenditure | RMR × FAO/WHO/UNU 2004 PAL band (1.4 / 1.55 / 1.7 / 1.85 / 2.0), no exercise-frequency add-on, TEF shown as 10% | same |
| kcal per kg | `energyDensityKcalPerKg`: Forbes/Hall partition when body fat is known, else 7,700. The only conversion | same |
| Weight trend and expenditure | One Kalman filter (`ExpenditureFilter`, `weightTrend`): trend weight, intake, expenditure, with an SD and a calibrating state | same |
| A real change | `isRealWeightChange`, `isRealChange`: the change against 1.28 × both ends' SD, or 1.96 for one picked out of many. Weight and expenditure by their own SD; `liftChange`, `repsChange`, `tapeChange` and `stepsChange` by a published error or the log's own scatter. Body fat, shoulders and bust get no verdict. Show the change that was judged | `docs/specs/adaptive-expenditure.md`, `docs/research/real-change.md` |
| Calorie target | Deadband controller (`evaluateTarget`, `proposeTarget`), at most weekly and ±150 kcal, adherence checked before lowering | same, and `docs/specs/weekly-check-in.md` |
| Nutrition targets | `proteinGrams`, `dailyMacros`, `calorieFloor`: protein tiers on a reference weight at BMI ≥ 30, fat floor, keto 30 g, sex-specific floors, rates as % of body weight | `docs/specs/adaptive-expenditure.md` |
| Training plan | `trainingPlan`, `trainingSeason`: every week to a race, or to each race of a season, from the person's answers, by fixed rules. With no race it is a year of the sports picked, which builds up or stays level. Seven distances, and settings held to `PLAN_LIMITS`. `weekWorkouts` and `zoneTarget` (`planWorkout.ts`) turn a session into warm-up, repeats and cool-down, and a zone into a pace, power or heart rate. `adjustWeek` (`planHealth.ts`) eases or stops a week for a sore spot, an illness or days off. `planCheck` (`planProgress.ts`) proposes writing the plan again when training fell behind or stopped, and never applies it. Raise `PLAN_GENERATOR` when a change alters an existing plan's weeks. The Swift copy is in `Compound/Managers/Training/Plan/Maths/`, and its `TrainingPlanRecord.currentGenerator` goes up with it. Its method notes are in `MethodInfo+Plan.swift` | `docs/specs/training-plan.md` |
| Strength | `estimatedOneRepMax` (Epley on reps + RIR, none past ten), `LoadIncrement`, `MesocycleDeload`, tapered warm-ups, rest by exercise type | `docs/specs/smart-progression.md` |
| Volume | `hardSets` (RPE ≥ 6, drops 0.5, secondaries 0.5), one 10–20 band with four tiers | `docs/specs/training-volume.md` |

## UI and the HIG

Check iOS UI work against Apple's live Human Interface Guidelines with the **`apple-hig` skill**
(user-level, `~/.claude/skills/apple-hig`), not from memory. If the skill is not installed, say so
and mark HIG claims as unverified.

```bash
python3 ~/.claude/skills/apple-hig/scripts/hig.py get tab-bars toolbars --platform ios
```

The app ships to iPhone and iPad (`TARGETED_DEVICE_FAMILY = "1,2"`). Pass `--platform ios` by
default and `--platform ipados` when the change affects layout or navigation at regular width.

**Precedence.** Where this project has already decided, the decision wins and the HIG fills in the
rest: the approved artboards, then [Design System](#design-system) and `docs/specs/ui-framework/CONTRACT.md`. If a HIG page
contradicts one of those, report it with the source URL; do not change the rule from inside a feature.

| Area | Read |
|---|---|
| Tab shell, navigation (`Compound/Core/TabBar`, `Compound/Root`) | `tab-bars`, `toolbars`, `searching`, `sheets`, `modality` |
| Onboarding (`Compound/Core/Onboarding`) | `onboarding`, `privacy`, `healthkit`, `managing-notifications`, `sign-in-with-apple`, `managing-accounts` |
| Paywalls (`Compound/Core/Paywalls`) | `apple-in-app-purchase` |
| Active workout, Live Activity (`Compound/Core/Training`, `WorkoutSessionActivity`) | `workouts`, `live-activities`, `playing-haptics` |
| Analytics and charts | `charting-data`, `charts` |
| Logging forms (food, sets, measurements) | `entering-data`, `pickers`, `text-fields`, `virtual-keyboards` |
| Lists and rows | `lists-and-tables`, `buttons`, `menus`, `context-menus` |
| Everything | `accessibility`, `typography`, `color`, `materials` |

**Reviews** go in `docs/reviews/`, one file per review, in the skill's finding format (severity,
`file:line`, quoted guideline with source URL, fix). State which appearances and text sizes were
actually checked.

## React Native app (`mobile/`)

The newest client, and the reference for behavior. It gets fixes only: new screens and designs go in the SwiftUI
app, which the release from `main` builds (see [Release](#release)). The plan and decisions are in `docs/specs/react-native/`; `mobile/README.md` says how to run it.

- **Stack:** Expo SDK 58 (development builds, not Expo Go), strict TypeScript, Expo Router. iOS
  screens are real SwiftUI through `@expo/ui/swift-ui`. `mobile/ios` is generated and gitignored.
- **Look:** the SwiftUI app's at tag `swift-final`, not `design-language.md`. Screens use the
  tokens and components in `mobile/src/design/` and no raw values. Read
  `docs/specs/react-native/design-system.md` before building a screen: which token and component to
  use when, and where the app strays from it.
- **Platforms:** the SwiftUI look is iOS only; Android uses native Material 3 controls. Views are
  `X.ios.tsx` and `X.android.tsx` (`@expo/ui/jetpack-compose`); hooks, rules and data are shared
  files with no view code. `src/platforms.test.ts` checks it. Android's views are not written yet.
- **Firebase:** screens reach it only through `DocumentStore` (`src/data/`) and `Auth`
  (`src/features/auth/`). Without the gitignored `mobile/firebase/GoogleService-Info.plist` the app
  runs on samples. `src/flavor.ts` takes the build's flavor from its bundle id: production runs only on
  `dialed-c3cb5` with App Attest, anything else only on `compound-development`.
- **Outside the app:** `targets/widgets/` is the Live Activity and Home Screen widget extension (added by
  `@bacons/apple-targets`), with `_shared/` compiled into the app too; `targets/app/` is Swift for the app
  itself, the Live Activity's host and Siri's App Intents. Both reach JavaScript through
  `modules/companion` and `src/data/companion.ts`. A content state's field is changed in
  `_shared/WorkoutActivityAttributes.swift` and `src/features/workout/liveActivity.ts` together.
- **Data:** screens follow it with `useLive(sources.…)` (`src/data/`), and the sample build reads
  `src/sample/documents.ts` the same way. A new read goes in `sources.ts`.
- **Parity and repairs:** `docs/specs/react-native/parity.md` lists every screen. Repair Flutter's bugs
  and bad UX while porting, and list each difference there.
- **Maths:** imported as `@maths` from [`maths/`](#shared-maths-maths). Method notes and sources
  are in `src/science/`; `MethodInfoButton` is the ⓘ.
- **Strings:** `t('key')`, in US spelling and 100% Spanish. This app's own are in
  `src/l10n/own.{en,es}.json`; the rest come from the Flutter app's ARB files. After changing the ARB files run `node scripts/mobile-strings.mjs`.
- **Behavior:** the Flutter code is the reference. Rules are pure functions beside their feature,
  with tests; time is always passed in.
- **Checks:** `npm run typecheck` and `npm test` in `mobile/`. `.github/workflows/mobile.yml` runs
  them on a PR that touches `mobile/`, on Linux. It takes a Mac only when a label asks: `on-a-mac` runs the
  app in a simulator and attaches screenshots of the screens the PR changed, `all-screens` of every screen.
  It is not a required check.
- **Flavors:** `mobile/app.config.ts` builds the development app unless `APP_FLAVOR=production` is in
  `mobile/.env.local` (`scripts/mobile-config.mjs production`). No release builds that one now. It
  refuses a Firebase config for the other app, and production without one or without RevenueCat's key.
- **Test builds:** `.github/workflows/mobile-testflight.yml` uploads `development` to TestFlight as
  `com.andrewcoyle.compound.dev`, for internal testers, when started by hand (merges no longer start it:
  paused 28 Dec 2026). Its secrets are in the `testflight` environment (`development` only, no approval), set by
  `scripts/mobile-testflight-setup.sh`. It never touches production.

## Backend (Cloud Functions)

`functions/` holds Firebase Cloud Functions v2 (Node, ES modules) using Genkit with Vertex AI.
Twelve `onCall` callables, all in `us-central1` except `coachChat`: `foodAnalyze`,
`mealDescribe`, `nutritionLabelAnalyze`, `imageGenerate`, `foodSearch`, `removeFollower`,
`acceptInvite`, `coachChat`, and four for Strava: `stravaConnect`, `stravaAccessToken`,
`stravaConnection` and `stravaDisconnect`. Strava's client secret lives only in the
`STRAVA_CLIENT_SECRET` Functions secret (`firebase functions:secrets:set` per project).

**Strava.** The tokens live server-side in `strava_connections/{uid}`, which no client can read,
so a connection belongs to the Compound account, not the device: signing out keeps it.
- `stravaConnect({clientId, code | refreshToken})` connects. The refresh-token form migrates an
  older build's Keychain token; a code without `activity:write` is refused with
  `failed-precondition`. One Compound account per athlete: connecting takes the athlete from any
  other account.
- `stravaAccessToken` hands the app a short-lived token, which it uses to call Strava directly. It
  answers `not-found` when not connected, and `permission-denied` when Strava refuses the
  refresh, which also drops the connection.
- `stravaConnection` answers the status and athlete; `stravaDisconnect` revokes at `/oauth/revoke`
  with Basic client credentials.
- Compound only posts to Strava (owner, 30 Dec 2026). Nothing reads an athlete's activities, and
  nothing writes `users/{uid}/strava_activities` any more; its rule and contract files stay for the
  older apps, which still listen to it.
- `stravaWebhook` (HTTP; verify token in the `STRAVA_WEBHOOK_VERIFY_TOKEN` secret) answers every
  event and queues only a deauthorization in `strava_events`. `onStravaEventCreated` believes it
  only after a forced refresh fails, because webhooks are unsigned.
- Disconnecting, a refused refresh, deauthorization and account deletion all remove the
  connection.
- Removing a function from the source does not delete it: delete it by hand first
  (`firebase functions:delete <name> --project <id> --force`), or the release's
  `--non-interactive` deploy aborts.
- One-time setup per project: set `STRAVA_WEBHOOK_VERIFY_TOKEN`, deploy, then create Strava's
  push subscription (`POST https://www.strava.com/api/v3/push_subscriptions` with `client_id`,
  `client_secret`, `callback_url` = the deployed `stravaWebhook` URL, `verify_token`). Strava
  allows one subscription per app, so dev and prod need separate Strava apps.
- Strava's rate limits (200 requests per 15 minutes, 2,000 a day by default) are per **app**, not
  per athlete: every user's uploads and backfills share them.

**Food calls** (`functions/food-ai.js`). `foodAnalyze`, `mealDescribe` and `nutritionLabelAnalyze` each pass an output
schema: without one Gemini answers JSON of any shape, and genkit 1.45 broke all meal estimates that way (1 Jan 2027).
After changing a prompt or a schema, run `node scripts/food-ai-eval.js` as for the coach below.
- **How accurate they are** is measured by `node scripts/food-ai-accuracy.js`, against meals that were weighed
  (`meals`, from the gitignored `weighed-meals/`) or the public Nutrition5k dishes (`nutrition5k`). Run it before
  and after changing the prompt or the model.
- The SwiftUI app sends `savesFoods: false`, so the server makes no foods: the app gives a guess the figures of the user's own
  food of that name, and saves a new food only once its meal is logged (`newFoods`). Older apps send nothing and still get
  one made for every guess.
- An AI's foods are checked in `EstimateCheck`, off the plate until they are added, and carry `isEstimate` on the logged item until the user puts them right.

**Live check** (`functions/scripts/live-check.js`). Calls every function for real on `compound-development`, with its own
temporary accounts and App Check debug token, and removes them. Run it on the owner's Mac mini, which has the credentials:
without `--local` it tests what is deployed there, and with `--local` this checkout's AI code against the real models.
- **After updating genkit or changing a model, run it with `--local`** and commit the `live-check.json` it writes. Until then
  `npm test` fails (`ai-wire.test.js`), which also checks what the library really sends to Gemini.
- A new function needs a check there; `npm test` fails without one.

**AI coach** (`docs/specs/ai-coach.md`). `coachChat` (options `COACH_CALLABLE_OPTIONS`) answers
read-only questions about the caller's own data with Gemini 3.5 Flash (3.8 Flash as the last try)
on Vertex's `eu` multi-region endpoint, beside Firestore's `eur3`. It streams `{ text }` chunks and
returns `{ chatId, messageId, text, remainingToday }`. Checks run in order, so a refusal costs
nothing:
- Consent: `users/{uid}/private/settings.coach_consent === true`.
- Premium: RevenueCat REST v2 `active_entitlements`, with a V2 key that can only read customer
  information (`REVENUECAT_SECRET_KEY` secret; project id `REVENUECAT_PROJECT_ID` in
  `functions/.env.<project>`). A yes is cached five minutes, a 404 means not premium, any other
  failure answers `unavailable`, and `compound-development` skips the check.
- Quota: 50 messages a day in the user's timezone plus 5 a minute, in the server-only
  `coach_usage/{uid}`.

The model reads data only through the ten tools in `functions/coach.js`, one allowed area each;
there is no tool for Strava, progress photos or anything social, and tests enforce that. The
app's expenditure engine, formula TDEE, weight trend, estimated 1RM and weekly muscle sets are
in `functions/coach-maths.js`, generated from `maths/`. `coach-maths.test.js` and the tests in `maths/`
both check it against `contracts/fixtures/coach-parity.json`. After changing the maths, run
`npm run build` in `maths/`, then rewrite the expected values with
`node scripts/coach-parity-expected.mjs` and read the diff. Run `node scripts/coach-eval.js` from `functions/`
(application-default credentials, `GCLOUD_PROJECT=compound-development`) after changing the
prompt, the tools or the model.

**Pushes and reminders** are listed in `docs/specs/swiftui/notifications.md`, with what each needs. A new push needs its
`loc-key` in `RemotePushCopy`, its type in `PushManager.socialPushTypes` and a `PushCategory`; a new local one needs its id in
`LocalReminder.allIds`, or the next launch withdraws it.

**Streak reminder.** `streakReminder` reads the app's weekly streak from the private settings doc
(`week_streak`, `week_sessions`, `week_goal`, `week_ends_at`, `last_trained_at`, `week_spares`, `workout_started_at`) and
pushes only when every remaining day of the week is needed, none is logged today, no workout is under way and no spare
week would fill it.

**Unused guests.** Everyone who doesn't sign in has an anonymous account, which only their device can open.
`deleteUnusedGuests` runs daily and deletes those unused for a year (`isUnusedGuest` in `functions/lib.js`: no sign-in
provider, and no sign-in or token refresh in `GUEST_UNUSED_DAYS`), through `onUserDeleted`. The sign-in screen states the year,
so change both together, and the Privacy Policy. Never turn on Identity Platform's own clean-up of anonymous
accounts: it goes by age, 30 days, so it deletes guests who are still using the app.

**What others may read.** The rules let only its owner read `users/{uid}`.
- `onUserPublicProfileChanged` copies the fields in `PUBLIC_PROFILE_FIELDS` (`functions/lib.js`) to
  `public_profiles/{uid}`, which any signed-in user reads and no client writes. A new profile field
  stays private unless it is added there. Clients read and search other people only through that copy.
- A private account's workouts are read by the followers it accepted, in `users/{uid}/followers`,
  which only the functions write. The rules can check that only by path, so a client reads each
  person's `workout_sessions` on their own (`SessionsByAuthorService`), never as a collection group.
- A workout's comments are read by whoever may see the workout, so a query on `workout_session_comments` must name
  `session_author_id` as well as `session_id`. `onCommentCreated` puts the writer's real name and picture on them.
- The apps only set `deleted_at` on a deleted comment. `onCommentDeleted` then empties its `text` (never removes it: every
  app drops a comment without one) and deletes the notifications that quote it, and `clearDeletedComments` does the same
  daily for any it missed. No trigger here retries by itself, because the release can't deploy one without `--force`.
- `users/{uid}/shared/status` holds the day someone on a break is back, for whoever may see their workouts. The breaks
  themselves are `training_breaks` in the private settings, which `streakReminder` and the nudges read.
- A notification's name, picture and words are put right from what it is about (`withTrueContents`), and one that tells of
  nothing that happened is never pushed. Nor is a share or mention to somebody with no tie to its sender (`notificationFacts`). `push_claims/{recipient}_{actor}`, which only the functions touch, keeps the same
  thing from being pushed twice. The digest counts only friends whose workouts its reader may see (`countsInDigest`).
- RevenueCat is told the user's id and nothing else (`PurchaseProfileAttributes.noneKept`).
- `onUserDeleted` first writes `erasures/{uid}`, a server-only list that `eraseOutsideRecords`
  works through daily, asking RevenueCat, Mixpanel and Google Analytics to erase each account. Its keys, and the Mixpanel
  token that expires every year, are in `docs/erasing-deleted-accounts.md`.
- A workout's notes are in `users/{uid}/workout_notes/{session_id}`, which only its author reads: whoever may see a workout
  downloads all of it. `PrivateNotesSessionService` parts them on a save and joins them on a read, so the rest of the
  app sees whole workouts, and `withNotes` in `functions/coach.js` does the same for the coach.
- A nudge needs its receiver to follow the sender, and `onChallengeMembersChanged` takes anyone who doesn't follow the
  owner out of a challenge. `onUsernameReserved` lets go of handles a person holds and doesn't use.
- `prepareAccountPrivacy` filled both in once for the accounts that were there already, and marks it
  in `server_state/account_privacy`.
- The food and image functions count each user's calls in `ai_usage/{uid}` (`AI_DAILY_LIMITS`). Someone who doesn't
  subscribe gets three meal estimates a day, words and photos together (`FREE_DAILY_ESTIMATES`, owner, 2 Jan 2027), in
  their own time zone; `withMealEstimate` (`functions/ai-limits.js`) asks RevenueCat only once those are used, and gives
  back one that failed. Labels don't count, and `compound-development` has no cap.
- Reports hide a workout only when three accounts that `isTrustedReporter` accepts agree.
- Analytics go through `PrivateLogService`, which sends only the parameters on its list: a new one stays on the phone
  until it is added there, and nothing about the person or what they log may be. `StatisticsLogService` starts
  Mixpanel and Google Analytics only for someone who switched statistics on.

**App Check.** Every callable shares `CALLABLE_OPTIONS = { region: REGION, enforceAppCheck: true }`
(the Strava ones extend it as `STRAVA_CALLABLE_OPTIONS` with the secret) and calls
`requireAuth(request)`, which throws `unauthenticated` when `request.auth` is missing. Keep both
on any new callable: they are the only thing stopping an arbitrary rebuilt client from calling
the backend, since the Firebase API keys are public by design. The SwiftUI app activates App Check in
`Compound/Utilities/AppCheckProviderFactory.swift` and the React Native one in `mobile/src/services/firebase.ts`:
App Attest with a DeviceCheck fallback in production, debug providers in development. A debug token must be registered in the **dev** Firebase project only, never prod.
- App Check **enforcement** is a per-service toggle in the Firebase console, separate from the
  `enforceAppCheck` flag here.
- Enabling enforcement breaks already-shipped app versions that predate the App Check wiring.
  Check App Check metrics for unverified traffic before turning it on.

**Deploying and testing.** Each release to `main` deploys the functions to prod (see Release).
Outside a release, deploy with `firebase deploy --only functions --project <id>`; the dev project
is only ever deployed by hand. In `functions/`:
- `npm test` runs every `*.test.js` with `node --test`, no emulator: the pure helpers, the coach
  and its maths, a source check that every `onCall` takes `CALLABLE_OPTIONS` and opens with
  `requireAuth`, and more. The emulator-backed suites skip.
- `npm run test:triggers`, `test:rules` and `test:storage-rules` run those suites under the
  Firestore (and Storage) emulator; they need Java.
- `npm ci` needs the lock file in sync with `package.json`; if it fails with "Missing: … from lock
  file", run `npm install` and commit the lock.

## CI

These workflows run on pull requests, and none takes a Mac unless a label asks (owner, 30 Dec 2026).
- **`.github/workflows/swift.yml`** runs on a PR that touches the SwiftUI app or `contracts/`: `SwiftLint` on Linux,
  from the official 0.59.1 image pinned by digest. The label `on-a-mac` also builds and tests on GitHub's Mac, for
  when the mini can't, and archives the app as the release does, unsigned; it is the same label `mobile.yml` uses. Neither is a required check.

- **`.github/workflows/whats-new.yml`** runs on a PR into anything but `main`: one that changes the app needs its line in
  `WhatsNew.json`. It is not a required check. `ci.yml` checks a PR into `main` for a higher version with its notes, in `Cloud Functions unit tests`,
  which is required.

`mobile.yml` is described under [React Native app](#react-native-app-mobile).

- **`.github/workflows/flutter.yml`** runs on every PR. Its `Flutter changes` job checks whether
  the PR touches `app/`, `scripts/flutter-ui-check.py`, `scripts/arb-spanish.py`, `scripts/data/` or
  the workflow itself; if not, every other job skips. A change to `maths/` or `contracts/` alone
  doesn't run it. The jobs: `Flutter app`
  (the app, through Very Good Workflows' `flutter_package.yml`, coverage reported, not gated; its
  Bloc lint runs at the version in `pubspec.lock`, not the newest), one
  job per package in `app/packages/` (held at 100%), `UI contract` (`flutter-ui-check.py`) and
  `Spanish strings` (`arb-spanish.py --check`). A reusable-workflow job reports as
  `<job name> / build`, for example `Flutter app / build`. **`Flutter CI`** always runs last and
  fails only if a job that ran failed or was cancelled; it is the check `main` requires. A new
  job must go in its `needs:` list and get the same `needs: changes` / `if:` pair as the others.
- **`.github/workflows/ci.yml`** runs `Cloud Functions unit tests` (`npm ci && npm test` in
  `functions/`, Node 22, Ubuntu) on every PR, and `Shared maths` (type-check, tests, and that the
  functions' copy is up to date), which is not a required check yet.

Every action in the workflows is pinned to a commit SHA, with its tag in a trailing comment, and
the release pins `firebase-tools` to an exact version: the release runs them with prod
credentials. Bump a pin deliberately, resolving the new tag with
`gh api repos/<owner>/<repo>/commits/<tag> -q .sha`. Lint the workflows with
`actionlint -ignore 'label "xcode-27" is unknown' .github/workflows/*.yml`.

## Release

`.github/workflows/release.yml` runs on every push to `main`, which the ruleset allows only by a
merged PR whose checks passed. Both jobs use the **`release`** environment: it accepts `main` only,
holds the secrets, and waits for the owner's approval. Each run, and each **re-run** of a job,
needs approving again. The TestFlight job `needs` the Cloud Functions job, so the backend is
always deployed first and a failed deploy stops the upload; it therefore asks for its own approval
once the deploy finishes. App Review submission stays manual in App Store Connect.

**TestFlight job**: the SwiftUI app, `Compound` scheme, with Xcode 27.2. Its config comes from
two secrets that keep the Flutter app's names (`FLUTTER_DART_DEFINES` and
`FLUTTER_GOOGLE_SERVICE_INFO_PROD`, base64 of `app/dart_defines.json` and
`app/ios/flavors/production/GoogleService-Info.plist`; update a secret whenever its file changes).
`scripts/swift-release-config.mjs` fills in `Keys.swift.example` from them and checks that the project's
Google client id is the plist's. `scripts/swift-archive.sh` archives and uploads with an App Store Connect API key
(`ASC_API_KEY_P8`, `ASC_API_KEY_ID`, `ASC_API_ISSUER_ID`; Admin role, because cloud-managed
distribution signing needs it). `manageAppVersionAndBuildNumber` takes the next free build number.
The export is not internal-only, so a release build can go to external testers and App Review.

- **Development certificates.** The archive step creates an Apple Development certificate
  ("Created via API") for each throwaway runner; at the account's limit of twelve the archive
  fails with "Your account has reached the maximum number of certificates" (20 Oct 2026, after a
  month of releases). The job's last step runs `scripts/revoke-ci-dev-certificates.mjs`, which
  revokes every development certificate named "Created via API". Certificates made in Xcode carry
  the owner's name and are never touched.
- It runs on the **`xcode-27`** runner image, unknown to actionlint, hence the `-ignore` above.
  GitHub cancels a job that waits 15 minutes for a Mac: re-run it, which asks for approval again.
- **The version** is `MARKETING_VERSION`, in the app's and the extension's settings alike. TestFlight offers a build as
  an update only when it is above the last: React Native shipped 1.2.0, so SwiftUI starts at 1.3.0.
  Each release needs a higher one with its notes in `WhatsNew.json`, or `"changes": []`. CI refuses a PR into `main` without.
- To try the release's build without its secrets: `scripts/swift-made-up-release-config.sh` (with
  `GITHUB_ACTIONS=true`, and never in a checkout that holds real keys), then
  `scripts/swift-archive.sh archive --unsigned`. The label `on-a-mac` does both on the release's own Mac image.
  Signing and the upload are tried only by a release.
- `KEYS_SWIFT`, `GOOGLE_SERVICE_INFO_PROD` and `FLUTTER_FIREBASE_OPTIONS_PROD` are older copies of the same
  config; nothing reads them.

**Cloud Functions job**: deploys the functions, `firestore.rules` and `firestore.indexes.json`, then `storage.rules`, to
`dialed-c3cb5` as the **`github-release`** service account
through workload identity federation; no key is stored anywhere.

- Pool `github`, provider `github-actions` (issuer `https://token.actions.githubusercontent.com`,
  condition `assertion.repository == 'andrewcoyle1/Compound'`), project number `94958324260`.
- This repo uses GitHub's **immutable subject** format, so the token's `sub` is
  `repo:andrewcoyle1@200482452/Compound@1064429405:environment:release`, IDs included. The
  Workload Identity User grant on `github-release` names exactly that subject. The usual guides
  show `repo:andrewcoyle1/Compound:environment:release`, which never matches and fails as
  `Permission 'iam.serviceAccounts.getAccessToken' denied`. Check the format with
  `gh api repos/andrewcoyle1/Compound/actions/oidc/customization/sub`.
- `github-release` holds the least the deploy was shown to need, found by re-running the job with
  nothing changed (every function is skipped, but every pre-deploy check runs):
  - Project: Cloud Functions Admin, Cloud Scheduler Admin (the scheduled functions' jobs), Firebase
    Rules Admin, Secret Manager Viewer, and the custom role **Release deploy reads** (`releaseDeployReads`):
    `firebase.projects.get`, `datastore.databases.getMetadata`,
    `artifactregistry.repositories.get`, `resourcemanager.projects.get`,
    `serviceusage.services.get`. None of them reads app data, which is why no Firebase viewer role
    is used: those include Firestore, Realtime Database and Storage reads.
  - Service Account User on **only** two accounts: `94958324260-compute@developer` (the functions'
    runtime account) and `dialed-c3cb5@appspot` (firebase-tools checks actAs on it before every
    deploy, though nothing runs as it). Never project-wide: that would let it act as the Admin SDK
    account.
  - Project: `roles/datastore.indexAdmin`, for deploying the indexes (granted 31 Dec 2026). Without it the job stops and
    names the refusal, and nothing is uploaded to TestFlight. The 1.3.0 release
    used it on 31 Dec 2026.
  - The Storage rules need only Firebase Rules Admin, because `firebase.json` gives them the deploy target `photos` and
    `.firebaserc` names each project's bucket for it. Without a target, firebase-tools looks up the default bucket, and
    this account got a 404 for it on 31 Dec 2026, though it exists and `releaseDeployReads` holds
    `firebasestorage.defaultBucket.get`. The release of 1 Jan 2027 deployed them this way.
- Not yet exercised: deploying a **new** callable, which sets its invoker policy and may need one
  more permission. If a deploy fails on a permission, add it to `releaseDeployReads` (reads) or the
  narrowest role that grants it, and record it here.
- The workflow requests a token with `gcloud auth print-access-token` before deploying, because
  firebase-tools reports any credential failure as "have you run firebase login?".
- The Cloud Billing API is enabled on the project because firebase-tools checks billing and the
  deploy account cannot enable APIs.

**Website**: the Cloud Functions job's last step publishes `hosting/` to https://dialed-c3cb5.web.app, replacing the whole
site, as the same `github-release` account, with `roles/firebasehosting.admin` and `roles/run.viewer` (the
`/s/**` rewrite to `sessionPage` may look its service up). The 1.4.0 release of 2 Jan 2027 published it with these two added;
whether it works without the second was not tried.

## Branching

Two long-lived branches, `main` and `development`.

- **`development`** is where work comes together, and it doesn't have to be stable (owner, 29 Dec 2026).
  Cut every feature, fix and agent branch from it and merge back into it by pull request. A merge
  doesn't wait for builds, screenshots or tests: what breaks is fixed on `development`, and `main`'s
  required checks stand before a release. Delete the branch and its worktree on merge.
- **`main`** is the release branch. Merges into it are periodic, by pull request from
  `development`, and the repository owner decides when. Do not merge or push to `main` unprompted.

The checks run on pull requests only, so a direct push to `development` is not checked until its pull
request into `main`.

`main` is protected by the **Protect main** ruleset: no direct pushes, force pushes or deletion,
and a PR merges only once its required checks have passed on a branch up to date with `main`.
Those are `Cloud Functions unit tests` and `Flutter CI` (the summary job above, so a PR that
changes nothing Flutter still reports). The ruleset is edited in GitHub's settings or with
`gh api repos/andrewcoyle1/Compound/rulesets/24390967`.
Each merge then starts `.github/workflows/release.yml` (the push itself, not a second CI run),
which waits for the owner's approval on the `release` environment, uploads to TestFlight from the
`xcode-27` image and deploys Cloud Functions to prod.

Before reviewing or changing code, `git fetch` and confirm the checkout is level with
`origin/development`. Do not order branches by commit date, because a merge commit is stamped
when it is merged: compare what each side has that the other lacks
(`git rev-list --count --no-merges A..B`).

## The Flutter app (`app/`, deprecated)

**Deprecated on 29 Dec 2026 (owner).** The React Native app in `mobile/` replaced it, and no release
builds it. Build nothing new here: this app gets fixes only. The code stays because `mobile/` still needs it:

- it is the reference for what a screen does, until every row of
  `docs/specs/react-native/parity.md` is settled and Android's views are written;
- `mobile/`'s strings are copied from `app/lib/l10n/arb/` (`scripts/mobile-strings.mjs`);
- `scripts/mobile-config.mjs` reads the gitignored config kept in `app/`, on the owner's Mac and in the
  release.

The rest of this section is for reading it or fixing it. Its plan, parity table and decisions are in
`docs/specs/flutter/`.

- **Stack:** Very Good Core template with VGV layered architecture. Packages live in `app/packages/`
  and features in `app/lib/<feature>/{bloc,view}`. Bloc, go_router, very_good_analysis.
- **Flavors:**
  - `development` uses `compound-development`. Its iOS bundle id is `com.andrewcoyle.compound.dev`
    (the old Swift dev app's), with App Group `group.com.compound.app`.
  - `staging` uses in-memory fakes and no Firebase.
  - `production` (iOS only) uses the prod project `dialed-c3cb5` and the App Store app's ids:
    `com.andrewcoyle.compound`, its extension `com.andrewcoyle.compound.WorkoutSessionActivity` and
    `group.com.compound.app`. App Attest with a DeviceCheck fallback, RevenueCat (it refuses to
    start without `REVENUECAT_APPLE_API_KEY_PROD`), Remote Config A/B tests. Keys come from `*_PROD`
    entries in `dart_defines.json`. Build with
    `flutter build ios --release --flavor production -t lib/main_production.dart --dart-define-from-file=dart_defines.json`.
    Agents may read only prod's iOS app config, never write there. Android production is not configured.
  - Run with `flutter run --flavor development -t lib/main_development.dart` from `app/`.
- **Config is gitignored** because the repo is public: `app/dart_defines.json`,
  `lib/firebase_options_*.dart`, `google-services.json` and `GoogleService-Info.plist`. Regenerate
  the Firebase ones with `flutterfire configure` (the arguments are in
  `docs/specs/flutter/decisions.md`); `app/README.md` lists the `dart_defines.json` keys. CI copies
  `lib/firebase_options_{development,production}.dart.example`.
- **iOS native code** (Live Activity widget, App Intents, home-screen widget snapshot) is in
  `app/ios/WorkoutSessionActivity/` and `app/ios/Shared/`. Plugins come in through Swift Package
  Manager; there is no CocoaPods.
- **Tests:** use the very_good_cli MCP `test` tool. A hook blocks `very_good test` and
  `very_good create` in the shell. Packages are held to 100% coverage. Run the narrowest suite
  that could fail (`paths` for one file, `directory` for one package).
- **UI:** follow `docs/specs/flutter/design-language.md` (the look: volt accent, dark first,
  Barlow Condensed numbers, screen types) and `docs/specs/flutter/ui-contract.md` (how to build it). Reuse an `app_ui` widget before building one,
  and put any new component in `app_ui`, not the screen. Feature code uses tokens only and no raw
  Material buttons, rows, cards or dialogs; `scripts/flutter-ui-check.py` (CI) blocks new ones.
  `scripts/flutter-screenshots.sh` shoots the staging screens.
- **Strings:** user-facing strings use US spelling and are 100% Spanish. After adding English ARB
  messages (`app/lib/l10n/arb/`), run `python3 scripts/arb-spanish.py`. It copies the Spanish from
  the Swift app's catalog, kept at `scripts/data/Localizable.xcstrings`; translate whatever it
  lists by hand. CI runs `--check`.

## Where the SwiftUI app came from

It was removed from this branch on 20 Oct 2026 and restored on 30 Dec 2026, from commit `30692e1d` (`7c34573c~1`):
the code of tag `swift-final` plus the Firestore contract and parity tests. Never delete or move the tags
**`swift-app-store`** and **`swift-final`** or the branch **`archive/swift`**.
