//
//  PlanLengthPresenter.swift
//  Compound
//

import SwiftUI

@Observable
@MainActor
final class PlanLengthPresenter {

    private let interactor: PlanEditorInteractor
    private let router: PlanEditorRouter
    let editor: PlanEditor

    init(interactor: PlanEditorInteractor, router: PlanEditorRouter, delegate: PlanEditorDelegate) {
        self.interactor = interactor
        self.router = router
        self.editor = delegate.editor
    }

    func onViewAppear() { interactor.trackScreenEvent(event: Event.onAppear) }

    func onStepPressed(_ step: Int) {
        guard editor.canStepRounds(step) else { return }
        editor.stepRounds(step)
        interactor.playHaptic(option: .selection)
    }

    /// "18 workouts to go, 6 more than before"
    var workoutsText: String {
        let count = editor.workoutsToGo
        let more = count - editor.savedWorkoutsToGo
        let text = editor.isActive ? String(localized: "\(count) workouts to go") : String(localized: "\(count) workouts")
        guard !editor.isNew, more != 0 else { return text }
        return more > 0
            ? String(localized: "\(text), \(more) more than before")
            : String(localized: "\(text), \(-more) fewer than before")
    }

    var limitText: String? {
        guard editor.hasRoundsBehind else { return nil }
        return String(localized: "Round \(editor.currentRound) is under way, so that is the shortest it can be.")
    }

    /// An easy first round can't be asked for once it is behind.
    var easyRounds: [DeloadType] {
        editor.hasRoundsBehind && editor.plan.deload != .start ? [.end, .none] : [.end, .start, .none]
    }

    func onEasyRoundPicked(_ deload: DeloadType) {
        guard deload != editor.plan.deload else { return }
        editor.edit { $0.deload = deload }
    }

    func onPhasesChanged(_ isOn: Bool) {
        editor.edit { $0.periodisation = isOn }
    }

    func onDonePressed() { router.dismissScreen() }
}

extension PlanLengthPresenter {
    enum Event: LoggableEvent {
        case onAppear

        var eventName: String { "PlanLengthView_Appear" }
        var parameters: [String: Any]? { nil }
        var type: LogType { .analytic }
    }
}
