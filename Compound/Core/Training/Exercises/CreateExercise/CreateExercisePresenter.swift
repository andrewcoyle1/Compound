//
//  CreateExercisePresenter.swift
//  Compound
//
//  Created by Andrew Coyle on 21/10/2025.
//

import SwiftUI

/// One of the person's own exercises to change.
struct EditExerciseDelegate {
    let exercise: ExerciseModel
    /// Takes the changed exercise in place of saving it, for one that isn't in their library yet.
    var onSave: (@MainActor (ExerciseModel) -> Void)?
}

@Observable
@MainActor
final class CreateExercisePresenter {
    private let interactor: CreateExerciseInteractor
    private let router: CreateExerciseRouter

    var draft: ExerciseDraft
    /// Nil for a new exercise.
    private let editing: EditExerciseDelegate?
    /// The rest of what can be said about it, which most exercises do without.
    var showsMore = false
    private(set) var isSaving = false

    init(interactor: CreateExerciseInteractor, router: CreateExerciseRouter, editing: EditExerciseDelegate? = nil) {
        self.interactor = interactor
        self.router = router
        self.editing = editing
        draft = editing.map { ExerciseDraft($0.exercise) } ?? ExerciseDraft()
    }

    var isEditing: Bool { editing != nil }

    func onViewAppear() { interactor.trackScreenEvent(event: Event.onAppear) }
    func onViewDisappear() { interactor.trackEvent(event: Event.onDisappear) }

    // MARK: - What you use

    func equipment(of way: EquipmentVariation) -> [AnyEquipment] {
        draft.equipment(ofWay: way.id).compactMap { ref in interactor.allEquipmentTypes.first { $0.ref == ref } }
    }

    func onPickEquipmentPressed(_ way: EquipmentVariation) {
        let id = way.id
        router.showEquipmentPickerView(delegate: EquipmentPickerDelegate(
            items: interactor.allEquipmentTypes,
            headerTitle: String(localized: "What You Use"),
            chosenItem: Binding(
                get: { self.draft.equipment(ofWay: id) },
                set: { self.draft.setEquipment($0, ofWay: id) }
            )
        ))
    }

    func onAddWayPressed() { draft.ways.append(EquipmentVariation()) }

    func onRemoveWayPressed(_ way: EquipmentVariation) { draft.removeWay(way.id) }

    func onBodyweightPressed() {
        draft.setBodyweight(!draft.isBodyweight)
        interactor.playHaptic(option: .selection)
    }

    // MARK: - What it trains

    func onMusclePressed(_ muscle: Muscles) {
        draft.tap(muscle)
        interactor.playHaptic(option: .selection)
    }

    /// By where they are on the body, as the exercise list's filters go.
    static let muscles: [Muscles] = {
        let order: [Muscles] = [
            .chest, .lats, .upperBack, .lowerBack, .upperTraps, .frontDelts, .sideDelts, .rearDelts, .neck, .biceps, .triceps, .forearms,
            .abs, .obliques, .serratus, .quads, .hamstrings, .glutes, .calves, .abductors, .adductors, .tibialis
        ]
        return order + Muscles.allCases.filter { !order.contains($0) }
    }()

    /// Said until the line under the figure does.
    var musclesUnit: String? {
        guard draft.missing != nil else { return nil }
        return draft.muscles.count == 1 ? String(localized: "muscle") : String(localized: "muscles")
    }

    /// "2 + 3": the muscles it trains, and those that help.
    var musclesText: String {
        let helpers = draft.count(.secondary)
        let mains = draft.count(.primary).formatted()
        return helpers == 0 ? mains : "\(mains) + \(helpers.formatted())"
    }

    /// What is still needed, else what the figure counts.
    var footText: String {
        switch draft.missing {
        case .name: return String(localized: "Give it a name")
        case .metric: return String(localized: "Say what you log")
        case .equipment: return String(localized: "Say what you use")
        case nil: break
        }
        if draft.muscles.isEmpty { return String(localized: "No muscles picked, so its sets won't count for any") }
        return draft.count(.secondary) == 0 ? String(localized: "main muscles") : String(localized: "main muscles, and helpers")
    }

    // MARK: - More about it

