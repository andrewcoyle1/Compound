//
//  PlanEditor.swift
//  Compound
//
//  A plan being edited, shared by the editor's screens: the plan, one of its workouts, an exercise, and
//  the list of what changes. Each writes to the same copy, and nothing reaches the plan itself until
//  Save. Until then the changes are kept on this iPhone, so leaving loses nothing.
//

import Foundation

@Observable
@MainActor
final class PlanEditor {

    /// What a save did, until the plan is changed again.
    struct Saved: Equatable {
        let changes: Int
        fileprivate(set) var before: Mesocycle
        /// Other plans it changed too, as they were.
        var others: [Mesocycle] = []

        static func == (lhs: Saved, rhs: Saved) -> Bool { lhs.changes == rhs.changes && lhs.before.id == rhs.before.id }
    }

    /// The plan as it is saved.
    private(set) var saved: Mesocycle
    /// The plan as it is on screen.
    private(set) var plan: Mesocycle
    /// Never saved: everything in it is new, so there are no changes to count and nothing to go back to.
    private(set) var isNew: Bool
    private(set) var changes: [PlanChange] = []
    private(set) var progress: MesocycleSchedule.Progress
    /// How many workouts the saved plan has left.
    private(set) var savedWorkoutsToGo = 0
    /// When the changes found waiting were made; nil once they are being edited again.
    private(set) var waitingSince: Date?
    private(set) var lastSave: Saved?
    private(set) var isSaving = false
    /// Where else the exercises changed here are, and the places picked to change with them.
    private(set) var twins: [PlanTwin] = []
    private(set) var pickedTwins: Set<String> = []

    /// Whether the plan is the one being followed, so that it has rounds behind it.
    var isActive: Bool { interactor.activeMesocycle?.id == plan.id }

    private let interactor: PlanEditorInteractor

    init(interactor: PlanEditorInteractor, plan: Mesocycle, isNew: Bool) {
        self.interactor = interactor
        self.saved = plan
        self.plan = plan
        self.isNew = isNew
        self.progress = MesocycleSchedule.Progress(cycles: [])
        if !isNew, let draft = interactor.planDraft(planId: plan.id) { pickUp(draft) }
        refresh()
        if changes.isEmpty { waitingSince = nil }
    }

    /// The plan may have been saved elsewhere since, with a note from a workout or on another device, so
    /// the changes are made again to the plan as it now is.
    private func pickUp(_ draft: PlanDraft) {
        for change in PlanChanges.changes(from: draft.saved, to: draft.edited, round: { _ in 1 }) {
            plan = PlanChanges.copying(change.subject, from: draft.edited, to: plan)
        }
        waitingSince = draft.changedAt
    }

    // MARK: - Editing

    func edit(_ change: (inout Mesocycle) -> Void) {
        guard !isSaving else { return }
        // A copy, because `change` may read the plan through this editor.
        var edited = plan
        change(&edited)
        edited.workoutTemplates = PlanDayNames.renumbered(edited.workoutTemplates)
        plan = edited
        lastSave = nil
        waitingSince = nil
        refresh()
        keep()
    }

    func edit(day dayId: String, _ change: (inout WorkoutTemplateModel) -> Void) {
        edit { plan in
            guard let index = plan.workoutTemplates.firstIndex(where: { $0.id == dayId }) else { return }
            change(&plan.workoutTemplates[index])
            plan.workoutTemplates[index].exercises = DefineWorkoutRules.dissolvingLoneGroups(plan.workoutTemplates[index].exercises)
        }
    }

    func edit(exercise slotId: String, in dayId: String, _ change: (inout WorkoutTemplateExercise) -> Void) {
        edit(day: dayId) { day in
            guard let index = day.exercises.firstIndex(where: { $0.id == slotId }) else { return }
            change(&day.exercises[index])
        }
    }

    func undo(_ subject: PlanChange.Subject) {
        edit { $0 = PlanChanges.copying(subject, from: saved, to: $0) }
    }

