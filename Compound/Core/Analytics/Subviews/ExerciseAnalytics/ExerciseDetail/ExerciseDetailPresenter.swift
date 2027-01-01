//
//  ExerciseDetailPresenter.swift
//  Compound
//
//  Created by Cursor on 07/02/2026.
//

import SwiftUI

@Observable
@MainActor
class ExerciseDetailPresenter {

    private let interactor: ExerciseDetailInteractor
    private let router: ExerciseDetailRouter
    private let templateId: String
    let name: String
    private let calendar = Calendar.current

    private(set) var cachedEntries: [ExerciseDetailEntry] = []
    private(set) var cachedTimeSeries: [TimeSeries] = []
    /// Every finished workout with this lift in it, newest first.
    private(set) var workouts: [LiftWorkout] = []
    private(set) var hasLoaded = false

    var workoutSessions: [WorkoutSessionModel] {
        interactor.workoutSessions
    }
    init(interactor: ExerciseDetailInteractor, router: ExerciseDetailRouter, templateId: String, name: String) {
        self.interactor = interactor
        self.router = router
        self.templateId = templateId
        self.name = name
    }

    func loadData() async {
        let completed = workoutSessions
            .filter { $0.endedAt != nil }
            .sorted { ($0.endedAt ?? .distantPast) > ($1.endedAt ?? .distantPast) }
        let oneRMByDay = computeOneRMByDay(from: completed)
        applyCachedData(oneRMByDay: oneRMByDay)
        workouts = completed.compactMap { LiftWorkout(session: $0, templateId: templateId) }
        hasLoaded = true
    }

    private func applyCachedData(oneRMByDay: [Date: Double]) {
        let sortedDays = oneRMByDay.keys.sorted()
        cachedEntries = sortedDays.reversed().map { day in
            ExerciseDetailEntry(
                id: day.timeIntervalSince1970.description,
                date: day,
                oneRMKg: oneRMByDay[day] ?? 0
            )
        }
        // Plotted in the exercise's own unit, like the rows and the axis label. The chart used to
        // plot stored kilograms under a "lbs" axis, so a 100kg bench drew at 100 beside rows
        // reading 220.5.
        let unit = weightUnit
        let seriesData = sortedDays.map { day in
            TimeSeriesDatapoint(
                id: day.timeIntervalSince1970.description,
                date: day,
                value: UnitConversion.convertWeight(oneRMByDay[day] ?? 0, to: unit)
            )
        }
        cachedTimeSeries = [TimeSeries(name: String(localized: "1-RM"), data: seriesData)]
    }

    private func computeOneRMByDay(from completed: [WorkoutSessionModel]) -> [Date: Double] {
        var oneRMByDay: [Date: Double] = [:]
        let startOfDay: (Date) -> Date = { self.calendar.startOfDay(for: $0) }
        for session in completed {
            let sessionDate = session.endedAt ?? session.dateCreated
            let day = startOfDay(sessionDate)
            for exercise in session.exercises where exercise.templateId == templateId {
                // The same sets and estimate as the Progress tab's card (`ExerciseOneRMAggregator`).
                let best1RM = exercise.sets
                    .filter { !$0.isWarmup && $0.completedAt != nil && !$0.isSubSet }
                    .compactMap { ExerciseOneRMAggregator.estimated1RM(of: $0) }
                    .max()
                if let oneRM = best1RM, oneRM > 0 {
                    oneRMByDay[day] = max(oneRMByDay[day] ?? 0, oneRM)
                }
            }
        }
        return oneRMByDay
    }

    // MARK: - The page

    var bests: [LiftBest] { LiftBest.bests(in: workouts) }

    /// The latest estimate for one rep, in the exercise's own unit.
    var latestText: String? {
        cachedEntries.first.map { displayValue(for: $0) }
    }

    var unitText: String { weightUnit.abbreviation }

    var points: [TrendPoint] {
        cachedTimeSeries.first?.data.map { TrendPoint(date: $0.date, value: $0.value) } ?? []
    }

