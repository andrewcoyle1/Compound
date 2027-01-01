//
//  PlanNamePresenter.swift
//  Compound
//

import SwiftUI

struct PlanNameDelegate {
    let editor: PlanEditor
    /// Set when this is a new plan's last step, which starts it.
    var onStart: (@MainActor () async throws -> Void)?
}

@Observable
@MainActor
final class PlanNamePresenter {

    private let interactor: PlanEditorInteractor
    private let router: PlanEditorRouter
    private let delegate: PlanNameDelegate
    let editor: PlanEditor

    init(interactor: PlanEditorInteractor, router: PlanEditorRouter, delegate: PlanNameDelegate) {
        self.interactor = interactor
        self.router = router
        self.delegate = delegate
        self.editor = delegate.editor
    }

    func onViewAppear() { interactor.trackScreenEvent(event: Event.onAppear) }

    // MARK: - Its name

    /// Empty for a plan that goes by what is in it.
    var name: String {
        get { editor.plan.name }
        set { editor.edit { $0.name = newValue } }
    }

    var suggestions: [PlanNames.Suggestion] { editor.nameSuggestions }

    func isPicked(_ suggestion: PlanNames.Suggestion) -> Bool { suggestion.name == editor.displayName }

    /// Words of the user's own.
    var isOwn: Bool { !suggestions.contains(where: isPicked) }

    func onSuggestionPicked(_ suggestion: PlanNames.Suggestion) {
        name = suggestion.name
        interactor.playHaptic(option: .selection)
    }

    /// A saved block's name is changed where it stands, so this page is then for its color alone.
    var isNamed: Bool { !editor.isNew }

    /// "6 rounds, 5 workouts each"
    var detail: String {
        let workouts = editor.plan.workoutTemplates.count { !$0.exercises.isEmpty }
        let rounds = String(localized: "\(editor.rounds) rounds"), each = String(localized: "\(workouts) workouts")
        return String(localized: "\(rounds), \(each) each")
    }

    // MARK: - Its color

    /// The plan's own is offered too when it isn't one of these.
    var colours: [Color] {
        let hex = editor.plan.colour
        let isListed = PlanLook.colours.contains { PlanLook.isColour($0, hex) }
        return isListed ? PlanLook.colours : [Color(hex: hex)] + PlanLook.colours
    }

    func isPicked(_ colour: Color) -> Bool { PlanLook.isColour(colour, editor.plan.colour) }

    func onColourPicked(_ colour: Color) {
        guard !isPicked(colour) else { return }
        editor.edit { $0.colour = PlanLook.hex(colour) }
        interactor.playHaptic(option: .selection)
    }

    // MARK: - On from here

    var isStarting: Bool { delegate.onStart != nil }

    var canGoOn: Bool { !isStarting || editor.canSave }

    func onMainPressed() async {
        guard let onStart = delegate.onStart else { return router.dismissScreen() }
        do {
            try await onStart()
        } catch {
            router.showAlert(title: String(localized: "Unable to Start Program"), error: error)
        }
    }
}

extension PlanNamePresenter {
    enum Event: LoggableEvent {
        case onAppear

        var eventName: String { "PlanNameView_Appear" }
        var parameters: [String: Any]? { nil }
        var type: LogType { .analytic }
    }
}
