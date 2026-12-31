//
//  SwapExercisePickerPresenter.swift
//  Compound
//

import Foundation

struct SwapExerciseDelegate {
    /// The plan's substitutions for the exercise being swapped, in the plan's order.
    var alternativeIds: [String] = []
    /// The exercise being swapped, to offer what comes closest to it first. Without one, the whole library.
    var replacingId: String?
}

@Observable
@MainActor
class SwapExercisePickerPresenter {
    private let interactor: SwapExercisePickerInteractor
    private let router: SwapExercisePickerRouter
    private let delegate: SwapExerciseDelegate
    let onSelect: (ExerciseModel) -> Void

    var searchText: String = ""
    /// What comes closest to the one being swapped, and the one of them picked.
    let choices: [PlanSwapChoice]
    private(set) var pickedId: String?
    /// The whole library, to search.
    private(set) var isSearching: Bool
    let replacing: ExerciseModel?

    var picked: PlanSwapChoice? { choices.first { $0.id == pickedId } }

    /// The plan's substitutions found in the library, listed before it. An id the library no
    /// longer holds is skipped.
    var plannedAlternatives: [ExerciseModel] {
        let library = interactor.allExercises
        return delegate.alternativeIds
            .compactMap { id in library.first { $0.id == id } }
            .filter(matchesSearch)
    }

    var filteredExercises: [ExerciseModel] {
        interactor.allExercises.filter(matchesSearch)
    }

    var exerciseCount: Int { interactor.allExercises.count }

    init(
        interactor: SwapExercisePickerInteractor,
        router: SwapExercisePickerRouter,
        delegate: SwapExerciseDelegate = SwapExerciseDelegate(),
        onSelect: @escaping (ExerciseModel) -> Void
    ) {
        self.interactor = interactor
        self.router = router
        self.delegate = delegate
        self.onSelect = onSelect
        let library = interactor.allExercises
        let replacing = delegate.replacingId.flatMap { id in library.first { $0.id == id } }
        let choices = replacing.map { exercise in
            PlanSwap.choices(
                for: exercise, planned: delegate.alternativeIds,
                inWorkout: Set((interactor.activeSession?.exercises ?? []).map(\.templateId)),
                library: library, sessions: interactor.workoutSessions
            )
        } ?? []
        self.replacing = replacing
        self.choices = choices
        pickedId = choices.first { !$0.isInWorkout }?.id
        isSearching = choices.isEmpty
    }

    func onViewAppear() {
        interactor.trackScreenEvent(event: Event.onAppear(alternatives: delegate.alternativeIds.count))
    }

    func onExerciseSelected(_ exercise: ExerciseModel) {
        interactor.trackEvent(event: Event.exerciseSelected(planned: delegate.alternativeIds.contains(exercise.id)))
        onSelect(exercise)
        router.dismissScreen()
    }

    func onPicked(_ choice: PlanSwapChoice) {
        pickedId = choice.id
        interactor.playHaptic(option: .selection)
    }

    func onSwapPressed() {
        guard let picked else { return }
        onExerciseSelected(picked.exercise)
    }

    func onAnyPressed() { isSearching = true }

    func onClosestPressed() {
        searchText = ""
        isSearching = false
    }

    func onDismissPressed() {
        router.dismissScreen()
    }

    private func matchesSearch(_ exercise: ExerciseModel) -> Bool {
        searchText.isEmpty || exercise.name.localizedCaseInsensitiveContains(searchText)
    }

    enum Event: LoggableEvent {
        case onAppear(alternatives: Int)
        case exerciseSelected(planned: Bool)

        var eventName: String {
            switch self {
            case .onAppear:         return "SwapExercisePicker_Appear"
            case .exerciseSelected: return "SwapExercisePicker_Exercise_Selected"
            }
        }

        var parameters: [String: Any]? {
            switch self {
            case .onAppear(let alternatives):    return ["planned_alternatives": alternatives]
            case .exerciseSelected(let planned): return ["planned_alternative": planned]
            }
        }

        var type: LogType { .analytic }
    }
}
