//
//  PlanPresenter.swift
//  Compound
//

import SwiftUI

@Observable
@MainActor
final class PlanPresenter {

    private let interactor: PlanEditorInteractor
    private let router: PlanEditorRouter
    /// Resumes onboarding, when the plan is made there.
    private let onComplete: (@Sendable () -> Void)?

    let editor: PlanEditor

    /// The workout being moved, while the order is being changed.
    private(set) var movingId: String?

    private let meantGaps: MeantGaps

    init(
        interactor: PlanEditorInteractor,
        router: PlanEditorRouter,
        plan: Mesocycle,
        isNew: Bool,
        onComplete: (@Sendable () -> Void)? = nil,
        defaults: UserDefaults = .standard
    ) {
        self.meantGaps = MeantGaps(defaults: defaults)
        self.interactor = interactor
        self.router = router
        self.onComplete = onComplete
        self.editor = PlanEditor(interactor: interactor, plan: plan, isNew: isNew)
    }

    func onViewAppear() { interactor.trackScreenEvent(event: Event.onAppear) }
    func onViewDisappear() { interactor.trackEvent(event: Event.onDisappear) }

    // MARK: - What it says

    var subtitle: String {
        if editor.lastSave != nil { return String(localized: "saved just now") }
        if movingId != nil { return String(localized: "tap one to pick it, then move it") }
        if editor.isNew { return String(localized: "tap a day to fill it") }
        if editor.isActive, editor.waitingSince != nil { return String(localized: "round \(editor.currentRound) of \(editor.rounds)") }
        return editor.isActive ? String(localized: "changes start next workout") : String(localized: "nothing is saved until you save")
    }

    /// Changes left here before, not picked up again yet.
    var waitingText: String? {
        guard let since = editor.waitingSince else { return nil }
        let isToday = Calendar.current.isDateInToday(since)
        let when = isToday ? since.formatted(date: .omitted, time: .shortened) : since.formatted(.dateTime.day().month(.wide))
        return isToday
            ? String(localized: "You left them at \(when). Your plan hasn’t changed.")
            : String(localized: "You left them on \(when). Your plan hasn’t changed.")
    }

    func detail(_ day: WorkoutTemplateModel) -> String? {
        if !editor.isNew, editor.savedDay(day.id) == nil { return String(localized: "new") }
        if let before = editor.savedSets(of: day.id), before != editor.sets(in: day) { return String(localized: "was \(before) sets") }
        guard editor.isActive, let next = editor.progress.next else { return nil }
        if next.dayPlan.id == day.id { return String(localized: "next up") }
        return editor.round(of: day.id) > editor.currentRound ? String(localized: "done this round") : nil
    }

    /// "Calves and Abs are left out"
    var gapsText: String? {
        guard movingId == nil else { return nil }
        let names = meantGaps.leftOut(of: editor.plan).map(\.name)
        guard !names.isEmpty else { return nil }
        return names.count > 3
            ? String(localized: "\(names.count) muscles are left out")
            : String(localized: "Left out: \(names.formatted(.list(type: .and)))")
    }

    func onGapsPressed() { router.showPlanGapsView(delegate: PlanEditorDelegate(editor: editor)) }

    // MARK: - The one thing to do

    enum Main { case keepEditing, save, start, add, done, doneMoving }

    var main: Main {
        if movingId != nil { return .doneMoving }
        if editor.waitingSince != nil { return .keepEditing }
        if !editor.isNew, !editor.changes.isEmpty { return .save }
        if !editor.isActive { return .start }
        return editor.lastSave == nil ? .add : .done
    }

    var isMainEnabled: Bool {
        switch main {
        case .save, .start: return editor.canSave
        default: return !editor.isSaving
        }
    }

    func onMainPressed() async {
        switch main {
        case .keepEditing: editor.keepEditing()
        case .save: await save()
        // A new plan has a name by now, to keep or change on the way out.
        case .start where editor.isNew:
            router.showPlanNameView(delegate: PlanNameDelegate(editor: editor) { [weak self] in try await self?.startAndGoOn() })
        case .start: await start()
        case .add: onAddPressed()
        case .done: router.dismissEnvironment()
        case .doneMoving: movingId = nil
        }
    }

