//
//  Phone.swift
//  CompoundUnitTests
//
//  The app's managers on one made-up person's cloud, and the screens that change from day to day.
//

import Foundation
import Testing
@testable import Compound

@MainActor
final class Phone {
    let cloud: CloudConnection
    let interactor: CoreInteractor
    /// Kept on the phone and never in the cloud, so a new phone starts without it.
    let defaults = TestManagers.scratchDefaults("month")
    private(set) var today: TodayPresenter
    private let router = TodayPresenterTests.Router()

    init(_ cloud: Cloud) async throws {
        let connection = CloudConnection(cloud)
        self.cloud = connection
        interactor = CoreInteractor(container: Self.container(on: connection))
        today = TodayPresenter(interactor: interactor, router: router, defaults: defaults)
        let auth = try #require(interactor.auth)
        try await interactor.logIn(user: auth, isNewUser: false)
        await TestManagers.eventually { self.interactor.currentUser != nil }
        today = TodayPresenter(interactor: interactor, router: router, defaults: defaults)
        today.onViewAppear(delegate: TodayDelegate())
        await settle()
    }

    /// Long enough for what was saved to reach the engines.
    func settle() async { try? await Task.sleep(for: .milliseconds(60)) }

    /// Today as it is drawn when the app is opened afresh.
    func openedAfresh() async -> TodayPresenter {
        let fresh = TodayPresenter(interactor: interactor, router: router, defaults: defaults)
        fresh.onViewAppear(delegate: TodayDelegate())
        await settle()
        return fresh
    }

    private static func container(on cloud: CloudConnection) -> DependencyContainer {
        let container = DevPreview(isSignedIn: true).container()
        let logs = LogManager(services: [])
        let users = UserManager(
            queryService: MockUserQueryService(),
            userSyncEngine: cloud.document("users"),
            followingUsersSyncEngine: TestManagers.collectionEngine([], key: "following-users"),
            privateSettingsSyncEngine: cloud.document("private")
        )
        container.register(LogManager.self, service: logs)
        container.register(UserManager.self, service: users)
        container.register(ExerciseUnitPreferenceManager.self, service: ExerciseUnitPreferenceManager(userManager: users))
        container.register(WorkoutSettingsManager.self, service: WorkoutSettingsManager(workoutSettingsSyncEngine: cloud.document("settings_workout")))
        container.register(FoodLogSettingsManager.self, service: FoodLogSettingsManager(foodLogSettingsSyncEngine: cloud.document("settings_food")))
        container.register(AnalyticsSettingsManager.self, service: AnalyticsSettingsManager(settingsSyncEngine: cloud.document("settings_analytics")))
        container.register(ShortcutSettingsManager.self, service: ShortcutSettingsManager(settingsSyncEngine: cloud.document("settings_shortcuts")))
        container.register(ExerciseSettingsManager.self, service: ExerciseSettingsManager(syncEngine: cloud.collection("exercise_settings")))
        registerTraining(in: container, on: cloud, logs: logs)
        registerNutrition(in: container, on: cloud)
        return container
    }

    private static func registerTraining(in container: DependencyContainer, on cloud: CloudConnection, logs: LogManager) {
        container.register(ExerciseModelManager.self, service: ExerciseModelManager(
            userExerciseSyncEngine: cloud.collection("exercise_models"),
            systemExercisePersistence: MockLocalCollectionPersistence(collection: PrebuiltSeedData.exercises)
        ))
        container.register(WorkoutTemplateManager.self, service: WorkoutTemplateManager(
            userWorkoutTemplateSyncEngine: cloud.collection("workout_templates"),
            systemWorkoutTemplatePersistence: MockLocalCollectionPersistence(collection: PrebuiltSeedData.workoutTemplates),
            userDefaults: TestManagers.scratchDefaults()
        ))
        container.register(WorkoutSessionManager.self, service: WorkoutSessionManager(
            likeService: MockWorkoutSessionLikeService(),
            activeWorkoutSessionPersistence: MockLocalDocumentPersistence<WorkoutSessionModel>(),
            userWorkoutSessionSyncEngine: cloud.collection("workout_sessions"),
            followingWorkoutSessionSyncEngine: CollectionGroupSyncEngine<WorkoutSessionModel>(
                remote: MockRemoteCollectionGroupService(collection: []),
                managerKey: TestManagers.key("following-sessions"),
                enableLocalPersistence: false
            )
        ))
        container.register(MesocycleManager.self, service: MesocycleManager(
            mesocycleSyncEngine: cloud.collection("mesocycles"),
            systemMesocyclePersistence: MockLocalCollectionPersistence(collection: PrebuiltSeedData.mesocycles),
            logManager: logs,
            userDefaults: TestManagers.scratchDefaults(),
            edits: .temporary()
        ))
        container.register(MacrocycleManager.self, service: MacrocycleManager(macrocycleSyncEngine: cloud.collection("macrocycles"), logManager: logs))
        container.register(GymProfileManager.self, service: GymProfileManager(gymProfileSyncEngine: cloud.collection("gym_profiles")))
    }