    func dropChanges() {
        edit { $0 = saved }
    }

    /// Puts an earlier version on screen as changes to look over. It is not saved by this.
    func bringBack(_ version: PlanVersion) {
        edit { $0 = version.plan }
    }

    func keepEditing() {
        waitingSince = nil
    }

    private func refresh() {
        progress = progress(of: plan)
        savedWorkoutsToGo = Self.workoutsToGo(isNew ? progress : progress(of: saved))
        changes = isNew ? [] : PlanChanges.changes(from: saved, to: plan, round: round(of:))
        twins = Self.twins(of: changes, in: plan, saved: saved, others: interactor.mesocycles.filter { $0.id != plan.id }, round: round(of:))
        pickedTwins.formIntersection(twins.map(\.id))
    }

    private func progress(of plan: Mesocycle) -> MesocycleSchedule.Progress {
        let run = interactor.activeMesocycleRun.flatMap { $0.mesocycle.id == plan.id ? $0 : nil }
        return MesocycleSchedule.progress(
            of: MesocycleSchedule.Run(
                mesocycle: plan,
                // Not followed, so nothing in it has been done.
                startedAt: run?.startedAt ?? .now,
                skips: run?.skips ?? [],
                firstMicrocycleIndex: run?.firstMicrocycleIndex ?? 0
            ),
            sessions: run == nil ? [] : interactor.workoutSessions
        )
    }

    func onTwinPressed(_ twin: PlanTwin) {
        if pickedTwins.remove(twin.id) == nil { pickedTwins.insert(twin.id) }
    }

    private static func workoutsToGo(_ progress: MesocycleSchedule.Progress) -> Int {
        progress.cycles.joined().filter(\.isOpenWorkout).count
    }

    private func keep() {
        guard !isNew else { return }
        let draft = changes.isEmpty ? nil : PlanDraft(saved: saved, edited: plan, changedAt: .now)
        interactor.keepPlanDraft(draft, planId: plan.id)
    }

    // MARK: - Saving

    /// A plan of rest days alone has nothing to train.
    var canSave: Bool {
        !isSaving && plan.workoutTemplates.contains { !$0.exercises.isEmpty }
    }

    func save() async throws {
        guard canSave else { return }
        plan.name = displayName
        isSaving = true
        defer { isSaving = false }
        try await interactor.saveMesocycle(mesocycle: plan)
        let others = try await saveTwins()
        interactor.keepPlanDraft(nil, planId: plan.id)
        if !isNew, !changes.isEmpty {
            interactor.keepPlanVersion(PlanVersion(plan: saved, replacedAt: .now), planId: plan.id)
            lastSave = Saved(changes: changes.count, before: saved, others: others)
        }
        isNew = false
        saved = plan
        waitingSince = nil
        refresh()
    }

    /// The other plans as they were.
    private func saveTwins() async throws -> [Mesocycle] {
        let picked = twins.filter { pickedTwins.contains($0.id) }
        let others = interactor.mesocycles.filter { other in picked.contains { $0.planId == other.id } }
        for other in others {
            let changed = picked.filter { $0.planId == other.id }.reduce(other) { $0.taking($1) }
            try await interactor.saveMesocycle(mesocycle: changed)
        }
        return others
    }

    /// Takes back the last save, all of it.
    func undoSave() async throws {
        guard let before = lastSave?.before, !isSaving else { return }
        isSaving = true
        defer { isSaving = false }
        try await interactor.saveMesocycle(mesocycle: before)
        for other in lastSave?.others ?? [] { try await interactor.saveMesocycle(mesocycle: other) }
        interactor.keepPlanVersion(nil, planId: plan.id)
        lastSave = nil
        saved = before
        plan = before
        refresh()
    }

    /// Saves the plan and follows it.
    func start() async throws {
        guard canSave else { return }
        try await save()
        try await interactor.setActiveMesocycle(mesocycleId: plan.id)
        refresh()
    }