    private func save() async {
        interactor.trackEvent(event: Event.saveStart)
        do {
            try await editor.save()
            interactor.trackEvent(event: Event.saveSuccess)
            interactor.playHaptic(option: .success)
        } catch {
            interactor.trackEvent(event: Event.saveFail(error: error))
            interactor.playHaptic(option: .error)
            router.showAlert(title: String(localized: "Unable to Save Mesocycle"), error: error)
        }
    }

    private func start() async {
        do {
            try await startAndGoOn()
        } catch {
            router.showAlert(title: String(localized: "Unable to Activate Mesocycle"), error: error)
        }
    }

    /// Throws to the page that asked, which is the one that can say so.
    private func startAndGoOn() async throws {
        interactor.trackEvent(event: Event.activateStart)
        do {
            try await editor.start()
            interactor.trackEvent(event: Event.activateSuccess)
            interactor.playHaptic(option: .success)
            if let onComplete { onComplete() } else { router.dismissEnvironment() }
        } catch {
            interactor.trackEvent(event: Event.activateFail(error: error))
            interactor.playHaptic(option: .error)
            throw error
        }
    }

    /// Onboarding goes on only from a plan that is started.
    var canSaveWithoutStarting: Bool { editor.isNew && onComplete == nil && editor.canSave }

    func onSaveWithoutStartingPressed() async {
        await save()
        if !editor.isNew { router.dismissEnvironment() }
    }

    func onUndoSavePressed() async {
        interactor.trackEvent(event: Event.undoSave)
        do {
            try await editor.undoSave()
            interactor.playHaptic(option: .success)
        } catch {
            interactor.playHaptic(option: .error)
            router.showAlert(title: String(localized: "Unable to Save Mesocycle"), error: error)
        }
    }

    // MARK: - The changes

    func onChangesPressed() { router.showPlanChangesView(delegate: PlanEditorDelegate(editor: editor)) }

    func onDropPressed() {
        editor.dropChanges()
        interactor.playHaptic(option: .selection)
    }

    /// The plan before its last save, to go back to.
    var earlierVersion: PlanVersion? {
        editor.isNew || editor.lastSave != nil ? nil : interactor.planVersion(planId: editor.plan.id)
    }

    /// It comes back as changes to look over, so nothing is lost by looking.
    func onEarlierVersionPressed() {
        guard let version = earlierVersion else { return }
        interactor.trackEvent(event: Event.broughtBack)
        editor.bringBack(version)
        onChangesPressed()
    }

    // MARK: - Its workouts

    func onDayPressed(_ day: WorkoutTemplateModel) {
        guard movingId == nil else {
            movingId = day.id
            return
        }
        router.showPlanWorkoutView(delegate: PlanWorkoutDelegate(editor: editor, dayId: day.id))
    }

    func onAddPressed() { router.showPlanAddDayView(delegate: PlanEditorDelegate(editor: editor)) }

    func onMovePressed(_ day: WorkoutTemplateModel) { movingId = day.id }

    func onChangeOrderPressed() { movingId = editor.plan.workoutTemplates.first?.id }

    var movingPlace: Int? { editor.plan.workoutTemplates.firstIndex { $0.id == movingId } }

    func onStepPressed(_ step: Int) {
        guard let place = movingPlace else { return }
        move(from: place, to: place + step)
    }

    func onDropped(_ draggedId: String, on day: WorkoutTemplateModel) {
        let days = editor.plan.workoutTemplates
        guard let from = days.firstIndex(where: { $0.id == draggedId }), let target = days.firstIndex(where: { $0.id == day.id }) else { return }
        move(from: from, to: target)
    }

    private func move(from: Int, to target: Int) {
        guard editor.plan.workoutTemplates.indices.contains(target) else { return }
        editor.edit { plan in
            let day = plan.workoutTemplates.remove(at: from)
            plan.workoutTemplates.insert(day, at: target)
        }
        interactor.playHaptic(option: .selection)
    }

