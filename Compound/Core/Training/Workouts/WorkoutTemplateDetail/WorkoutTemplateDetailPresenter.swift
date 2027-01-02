//
//  WorkoutTemplateDetailPresenter.swift
//  Compound
//
//  Created by Andrew Coyle on 21/10/2025.
//

import SwiftUI

@Observable
@MainActor
class WorkoutTemplateDetailPresenter {
    private let interactor: WorkoutTemplateDetailInteractor
    private let router: WorkoutTemplateDetailRouter

    private(set) var isDeleting: Bool = false
    /// Start Workout had no guard, so a second tap during the start ran it twice.
    private(set) var isStarting: Bool = false

    /// What each exercise starts at, by its place in the workout, once it is known.
    private(set) var targets: [NextTarget] = []
    /// Each exercise as planned, on a day it was made lighter. Empty on any other.
    private(set) var wholeSets: [WholeSets] = []
    /// What making it lighter took off, once it is known. Nil on any other day.
    private(set) var lighterCut: LighterCut?

    var currentUser: UserModel? {
        interactor.currentUser
    }
    
    var activeSession: WorkoutSessionModel? {
        interactor.activeSession
    }
    
    init(
        interactor: WorkoutTemplateDetailInteractor,
        router: WorkoutTemplateDetailRouter
    ) {
        self.interactor = interactor
        self.router = router
    }

    func onViewAppear(delegate: WorkoutTemplateDetailDelegate) {
        interactor.trackScreenEvent(event: Event.onAppear(delegate: delegate))
    }

    func onViewDisappear(delegate: WorkoutTemplateDetailDelegate) {
        interactor.trackEvent(event: Event.onDisappear(delegate: delegate))
    }

    func showDeleteConfirmation(workoutTemplate: WorkoutTemplateModel) {
        router.showAlert(title: String(localized: "Delete Workout"), subtitle: String(localized: "Are you sure you want to delete '\(workoutTemplate.name)'? This action cannot be undone."), buttons: {
            AnyView(
                HStack {
                    Button("Delete", role: .destructive) {
                        Task {
                            await self.deleteWorkout(template: workoutTemplate, onDismiss: {
                                self.router.dismissScreen()
                            })
                        }
                    }
                    Button("Cancel", role: .cancel) {}
                }
            )
        })
    }

    func deleteWorkout(template: WorkoutTemplateModel, onDismiss: @escaping () -> Void) async {
        isDeleting = true
        interactor.trackEvent(event: Event.deleteWorkoutStart)
        do {
            // Delete the workout template
            try await interactor.deleteWorkoutTemplate(id: template.id)
            interactor.trackEvent(event: Event.deleteWorkoutSuccess)

            // Dismiss the view after successful deletion
            onDismiss()
        } catch {
            interactor.trackEvent(event: Event.deleteWorkoutFail(error: error))
            isDeleting = false
            router.showSimpleAlert(title: String(localized: "Unable to Delete Workout"), subtitle: String(localized: "Please try again."))
        }
    }

    func onStartWorkoutPressed(
        onStartWorkout: (@Sendable () -> Void)?,
        workoutTemplate: WorkoutTemplateModel,
        mesocycleId: String?,
        microcycleIndex: Int? = nil,
        isDeloadCycle: Bool = false
    ) {
        let shouldProceed = checkForActiveWorkout(
            onResumeWorkout: { [weak self] in
                Task { @MainActor in
                    self?.resumeActiveWorkout()
                }
            },
            onStartNewWorkout: { [weak self] in
                Task { @MainActor in
                    self?.performStartWorkout(
                        onStartWorkout: onStartWorkout,
                        workoutTemplate: workoutTemplate,
                        mesocycleId: mesocycleId,
                        microcycleIndex: microcycleIndex,
                        isDeloadCycle: isDeloadCycle
                    )
                }
            }
        )

        if shouldProceed {
            performStartWorkout(
                onStartWorkout: onStartWorkout,
                workoutTemplate: workoutTemplate,
                mesocycleId: mesocycleId,
                microcycleIndex: microcycleIndex,
                isDeloadCycle: isDeloadCycle
            )
        }
    }
    
