//
//  CreateWorkoutPresenter.swift
//  Compound
//

import SwiftUI

@Observable
@MainActor
final class CreateWorkoutPresenter {

    /// What a tap on an exercise does.
    enum Mode: Equatable {
        case opening
        /// Changing the order; this one moves.
        case moving(String)
        /// Picking the exercises to run together.
        case pairing(Set<String>)
    }

    private let interactor: CreateWorkoutInteractor
    private let router: CreateWorkoutRouter
    /// The one being edited; nil for a new one.
    private let saved: WorkoutTemplateModel?
    /// What the page opened with, to tell whether there is anything to lose.
    private let openedGymId: String?

    var name: String
    private(set) var exercises: [WorkoutTemplateExercise]
    private(set) var gymId: String?
    private(set) var mode: Mode = .opening
    private(set) var isSaving = false

    init(interactor: CreateWorkoutInteractor, router: CreateWorkoutRouter, template: WorkoutTemplateModel? = nil) {
        self.interactor = interactor
        self.router = router
        saved = template
        name = template?.name ?? ""
        exercises = template?.exercises ?? []
        // The gym it was made for may be gone since.
        let gyms = interactor.gymProfiles.filter { $0.deletedAt == nil }
        let own = gyms.first { $0.id == template?.gymProfileId }
        let gym = (own ?? gyms.first { $0.id == interactor.favouriteGymProfile?.id } ?? gyms.first)?.id
        gymId = gym
        openedGymId = gym
    }

    var isNew: Bool { saved == nil }

    func onViewAppear() { interactor.trackScreenEvent(event: Event.onAppear) }
    func onViewDisappear() { interactor.trackEvent(event: Event.onDisappear) }

    // MARK: - Its name

    /// "Chest and Triceps": what it trains most, for one left without a name.
    var suggestedName: String {
        let names = WorkoutMuscle.top(of: workout(named: ""), limit: 2).map(\.id.name)
        return names.isEmpty ? String(localized: "Workout") : names.formatted(.list(type: .and))
    }

    private var savedName: String {
        let typed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        return typed.isEmpty ? suggestedName : typed
    }

    var subtitle: String {
        switch mode {
        case .opening where exercises.isEmpty: return ""
        case .opening: return String(localized: "tap one to change it, hold to move it")
        case .moving: return String(localized: "drag it, or use the arrows")
        case .pairing: return String(localized: "tap the ones to do together")
        }
    }

    // MARK: - Its gym

    var gyms: [GymProfileModel] { interactor.gymProfiles.filter { $0.deletedAt == nil } }

    var gymName: String { gyms.first { $0.id == gymId }?.name ?? String(localized: "No gym") }

    func onGymPicked(_ id: String) {
        gymId = id
        interactor.playHaptic(option: .selection)
    }

    /// The gym that comes back is used, when there was none before it.
    func onNewGymPressed() {
        router.showCreateGymProfileView(delegate: CreateGymProfileDelegate { [weak self] in
            guard let self, gymId == nil else { return }
            gymId = gyms.first?.id
        })
    }

    // MARK: - Its exercises

    private func workout(named name: String) -> WorkoutTemplateModel {
        WorkoutTemplateModel(
            id: saved?.id ?? "new", authorId: "", name: name, dateCreated: .distantPast, dateModified: .distantPast, exercises: exercises
        )
    }

    func targets(_ exercise: WorkoutTemplateExercise) -> String { PlanTargets.text(exercise.setTargets) }

    /// "Superset A · 2 warm-ups", only what is set.
    func detail(_ exercise: WorkoutTemplateExercise) -> String? {
        let letter = exercise.supersetGroupId.flatMap { DefineWorkoutRules.supersetLetters(exercises)[$0] }
        let parts = [letter.map { String(localized: "Superset \($0)") }, DefineWorkoutRules.planSummary(for: exercise)].compactMap { $0 }
        return parts.isEmpty ? nil : parts.joined(separator: " · ")
    }

    func onExercisePressed(_ exercise: WorkoutTemplateExercise) {
        switch mode {
        case .opening:
            let id = exercise.id
            router.showSetTargetView(delegate: SetTargetDelegate(exercise: Binding(
                get: { self.exercises.first { $0.id == id } ?? exercise },
                set: { new in
                    guard let index = self.exercises.firstIndex(where: { $0.id == id }) else { return }
                    self.exercises[index] = new
                }
            ), scope: .template))
        case .moving:
            mode = .moving(exercise.id)
        case .pairing(var picked):
            if picked.remove(exercise.id) == nil { picked.insert(exercise.id) }
            mode = .pairing(picked)
            interactor.playHaptic(option: .selection)
        }
    }

    func onAddPressed() {
        router.showExercisesPickerView(delegate: ExercisesPickerDelegate(addedExercises: Binding(
            get: { self.exercises },
            set: { self.exercises = PlanWorkoutPresenter.filled($0, before: self.exercises) }
        )))
    }

    /// A superset left with one member is dissolved.
    func onTakeOutPressed(_ exercise: WorkoutTemplateExercise) {
        exercises = DefineWorkoutRules.dissolvingLoneGroups(exercises.filter { $0.id != exercise.id })
    }

    // MARK: - The order

    var movingPlace: Int? {
        guard case .moving(let id) = mode else { return nil }
        return exercises.firstIndex { $0.id == id }
    }

    func onMovePressed(_ exercise: WorkoutTemplateExercise) { mode = .moving(exercise.id) }

