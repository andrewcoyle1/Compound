//
//  ExerciseModelDetailPresenter.swift
//  Compound
//
//  Created by Andrew Coyle on 21/10/2025.
//

import SwiftUI

@Observable
@MainActor
class ExerciseModelDetailPresenter {
    private let interactor: ExerciseModelDetailInteractor
    private let router: ExerciseModelDetailRouter

    /// The last four times, until more are asked for.
    var showsAllTimes = false
    private(set) var unitPreference: ExerciseUnitPreference?

    init(
        interactor: ExerciseModelDetailInteractor,
        router: ExerciseModelDetailRouter
    ) {
        self.interactor = interactor
        self.router = router
    }

    var currentUser: UserModel? {
        interactor.currentUser
    }
    
    private(set) var stats = ExerciseModelDetailStats()
    /// What to lift next, and the workout it comes up in.
    private(set) var next: NextTarget?
    private(set) var nextWorkout: WorkoutTemplateDetailDelegate?
    /// The built-in exercise its blanks could be filled in from.
    private(set) var fillSource: ExerciseModel?

    /// Read again each time it appears: a workout may have been logged since.
    func onViewAppear(delegate: ExerciseModelDetailDelegate) {
        interactor.trackScreenEvent(event: Event.onAppear(delegate: delegate))
        unitPreference = interactor.getPreference(templateId: delegate.exerciseModel.id)
        stats = ExerciseModelDetailStats.make(
            from: interactor.workoutSessions,
            templateId: delegate.exerciseModel.id
        )
    }

    func onViewDisappear(delegate: ExerciseModelDetailDelegate) {
        interactor.trackEvent(event: Event.onDisappear(delegate: delegate))
    }

    /// The unit the charts and figures are in.
    var weightUnit: ExerciseWeightUnit { unitPreference?.weightUnit ?? .kilograms }

    /// Sessions whose estimated 1-RM beat every session before it, newest first.
    var oneRMRecords: [ExerciseModelDetailStats.Performance] {
        var best: Double = 0
        var records: [ExerciseModelDetailStats.Performance] = []
        for performance in stats.performances.sorted(by: { $0.date < $1.date }) where performance.bestOneRMKg > best {
            best = performance.bestOneRMKg
            records.append(performance)
        }
        return records.reversed()
    }

    fileprivate func setNext(_ target: NextTarget?, workout: WorkoutTemplateDetailDelegate?) {
        next = target
        nextWorkout = workout
    }

    func formattedWeight(_ kilos: Double) -> String {
        Format.weight(kg: kilos, unit: weightUnit)
    }

    /// The variations list printed equipment ids; a user's own machine has only a UUID for one.
    func equipmentName(for ref: EquipmentRef) -> String {
        interactor.allEquipmentTypes.name(for: ref)
    }
        
    private(set) var isDeleting: Bool = false

    /// Only the author's own exercises can go; the seeded library is shared by everyone.
    func canDelete(exercise: ExerciseModel) -> Bool {
        !exercise.isSystemExercise && exercise.authorId == currentUser?.userId
    }

    func showDeleteConfirmation(exercise: ExerciseModel) {
        router.showAlert(title: String(localized: "Delete Exercise"), subtitle: String(localized: "Are you sure you want to delete '\(exercise.name)'? This action cannot be undone."), buttons: {
            AnyView(
                HStack {
                    Button("Delete", role: .destructive) {
                        Task {
                            await self.deleteExercise(exercise, onDismiss: { self.router.dismissScreen() })
                        }
                    }
                    Button("Cancel", role: .cancel) {}
                }
            )
        })
    }

    /// `onDismiss` is the router's dismiss in the app; a parameter so a test can see it happen.
    func deleteExercise(_ exercise: ExerciseModel, onDismiss: @escaping () -> Void) async {
        isDeleting = true
        interactor.trackEvent(event: Event.deleteExerciseStart)
        do {
            try await interactor.deleteExerciseModel(exerciseId: exercise.id)
            interactor.trackEvent(event: Event.deleteExerciseSuccess)
            onDismiss()
        } catch {
            interactor.trackEvent(event: Event.deleteExerciseFail(error: error))
            isDeleting = false
            router.showSimpleAlert(title: String(localized: "Failed to delete exercise"), subtitle: String(localized: "Please try again later"))
        }
    }

    enum Event: LoggableEvent {
        case onAppear(delegate: ExerciseModelDetailDelegate)
        case onDisappear(delegate: ExerciseModelDetailDelegate)
        case nextWorkoutPressed
        case loadNextFail(error: Error)
        case setMusclesSuccess
        case setMusclesFail(error: Error)
        case fillSuccess
        case fillFail(error: Error)
        case deleteExerciseStart
        case deleteExerciseSuccess
        case deleteExerciseFail(error: Error)