    /// "About 60 kg at your current weight."
    var bodyShareText: String {
        guard let kilograms = interactor.currentUser?.submittedWeightKilograms else {
            return String(localized: "The share of your body weight this exercise moves.")
        }
        let unit = interactor.currentUser?.submittedWeightUnitPreference ?? .kilograms
        let moved = kilograms * Double(draft.bodyShare) / 100
        let shown = unit == .pounds ? UnitConversion.kgToLbs(moved) : moved
        return String(localized: "About \(String(describing: Int(shown.rounded()))) \(unit.abbreviation) at your current weight.")
    }

    func onOtherNamesChanged(_ text: String) {
        draft.otherNames = String(text.prefix(ExerciseDraft.otherNamesLimit))
    }

    // MARK: - Making it

    /// One being changed can be saved with its equipment still unsaid, as it was before.
    var canCreate: Bool {
        guard !isSaving else { return false }
        guard isEditing else { return draft.missing == nil }
        return hasUnsavedChanges && (draft.missing == nil || draft.missing == .equipment)
    }

    func onCreatePressed() {
        guard canCreate else { return }
        if let editing { return saveChanges(editing) }
        interactor.trackEvent(event: Event.createExerciseStart)
        // The user document arrives on the sync engine's own task, so this can happen.
        guard let userId = interactor.currentUser?.userId else {
            fail(CreateExerciseError.noCurrentUser)
            return
        }
        let model = draft.model(authorId: userId)
        // Raised here, not in the task, so a second tap on the same tick is refused.
        isSaving = true
        Task {
            defer { isSaving = false }
            do {
                try await interactor.saveExerciseModel(exercise: model, image: nil)
                interactor.trackEvent(event: Event.createExerciseSuccess)
                interactor.playHaptic(option: .success)
                router.dismissScreen()
            } catch {
                fail(error)
            }
        }
    }

    private func saveChanges(_ editing: EditExerciseDelegate) {
        let exercise = draft.applied(to: editing.exercise)
        if let onSave = editing.onSave {
            onSave(exercise)
            router.dismissScreen()
            return
        }
        isSaving = true
        Task {
            defer { isSaving = false }
            do {
                try await interactor.updateOwnExercises([exercise])
                interactor.trackEvent(event: Event.editExerciseSuccess)
                interactor.playHaptic(option: .success)
                router.dismissScreen()
            } catch {
                interactor.trackEvent(event: Event.editExerciseFail(error: error))
                interactor.playHaptic(option: .error)
                router.showSimpleAlert(title: String(localized: "Unable to Save"), subtitle: String(localized: "Please try again."))
            }
        }
    }

    private func fail(_ error: Error) {
        interactor.trackEvent(event: Event.createExerciseFail(error: error))
        interactor.playHaptic(option: .error)
        router.showSimpleAlert(title: String(localized: "Unable to Create Exercise"), subtitle: String(localized: "Please try again."))
    }

    /// Anything typed or picked. An empty way that was added is nothing yet.
    var hasUnsavedChanges: Bool {
        draft.tidied != (editing.map { ExerciseDraft($0.exercise) } ?? ExerciseDraft()).tidied
    }

    func onCancelPressed() {
        guard hasUnsavedChanges else {
            router.dismissScreen()
            return
        }
        router.showDiscardChangesDialog { [weak self] in
            Task { @MainActor in self?.router.dismissScreen() }
        }
    }
}

extension CreateExercisePresenter {
    enum Event: LoggableEvent {
        case onAppear
        case onDisappear
        case createExerciseStart
        case createExerciseSuccess
        case createExerciseFail(error: Error)
        case editExerciseSuccess
        case editExerciseFail(error: Error)

        var eventName: String {
            switch self {
            case .onAppear: return "CreateExerciseView_Appear"
            case .onDisappear: return "CreateExerciseView_Disappear"
            case .createExerciseStart: return "CreateExercise_Start"
            case .createExerciseSuccess: return "CreateExercise_Success"
            case .createExerciseFail: return "CreateExercise_Fail"
            case .editExerciseSuccess: return "EditExercise_Success"
            case .editExerciseFail: return "EditExercise_Fail"
            }
        }

        var parameters: [String: Any]? {
            switch self {
            case .createExerciseFail(let error), .editExerciseFail(let error): return error.eventParameters
            default: return nil
            }
        }

        var type: LogType {
            switch self {
            case .createExerciseFail, .editExerciseFail: return .severe
            default: return .analytic
            }
        }
    }
}

enum CreateExerciseError: LocalizedError {
    case noCurrentUser

    var errorDescription: String? { String(localized: "No signed-in user to own the exercise") }
}
