//
//  ProgressMomentScreen.swift
//  Compound
//
//  Progress as it is for one person at one moment, for screenshots and previews: the same screens on
//  logs made up here.
//

import SwiftUI

/// Named by the launch argument that opens it, which `scripts/screenshots.sh` finds here.
enum ProgressMoment: String, CaseIterable {
    case losing = "STARTSCREEN_PROGRESS_LOSING"
    case wrongWay = "STARTSCREEN_PROGRESS_WRONG_WAY"
    case reached = "STARTSCREEN_PROGRESS_REACHED"
    case back = "STARTSCREEN_PROGRESS_BACK"
    case firstDay = "STARTSCREEN_PROGRESS_FIRST_DAY"
    case lifts = "STARTSCREEN_PROGRESS_LIFTS"
    case hidden = "STARTSCREEN_PROGRESS_HIDDEN"
    case paused = "STARTSCREEN_PROGRESS_PAUSED"
    case weight = "STARTSCREEN_PROGRESS_WEIGHT"
    case jump = "STARTSCREEN_PROGRESS_JUMP"
    case bench = "STARTSCREEN_PROGRESS_BENCH"
    case waist = "STARTSCREEN_PROGRESS_WAIST"
    case expenditure = "STARTSCREEN_PROGRESS_EXPENDITURE"
    case learning = "STARTSCREEN_PROGRESS_LEARNING"
    case eaten = "STARTSCREEN_PROGRESS_EATEN"
    case steps = "STARTSCREEN_PROGRESS_STEPS"
    case beside = "STARTSCREEN_PROGRESS_BESIDE"
    case weighIns = "STARTSCREEN_PROGRESS_WEIGH_INS"

    @MainActor fileprivate var metric: ProgressMetric? {
        switch self {
        case .weight, .jump: return .weight
        case .bench: return .lift(ProgressSample.benchId)
        case .waist: return .tape(.waist)
        case .expenditure, .learning: return .expenditure
        case .eaten: return .eaten
        case .steps: return .steps
        default: return nil
        }
    }
}

struct ProgressMomentScreen: View {
    let builder: CoreBuilder
    let router: AnyRouter
    let moment: ProgressMoment

    var body: some View {
        let sample = ProgressSample(base: builder.interactor, moment: moment)
        let coreRouter = CoreRouter(router: router, builder: builder)
        // Its own defaults, so that the range picked in one picture isn't in the next.
        let defaults = UserDefaults(suiteName: "progress-moments") ?? .standard
        if let metric = moment.metric {
            ProgressMetricView(presenter: ProgressMetricPresenter(
                interactor: sample,
                router: coreRouter,
                delegate: ProgressMetricDelegate(metric: metric),
                defaults: defaults
            ))
        } else if moment == .beside {
            ProgressCompareView(presenter: ProgressComparePresenter(
                interactor: sample,
                delegate: ProgressCompareDelegate(first: .weight, second: .eaten),
                defaults: defaults
            ))
        } else if moment == .weighIns {
            ScaleWeightView(presenter: ScaleWeightPresenter(interactor: sample, router: coreRouter), delegate: ScaleWeightDelegate())
        } else {
            AnalyticsView(
                presenter: AnalyticsPresenter(interactor: sample, router: coreRouter, defaults: defaults),
                delegate: AnalyticsDelegate()
            )
        }
    }
}

/// The app's own interactor with somebody else's logs.
@MainActor
struct ProgressSample: AnalyticsInteractor, ProgressMetricInteractor, ProgressCompareInteractor, ScaleWeightInteractor {
    static let benchId = "sample-bench"

    let base: CoreInteractor
    let moment: ProgressMoment

    private let today = Calendar.current.startOfDay(for: Date())
    private let author = "sample"

    init(base: CoreInteractor, moment: ProgressMoment) {
        self.base = base
        self.moment = moment
    }

    private func day(_ daysAgo: Int, hour: Double = 8) -> Date {
        today.addingTimeInterval(Double(-daysAgo) * 86_400 + hour * 3_600)
    }

    /// The same wobble each time, so that two pictures of one screen match.
    private func wobble(_ index: Int) -> Double {
        sin(Double(index) * 2.7) * 0.6 + sin(Double(index) * 1.3) * 0.4
    }

    // MARK: - The logs

