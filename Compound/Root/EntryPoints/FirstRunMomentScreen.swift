//
//  FirstRunMomentScreen.swift
//  Compound
//
//  The first days at one moment, for screenshots and previews: the same screens for somebody who has just
//  started. Nothing is saved.
//

import SwiftUI

/// Named by the launch argument that opens it, which `scripts/screenshots.sh` finds here.
enum FirstRunMoment: String, CaseIterable {
    case permission = "STARTSCREEN_FIRST_PERMISSION"
    case welcome = "STARTSCREEN_FIRST_WELCOME"
    case empty = "STARTSCREEN_FIRST_TODAY"
    case half = "STARTSCREEN_FIRST_HALF"
    case loaded = "STARTSCREEN_FIRST_LOADED"
    case about = "STARTSCREEN_FIRST_ABOUT"
    case aboutHeight = "STARTSCREEN_FIRST_ABOUT_HEIGHT"
    case notice = "STARTSCREEN_FIRST_NOTICE"
    case number = "STARTSCREEN_FIRST_NUMBER"
    case gym = "STARTSCREEN_FIRST_GYM"
    case signIn = "STARTSCREEN_FIRST_SIGN_IN"
    case keep = "STARTSCREEN_FIRST_KEEP"
    case trainingOnly = "STARTSCREEN_FIRST_TRAINING_ONLY"
    // The morning after a day of food that looks short
    case shortDay = "STARTSCREEN_SHORT_DAY"
    case shortDaySheet = "STARTSCREEN_SHORT_DAY_MISSING"
    case shortDayAdded = "STARTSCREEN_SHORT_DAY_ADDED"
}

struct FirstRunMomentScreen: View {
    let builder: CoreBuilder
    let router: AnyRouter
    let moment: FirstRunMoment

    var body: some View {
        let sample = FirstRunSample(base: builder.interactor, moment: moment)
        let coreRouter = CoreRouter(router: router, builder: builder)
        switch moment {
        case .permission:
            DataPermissionView(presenter: DataPermissionPresenter(interactor: sample, router: coreRouter))
        case .welcome:
            WelcomeView(presenter: WelcomePresenter(interactor: sample, router: coreRouter), delegate: WelcomeDelegate())
        case .empty, .half, .loaded, .trainingOnly:
            TodayView(
                presenter: TodayPresenter(interactor: sample, router: coreRouter, defaults: sample.defaults),
                delegate: TodayDelegate(opensOn: { $0 == .setUp }),
                workoutStage: { builder.todaysWorkoutStage(router: router, delegate: $0) },
                weekCard: { _ in EmptyView() }
            )
        case .shortDay, .shortDaySheet, .shortDayAdded:
            shortDay(sample, router: coreRouter)
        case .about, .aboutHeight, .number:
            AboutYouView(presenter: aboutYou(sample, router: coreRouter))
        case .notice:
            HealthNoticeView(presenter: HealthNoticePresenter(interactor: sample, router: coreRouter))
        case .gym:
            GymPickView(presenter: GymPickPresenter(interactor: sample, router: coreRouter))
        case .signIn:
            builder.authView(router: router, delegate: AuthDelegate(isWelcome: true))
        case .keep:
            builder.authView(router: router)
        }
    }

    private func shortDay(_ sample: FirstRunSample, router coreRouter: CoreRouter) -> some View {
        let presenter = TodayPresenter(interactor: sample, router: coreRouter, defaults: sample.defaults)
        return TodayView(
            presenter: presenter,
            delegate: TodayDelegate(opensOn: { $0 == .weighIn }),
            workoutStage: { builder.todaysWorkoutStage(router: router, delegate: $0) },
            weekCard: { _ in EmptyView() }
        )
        .task {
            // After the cover this stands in has arrived.
            try? await Task.sleep(for: .milliseconds(700))
            guard let reading = presenter.shortDay else { return }
            if moment == .shortDaySheet { presenter.onShortDayMissedPressed(reading) }
            if moment == .shortDayAdded { await presenter.onAddUsualMealPressed(reading) }
        }
    }

    private func aboutYou(_ sample: FirstRunSample, router: CoreRouter) -> AboutYouPresenter {
        let presenter = AboutYouPresenter(
            interactor: sample,
            router: router,
            notice: HealthNoticePresenter(interactor: sample, router: router)
        )
        if moment == .aboutHeight { presenter.onQuestionPressed(.height) }
        if moment == .number {
            presenter.onQuestionPressed(.day)
            Task { await presenter.onNextPressed() }
        }
        return presenter
    }
}