    func onStepPressed(_ step: Int) {
        guard let place = movingPlace else { return }
        move(from: place, to: place + step)
    }

    func onDropped(_ draggedId: String, on exercise: WorkoutTemplateExercise) {
        guard let from = exercises.firstIndex(where: { $0.id == draggedId }),
              let target = exercises.firstIndex(where: { $0.id == exercise.id }) else { return }
        move(from: from, to: target)
    }

    /// A superset moves as one, and nothing lands inside another.
    private func move(from: Int, to target: Int) {
        guard exercises.indices.contains(target), from != target else { return }
        exercises = DefineWorkoutRules.moving(exercises, from: IndexSet(integer: from), to: target > from ? target + 1 : target)
        interactor.playHaptic(option: .selection)
    }

    // MARK: - Supersets

    var picked: Set<String> {
        if case .pairing(let ids) = mode { return ids }
        return []
    }

    var canPair: Bool { exercises.count > 1 }

    func onPairPressed(_ exercise: WorkoutTemplateExercise? = nil) {
        guard canPair else { return }
        mode = .pairing(Set([exercise?.id].compactMap { $0 }))
    }

    /// Back to the plain page, from moving or pairing.
    func onModeDone() { mode = .opening }

    func onPairConfirmed() {
        let ids = picked
        guard ids.count > 1 else { return }
        exercises = DefineWorkoutRules.grouping(ids, in: exercises, groupId: UUID().uuidString)
        mode = .opening
        interactor.trackEvent(event: Event.supersetCreated(count: ids.count))
        interactor.playHaptic(option: .success)
    }

    func onUnpairPressed(_ exercise: WorkoutTemplateExercise) {
        exercises = DefineWorkoutRules.removingFromSuperset(exercise.id, in: exercises)
        interactor.trackEvent(event: Event.supersetRemoved)
    }

    // MARK: - What it adds up to

    var setsText: String { workout(named: "").plannedSets.formatted() }

    /// "sets, ~40 min"
    var unitText: String {
        guard !exercises.isEmpty else { return String(localized: "sets") }
        let minutes = PlanMinutes.text(of: workout(named: ""), saved: saved, history: interactor.workoutSessions)
        return String(localized: "sets, \(minutes)")
    }

    var muscles: [WorkoutMuscle] { WorkoutMuscle.top(of: workout(named: "")) }

    // MARK: - Saving

    /// An empty one starts a workout with nothing to do.
    var canSave: Bool { !exercises.isEmpty && !isSaving }

    func onSavePressed() {
        guard canSave else { return }
        // The user document arrives on the sync engine's own task, so this can happen.
        guard let userId = interactor.currentUser?.userId else {
            fail()
            return
        }
        let now = Date.now
        let template = WorkoutTemplateModel(
            id: saved?.id ?? UUID().uuidString,
            authorId: saved?.authorId ?? userId,
            name: savedName,
            description: saved?.description,
            gymProfileId: gymId ?? saved?.gymProfileId,
            imageURL: saved?.imageURL,
            dateCreated: saved?.dateCreated ?? now,
            dateModified: now,
            exercises: exercises
        )
        // Raised here, not in the task, so a second tap on the same tick is refused.
        isSaving = true
        Task {
            defer { isSaving = false }
            interactor.trackEvent(event: Event.saveStart(isNew: isNew))
            do {
                try await interactor.saveWorkoutTemplate(workoutTemplate: template, image: nil)
                interactor.trackEvent(event: Event.saveSuccess(isNew: isNew))
                interactor.playHaptic(option: .success)
                router.dismissScreen()
            } catch {
                interactor.trackEvent(event: Event.saveFail(error: error))
                fail()
            }
        }
    }

    private func fail() {
        interactor.playHaptic(option: .error)
        router.showSimpleAlert(title: String(localized: "Unable to Save Workout"), subtitle: String(localized: "Please try again."))
    }

    var hasUnsavedChanges: Bool {
        name.trimmingCharacters(in: .whitespacesAndNewlines) != (saved?.name ?? "")
            || exercises != (saved?.exercises ?? [])
            || gymId != openedGymId
    }

    func onClosePressed() {
        guard hasUnsavedChanges else {
            router.dismissScreen()
            return
        }
        router.showDiscardChangesDialog { [weak self] in
            Task { @MainActor in self?.router.dismissScreen() }
        }
    }
}

extension CreateWorkoutPresenter {
    enum Event: LoggableEvent {
        case onAppear
        case onDisappear
        case saveStart(isNew: Bool)
        case saveSuccess(isNew: Bool)
        case saveFail(error: Error)
        case supersetCreated(count: Int)
        case supersetRemoved

        var eventName: String {
            switch self {
            case .onAppear: return "CreateWorkoutView_Appear"
            case .onDisappear: return "CreateWorkoutView_Disappear"
            case .saveStart: return "CreateWorkoutView_Save_Start"
            case .saveSuccess: return "CreateWorkoutView_Save_Success"
            case .saveFail: return "CreateWorkoutView_Save_Fail"
            case .supersetCreated: return "CreateWorkoutView_Superset_Created"
            case .supersetRemoved: return "CreateWorkoutView_Superset_Removed"
            }
        }

        var parameters: [String: Any]? {
            switch self {
            case .saveStart(let isNew), .saveSuccess(let isNew): return ["is_new": isNew]
            case .saveFail(let error): return error.eventParameters
            case .supersetCreated(let count): return ["exercise_count": count]
            default: return nil
            }
        }

        var type: LogType {
            if case .saveFail = self { return .severe }
            return .analytic
        }
    }
}