        var eventName: String {
            switch self {
            case .onAppear:              return "ExerciseModelDetailView_Appear"
            case .onDisappear:           return "ExerciseModelDetailView_Disappear"
            case .nextWorkoutPressed:    return "ExerciseModelDetailView_NextWorkout_Pressed"
            case .loadNextFail:          return "ExerciseModelDetailView_LoadNext_Fail"
            case .setMusclesSuccess:     return "ExerciseModelDetailView_SetMuscles_Success"
            case .setMusclesFail:        return "ExerciseModelDetailView_SetMuscles_Fail"
            case .fillSuccess:           return "ExerciseModelDetailView_Fill_Success"
            case .fillFail:              return "ExerciseModelDetailView_Fill_Fail"
            case .deleteExerciseStart:   return "ExerciseModelDetailView_DeleteExercise_Start"
            case .deleteExerciseSuccess: return "ExerciseModelDetailView_DeleteExercise_Success"
            case .deleteExerciseFail:    return "ExerciseModelDetailView_DeleteExercise_Fail"
            }
        }

        var parameters: [String: Any]? {
            switch self {
            case .onAppear(let delegate), .onDisappear(let delegate):
                return ["exercise_id": delegate.exerciseModel.id]
            case .deleteExerciseFail(let error), .loadNextFail(let error), .setMusclesFail(let error), .fillFail(let error):
                return error.eventParameters
            default:
                return nil
            }
        }

        var type: LogType {
            switch self {
            case .deleteExerciseFail, .setMusclesFail, .fillFail: return .severe
            case .loadNextFail:       return .warning
            default:                  return .analytic
            }
        }
    }
    
}

// MARK: - Changing one of their own

extension ExerciseModelDetailPresenter {
    /// The library's own copy of it, where it is one of theirs: it may have been changed since the page opened.
    func current(_ exercise: ExerciseModel) -> ExerciseModel {
        interactor.userExercises.first { $0.id == exercise.id } ?? exercise
    }

    func canEdit(_ exercise: ExerciseModel) -> Bool {
        interactor.userExercises.contains { $0.id == exercise.id }
    }

    func onMusclesPressed(exercise: ExerciseModel) {
        router.showPickMusclesView(delegate: PickMusclesDelegate(name: exercise.name, muscles: exercise.muscleGroups) { [weak self] muscles in
            Task { await self?.setMuscles(muscles, of: exercise) }
        })
    }

    func setMuscles(_ muscles: [Muscles: MuscleTargetType], of exercise: ExerciseModel) async {
        var new = current(exercise)
        new.muscleGroups = muscles
        await save(new, success: .setMusclesSuccess, fail: Event.setMusclesFail)
    }

    func onEditPressed(exercise: ExerciseModel) {
        router.showEditExerciseView(delegate: EditExerciseDelegate(exercise: current(exercise)))
    }

    /// What it doesn't say yet. Empty for one they can't change.
    func gaps(of exercise: ExerciseModel) -> Set<ExerciseGap> {
        canEdit(exercise) ? exercise.gaps : []
    }

    func findFillSource(for exercise: ExerciseModel) {
        fillSource = gaps(of: exercise).isEmpty ? nil : ExerciseFiller(library: interactor.systemExercises).source(for: exercise)
    }

    func fill(_ exercise: ExerciseModel, from source: ExerciseModel) async {
        await save(current(exercise).filled(from: source), success: .fillSuccess, fail: Event.fillFail)
    }

    private func save(_ exercise: ExerciseModel, success: Event, fail: (Error) -> Event) async {
        do {
            try await interactor.updateOwnExercises([exercise])
            interactor.trackEvent(event: success)
            interactor.playHaptic(option: .success)
        } catch {
            interactor.trackEvent(event: fail(error))
            interactor.playHaptic(option: .error)
            router.showSimpleAlert(title: String(localized: "Unable to Save"), subtitle: String(localized: "Please try again."))
        }
    }
}

// MARK: - Coach

extension ExerciseModelDetailPresenter {
    func onAskCoachPressed(exercise: ExerciseModel) {
        router.showCoach(context: CoachContext(kind: .exercise, id: exercise.id, title: exercise.name))
    }
}

// MARK: - What to aim for next

extension ExerciseModelDetailPresenter {
    /// The plan's next workout with this exercise in it, else the workout it was last done in.
    func onNextTask(exercise: ExerciseModel) async {
        guard let workout = workoutToCome(with: exercise.id) else {
            setNext(nil, workout: nil)
            return
        }
        do {
            var session = try await interactor.plannedSession(
                for: workout.workoutTemplate, in: workout.mesocycleId, microcycleIndex: workout.microcycleIndex
            )
            if workout.isDeloadCycle { session.applyDeload { interactor.deloadRounding(for: $0) } }
            let target = session.exercises.first { $0.templateId == exercise.id }.map {
                NextTarget(
                    planned: $0,
                    last: NextTarget.lastTimes(in: interactor.workoutSessions)[exercise.id],
                    preference: interactor.getPreference(templateId: exercise.id)
                )
            }
            setNext(target, workout: workout)
        } catch {
            setNext(nil, workout: nil)
            interactor.trackEvent(event: Event.loadNextFail(error: error))
        }
    }

