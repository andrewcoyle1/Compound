//
//  ScreenSpeedTests.swift
//  CompoundUnitTests
//
//  How long the main screens take on two years of logs. The Mock scheme's samples are too few to show a
//  slow screen. Off unless asked for, because a time says something only on a quiet Mac and an optimized
//  build: docs/specs/swiftui/performance.md has the command.
//

import SwiftUI
import Testing
@testable import Compound

@MainActor
@Suite(.serialized, .enabled(if: ProcessInfo.processInfo.environment["COMPOUND_SPEED"] != nil))
struct ScreenSpeedTests {

    private typealias Logs = ProgressLogs

    static let author = "mock_user_123"
    /// Two years unless `COMPOUND_SPEED_YEARS` says otherwise, to see what grows with the log.
    static let years = ProcessInfo.processInfo.environment["COMPOUND_SPEED_YEARS"].flatMap(Int.init) ?? 2
    static let days = 365 * years

    // MARK: - Two years of logs

    static func meals() -> [MealLogModel] {
        (0..<days).flatMap { daysAgo in
            (0..<4).map { index in
                let date = Logs.date(daysAgo, hour: [8, 13, 16, 19][index])
                let items = (0..<3).map { item in
                    MealItemModel(
                        itemId: "item-\(daysAgo)-\(index)-\(item)",
                        sourceType: .ingredient,
                        sourceId: "food-\((index * 3 + item + daysAgo) % 40)",
                        displayName: "Food \((index * 3 + item + daysAgo) % 40)",
                        amount: 100,
                        unit: "g",
                        resolvedGrams: 100,
                        nutrients: NutrientMap(Dictionary(uniqueKeysWithValues: NutrientKey.allCases.prefix(20).map { ($0, $0 == .calories ? 190.0 : 12.0) }))
                    )
                }
                return MealLogModel(mealId: "meal-\(daysAgo)-\(index)", authorId: author, dayKey: date.dayKey, date: date, items: items)
            }
        }
    }

    static func measurements() -> [BodyMeasurementEntry] {
        (0..<days).map { daysAgo in
            BodyMeasurementEntry(
                id: "body-\(daysAgo)",
                authorId: author,
                weightKg: 80 + Double(daysAgo) / 100 + sin(Double(daysAgo)) * 0.4,
                bodyFatPercentage: daysAgo.isMultiple(of: 14) ? 18 : nil,
                waistCircumference: daysAgo.isMultiple(of: 14) ? 84 : nil,
                date: Logs.date(daysAgo, hour: 7)
            )
        }
    }

    static func sessions() -> [WorkoutSessionModel] {
        stride(from: 1, to: days, by: 2).map { daysAgo in
            let done = Logs.date(daysAgo, hour: 18)
            return WorkoutSessionModel(
                id: "session-\(daysAgo)",
                authorId: author,
                name: "Workout \(daysAgo % 4)",
                dateCreated: done,
                endedAt: done.addingTimeInterval(3_600),
                exercises: (0..<6).map { index in
                    let lift = (daysAgo * 3 + index) % 24
                    return WorkoutExerciseModel(
                        id: "exercise-\(daysAgo)-\(index)",
                        authorId: author,
                        templateId: "lift-\(lift)",
                        name: "Lift \(lift)",
                        trackingMode: .weightReps,
                        index: index + 1,
                        sets: (0..<4).map { set in
                            WorkoutSetModel(
                                id: "set-\(daysAgo)-\(index)-\(set)",
                                authorId: author,
                                index: set + 1,
                                reps: 8,
                                weightKg: 60 + Double((days - daysAgo) / 30),
                                isWarmup: set == 0,
                                completedAt: done,
                                dateCreated: done
                            )
                        }
                    )
                }
            )
        }
    }

    static func steps() -> [StepsModel] {
        (0..<days).map { StepsModel(id: "steps-\($0)", authorId: author, number: 7_000 + $0 % 900, date: Logs.date($0)) }
    }

    static func container() async throws -> DependencyContainer {
        let container = DevPreview().container()
        let mealLog = TestManagers.mealLogManager(meals: meals())
        await mealLog.signIn(userId: author)
        let body = TestManagers.bodyMeasurementsManager(entries: measurements())
        await body.signIn(userId: author)
        let workouts = TestManagers.workoutSessionManager(sessions: sessions())
        await workouts.signIn(userId: author)
        let walks = TestManagers.stepsManager(entries: steps())
        await walks.signIn(userId: author, importSince: nil)
        container.register(UserManager.self, service: try await TestManagers.signedInUserManager(.mockExisting))
        container.register(MealLogManager.self, service: mealLog)
        container.register(BodyMeasurementsManager.self, service: body)
        container.register(WorkoutSessionManager.self, service: workouts)
        container.register(StepsManager.self, service: walks)
        container.register(ExerciseModelManager.self, service: try await exerciseLibrary())
        let arrived = await TestManagers.eventually {
            mealLog.userMeals.count == days * 4 && body.bodyMeasurements.count == days
                && walks.stepsHistory.count == days && !workouts.workoutSessions.isEmpty
        }
        #expect(arrived)
        return container
    }