    private static func registerNutrition(in container: DependencyContainer, on cloud: CloudConnection) {
        container.register(NutritionStrategySettingsManager.self, service: NutritionStrategySettingsManager(
            settingsSyncEngine: cloud.document("settings_strategy")
        ))
        container.register(NutritionStrategyManager.self, service: NutritionStrategyManager(
            dayAnnotationSyncEngine: cloud.collection("nutrition_days"),
            loggingBreakSyncEngine: cloud.document("logging_break"),
            checkInRecordSyncEngine: cloud.document("check_in")
        ))
        container.register(NutritionManager.self, service: NutritionManager(dietPlanSyncEngine: cloud.document("diet_plans")))
        container.register(MealLogManager.self, service: MealLogManager(
            draftMealLogPersistence: MockLocalDocumentPersistence<MealLogModel>(),
            mealLogSyncEngine: cloud.collection("meal_logs"),
            healthKitService: nil
        ))
        container.register(FoodManager.self, service: FoodManager(foodSyncEngine: cloud.collection("foods")))
        container.register(BodyMeasurementsManager.self, service: BodyMeasurementsManager(
            bodyMeasurementsSyncEngine: cloud.collection("body_measurements"),
            healthKitService: MockHealthKitWeightService()
        ))
        container.register(StepsManager.self, service: StepsManager(
            stepsSyncEngine: cloud.collection("steps"),
            healthKitService: MockHealthKitStepsService()
        ))
        container.register(GoalManager.self, service: GoalManager(userGoalSyncEngine: cloud.document("goals")))
    }
}

// MARK: - What is logged

extension Phone {
    private var userId: String { interactor.userId ?? "" }

    func eat(_ name: String, kcal: Double, protein: Double) async throws {
        let rest = max(0, kcal - protein * 4)
        let item = MealItemModel(
            itemId: UUID().uuidString, sourceType: .ingredient, sourceId: name, displayName: name, amount: 1, unit: "serving",
            nutrients: NutrientMap([.calories: kcal, .protein: protein, .carbs: rest * 0.6 / 4, .fatTotal: rest * 0.4 / 9])
        )
        try await interactor.addMeal(MealLogModel(authorId: userId, dayKey: Date().dayKey, date: Date(), items: [item]))
    }

    /// As `LogWeightPresenter` saves it.
    func weighIn(_ kilograms: Double) async throws {
        try await interactor.saveBodyMeasurement(bodyMeasurement: BodyMeasurementEntry(authorId: userId, weightKg: kilograms, date: Date()))
        try await interactor.updateWeight(userId: userId, weight: kilograms, weightUnitPreference: .kilograms)
    }

    /// Starts what Today offers and ticks every set, `lifts` by lift. Answers what was trained, or nil on a day
    /// with no workout in it, or with one that is done: last night's counts for the day it ended on.
    func train(minutes: Double = 55, setClock: (Date) -> Void) async throws -> WorkoutSessionModel? {
        guard let item = MesocycleSchedule.todayItem(run: interactor.activeMesocycleRun, sessions: interactor.workoutSessions),
              item.completedSessionId == nil, !item.dayPlan.exercises.isEmpty else { return nil }
        var session = try await interactor.plannedSession(
            for: item.dayPlan, in: interactor.activeMesocycle?.id, microcycleIndex: item.cycleIndex
        )
        if let run = interactor.activeMesocycleRun, let cycle = item.cycleIndex, MesocycleSchedule.isDeload(cycleIndex: cycle, of: run.mesocycle) {
            session.applyDeload { interactor.deloadRounding(for: $0) }
        }
        try interactor.updateActiveSession(session)
        let began = Date()
        let sets = session.exercises.reduce(0) { $0 + $1.sets.count }
        var done = 0.0
        for exercise in session.exercises.indices {
            for index in session.exercises[exercise].sets.indices {
                done += 1
                setClock(began.addingTimeInterval(minutes * 60 * done / Double(max(sets, 1))))
                var set = session.exercises[exercise].sets[index]
                set.reps = set.reps ?? 8
                set.weightKg = set.weightKg ?? 40
                set.rpe = 8
                set.completedAt = Date()
                session.exercises[exercise].sets[index] = set
            }
            try interactor.updateActiveSession(session)
        }
        session.endSession(at: Date())
        #expect(await interactor.finishWorkout(session) == .saved)
        await settle()
        return session
    }
}