    // MARK: - Active Workout Safeguard
    
    /// The shared prompt, so both start buttons ask the same question with the same answers.
    private func checkForActiveWorkout(onResumeWorkout: @escaping @Sendable () -> Void, onStartNewWorkout: @escaping @Sendable () -> Void) -> Bool {
        guard activeSession != nil else {
            return true
        }

        router.showActiveWorkoutAlert(
            onResume: onResumeWorkout,
            onReplace: { [weak self] in
                Task { @MainActor in
                    do {
                        try self?.interactor.deleteActiveSession()
                    } catch {
                        self?.interactor.trackEvent(event: Event.deleteActiveSessionFail(error: error))
                    }
                    onStartNewWorkout()
                }
            }
        )

        return false
    }
    
    private func resumeActiveWorkout() {
        guard activeSession != nil else { return }
        router.dismissEnvironment()
        router.showWorkoutTrackerView()
    }
    
    private func performStartWorkout(
        onStartWorkout: (() -> Void)?,
        workoutTemplate: WorkoutTemplateModel,
        mesocycleId: String?,
        microcycleIndex: Int?,
        isDeloadCycle: Bool
    ) {
        guard !isStarting else { return }
        isStarting = true
        interactor.trackEvent(event: Event.startWorkoutStart(templateId: workoutTemplate.id))
        Task {
            defer { isStarting = false }
            do {
                try await self.interactor.startWorkout(
                    for: workoutTemplate,
                    in: mesocycleId,
                    microcycleIndex: microcycleIndex,
                    isDeloadCycle: isDeloadCycle
                )
                self.interactor.trackEvent(event: Event.startWorkoutSuccess(templateId: workoutTemplate.id))
                self.router.dismissEnvironment()
                self.router.dismissScreen()
                onStartWorkout?()
            } catch {
                self.interactor.trackEvent(event: Event.startWorkoutFail(error: error))
                self.router.showSimpleAlert(title: String(localized: "Unable to Start Workout"), subtitle: String(localized: "Please try again."))
            }
        }
    }

    /// The call behind every exercise row was commented out, so the rows highlighted on press and
    /// then did nothing. Opens the exercise's own detail — history, charts and records.
    func onExercisePressed(_ exercise: ExerciseModel) {
        interactor.trackEvent(eventName: "WorkoutTemplateDetailView_Exercise_Press", parameters: ["exercise_id": exercise.id], type: .analytic)
        router.showExerciseModelDetailView(delegate: ExerciseModelDetailDelegate(exerciseModel: exercise))
    }

    // MARK: - The plan

    /// The workout as its round trains it.
    func planned(_ delegate: WorkoutTemplateDetailDelegate) -> WorkoutTemplateModel {
        interactor.standingIn(delegate.workoutTemplate, in: delegate.mesocycleId, microcycleIndex: delegate.microcycleIndex)
            .trained(inRound: delegate.microcycleIndex, isEasy: delegate.isDeloadCycle)
    }

    // MARK: - Where

    var gyms: [GymProfileModel] { interactor.gymProfiles }

    /// A machine out of order at this gym that one of these exercises needs.
    struct Repair: Identifiable {
        let id: String
        let name: String
        let since: Date
        /// It has been a week.
        let isAsking: Bool
    }

    func repairs(_ delegate: WorkoutTemplateDetailDelegate, now: Date = Date()) -> [Repair] {
        guard let gym = gym(delegate) else { return [] }
        return delegate.workoutTemplate.exercises.compactMap { slot in
            interactor.standIns.first { $0.isRepair && $0.until == nil && $0.gymId == gym.id && $0.exerciseId == slot.exercise.id }
                .map { Repair(id: $0.id, name: slot.exercise.name, since: $0.madeAt, isAsking: ($0.asksAt ?? .distantFuture) <= now) }
        }
    }

    func onRepairedPressed(_ repair: Repair) {
        interactor.dropStandIns([repair.id])
        interactor.playHaptic(option: .success)
    }

    func onNewPlacePressed(_ delegate: WorkoutTemplateDetailDelegate) {
        router.showVisitGymView(delegate: VisitGymDelegate(template: delegate.workoutTemplate, mesocycleId: delegate.mesocycleId))
    }