    // MARK: - Its name

    /// Saves the name alone, at once. The other changes still wait, and nothing kept here brings the old name back.
    func rename(to name: String) async throws {
        try await interactor.renameBlock(plan.id, to: name)
        saved.name = name
        plan.name = name
        lastSave?.before.name = name
        if let draft = interactor.planDraft(planId: plan.id) {
            var was = draft.saved, edited = draft.edited
            was.name = name
            edited.name = name
            interactor.keepPlanDraft(PlanDraft(saved: was, edited: edited, changedAt: draft.changedAt), planId: plan.id)
        }
        if let version = interactor.planVersion(planId: plan.id) {
            var was = version.plan
            was.name = name
            interactor.keepPlanVersion(PlanVersion(plan: was, replacedAt: version.replacedAt), planId: plan.id)
        }
        refresh()
    }

    /// Names made from what is in it, for one the user hasn't named.
    var nameSuggestions: [PlanNames.Suggestion] {
        PlanNames.suggestions(
            for: plan.workoutTemplates,
            taken: interactor.mesocycles.filter { $0.id != plan.id }.map(\.name),
            objective: interactor.currentGoal?.objective,
            now: .now
        )
    }

    var displayName: String {
        let name = plan.name.trimmingCharacters(in: .whitespacesAndNewlines)
        return name.isEmpty ? nameSuggestions.first?.name ?? "" : name
    }

    // MARK: - Rounds

    var rounds: Int { max(plan.numMicrocycles, 1) }

    /// The round under way, from 1.
    var currentRound: Int { progress.currentCycleIndex + 1 }

    var hasRoundsBehind: Bool { isActive && currentRound > 1 }

    /// The first round a workout is still to be done in, which is the first its changes show in.
    func round(of dayId: String) -> Int {
        let cycle = progress.cycles.firstIndex { $0.contains { $0.dayPlan.id == dayId && $0.isOpenWorkout } }
        return cycle.map { $0 + 1 } ?? min(currentRound + 1, rounds)
    }

    var workoutsToGo: Int { Self.workoutsToGo(progress) }

    func isEasy(_ round: Int) -> Bool { MesocycleSchedule.isDeload(cycleIndex: round, of: plan) }

    // MARK: - What it adds up to

    func day(_ id: String) -> WorkoutTemplateModel? { plan.workoutTemplates.first { $0.id == id } }

    func savedDay(_ id: String) -> WorkoutTemplateModel? {
        isNew ? nil : saved.workoutTemplates.first { $0.id == id }
    }

    /// The workout as its next round has it.
    func next(_ day: WorkoutTemplateModel) -> WorkoutTemplateModel { day.asTrained(inRound: round(of: day.id)) }

    func sets(in day: WorkoutTemplateModel) -> Int { next(day).plannedSets }

    /// How many sets a saved workout had in the same round.
    func savedSets(of dayId: String) -> Int? {
        savedDay(dayId)?.asTrained(inRound: round(of: dayId)).plannedSets
    }

    var setsARound: Int { plan.workoutTemplates.reduce(0) { $0 + sets(in: $1) } }

    var savedSetsARound: Int { saved.workoutTemplates.reduce(0) { $0 + (savedSets(of: $1.id) ?? 0) } }

    /// "~40 min", or nil for a rest day.
    func minutes(_ day: WorkoutTemplateModel) -> String? {
        day.exercises.isEmpty ? nil : TodaysWorkoutCardPresenter.aboutText(seconds(day))
    }

    func seconds(_ day: WorkoutTemplateModel) -> TimeInterval {
        let before = savedDay(day.id).map { $0.asTrained(inRound: round(of: day.id)) }
        return PlanMinutes.seconds(of: next(day), saved: before?.exercises.isEmpty == true ? nil : before, history: interactor.workoutSessions)
    }
}