    var canTakeOut: Bool { editor.plan.workoutTemplates.count > 1 }

    func onTakeOutPressed(_ dayId: String) {
        guard canTakeOut else { return }
        editor.edit { $0.workoutTemplates.removeAll { $0.id == dayId } }
    }

    /// Workouts taken out, which stay dashed in their places until Save.
    var takenOut: [WorkoutTemplateModel] {
        guard !editor.isNew else { return [] }
        return editor.saved.workoutTemplates.filter { editor.day($0.id) == nil }
    }

    func onPutBackPressed(_ day: WorkoutTemplateModel) { editor.undo(.day(day.id)) }

    // MARK: - The plan itself

    func onLengthPressed() { router.showPlanLengthView(delegate: PlanEditorDelegate(editor: editor)) }

    func onRoundsPressed(_ step: Int) { editor.stepRounds(step) }

    func onNamePressed() { router.showPlanNameView(delegate: PlanNameDelegate(editor: editor)) }

    /// The saved plan, not the changes still waiting.
    func onSharePressed() {
        router.showShareToFollowerView(delegate: ShareToFollowerDelegate(payload: .mesocycle(editor.saved)))
    }

    func onClosePressed() { router.dismissEnvironment() }

    func onDeletePressed() {
        router.showConfirmationDialog(
            title: String(localized: "Delete Mesocycle?"),
            subtitle: String(localized: "“\(editor.saved.name)” will be deleted. This can't be undone.")
        ) {
            AnyView(
                VStack {
                    Button("Delete Mesocycle", role: .destructive) { Task { await self.deletePlan() } }
                    Button("Cancel", role: .cancel) { }
                }
            )
        }
    }

    func deletePlan() async {
        interactor.trackEvent(event: Event.deleteStart)
        do {
            try await interactor.deleteMesocycle(mesocycleId: editor.plan.id)
            interactor.trackEvent(event: Event.deleteSuccess)
            interactor.playHaptic(option: .success)
            router.dismissEnvironment()
        } catch {
            interactor.trackEvent(event: Event.deleteFail(error: error))
            interactor.playHaptic(option: .error)
            router.showAlert(title: String(localized: "Unable to Delete Mesocycle"), error: error)
        }
    }
}

extension PlanPresenter {
    enum Event: LoggableEvent {
        case onAppear
        case onDisappear
        case activateStart
        case activateSuccess
        case activateFail(error: Error)
        case deleteStart
        case deleteSuccess
        case deleteFail(error: Error)
        case saveStart
        case saveSuccess
        case saveFail(error: Error)
        case undoSave
        case broughtBack

        /// The names the screen before this one had, so that its figures carry on.
        var eventName: String {
            switch self {
            case .onAppear: return "ProgramDesignView_Appear"
            case .onDisappear: return "ProgramDesignView_Disappear"
            case .activateStart: return "ProgramDesignView_Activate_Start"
            case .activateSuccess: return "ProgramDesignView_Activate_Success"
            case .activateFail: return "ProgramDesignView_Activate_Fail"
            case .deleteStart: return "ProgramDesignView_Delete_Start"
            case .deleteSuccess: return "ProgramDesignView_Delete_Success"
            case .deleteFail: return "ProgramDesignView_Delete_Fail"
            default: return saveEventName
            }
        }

        private var saveEventName: String {
            switch self {
            case .saveStart: return "ProgramDesignView_Save_Start"
            case .saveSuccess: return "ProgramDesignView_Save_Success"
            case .saveFail: return "ProgramDesignView_Save_Fail"
            case .undoSave: return "ProgramDesignView_Save_Undo"
            default: return "ProgramDesignView_BroughtBack"
            }
        }

        var parameters: [String: Any]? {
            switch self {
            case .activateFail(let error), .deleteFail(let error), .saveFail(let error): return error.eventParameters
            default: return nil
            }
        }

        var type: LogType {
            switch self {
            case .activateFail, .deleteFail, .saveFail: return .severe
            default: return .analytic
            }
        }
    }
}