    func gym(_ delegate: WorkoutTemplateDetailDelegate) -> GymProfileModel? { interactor.trainingGym(for: delegate.workoutTemplate) }

    /// What is swapped there, "2 swapped here", so that a changed exercise isn't a surprise.
    func gymDetail(_ delegate: WorkoutTemplateDetailDelegate) -> String {
        let now = planned(delegate).exercises
        let swapped = zip(delegate.workoutTemplate.exercises, now).filter { $0.exercise.id != $1.exercise.id }.count
        return swapped == 0 ? String(localized: "tap to train somewhere else today") : String(localized: "\(swapped) exercises swapped for today")
    }

    func onGymPicked(_ gym: GymProfileModel) {
        interactor.setTodaysGym(gym.id)
        interactor.playHaptic(option: .selection)
    }

    /// Today's workout whole again. Back to the page it came from, which shows it.
    func onDoAllOfItPressed(delegate: WorkoutTemplateDetailDelegate) {
        guard let mesocycleId = delegate.mesocycleId, let round = delegate.microcycleIndex else { return }
        interactor.askForLighter(LighterAsk(
            day: Date(), mesocycleId: mesocycleId, round: round, templateId: delegate.workoutTemplate.id, isWhole: true
        ))
        interactor.playHaptic(option: .success)
        router.dismissScreen()
    }

    /// What the tracker would start each exercise at. The page works without them.
    func onTargetsTask(delegate: WorkoutTemplateDetailDelegate) async {
        do {
            var session = try await interactor.plannedSession(
                for: delegate.workoutTemplate, in: delegate.mesocycleId, microcycleIndex: delegate.microcycleIndex
            )
            wholeSets = delegate.isLighterToday ? session.exercises.map { exercise in
                var unit = interactor.getPreference(templateId: exercise.templateId)
                unit.weightUnit = exercise.weightUnit ?? unit.weightUnit
                let sets = exercise.workingSets
                let weight = exercise.trackingMode == .weightReps ? sets.first?.loadKg.flatMap { $0 > 0 ? Format.weight(kg: $0, unit: unit.weightUnit) : nil } : nil
                return WholeSets(sets: sets.pairedSetCount, weight: weight)
            } : []
            let whole = session.exercises
            if delegate.isDeloadCycle { session.applyDeload { interactor.deloadRounding(for: $0) } }
            lighterCut = delegate.isLighterToday ? LighterCut(from: whole, to: session.exercises) : nil
            let last = NextTarget.lastTimes(in: interactor.workoutSessions)
            targets = session.exercises.map { exercise in
                NextTarget(planned: exercise, last: last[exercise.templateId], preference: interactor.getPreference(templateId: exercise.templateId))
            }
        } catch {
            targets = []
            wholeSets = []
            lighterCut = nil
            interactor.trackEvent(event: Event.loadTargetsFail(error: error))
        }
    }

    /// "sets, 5 exercises", after the large number of sets.
    func unitText(_ workout: WorkoutTemplateModel) -> String {
        let exercises = String(localized: "\(workout.exercises.count) exercises")
        return workout.plannedSets == 1 ? String(localized: "set, \(exercises)") : String(localized: "sets, \(exercises)")
    }

    func target(at place: Int) -> NextTarget? {
        targets.indices.contains(place) ? targets[place] : nil
    }

    /// What came off. An exercise planned at one set keeps it, and some weights have nothing lighter, so it says only what changed.
    struct LighterCut: Equatable {
        let sets: Bool
        let weight: Bool

        init(from whole: [WorkoutExerciseModel], to lighter: [WorkoutExerciseModel]) {
            let pairs = zip(whole, lighter)
            sets = pairs.contains { $0.workingSets.pairedSetCount > $1.workingSets.pairedSetCount }
            weight = pairs.contains { $0.workingSets.first?.weightKg != $1.workingSets.first?.weightKg }
        }

        var text: String? {
            switch (sets, weight) {
            case (true, true): String(localized: "Half the sets and 10% less weight. Warm-ups stay.")
            case (true, false): String(localized: "Half the sets. Warm-ups stay.")
            case (false, true): String(localized: "10% less weight. Warm-ups stay.")
            case (false, false): nil
            }
        }
    }

