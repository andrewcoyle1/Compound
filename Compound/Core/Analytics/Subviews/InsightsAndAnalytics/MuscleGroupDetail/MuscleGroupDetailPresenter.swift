//
//  MuscleGroupDetailPresenter.swift
//  Compound
//
//  Created by Cursor on 07/02/2026.
//

import SwiftUI

@Observable
@MainActor
class MuscleGroupDetailPresenter {

    private let interactor: MuscleGroupDetailInteractor
    private let router: MuscleGroupDetailRouter
    private let muscle: Muscles
    private let calendar = Calendar.current

    /// The chart's header shows the series' name as it is, so it is translated here.
    private static let seriesName = String(localized: "Sets")

    private(set) var cachedEntries: [MuscleGroupDetailEntry] = []
    private(set) var cachedTimeSeries: [TimeSeries] = []
    /// The suggestion for the next block's sets (`VolumeRecommendation`), worked out on load.
    private(set) var recommendation: VolumeRecommendation.Result?

    var allExercises: [ExerciseModel] {
        interactor.allExercises
    }

    var workoutSessions: [WorkoutSessionModel] {
        interactor.workoutSessions
    }

    init(interactor: MuscleGroupDetailInteractor, router: MuscleGroupDetailRouter, muscle: Muscles) {
        self.interactor = interactor
        self.router = router
        self.muscle = muscle
    }

    func loadData() async {
        let completed = workoutSessions
            .filter { $0.endedAt != nil }
            .sorted { ($0.endedAt ?? .distantPast) > ($1.endedAt ?? .distantPast) }
        let templateIds = Set(completed.flatMap { $0.exercises.map(\.templateId) })
        let templates: [String: ExerciseModel]
        if templateIds.isEmpty {
            templates = [:]
        } else {
            templates = Dictionary(uniqueKeysWithValues: allExercises.map { ($0.id, $0) })
        }
        let setsByDay = computeSetsByDay(completed: completed, templates: templates)
        let sortedDays = setsByDay.keys.sorted()
        cachedEntries = sortedDays.reversed().map { day in
            MuscleGroupDetailEntry(
                id: day.timeIntervalSince1970.description,
                date: day,
                sets: setsByDay[day] ?? 0
            )
        }
        recommendation = VolumeRecommendation.recommend(VolumeRecommendation.inputs(
            muscle: muscle,
            sessions: completed,
            templates: templates,
            age: userAge,
            calendar: calendar
        ))
        cachedTimeSeries = [
            TimeSeries(
                name: Self.seriesName,
                data: sortedDays.map { day in
                    TimeSeriesDatapoint(
                        id: day.timeIntervalSince1970.description,
                        date: day,
                        value: setsByDay[day] ?? 0
                    )
                }
            )
        ]
    }

    private func computeSetsByDay(
        completed: [WorkoutSessionModel],
        templates: [String: ExerciseModel]
    ) -> [Date: Double] {
        var setsByDay: [Date: Double] = [:]
        let startOfDay: (Date) -> Date = { self.calendar.startOfDay(for: $0) }
        for session in completed {
            let sessionDate = session.endedAt ?? session.dateCreated
            let day = startOfDay(sessionDate)
            for exercise in session.exercises {
                guard let template = templates[exercise.templateId],
                      let sets = MuscleVolume.weightedSets(exercise, template: template)[muscle] else { continue }
                setsByDay[day, default: 0] += sets
            }
        }
        return setsByDay
    }

    private var userAge: Int? {
        guard let dateOfBirth = interactor.currentUser?.submittedDateOfBirth else { return nil }
        return calendar.dateComponents([.year], from: dateOfBirth, to: Date()).year
    }

    func onDismissPressed() {
        router.dismissScreen()
    }
}

extension MuscleGroupDetailPresenter: @MainActor MetricDetailPresenter {
    typealias Entry = MuscleGroupDetailEntry

    var entries: [MuscleGroupDetailEntry] {
        cachedEntries
    }

    var timeSeries: [TimeSeries] {
        cachedTimeSeries
    }

    var configuration: MetricConfiguration {
        MetricConfiguration(
            title: muscle.name,
            analyticsName: "MuscleGroupDetailView",
            yAxisSuffix: " " + String(localized: "sets"),
            seriesNames: [Self.seriesName],
            showsAddButton: true,
            sectionHeader: "Daily Sets",
            emptyStateMessage: String(localized: "No sets for \(muscle.name) in recent workouts"),
            chartColor: Color.Metric.muscleGroups,
            chartType: .bar,
            addActionTitle: String(localized: "Start Workout"),
            addActionSystemImage: "figure.run",
            keepsHalves: true,
            singularUnit: String(localized: "set")
        )
    }

    func onViewAppear() {
        interactor.trackScreenEvent(event: Event.onAppear(muscle: muscle))
    }

    func onViewDisappear() {
        interactor.trackEvent(event: Event.onDisappear(muscle: muscle))
    }

    func onAppear() async {
        await loadData()
    }

    var methodInfo: MethodInfo? { .weeklyHardSets }

    var summarySection: AnyView? {
        recommendation.map { AnyView(VolumeRecommendationSection(result: $0)) }
    }

    func onAddPressed() {
        // Sets do come from workouts — so this starts one rather than doing nothing.
        router.showWorkoutsView(delegate: WorkoutsDelegate())
    }
}

extension MuscleGroupDetailPresenter {
    enum Event: LoggableEvent {
        case onAppear(muscle: Muscles)
        case onDisappear(muscle: Muscles)

        var eventName: String {
            switch self {
            case .onAppear: return "MuscleGroupDetailView_Appear"
            case .onDisappear: return "MuscleGroupDetailView_Disappear"
            }
        }

        var parameters: [String: Any]? {
            switch self {
            case .onAppear(let muscle), .onDisappear(let muscle):
                return ["muscle": muscle.rawValue]
            }
        }

        var type: LogType { .analytic }
    }
}

// MARK: - Coach

extension MuscleGroupDetailPresenter {
    func onAskCoachPressed() {
        router.showCoach(context: CoachContext(kind: .muscleGroup, id: muscle.rawValue, title: muscle.name))
    }
}