/// The app's own interactor for somebody with nothing in it yet.
@MainActor
struct FirstRunSample {
    let base: CoreInteractor
    let moment: FirstRunMoment

    private let author = "sample"

    /// Its own, so the screens open the same each time.
    var defaults: UserDefaults {
        let name = "first-run-sample"
        let defaults = UserDefaults(suiteName: name) ?? .standard
        defaults.removePersistentDomain(forName: name)
        if moment == .loaded { defaults.set(true, forKey: SetUpProgress.foodKey(author)) }
        return defaults
    }

    private var isShortDay: Bool { moment == .shortDay || moment == .shortDaySheet || moment == .shortDayAdded }
    private var isSetUp: Bool { moment == .half || moment == .loaded || moment == .number || isShortDay }

    var userId: String? { author }

    var currentUser: UserModel? {
        guard isSetUp else { return UserModel(userId: author, isAnonymous: true) }
        return UserModel(
            userId: author,
            isAnonymous: true,
            submittedDateOfBirth: Calendar.current.date(byAdding: .year, value: -34, to: Date()),
            submittedGender: .male,
            submittedHeightCentimeters: 180,
            submittedWeightKilograms: 80,
            submittedDailyActivityLevel: .moderate,
            submittedFavouriteGymProfileId: "gym",
            acceptedHealthDisclaimerVersion: UserModel.currentHealthDisclaimerVersion
        )
    }

    var currentGoal: WeightGoal? {
        guard moment == .loaded || moment == .half else { return nil }
        return WeightGoal(userId: author, objective: .loseWeight, startingWeightKg: 80, targetWeightKg: 76, weeklyChangeKg: 0.4)
    }

    var activeMesocycle: Mesocycle? { moment == .loaded ? base.activeMesocycle : nil }
    var activeMesocycleRun: MesocycleSchedule.Run? { moment == .loaded ? base.activeMesocycleRun : nil }
    var currentDietPlan: DietPlan? {
        guard moment == .loaded else { return nil }
        let target = DailyMacroTarget(calories: 2_350, proteinGrams: 160, carbGrams: 250, fatGrams: 78)
        return DietPlan(
            planId: author, userId: author, createdAt: Date(), tdeeEstimate: 2_750, preferredDiet: PreferredDiet.balanced.rawValue,
            calorieFloor: CalorieFloor.standard.rawValue, trainingType: "", calorieDistribution: CalorieDistribution.even.rawValue,
            proteinIntake: ProteinIntake.moderate.rawValue, days: Array(repeating: target, count: 7)
        )
    }
}

extension FirstRunSample: TodayInteractor, WelcomeInteractor, AboutYouInteractor, HealthNoticeInteractor, GymPickInteractor, DataPermissionInteractor {

    // MARK: - The screens before Today

    var auth: UserAuthInfo? { nil }
    func agreeToKeepData(sharesStatistics: Bool) { }
    var isPremium: Bool { true }
    var isOffline: Bool { false }
    var currentWeightKilograms: Double? { currentUser?.submittedWeightKilograms }
    func setFirstLog(_ log: FirstLog) { }
    func takeFirstLog() -> FirstLog? { nil }
    func saveOnboardingComplete() async throws { }
    var isTrainingOnly: Bool { moment == .trainingOnly }
    func setTrainingOnly(_ isOn: Bool) async { }
    func saveUserCompleteAccountSetup(input: [String: any DMCodableSendable]) async throws { }
    func readSexFromAppleHealth() async -> Gender? { nil }
    func readDateOfBirthFromAppleHealth() async -> Date? { nil }
    func readHeightCentimetersFromAppleHealth() async -> Double? { nil }
    func readWeightKilogramsFromAppleHealth() async -> Double? { nil }
    func updateHealthConsents(disclaimerVersion: String, acceptedAt: Date) async throws { }
    func saveGymProfile(profile: GymProfileModel, image: PlatformImage?) async throws { }
    func updateFavouriteGymProfileId(profileId: String?) async throws { }

    // MARK: - An empty day

