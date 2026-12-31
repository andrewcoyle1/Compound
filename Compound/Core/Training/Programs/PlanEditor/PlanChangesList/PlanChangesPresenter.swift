//
//  PlanChangesPresenter.swift
//  Compound
//

import SwiftUI

@Observable
@MainActor
final class PlanChangesPresenter {

    private let interactor: PlanEditorInteractor
    private let router: PlanEditorRouter
    let editor: PlanEditor

    init(interactor: PlanEditorInteractor, router: PlanEditorRouter, delegate: PlanEditorDelegate) {
        self.interactor = interactor
        self.router = router
        self.editor = delegate.editor
    }

    func onViewAppear() { interactor.trackScreenEvent(event: Event.onAppear) }

    /// When they start: with the next workout, whichever round that is in.
    var startText: String {
        guard editor.isActive, let next = editor.progress.next else { return String(localized: "From the plan’s first round.") }
        return String(localized: "From \(next.dayPlan.name), in round \(editor.round(of: next.dayPlan.id)).")
    }

    /// Undoing the last of them leaves nothing to list.
    func onUndoPressed(_ change: PlanChange) {
        editor.undo(change.subject)
        interactor.playHaptic(option: .selection)
        if editor.changes.isEmpty { router.dismissScreen() }
    }

    func onSavePressed() async {
        interactor.trackEvent(event: Event.saveStart(count: editor.changes.count))
        do {
            try await editor.save()
            interactor.trackEvent(event: Event.saveSuccess)
            interactor.playHaptic(option: .success)
            router.dismissScreen()
        } catch {
            interactor.trackEvent(event: Event.saveFail(error: error))
            interactor.playHaptic(option: .error)
            router.showAlert(title: String(localized: "Unable to Save Mesocycle"), error: error)
        }
    }
}

extension PlanChangesPresenter {
    enum Event: LoggableEvent {
        case onAppear
        case saveStart(count: Int)
        case saveSuccess
        case saveFail(error: Error)

        var eventName: String {
            switch self {
            case .onAppear: return "PlanChangesView_Appear"
            case .saveStart: return "PlanChangesView_Save_Start"
            case .saveSuccess: return "PlanChangesView_Save_Success"
            case .saveFail: return "PlanChangesView_Save_Fail"
            }
        }

        var parameters: [String: Any]? {
            switch self {
            case .saveStart(let count): return ["change_count": count]
            case .saveFail(let error): return error.eventParameters
            default: return nil
            }
        }

        var type: LogType {
            if case .saveFail = self { return .severe }
            return .analytic
        }
    }
}