    /// An exercise before today was made lighter.
    struct WholeSets: Equatable {
        let sets: Int
        let weight: String?

        /// "was 4 at 100 kg", or "was 100 kg" where the sets stayed. Nil with nothing to say.
        func text(now kept: Int) -> String? {
            guard kept != sets else { return weight.map { String(localized: "was \($0)") } }
            return weight.map { String(localized: "was \(sets) at \($0)") } ?? String(localized: "was \(sets)")
        }
    }

    /// "2 sets, was 4 at 100 kg" on a lighter day. "3 sets, 1 rep up", or the reps to aim for the first time.
    func detail(of exercise: WorkoutTemplateExercise, at place: Int) -> String {
        if wholeSets.indices.contains(place) {
            let kept = exercise.setTargets.count
            return [Format.sets(Double(kept)), wholeSets[place].text(now: kept)].compactMap { $0 }.joined(separator: ", ")
        }
        guard let change = target(at: place)?.change else {
            return WorkoutTemplateExercise.targetSummary(exercise.setTargets, separator: ", ")
        }
        return "\(Format.sets(Double(exercise.setTargets.count))), \(change)"
    }

    /// "~40 min"
    func lengthText(_ delegate: WorkoutTemplateDetailDelegate) -> String {
        TodaysWorkoutCardPresenter.aboutText(TodaysWorkoutCardPresenter.estimatedDuration(
            of: delegate.workoutTemplate, round: delegate.microcycleIndex, isLight: delegate.isDeloadCycle, history: interactor.workoutSessions
        ))
    }

    /// What the plan says about an exercise beyond its sets: warm-ups, rest, a superset, other choices,
    /// how the sets change, and the author's note.
    func planLines(for exercise: WorkoutTemplateExercise, supersets: [String: String]) -> [String] {
        let names = alternativeNames(for: exercise)
        let note = exercise.notes?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        return [
            exercise.supersetGroupId.flatMap { supersets[$0] },
            exercise.warmupSetCount.map { String(localized: "\($0) warm-ups") },
            exercise.restSeconds.flatMap { $0 > 0 ? String(localized: "Rest \(Format.duration(TimeInterval($0)))") : nil },
            exercise.variationSummary,
            names.isEmpty ? nil : String(localized: "Or: \(names.joined(separator: ", "))"),
            note.isEmpty ? nil : note
        ].compactMap { $0 }
    }

    func alternativeNames(for exercise: WorkoutTemplateExercise) -> [String] {
        exercise.alternativeNames(in: interactor.allExercises)
    }

    /// "Superset A", "Superset B" by group id, lettered in the order the groups first appear.
    func supersetLabels(in exercises: [WorkoutTemplateExercise]) -> [String: String] {
        WorkoutTemplateExercise.supersetLetters(in: exercises).mapValues { "\(String(localized: "Superset")) \($0)" }
    }

    func onDismissPressed() {
        router.dismissScreen()
    }

    func onEditWorkoutPressed(template: WorkoutTemplateModel) {
        router.showCreateWorkoutView(delegate: CreateWorkoutDelegate(workoutTemplate: template))
    }

    func onSharePressed(template: WorkoutTemplateModel) {
        router.showShareToFollowerView(delegate: ShareToFollowerDelegate(payload: .template(template)))
    }

    /// The user's own mesocycle this workout is a day of, nil for a library template. Edit
    /// Workout on a day used to save it to the library, which made the copy that drifted.
    func owningMesocycle(delegate: WorkoutTemplateDetailDelegate) -> Mesocycle? {
        guard let userId = currentUser?.userId,
              let id = delegate.mesocycle?.id ?? delegate.mesocycleId else { return nil }
        return interactor.mesocycles.first { $0.id == id && $0.authorId == userId }
    }

    func onEditMesocyclePressed(_ mesocycle: Mesocycle) {
        router.showEditMesocycleView(delegate: EditMesocycleDelegate(mesocycle: mesocycle))
    }