    var userImageUrl: String? { nil }
    var endedBlock: EndedBlock? { nil }
    var workoutSessions: [WorkoutSessionModel] { [] }
    var activeSession: WorkoutSessionModel? { nil }
    var draftMeal: MealLogModel? { nil }
    var bodyMeasurements: [BodyMeasurementEntry] {
        guard isShortDay else { return [] }
        return [BodyMeasurementEntry(authorId: author, weightKg: 82.6, date: Date().addingTimeInterval(-2 * 86_400))]
    }
    var checkInState: CheckInState { .notDue }
    var nutritionStrategySettings: NutritionStrategySettings { NutritionStrategySettings(authorId: "me") }
    var openLoggingBreak: LoggingBreak? { nil }
    var userMeals: [MealLogModel] { isShortDay ? shortDayMeals : [] }
    var stepsHistory: [StepsModel] { [] }
    var analyticsSettings: AnalyticsSettings { base.analyticsSettings }
    var stravaIsConnected: Bool { false }
    var followingWorkoutSessions: [WorkoutSessionModel] { [] }
    var followingUsers: [UserModel] { [] }
    var privateUserSettings: PrivateUserSettings { PrivateUserSettings() }
    var weeklyStreak: WeeklyStreak { base.weeklyStreak }

    // MARK: - A day of food that looks short

    var nutritionStrategySettings: NutritionStrategySettings { NutritionStrategySettings(authorId: author) }
    var foodDays: FoodDays { FoodDays(meals: userMeals) { _ in 2_600 } }
    func saveNutritionDayAnnotations(_ annotations: [NutritionDayAnnotation]) async throws { }
    func saveMeal(_ meal: MealLogModel) async throws { }
    func deleteMealAndSync(id: String, dayKey: String, authorId: String) async throws { }

    /// Three weeks of whole days, and a yesterday without its dinner.
    private var shortDayMeals: [MealLogModel] {
        let calendar = Calendar.current
        return (1...21).flatMap { back -> [MealLogModel] in
            guard let day = calendar.date(byAdding: .day, value: -back, to: calendar.startOfDay(for: Date())) else { return [] }
            let meals: [(hour: Int, foods: [(String, Double)])] = [
                (8, [("Oatmeal", 480), ("Banana", 105)]), (13, [("Turkey Sandwich", 615), ("Greek Yogurt", 500)]),
                (19, [("Chicken Breast", 330), ("White Rice", 380), ("Broccoli", 70)])
            ]
            return meals.filter { back > 1 || $0.hour < 17 }.map { meal in
                MealLogModel(
                    mealId: "\(back)-\(meal.hour)", authorId: author, dayKey: day.dayKey,
                    date: calendar.date(bySettingHour: meal.hour, minute: 0, second: 0, of: day) ?? day,
                    items: meal.foods.map { name, kcal in
                        MealItemModel(
                            itemId: name, sourceType: .ingredient, sourceId: name, displayName: name, amount: 1, unit: "serving",
                            nutrients: [.calories: kcal]
                        )
                    }
                )
            }
        }
    }

    func startBlankWorkout() async throws { }
    func deleteActiveSession() throws { }
    func deleteDraftMeal() throws { }
    func getDailyTotals(dayKey: String) throws -> DailyMacroTarget {
        DailyMacroTarget(calories: 0, proteinGrams: 0, carbGrams: 0, fatGrams: 0)
    }
    func markCheckInSkipped(weekStart: Date) async throws { }
    func endLoggingBreak() async throws { }
    func moveTrainingToTomorrow() async { }
    func weekNote(now: Date) -> WeekNote? { nil }
    func markWeekNoteTold(_ note: WeekNote) { }
    func syncStepsFromHealthKit(fromScratch: Bool) async { }
    func canRequestHealthDataAuthorisation() -> Bool { false }
    func requestHealthKitAuthorisation(for scope: HealthDataScope) async throws { }
    func saveAnalyticsSettings(_ settings: AnalyticsSettings) async throws { }
    func canRequestNotificationAuthorisation() async -> Bool { false }
    func requestPushAuthorisation() async throws -> Bool { false }
    func setMealReminders(isEnabled: Bool) async throws { }
    func setStreakReminder(isEnabled: Bool) async throws { }

    // MARK: - Shared by every screen

    func trackEvent(eventName: String, parameters: [String: Any]?, type: LogType) { }
    func trackEvent(event: AnyLoggableEvent) { }
    func trackEvent(event: LoggableEvent) { }
    func trackScreenEvent(event: LoggableEvent) { }
    func playHaptic(option: HapticOption) { }
    func showAppToast(_ toast: AppToast) { }
}

#Preview("Half set up") {
    let builder = CoreBuilder(interactor: CoreInteractor(container: DevPreview.shared.container()))
    RouterView { router in FirstRunMomentScreen(builder: builder, router: router, moment: .half) }
}

#Preview("Bar loaded") {
    let builder = CoreBuilder(interactor: CoreInteractor(container: DevPreview.shared.container()))
    RouterView { router in FirstRunMomentScreen(builder: builder, router: router, moment: .loaded) }
}