    private func workoutToCome(with exerciseId: String) -> WorkoutTemplateDetailDelegate? {
        func has(_ template: WorkoutTemplateModel) -> Bool { template.exercises.contains { $0.exercise.id == exerciseId } }

        if let run = interactor.activeMesocycleRun {
            let progress = MesocycleSchedule.progress(of: run, sessions: interactor.workoutSessions)
            if let slot = progress.cycles.joined().first(where: { $0.isOpenWorkout && has($0.dayPlan) }) {
                return WorkoutTemplateDetailDelegate(
                    workoutTemplate: slot.dayPlan,
                    mesocycleId: run.mesocycle.id,
                    onStartWorkoutPressed: nil,
                    lightDay: interactor.lightDay(for: slot.dayPlan.id, round: slot.cycleIndex + 1, of: run.mesocycle),
                    microcycleIndex: slot.cycleIndex + 1,
                    // Only the plan's own next workout starts from here; a later one is to read.
                    allowsStart: slot.id == progress.next?.id
                )
            }
        }
        let library = Dictionary(interactor.allWorkoutTemplates.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        return interactor.workoutSessions
            .filter { $0.isFinishedWorkout }
            .sorted { $0.dateCreated > $1.dateCreated }
            .lazy
            .compactMap { $0.workoutTemplateId.flatMap { library[$0] } }
            .first(where: has)
            .map { WorkoutTemplateDetailDelegate(workoutTemplate: $0, mesocycleId: nil, onStartWorkoutPressed: nil) }
    }

    func onNextWorkoutPressed() {
        guard let nextWorkout else { return }
        interactor.trackEvent(event: Event.nextWorkoutPressed)
        router.showWorkoutTemplateDetailView(delegate: nextWorkout)
    }
}

// MARK: - Its past, in words

extension ExerciseModelDetailPresenter {
    /// How many of the last times are shown before "Show All".
    static let shownTimes = 4
    /// The chart looks back this far from the last time it was done.
    static let chartDays = 182

    var times: [ExerciseModelDetailStats.Performance] {
        showsAllTimes ? stats.mostRecentFirst : Array(stats.mostRecentFirst.prefix(Self.shownTimes))
    }

    var hasMoreTimes: Bool { !showsAllTimes && stats.performances.count > Self.shownTimes }

    /// The estimated one-rep max each time, else the reps for an exercise with no weight to it.
    var trend: Trend? {
        let performances = stats.performances.sorted { $0.date < $1.date }
        let isWeighted = performances.contains { $0.bestOneRMKg > 0 }
        let points = performances.compactMap { performance -> TrendPoint? in
            let value = isWeighted ? UnitConversion.convertWeight(performance.bestOneRMKg, to: weightUnit) : Double(performance.totalReps)
            return value > 0 ? TrendPoint(date: performance.date, value: value) : nil
        }
        guard let last = points.last else { return nil }
        let start = last.date.addingTimeInterval(-Double(Self.chartDays) * 86_400)
        return Trend(isWeighted: isWeighted, points: points.filter { $0.date >= start })
    }

    struct Trend: Equatable {
        let isWeighted: Bool
        let points: [TrendPoint]

        /// "+4.5" over "kg in 8 weeks", from the first point drawn to the last.
        func change(unit: String) -> (figure: String, detail: String)? {
            guard let first = points.first, let last = points.last else { return nil }
            let weeks = Int((last.date.timeIntervalSince(first.date) / (7 * 86_400)).rounded())
            guard weeks >= 1 else { return nil }
            let digits = isWeighted ? 1 : 0
            let figure = (last.value - first.value)
                .formatted(.number.precision(.fractionLength(0...digits)).sign(strategy: .always(includingZero: false)))
            return (figure, String(localized: "\(unit) in \(weeks) weeks"))
        }
    }

    /// The sessions that beat every one before them. The first time has nothing to beat.
    var recordSessionIds: Set<String> {
        let firstId = stats.performances.min { $0.date < $1.date }?.sessionId
        return Set(oneRMRecords.map(\.sessionId)).subtracting([firstId].compactMap { $0 })
    }

    func setLine(_ set: WorkoutSetModel, mode: TrackingMode) -> String {
        guard let unitPreference else { return Format.placeholder }
        return TodaysWorkoutCardPresenter.targetDetail(set, mode: mode, unit: unitPreference) ?? Format.placeholder
    }

    /// "Upper back, lats and biceps", the ones it is for first.
    func muscles(of exercise: ExerciseModel) -> String { exercise.muscleNames }

    /// "Barbell and bench", every way it can be set up.
    func equipment(of exercise: ExerciseModel) -> String? {
        let ways = exercise.equipmentVariations.map { variation in
            (variation.resistanceEquipment + variation.supportEquipment).map { equipmentName(for: $0) }.formatted(.list(type: .and))
        }
        let named = ways.filter { !$0.isEmpty }
        return named.isEmpty ? nil : named.formatted(.list(type: .or))
    }
}
