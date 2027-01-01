//
//  ProgressLibraryPresenter.swift
//  Compound
//

import SwiftUI

@MainActor
protocol ProgressLibraryInteractor: GlobalInteractor, ProgressReading {
    var allExercises: [ExerciseModel] { get }
    var currentDietPlan: DietPlan? { get }
    var draftMeal: MealLogModel? { get }
}

extension CoreInteractor: ProgressLibraryInteractor { }

@MainActor
protocol ProgressLibraryRouter: GlobalRouter {
    func showProgressMetricView(delegate: ProgressMetricDelegate)
    func showGoalProgressView(delegate: GoalProgressDelegate, themeColor: Color?)
    func showEnergyBalanceView(delegate: EnergyBalanceDelegate)
    func showWorkoutView(delegate: WorkoutDelegate, themeColor: Color?)
    func showHabitsView(delegate: HabitsDelegate)
    func showNutritionAnalyticsView(delegate: NutritionAnalyticsDelegate)
    func showBodyMetricsView(delegate: BodyMetricsDelegate)
    func showMuscleGroupsView(delegate: MuscleGroupsDelegate)
    func showExerciseAnalyticsView(delegate: ExerciseAnalyticsDelegate)
    func showProgressPhotosView()
    func showYourWeeksView()
    func showThisWeekView()
    func showCustomiseAnalyticsView(delegate: CustomiseAnalyticsDelegate)
    func showLogWeightView()
    func showWorkoutsView(delegate: WorkoutsDelegate)
    func showAddMealView(delegate: AddMealDelegate)
}

extension CoreRouter: ProgressLibraryRouter { }

/// Everything You Track: what stands out, then every figure in its group, the biggest change first.
@Observable
@MainActor
final class ProgressLibraryPresenter {
    private let interactor: ProgressLibraryInteractor
    private let router: ProgressLibraryRouter
    private let defaults: UserDefaults

    var search = ""
    /// The groups whose every row was asked for.
    private(set) var opened: Set<ProgressLibrary.Group> = []

    var range: ProgressRange {
        didSet {
            // Not when it only follows what another screen picked.
            guard range != .stored(in: defaults) else { return }
            range.store(in: defaults)
            interactor.trackEvent(event: Event.rangePicked(range))
        }
    }

    /// How many lifts, and how many measurements, show before the rest are asked for.
    static let rowsShown = 4

    init(interactor: ProgressLibraryInteractor, router: ProgressLibraryRouter, defaults: UserDefaults = .standard) {
        self.interactor = interactor
        self.router = router
        self.defaults = defaults
        range = .stored(in: defaults)
    }

    // MARK: - What it shows

    var figures: ProgressFigures { interactor.progressFigures }

    @ObservationIgnored private let remembered = Remembered<ProgressLibrary>()

    /// Read from every log there is, so kept until one changes: typing in the search only looks through it.
    var library: ProgressLibrary {
        remembered.value(on: Date(), for: range) {
            let now = Date()
            let calendar = Calendar.current
            let settings = interactor.analyticsSettings
            let plan = interactor.currentDietPlan
            let reader = interactor.progressReader(range: range, now: now, calendar: calendar)
            let tab = ProgressTab(reader: reader, goal: nil) { settings.hides($0) }
            return ProgressLibrary(reader: reader, tab: tab, inputs: .init(
                figures: figures,
                onTab: Set([.weight] + (tab.big + tab.small).map(\.metric)),
                isWeightHidden: settings.isWeightHidden,
                habits: HabitLog(
                    sessions: interactor.workoutSessions,
                    measurements: interactor.bodyMeasurements,
                    food: interactor.foodDays,
                    // Only how often is read from it, and never against a goal.
                    workoutGoal: 0,
                    now: now,
                    calendar: calendar
                ),
                hiddenHabits: Set(Habit.allCases.filter(settings.isHidden)),
                muscles: MuscleLoad.all(
                    sessions: interactor.workoutSessions, exercises: interactor.allExercises, calendar: calendar, endDate: now, weeks: 1
                ),
                proteinTarget: { plan?.target(on: $0, calendar: calendar)?.proteinGrams }
            ))
        }
    }

    /// A hidden weight's figure stays off this screen too.
    func isHidden(_ row: ProgressRow) -> Bool {
        row.subject == .metric(.weight) && interactor.analyticsSettings.isWeightHidden
    }

    func rows(_ section: ProgressLibrary.Section) -> [ProgressRow] {
        opened.contains(section.group) ? section.rows : first(section)
    }

    /// How many rows the button under them opens or puts away.
    func more(_ section: ProgressLibrary.Section) -> Int { section.rows.count - first(section).count }

    /// The first few lifts. Of the body, those on the tab and all that changed too, so that only measurements that
    /// held are put away.
    private func first(_ section: ProgressLibrary.Section) -> [ProgressRow] {
        switch section.group {
        case .training: return Array(section.rows.prefix(Self.rowsShown))
        case .body: return section.rows.enumerated().filter { $0.offset < Self.rowsShown || $0.element.isOnTab || $0.element.hasMoved }.map(\.element)
        case .food, .habits: return section.rows
        }
    }