    /// The built-in exercises on disk, where the app keeps them. The Mock scheme's are in memory, which hides what
    /// reading them costs.
    static func exerciseLibrary() async throws -> ExerciseModelManager {
        let url = try #require(Bundle.main.url(forResource: "PrebuiltExercises", withExtension: "json"))
        let exercises = try JSONDecoder().decode(PrebuiltExercisesContainer.self, from: Data(contentsOf: url)).exercises
        let store = SwiftDataCollectionPersistence<ExerciseModel>(managerKey: "speed_exercises")
        try await store.saveCollection(managerKey: "speed_exercises", exercises)
        return ExerciseModelManager(userExerciseSyncEngine: TestManagers.collectionEngine([]), systemExercisePersistence: store)
    }

    // MARK: - Timing

    /// What the app holds on the heap, in megabytes.
    static func memory() -> Double {
        var statistics = malloc_statistics_t()
        malloc_zone_statistics(nil, &statistics)
        return Double(statistics.size_in_use) / 1_048_576
    }

    /// The first run and the middle one of the rest, in milliseconds.
    static func time(_ name: String, runs: Int = 5, _ work: () -> Void) {
        let clock = ContinuousClock()
        let times = (0...runs).map { _ in clock.measure(work) / .milliseconds(1) }
        let later = times.dropFirst().sorted()
        print("SPEED | \(name) | first \(times[0].formatted(.number.precision(.fractionLength(1)))) ms | then \(later[later.count / 2].formatted(.number.precision(.fractionLength(1)))) ms")
    }

    @Test("Time What The Screens Work Out")
    func testFigures() async throws {
        let container = try await Self.container()
        let interactor = CoreInteractor(container: container)
        let defaults = TestManagers.scratchDefaults("speed")
        Self.time("1,000 day keys read") { for _ in 0..<1_000 { _ = Date(dayKey: "2026-12-30") } }
        Self.time("1,000 day keys written") { for _ in 0..<1_000 { _ = Date(timeIntervalSince1970: 1_798_700_000).dayKey } }
        Self.time("expenditureHistory") { _ = interactor.expenditureHistory }
        Self.time("foodDays") { _ = interactor.foodDays }
        let reader = interactor.progressReader(range: .threeMonths)
        Self.time("ProgressReader.weight") { _ = reader.weight }
        Self.time("ProgressReader.lifts") { _ = reader.lifts }
        Self.time("ProgressReader.eaten") { _ = reader.series(.eaten) }

        Self.time("Everything You Track, nothing worked out yet") {
            let interactor = CoreInteractor(container: container)
            _ = ProgressLibraryPresenter(interactor: interactor, router: AnalyticsRouterDouble(), defaults: defaults).library
        }
        // The first is what opening the screen costs, and the rest what drawing it again does.
        let library = ProgressLibraryPresenter(interactor: interactor, router: AnalyticsRouterDouble(), defaults: defaults)
        Self.time("Everything You Track, library") { _ = library.library }
        let tab = AnalyticsPresenter(interactor: interactor, router: AnalyticsRouterDouble(), defaults: defaults)
        Self.time("Progress, tab") { _ = tab.tab }
        let metric = ProgressMetricPresenter(interactor: interactor, router: AnalyticsRouterDouble(), delegate: ProgressMetricDelegate(metric: .weight), defaults: defaults)
        Self.time("One metric, page") { _ = metric.page }
        let (first, last) = (Logs.date(Self.days).dayKey, Logs.date(0).dayKey)
        Self.time("A nutrient's two years, macros") { _ = try? interactor.getDailyTotals(startDayKey: first, endDayKey: last) }
        Self.time("A nutrient's two years, the rest") { _ = try? interactor.getDailyNutritionBreakdown(startDayKey: first, endDayKey: last) }
    }