    var bodyMeasurements: [BodyMeasurementEntry] {
        guard moment != .firstDay else { return [] }
        let weighIns = moment == .lifts ? [] : stride(from: 88, through: 0, by: -2).compactMap(weighIn)
        let tape = [84, 60, 32, 4].enumerated().map { index, daysAgo in
            BodyMeasurementEntry(
                id: "tape-\(daysAgo)",
                authorId: author,
                bodyFatPercentage: index == 3 ? 19.5 : nil,
                waistCircumference: 86.5 - 0.8 * Double(index),
                date: day(daysAgo, hour: 9)
            )
        }
        return weighIns + tape
    }

    private func weighIn(_ daysAgo: Int) -> BodyMeasurementEntry? {
        if moment == .back, (1...34).contains(daysAgo) { return nil }
        let share = Double(88 - daysAgo) / 88
        let change = moment == .wrongWay ? 2.4 : -3.1
        var weight = 85.5 + change * share + 0.35 * wobble(daysAgo)
        if moment == .jump, daysAgo == 0 { weight += 1.4 }
        // Two figures the wrong way round.
        if moment == .weighIns, daysAgo == 6 { weight = 28.6 }
        return BodyMeasurementEntry(id: "weight-\(daysAgo)", authorId: author, weightKg: weight, date: day(daysAgo))
    }

    var workoutSessions: [WorkoutSessionModel] {
        guard moment != .firstDay else { return [] }
        return stride(from: 87, through: 3, by: -7).enumerated().map { week, daysAgo in
            let exercises = [
                exercise(Self.benchId, "Bench Press", reps: 6, weightKg: 77.5 + 0.6 * Double(week), daysAgo: daysAgo),
                exercise("sample-row", "Barbell Row", reps: 8, weightKg: 62.5 + 0.4 * Double(week), daysAgo: daysAgo),
                exercise("sample-pull-up", "Pull-Up", reps: 6 + week / 4, weightKg: nil, daysAgo: daysAgo)
            ]
            return WorkoutSessionModel(
                id: "session-\(daysAgo)",
                authorId: author,
                name: "Push Day",
                dateCreated: day(daysAgo, hour: 18),
                endedAt: day(daysAgo, hour: 19),
                exercises: week.isMultiple(of: 2) ? exercises : Array(exercises.prefix(2))
            )
        }
    }

    private func exercise(_ id: String, _ name: String, reps: Int, weightKg: Double?, daysAgo: Int) -> WorkoutExerciseModel {
        let done = day(daysAgo, hour: 18)
        let sets = (1...3).map { number in
            WorkoutSetModel(
                id: "\(id)-\(daysAgo)-\(number)",
                authorId: author,
                index: number,
                reps: reps,
                weightKg: weightKg,
                isWarmup: false,
                completedAt: done,
                dateCreated: done
            )
        }
        return WorkoutExerciseModel(
            id: "\(id)-\(daysAgo)",
            authorId: author,
            templateId: id,
            name: name,
            trackingMode: weightKg == nil ? .repsOnly : .weightReps,
            index: 1,
            sets: sets
        )
    }

    var userMeals: [MealLogModel] {
        guard moment != .firstDay else { return [] }
        return (1...180).filter { !$0.isMultiple(of: 9) }.map { daysAgo in
            let kcal = 2_140 + 180 * wobble(daysAgo)
            let item = MealItemModel(
                itemId: "item-\(daysAgo)",
                sourceType: .ingredient,
                sourceId: "sample",
                displayName: "Sample",
                amount: 1,
                unit: "serving",
                resolvedGrams: nil,
                resolvedMilliliters: nil,
                nutrients: [.calories: kcal, .protein: 150 + 12 * wobble(daysAgo + 1), .carbs: 210, .fatTotal: 70]
            )
            return MealLogModel(mealId: "meal-\(daysAgo)", authorId: author, dayKey: day(daysAgo).dayKey, date: day(daysAgo, hour: 13), items: [item])
        }
    }

    var stepsHistory: [StepsModel] {
        guard moment != .firstDay else { return [] }
        return (0...180).map { daysAgo in
            StepsModel(id: "steps-\(daysAgo)", authorId: author, number: Int(7_960 + 2_400 * wobble(daysAgo)), date: day(daysAgo, hour: 20))
        }
    }