    // MARK: - Search

    struct Found: Identifiable {
        let group: ProgressLibrary.Group
        let rows: [ProgressRow]
        let overviews: [ProgressOverview]
        var id: ProgressLibrary.Group { group }
    }

    private var words: String { search.trimmingCharacters(in: .whitespaces) }

    var isSearching: Bool { !words.isEmpty }

    var found: [Found] {
        let sections = library.sections
        // Searched together, so that a typo in one group stays out when another has a match as typed.
        let names = sections.flatMap { section in
            (section.rows + section.stale).map(\.name) + ([section.group.main] + section.group.others).map(\.title)
        }
        let matches = Set(FuzzySearch.narrow(names, to: words, order: .asListed) { [[$0]] })
        return sections.compactMap { section in
            let rows = (section.rows + section.stale).filter { matches.contains($0.name) }
            let overviews = ([section.group.main] + section.group.others).filter { matches.contains($0.title) }
            return rows.isEmpty && overviews.isEmpty ? nil : Found(group: section.group, rows: rows, overviews: overviews)
        }
    }

    // MARK: - Actions

    func onViewAppear() {
        range = .stored(in: defaults)
        interactor.trackScreenEvent(event: Event.onAppear)
    }

    func onRowPressed(_ row: ProgressRow) {
        switch row.subject {
        case .metric(let metric): open(metric)
        case .habit(.trained): onOverviewPressed(.workouts)
        case .habit: onOverviewPressed(.habits)
        }
    }

    func onFindingPressed(_ finding: ProgressFinding) {
        interactor.trackEvent(event: Event.findingPressed(finding))
        switch finding {
        case .moved(let series), .best(let series, _): open(series.metric)
        case .shortMuscles: onOverviewPressed(.muscles)
        case .protein: open(.protein)
        }
    }

    private func open(_ metric: ProgressMetric) {
        router.showProgressMetricView(delegate: ProgressMetricDelegate(metric: metric))
    }

    func onMorePressed(_ group: ProgressLibrary.Group) {
        opened.formSymmetricDifference([group])
    }

    func onOverviewPressed(_ overview: ProgressOverview) {
        switch overview {
        case .thisWeek: router.showThisWeekView()
        case .weeks: router.showYourWeeksView()
        case .goal: router.showGoalProgressView(delegate: GoalProgressDelegate(), themeColor: Color.Metric.goalProgress)
        case .energy: router.showEnergyBalanceView(delegate: EnergyBalanceDelegate())
        default: openOther(overview)
        }
    }

    private func openOther(_ overview: ProgressOverview) {
        switch overview {
        case .workouts: router.showWorkoutView(delegate: WorkoutDelegate(), themeColor: Color.Metric.workouts)
        case .muscles: router.showMuscleGroupsView(delegate: MuscleGroupsDelegate())
        case .exercises: router.showExerciseAnalyticsView(delegate: ExerciseAnalyticsDelegate())
        case .nutrition: router.showNutritionAnalyticsView(delegate: NutritionAnalyticsDelegate())
        case .body: router.showBodyMetricsView(delegate: BodyMetricsDelegate(isPushed: true))
        case .photos: router.showProgressPhotosView()
        case .habits: router.showHabitsView(delegate: HabitsDelegate())
        case .thisWeek, .weeks, .goal, .energy: break
        }
    }

    func onStarterPressed(_ starter: ProgressTab.Starter) {
        switch starter {
        case .weighIn: router.showLogWeightView()
        case .train: router.showWorkoutsView(delegate: WorkoutsDelegate())
        case .food: onLogFoodPressed()
        case .measure, .photo, .health: break
        }
    }

    /// The meal being put together, or a new one.
    private func onLogFoodPressed() {
        guard let userId = interactor.currentUser?.userId else { return }
        let now = Date()
        let meal = interactor.draftMeal ?? MealLogModel(authorId: userId, dayKey: now.dayKey, date: now, items: [])
        router.showAddMealView(delegate: AddMealDelegate(mealLog: meal))
    }

    func onCustomizePressed() {
        router.showCustomiseAnalyticsView(delegate: CustomiseAnalyticsDelegate())
    }

    enum Event: LoggableEvent {
        case onAppear
        case rangePicked(ProgressRange)
        case findingPressed(ProgressFinding)

        var eventName: String {
            switch self {
            case .onAppear: return "ProgressLibraryView_Appear"
            case .rangePicked: return "ProgressLibraryView_Range_Picked"
            case .findingPressed: return "ProgressLibraryView_Finding_Pressed"
            }
        }

        var parameters: [String: Any]? {
            switch self {
            case .onAppear: return nil
            case .rangePicked(let range): return ["range": range.rawValue]
            case .findingPressed(let finding): return ["finding": finding.eventName]
            }
        }

        var type: LogType { .analytic }
    }
}

private extension ProgressFinding {
    /// What events call it. An exercise's own name stays out of them.
    var eventName: String {
        switch self {
        case .moved(let series): return "moved_\(series.metric.eventName)"
        case .best: return "best"
        case .shortMuscles: return "muscles"
        case .protein: return "protein"
        }
    }
}