    func weightText(_ kilograms: Double) -> String {
        UnitConversion.formatWeight(kilograms, unit: weightUnit)
    }

    /// "80 × 8", as short as says it.
    func setText(_ set: WorkoutSetModel, of exercise: WorkoutExerciseModel) -> String {
        switch exercise.trackingMode {
        case .weightReps:
            let load = Format.load(set.levelText ?? set.loadKg.map(weightText), bands: set.bands)
            return [load, set.reps?.formatted()].compactMap { $0 }.joined(separator: " × ")
        case .repsOnly:
            return set.reps?.formatted() ?? Format.placeholder
        case .timeOnly, .distanceTime:
            return spokenText(set, of: exercise)
        }
    }

    /// "80 kg × 8 reps", for VoiceOver.
    func spokenText(_ set: WorkoutSetModel, of exercise: WorkoutExerciseModel) -> String {
        let units = exercise.units(interactor.getPreference(templateId: exercise.templateId))
        return SetDetailRow(
            set: set,
            index: 0,
            trackingMode: exercise.trackingMode,
            weightUnit: units.weightUnit,
            distanceUnit: units.distanceUnit
        ).valueText ?? Format.placeholder
    }

    func onWorkoutPressed(_ workout: LiftWorkout) {
        interactor.trackEvent(event: Event.workoutPressed(templateId: templateId))
        router.showWorkoutSessionDetailView(delegate: WorkoutSessionDetailDelegate(workoutSession: workout.session))
    }

    func onDismissPressed() {
        router.dismissScreen()
    }
}

extension ExerciseDetailPresenter: @MainActor MetricDetailPresenter {
    typealias Entry = ExerciseDetailEntry

    var methodInfo: MethodInfo? { .estimatedOneRepMax }

    var entries: [ExerciseDetailEntry] {
        cachedEntries
    }

    var timeSeries: [TimeSeries] {
        cachedTimeSeries
    }

    /// Weight unit is a per-exercise preference — the Analytics card honours it, this screen
    /// hardcoded kilograms.
    private var weightUnit: ExerciseWeightUnit {
        interactor.getPreference(templateId: templateId).weightUnit
    }

    func displayValue(for entry: ExerciseDetailEntry) -> String {
        UnitConversion.formatWeight(entry.oneRMKg, unit: weightUnit)
    }

    var configuration: MetricConfiguration {
        MetricConfiguration(
            title: name,
            analyticsName: "ExerciseDetailView",
            yAxisSuffix: " \(weightUnit.abbreviation)",
            seriesNames: [String(localized: "1-RM")],
            showsAddButton: true,
            sectionHeader: "Daily 1-RM",
            emptyStateMessage: String(localized: "No 1-RM data for \(name)"),
            chartColor: Color.Metric.exercises,
            chartType: .line,
            addActionTitle: String(localized: "Start Workout"),
            addActionSystemImage: "figure.run"
        )
    }

    func onViewAppear() {
        interactor.trackScreenEvent(event: Event.onAppear(templateId: templateId))
    }

    func onViewDisappear() {
        interactor.trackEvent(event: Event.onDisappear(templateId: templateId))
    }

    func onAppear() async {
        await loadData()
    }

    func onAddPressed() {
        // 1-RM is estimated from logged sets, so the way to add one is to train.
        router.showWorkoutsView(delegate: WorkoutsDelegate())
    }
}

extension ExerciseDetailPresenter {
    enum Event: LoggableEvent {
        case onAppear(templateId: String)
        case onDisappear(templateId: String)
        case workoutPressed(templateId: String)

        var eventName: String {
            switch self {
            case .onAppear: return "ExerciseDetailView_Appear"
            case .onDisappear: return "ExerciseDetailView_Disappear"
            case .workoutPressed: return "ExerciseDetailView_Workout_Pressed"
            }
        }

        var parameters: [String: Any]? {
            switch self {
            case .onAppear(let templateId), .onDisappear(let templateId), .workoutPressed(let templateId):
                return ["exercise_template_id": templateId]
            }
        }

        var type: LogType { .analytic }
    }
}