    var expenditureHistory: [ExpenditureEstimate] {
        guard moment != .firstDay else { return [] }
        let isLearning = moment == .learning || moment == .lifts
        return stride(from: 88, through: 0, by: -1).map { (daysAgo: Int) -> ExpenditureEstimate in
            let age = Double(daysAgo)
            let kcal: Double = 2_640 - 0.45 * (88 - age) + 12 * sin(age / 9)
            let sdKcal: Double = isLearning ? 260 : 70 + 0.4 * age
            return ExpenditureEstimate(
                day: day(daysAgo, hour: 0),
                kcal: kcal.rounded(),
                source: isLearning ? .prior : .adaptive,
                isProvisional: isLearning,
                trendWeightKg: 82.4,
                weeklyTrendChangeKg: -0.25,
                loggedDays: isLearning ? 12 : 26,
                weighInCount: isLearning ? 8 : 24,
                windowDays: 28,
                stepAdjustmentKcal: 0,
                sdKcal: sdKcal
            )
        }
    }

    /// By the app's own rule, from the logs made up here.
    var foodDays: FoodDays {
        FoodDays(
            meals: userMeals,
            loggingBreak: openLoggingBreak,
            expenditure: EnergyBalanceSummary.expenditureLookup(
                history: expenditureHistory,
                formulaKcal: base.estimateTDEE(user: currentUser),
                calendar: .current
            )
        )
    }

    var currentGoal: WeightGoal? {
        guard moment != .firstDay else { return nil }
        return WeightGoal(
            userId: author,
            objective: .loseWeight,
            startingWeightKg: 88,
            targetWeightKg: moment == .reached ? 83 : 81,
            weeklyChangeKg: 0.3,
            createdAt: day(275)
        )
    }

    var analyticsSettings: AnalyticsSettings {
        var settings = AnalyticsSettings(authorId: author)
        settings.isWeightHidden = moment == .hidden
        return settings
    }

    var openLoggingBreak: LoggingBreak? {
        moment == .paused ? LoggingBreak(authorId: author, startDate: day(9)) : nil
    }

    // MARK: - The app's own

    var userImageUrl: String? { base.userImageUrl }
    var currentUser: UserModel? { base.currentUser }
    var activeSession: WorkoutSessionModel? { base.activeSession }
    var draftMeal: MealLogModel? { base.draftMeal }
    func getPreference(templateId: String) -> ExerciseUnitPreference { base.getPreference(templateId: templateId) }
    func startBlankWorkout() async throws { try await base.startBlankWorkout() }

    // Nothing made up here is saved.
    func endLoggingBreak() async throws { }
    func saveAnalyticsSettings(_ settings: AnalyticsSettings) async throws { }
    func syncStepsFromHealthKit(fromScratch: Bool) async { }
    func saveBodyMeasurement(bodyMeasurement: BodyMeasurementEntry) async throws { }
    func updateWeight(userId: String, weight: Double, weightUnitPreference: WeightUnitPreference) async throws { }
    func syncWeightFromHealthKit() async { }

    func trackEvent(eventName: String, parameters: [String: Any]?, type: LogType) { base.trackEvent(eventName: eventName, parameters: parameters, type: type) }
    func trackEvent(event: AnyLoggableEvent) { base.trackEvent(event: event) }
    func trackEvent(event: LoggableEvent) { base.trackEvent(event: event) }
    func trackScreenEvent(event: LoggableEvent) { base.trackScreenEvent(event: event) }
    func playHaptic(option: HapticOption) { base.playHaptic(option: option) }
    func showAppToast(_ toast: AppToast) { base.showAppToast(toast) }
}

#Preview("On the way") {
    let builder = CoreBuilder(interactor: CoreInteractor(container: DevPreview.shared.container()))
    RouterView { router in ProgressMomentScreen(builder: builder, router: router, moment: .losing) }
}

#Preview("First day") {
    let builder = CoreBuilder(interactor: CoreInteractor(container: DevPreview.shared.container()))
    RouterView { router in ProgressMomentScreen(builder: builder, router: router, moment: .firstDay) }
}

#Preview("Weight") {
    let builder = CoreBuilder(interactor: CoreInteractor(container: DevPreview.shared.container()))
    RouterView { router in ProgressMomentScreen(builder: builder, router: router, moment: .weight) }
}