    /// A library workout of its own, with a new id, that no longer follows the mesocycle. Named
    /// apart from a library workout it would otherwise share a name with.
    func onSaveCopyPressed(template: WorkoutTemplateModel) {
        guard let userId = currentUser?.userId else { return }
        let clashes = interactor.allWorkoutTemplates.contains { $0.name.caseInsensitiveCompare(template.name) == .orderedSame }
        let copy = WorkoutTemplateModel(
            authorId: userId,
            name: clashes ? String(localized: "\(template.name) (copy)") : template.name,
            description: template.description,
            gymProfileId: template.gymProfileId,
            exercises: template.exercises
        )
        interactor.trackEvent(event: Event.saveCopyStart)
        Task {
            do {
                try await interactor.saveWorkoutTemplate(workoutTemplate: copy, image: nil)
                interactor.trackEvent(event: Event.saveCopySuccess)
                interactor.playHaptic(option: .success)
                interactor.showAppToast(AppToast(style: .success, message: String(localized: "Saved \(copy.name) to your workouts")))
            } catch {
                interactor.trackEvent(event: Event.saveCopyFail(error: error))
                interactor.playHaptic(option: .error)
                router.showAlert(title: String(localized: "Unable to Save Workout"), error: error)
            }
        }
    }
}

extension WorkoutTemplateDetailPresenter {
    enum Event: LoggableEvent {
        case onAppear(delegate: WorkoutTemplateDetailDelegate)
        case onDisappear(delegate: WorkoutTemplateDetailDelegate)
        case deleteWorkoutStart
        case deleteWorkoutSuccess
        case deleteWorkoutFail(error: Error)
        case startWorkoutStart(templateId: String)
        case startWorkoutSuccess(templateId: String)
        case startWorkoutFail(error: Error)
        case deleteActiveSessionFail(error: Error)
        case saveCopyStart
        case saveCopySuccess
        case saveCopyFail(error: Error)
        case loadTargetsFail(error: Error)

        var eventName: String {
            switch self {
            case .onAppear:                return "WorkoutTemplateDetailView_Appear"
            case .onDisappear:             return "WorkoutTemplateDetailView_Disappear"
            case .deleteWorkoutStart:      return "WorkoutTemplateDetailView_DeleteWorkout_Start"
            case .deleteWorkoutSuccess:    return "WorkoutTemplateDetailView_DeleteWorkout_Success"
            case .deleteWorkoutFail:       return "WorkoutTemplateDetailView_DeleteWorkout_Fail"
            case .startWorkoutStart:       return "WorkoutTemplateDetailView_StartWorkout_Start"
            case .startWorkoutSuccess:     return "WorkoutTemplateDetailView_StartWorkout_Success"
            case .startWorkoutFail:        return "WorkoutTemplateDetailView_StartWorkout_Fail"
            case .deleteActiveSessionFail: return "WorkoutTemplateDetailView_DeleteActiveSession_Fail"
            case .saveCopyStart:           return "WorkoutTemplateDetailView_SaveCopy_Start"
            case .saveCopySuccess:         return "WorkoutTemplateDetailView_SaveCopy_Success"
            case .saveCopyFail:            return "WorkoutTemplateDetailView_SaveCopy_Fail"
            case .loadTargetsFail:         return "WorkoutTemplateDetailView_LoadTargets_Fail"
            }
        }

        var parameters: [String: Any]? {
            switch self {
            case .onAppear(let delegate), .onDisappear(let delegate):
                return ["workout_id": delegate.workoutTemplate.id, "allows_start": delegate.allowsStart]
            case .startWorkoutStart(let templateId), .startWorkoutSuccess(let templateId):
                return ["workout_id": templateId]
            case .deleteWorkoutFail(let error), .startWorkoutFail(let error), .deleteActiveSessionFail(let error), .saveCopyFail(let error),
                 .loadTargetsFail(let error):
                return error.eventParameters
            default:
                return nil
            }
        }

        var type: LogType {
            switch self {
            case .deleteWorkoutFail, .startWorkoutFail, .saveCopyFail: return .severe
            case .deleteActiveSessionFail, .loadTargetsFail: return .warning
            default:                                    return .analytic
            }
        }
    }
}