    /// What one drawing of Today is made of, to see which part grows with the log.
    @Test("Time What Today Works Out")
    func testToday() async throws {
        let interactor = CoreInteractor(container: try await Self.container())
        let today = TodayPresenter(interactor: interactor, router: TodayPresenterTests.Router(), defaults: TestManagers.scratchDefaults("speed"))
        Self.time("TODAY moments") { _ = today.moments }
        Self.time("TODAY checklist") { _ = today.checklist }
        Self.time("TODAY is it new") { _ = today.isNew }
        Self.time("TODAY comeback") { _ = today.comeback }
        Self.time("TODAY short day") { _ = today.shortDay }
        Self.time("TODAY last week") { _ = (today.showsWeeklyReviewCard, today.lastWeekText) }
        Self.time("TODAY week ready") { _ = today.weekFan }
        Self.time("TODAY training days") { _ = today.trainingAgenda }
        Self.time("TODAY opening moment") { _ = today.shownMoment(of: today.moments, delegate: TodayDelegate()) }
        Self.time("TODAY weigh-in") { _ = today.weighInStage }
        let workout = TodaysWorkoutCardPresenter(interactor: interactor, router: CoreRouter(router: TestRouting.anyRouter, builder: CoreBuilder(interactor: interactor)))
        Self.time("TODAY workout") { _ = (workout.stageLines, workout.canStart, workout.isUnderWay, workout.isTodayRestDay, workout.agenda?.isLate) }
        let card = WorkoutStreakPresenter(interactor: interactor, router: CardRouter())
        Self.time("TODAY week card") { _ = (card.streak, card.plates, card.recordText, card.workoutDaysThisWeek) }
    }

    private struct CardRouter: WorkoutStreakRouter {
        let router: AnyRouter = TestRouting.anyRouter
    }

    /// From nothing to laid out and drawn, as a push or a tab's first showing does it.
    @Test("Time Each Screen's First Drawing")
    func testScreens() async throws {
        let builder = CoreBuilder(interactor: CoreInteractor(container: try await Self.container()))
        let screens: [(String, (AnyRouter) -> AnyView)] = [
            ("Today", { AnyView(builder.todayView(router: $0, delegate: TodayDelegate())) }),
            ("Training", { AnyView(builder.trainingView(delegate: TrainingDelegate(), router: $0)) }),
            ("Nutrition", { AnyView(builder.nutritionView(delegate: NutritionDelegate(), router: $0)) }),
            ("Progress", { AnyView(builder.analyticsView(delegate: AnalyticsDelegate(), router: $0)) }),
            ("Social", { AnyView(builder.socialView(router: $0, delegate: SocialDelegate())) }),
            ("Everything You Track", { AnyView(builder.progressLibraryView(router: $0)) }),
            ("One metric", { AnyView(builder.progressMetricView(router: $0, delegate: ProgressMetricDelegate(metric: .weight))) }),
            ("Past Workouts", { AnyView(builder.workoutHistoryView(router: $0)) }),
            ("Workouts metric", { AnyView(builder.workoutView(router: $0, delegate: WorkoutDelegate())) }),
            ("Muscle Groups", { AnyView(builder.muscleGroupsView(router: $0, delegate: MuscleGroupsDelegate())) }),
            ("Muscle Balance", { AnyView(builder.muscleBalanceView(router: $0)) }),
            ("Exercise maxes", { AnyView(builder.exerciseAnalyticsView(router: $0, delegate: ExerciseAnalyticsDelegate())) }),
            ("Exercises", { AnyView(builder.exercisesView(router: $0)) }),
            ("Workouts", { AnyView(builder.workoutsView(router: $0, delegate: WorkoutsDelegate())) }),
            ("Habits", { AnyView(builder.habitsView(router: $0, delegate: HabitsDelegate())) }),
            ("Energy Balance", { AnyView(builder.energyBalanceView(router: $0, delegate: EnergyBalanceDelegate())) }),
            ("Nutrition analytics", { AnyView(builder.nutritionAnalyticsView(router: $0, delegate: NutritionAnalyticsDelegate())) }),
            ("Body Metrics", { AnyView(builder.bodyMetricsView(router: $0, delegate: BodyMetricsDelegate(isPushed: true))) }),
            ("Every weigh-in", { AnyView(builder.scaleWeightView(router: $0, delegate: ScaleWeightDelegate())) }),
            ("Steps", { AnyView(builder.stepsView(router: $0, delegate: StepsDelegate())) }),
            ("Weekly Review", { AnyView(builder.yourWeeksView(router: $0)) }),
            ("Your Plan", { AnyView(builder.yourPlanView(router: $0, delegate: YourPlanDelegate())) })
        ]
        let scene = try #require(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first)
        for (name, screen) in screens {
            Self.time(name, runs: 2) {
                let window = UIWindow(windowScene: scene)
                window.rootViewController = UIHostingController(rootView: RouterView { screen($0) })
                window.isHidden = false
                window.layoutIfNeeded()
                // What `onAppear` changes is drawn in the turn after.
                RunLoop.main.run(until: Date())
                window.layoutIfNeeded()
                window.isHidden = true
            }
        }
    }
}
