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
    /// What it was called when the page opened, to put back.
    let openedName: String

    init(interactor: PlanEditorInteractor, router: PlanEditorRouter, delegate: PlanNameDelegate) {
        self.interactor = interactor
        self.router = router
        self.delegate = delegate
        self.editor = delegate.editor
        self.openedName = delegate.editor.displayName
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

    var canPutBack: Bool { !editor.isNew && editor.displayName != openedName }

    func onPutBackPressed() { name = openedName }

    /// "6 rounds, 5 workouts each"
    var detail: String {
        let workouts = editor.plan.workoutTemplates.count { !$0.exercises.isEmpty }
        let rounds = String(localized: "\(editor.rounds) rounds"), each = String(localized: "\(workouts) workouts")
        return String(localized: "\(rounds), \(each) each")
    }

    /// Finished workouts go by the plan's id, so a new name reaches them too.
    var finishedText: String? {
        let count = interactor.workoutSessions.count { $0.mesocycleId == editor.plan.id && $0.isFinishedWorkout }
        guard !editor.isNew, count > 0 else { return nil }
        return String(localized: "Your \(count) finished workouts stay in it.")
    }

    // MARK: - Its color

    /// The plan's own is offered too when it isn't one of these.
    var colours: [Color] {
        let hex = editor.plan.colour
        let isListed = PlanLook.colours.contains { isSame(PlanLook.hex($0), hex) }
        return isListed ? PlanLook.colours : [Color(hex: hex)] + PlanLook.colours
    }

    func isPicked(_ colour: Color) -> Bool { isSame(PlanLook.hex(colour), editor.plan.colour) }

    private func isSame(_ first: String, _ second: String) -> Bool { first.caseInsensitiveCompare(second) == .orderedSame }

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
            router.showAlert(title: String(localized: "Unable to Activate Mesocycle"), error: error)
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
