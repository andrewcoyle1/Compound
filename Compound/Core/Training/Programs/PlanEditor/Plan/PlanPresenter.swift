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

    /// Where the block is, when it was opened from a program, or is the one under way.
    private let opened: (macrocycle: Macrocycle, place: Int)?
    /// A program of one block, which this is the page of.
    let isPage: Bool
    private let onBlockAdded: (@MainActor (ProgramChange) -> Void)?
    /// Set when the block is being made for a program, which takes it from here.
    private let onMade: (@MainActor (Mesocycle) -> Void)?
    /// A name just saved, a start or a block added, until the next one.
    private(set) var change: ProgramChange?
    var isNaming = false

    init(
        interactor: PlanEditorInteractor,
        router: PlanEditorRouter,
        plan: Mesocycle,
        isNew: Bool,
        onComplete: (@Sendable () -> Void)? = nil,
        program: EditMesocycleDelegate? = nil,
        onMade: (@MainActor (Mesocycle) -> Void)? = nil,
        defaults: UserDefaults = .standard
    ) {
        self.meantGaps = MeantGaps(defaults: defaults)
        self.interactor = interactor
        self.router = router
        self.onComplete = onComplete
        self.onMade = onMade
        isPage = program?.onBlockAdded != nil
        onBlockAdded = program?.onBlockAdded
        if let macrocycle = program?.macrocycle, let place = program?.place {
            opened = (macrocycle, place)
        } else if !isNew, let current = interactor.currentMacrocycle, current.currentMesocycleId == plan.id {
            opened = (current, current.mesocycleIndex)
        } else {
            opened = nil
        }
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
        if editor.changes.isEmpty { return placeText }
        return editor.isActive ? String(localized: "changes start next workout") : String(localized: "nothing is saved until you save")
    }

    /// "Block 2 of 3 in Winter Strength", or "1 block, 6 rounds" for a program of its own.
    private var placeText: String {
        guard let program, !program.isSingle, let row = program.blocks.firstIndex(where: { $0.place == opened?.place }) else {
            return isPage ? program?.summary ?? "" : editor.saved.roundsText
        }
        return String(localized: "Block \(row + 1) of \(program.blocks.count) in \(program.name)")
    }

    /// The program this was opened in, as it is now.
    private var program: Program? { opened.map { interactor.program($0.macrocycle) } }

    private var isFollowed: Bool { program?.macrocycle.isFollowed ?? false }

    /// Changes left here before, not picked up again yet.
    var waitingText: String? {
        guard let since = editor.waitingSince else { return nil }
        let isToday = Calendar.current.isDateInToday(since)
        let when = isToday ? since.formatted(date: .omitted, time: .shortened) : since.formatted(.dateTime.day().month(.wide))
        return isToday
            ? String(localized: "You left them at \(when). Your block hasn’t changed.")
            : String(localized: "You left them on \(when). Your block hasn’t changed.")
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

    enum Main { case keepEditing, save, start, addToProgram, nextWorkout, whatNext, done, doneMoving }

    var main: Main {
        if movingId != nil { return .doneMoving }
        if editor.waitingSince != nil { return .keepEditing }
        if !editor.isNew, !editor.changes.isEmpty { return .save }
        if editor.isNew { return onMade == nil ? .start : .addToProgram }
        if isPage, isFollowed { return interactor.endedBlock == nil ? .nextWorkout : .whatNext }
        if let program, !program.isSingle { return .done }
        return editor.isActive && !isPage ? .done : .start
    }

    var isMainEnabled: Bool {
        switch main {
        case .save, .start, .addToProgram: return editor.canSave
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
        case .start: start()
        case .addToProgram: await addToProgram()
        case .nextWorkout: showNextWorkout()
        case .whatNext:
            change = nil
            router.showBlockEndView()
        case .done: router.dismissEnvironment()
        case .doneMoving: movingId = nil
        }
    }

    private func save() async {
        interactor.trackEvent(event: Event.saveStart)
        do {
            try await editor.save()
            interactor.trackEvent(event: Event.saveSuccess)
            change = nil
            interactor.playHaptic(option: .success)
        } catch {
            interactor.trackEvent(event: Event.saveFail(error: error))
            interactor.playHaptic(option: .error)
            router.showAlert(title: String(localized: "Unable to Save Block"), error: error)
        }
    }

    /// Asks where. A block that is no program of its own yet becomes one as it starts.
    private func start() {
        guard let userId = interactor.userId else { return }
        change = nil
        let block = editor.saved
        let program = opened?.macrocycle ?? Program.single(of: block.id, in: interactor.macrocycles)
            ?? Macrocycle(authorId: userId, name: block.name, mesocycleIds: [block.id], status: .notStarted)
        router.showProgramStartView(delegate: ProgramStartDelegate(macrocycle: interactor.program(program).macrocycle) { [weak self] change in
            guard let self else { return }
            if isPage { self.change = change } else { router.dismissEnvironment() }
        })
    }

    private func addToProgram() async {
        await save()
        if !editor.isNew { onMade?(editor.saved) }
    }

    private func showNextWorkout() {
        let delegate = WorkoutTemplateDetailDelegate(
            nextIn: interactor.activeMesocycleRun, sessions: interactor.workoutSessions, ask: interactor.lighterAsk
        ) { [weak self] in
            Task { @MainActor in self?.router.showWorkoutTrackerView() }
        }
        guard let delegate else { return }
        change = nil
        router.showWorkoutTemplateDetailView(delegate: delegate)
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
    var canSaveWithoutStarting: Bool { editor.isNew && onComplete == nil && onMade == nil && editor.canSave }

    func onSaveWithoutStartingPressed() async {
        await save()
        guard !editor.isNew else { return }
        // The block is saved by now, so a program that fails to save loses nothing: the block is in Your Blocks.
        do {
            _ = try await interactor.programOfBlock(editor.saved)
        } catch {
            interactor.trackEvent(event: Event.saveFail(error: error))
        }
        router.dismissEnvironment()
    }

    func onUndoSavePressed() async {
        interactor.trackEvent(event: Event.undoSave)
        do {
            try await editor.undoSave()
            interactor.playHaptic(option: .success)
        } catch {
            interactor.playHaptic(option: .error)
            router.showAlert(title: String(localized: "Unable to Save Block"), error: error)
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

    /// A new plan's name, or a saved one's color: that one's name is changed where it stands.
    func onNamePressed() { router.showPlanNameView(delegate: PlanNameDelegate(editor: editor)) }

    func onRenamePressed() {
        change = nil
        isNaming = true
    }

    /// The other programs the name shows in too.
    var othersWithName: [String] {
        editor.isNew ? [] : interactor.otherPrograms(with: editor.plan.id, than: opened?.macrocycle.id)
    }

    func onRenamed(_ name: String) async {
        guard !editor.isNew else {
            editor.edit { $0.name = name }
            return
        }
        let before = editor.saved.name
        do {
            try await editor.rename(to: name)
            interactor.trackEvent(event: Event.renamed)
            interactor.playHaptic(option: .success)
            change = ProgramChange(kind: .renamed) { [editor] in try await editor.rename(to: before) }
        } catch {
            fail(error)
        }
    }

    func onUndoChangePressed() async {
        guard let change else { return }
        do {
            try await change.undo()
            self.change = nil
            interactor.playHaptic(option: .success)
        } catch {
            fail(error)
        }
    }

    private func fail(_ error: Error) {
        interactor.trackEvent(event: Event.saveFail(error: error))
        interactor.playHaptic(option: .error)
        router.showAlert(title: String(localized: "Unable to Save Block"), error: error)
    }

    // MARK: - The program it is

    func onAddBlockPressed() {
        change = nil
        router.showNewProgramView(delegate: NewProgramDelegate(purpose: .block(onPicked: { [weak self] mesocycle in
            Task { await self?.addBlock(mesocycle) }
        })))
    }

    func addBlock(_ mesocycle: Mesocycle) async {
        guard let program else { return }
        let before = interactor.programSnapshot
        do {
            try await interactor.saveMacrocycle(program.macrocycle.addingBlock(mesocycle.id))
            interactor.playHaptic(option: .success)
            onBlockAdded?(ProgramChange(kind: .added) { [interactor] in try await interactor.putBackPrograms(before) })
        } catch {
            fail(error)
        }
    }

    func onStartAgainPressed() { start() }

    var canStartAgain: Bool { isPage && isFollowed }

    func onInfoPressed() { router.showProgramWords() }

    /// The saved plan, not the changes still waiting.
    func onSharePressed() {
        router.showShareToFollowerView(delegate: ShareToFollowerDelegate(payload: .mesocycle(editor.saved)))
    }

    func onClosePressed() { router.dismissEnvironment() }

    func onDeletePressed() {
        if isPage, let program {
            router.showDeleteProgramAlert(program) { [weak self] in await self?.deleteProgram(program) }
            return
        }
        router.showConfirmationDialog(
            title: String(localized: "Delete Block?"),
            subtitle: String(localized: "“\(editor.saved.name)” will be deleted. This can't be undone.")
        ) {
            AnyView(
                VStack {
                    Button("Delete Block", role: .destructive) { Task { await self.deletePlan() } }
                    Button("Cancel", role: .cancel) { }
                }
            )
        }
    }

    private func deleteProgram(_ program: Program) async {
        interactor.trackEvent(event: Event.deleteStart)
        do {
            try await interactor.deleteProgram(program.macrocycle)
            interactor.trackEvent(event: Event.deleteSuccess)
            interactor.playHaptic(option: .success)
            router.dismissScreen()
        } catch {
            interactor.trackEvent(event: Event.deleteFail(error: error))
            interactor.playHaptic(option: .error)
            router.showAlert(title: String(localized: "Unable to Delete Program"), error: error)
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
            router.showAlert(title: String(localized: "Unable to Delete Block"), error: error)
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
        case renamed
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
            case .renamed: return "ProgramDesignView_Renamed"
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
