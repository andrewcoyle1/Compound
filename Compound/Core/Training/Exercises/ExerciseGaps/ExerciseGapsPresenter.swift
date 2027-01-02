//
//  ExerciseGapsPresenter.swift
//  Compound
//

import SwiftUI

@Observable
@MainActor
final class ExerciseGapsPresenter {
    private let interactor: ExerciseGapsInteractor
    private let router: ExerciseGapsRouter

    private(set) var isSaving = false
    private let filler: ExerciseFiller

    init(interactor: ExerciseGapsInteractor, router: ExerciseGapsRouter) {
        self.interactor = interactor
        self.router = router
        filler = ExerciseFiller(library: interactor.systemExercises)
    }

    struct Blank: Identifiable, Equatable {
        let exercise: ExerciseModel
        /// The built-in exercise it would be filled in from.
        let source: ExerciseModel?

        var id: String { exercise.id }
    }

    /// Those that can be filled in first, then those to do by hand.
    var blanks: [Blank] {
        let all = interactor.userExercises.filter { !$0.gaps.isEmpty }.map { Blank(exercise: $0, source: filler.source(for: $0)) }
        return all.filter { $0.source != nil } + all.filter { $0.source == nil }
    }

    func onViewAppear() { interactor.trackScreenEvent(event: Event.onAppear) }
    func onViewDisappear() { interactor.trackEvent(event: Event.onDisappear) }

    func onExercisePressed(_ exercise: ExerciseModel) {
        router.showEditExerciseView(delegate: EditExerciseDelegate(exercise: exercise))
    }

    func onFillPressed() {
        guard !isSaving else { return }
        isSaving = true
        Task { await fillAll() }
    }

    func fillAll() async {
        defer { isSaving = false }
        let filled = blanks.compactMap { blank in blank.source.map { blank.exercise.filled(from: $0) } }
        guard !filled.isEmpty else { return }
        do {
            try await interactor.updateOwnExercises(filled)
            interactor.trackEvent(event: Event.fillSuccess(count: filled.count))
            interactor.playHaptic(option: .success)
        } catch {
            interactor.trackEvent(event: Event.fillFail(error: error))
            interactor.playHaptic(option: .error)
            router.showSimpleAlert(title: String(localized: "Unable to Save"), subtitle: String(localized: "Please try again."))
        }
    }

    enum Event: LoggableEvent {
        case onAppear
        case onDisappear
        case fillSuccess(count: Int)
        case fillFail(error: Error)

        var eventName: String {
            switch self {
            case .onAppear: return "ExerciseGapsView_Appear"
            case .onDisappear: return "ExerciseGapsView_Disappear"
            case .fillSuccess: return "ExerciseGapsView_Fill_Success"
            case .fillFail: return "ExerciseGapsView_Fill_Fail"
            }
        }

        var parameters: [String: Any]? {
            switch self {
            case .fillSuccess(let count): return ["count": count]
            case .fillFail(let error): return error.eventParameters
            default: return nil
            }
        }

        var type: LogType {
            if case .fillFail = self { return .severe }
            return .analytic
        }
    }
}
