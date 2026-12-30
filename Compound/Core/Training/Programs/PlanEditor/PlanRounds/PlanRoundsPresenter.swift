//
//  PlanRoundsPresenter.swift
//  Compound
//

import SwiftUI

@Observable
@MainActor
final class PlanRoundsPresenter {

    private let interactor: PlanEditorInteractor
    private let router: PlanEditorRouter

    let editor: PlanEditor
    let dayId: String
    let slotId: String

    private(set) var picked: Int
    private(set) var scope: PlanScope = .fromNowOn

    /// Above this many hard sets a week, each one more adds less (`MethodInfo.weeklyVolumeTiers`).
    private static let weeklyBand = 10.0...20.0

    init(interactor: PlanEditorInteractor, router: PlanEditorRouter, delegate: PlanExerciseDelegate) {
        self.interactor = interactor
        self.router = router
        self.editor = delegate.editor
        self.dayId = delegate.dayId
        self.slotId = delegate.slotId
        self.picked = delegate.editor.round(of: delegate.dayId)
    }

    func onViewAppear() { interactor.trackScreenEvent(event: Event.onAppear) }

    // MARK: - The rounds

    var exercise: WorkoutTemplateExercise? { editor.day(dayId)?.exercises.first { $0.id == slotId } }

    /// Rounds before this one are done, and stay as they were done.
    var firstOpen: Int { editor.round(of: dayId) }

    private func planned(_ round: Int) -> Int { exercise?.setTargets(forMicrocycle: round).count ?? 0 }

    /// What the round trains: an easy one leaves some out.
    func sets(_ round: Int) -> Int {
        editor.isEasy(round) ? MesocycleDeload.setCount(from: planned(round)) : planned(round)
    }

    var most: Int { (1...editor.rounds).map(sets).max() ?? 0 }

    func isDone(_ round: Int) -> Bool { editor.isActive && round < firstOpen }

    func onRoundPicked(_ round: Int) {
        picked = round
        interactor.playHaptic(option: .selection)
    }

    /// "round 3, and on"
    var reach: String {
        if isDone(picked) { return String(localized: "round \(picked), done") }
        if editor.isEasy(picked) { return String(localized: "round \(picked), the easy one") }
        return scope == .fromNowOn && picked < editor.rounds
            ? String(localized: "round \(picked), and on")
            : String(localized: "round \(picked) alone")
    }

    // MARK: - Changing them

    /// An easy round goes by the sets of the others, so it isn't set by itself.
    var canEdit: Bool { exercise != nil && !isDone(picked) && !editor.isEasy(picked) }

    var offersScope: Bool { canEdit && picked < editor.rounds }

    func scopeTitle(_ scope: PlanScope) -> String {
        scope == .fromNowOn ? String(localized: "From Here On") : String(localized: "Just This Round")
    }

    func onScopePicked(_ scope: PlanScope) { self.scope = scope }

    func canStep(_ step: Int) -> Bool {
        canEdit && (1...max(PlanTargets.mostSets, planned(picked))).contains(planned(picked) + step)
    }

    /// From here on, later rounds move by as much. For this round alone, the next keeps what it had.
    func onStepPressed(_ step: Int) {
        guard canStep(step) else { return }
        setCounts { [picked, scope] round, now in
            round == picked || (scope == .fromNowOn && round > picked) ? now + step : now
        }
    }

    /// The round the shapes below start from: the first to come that isn't easy.
    private var start: Int { editor.isEasy(firstOpen) ? min(firstOpen + 1, editor.rounds) : firstOpen }

    var isSameEveryRound: Bool {
        let base = planned(start)
        return (start...max(start, editor.rounds)).allSatisfy { planned($0) == base }
    }

    var canShape: Bool { editor.rounds > start }

    func onSamePressed() {
        let base = planned(start), first = firstOpen
        setCounts { round, now in round >= first ? base : now }
    }

    func onAddAsYouGoPressed() {
        let start = self.start, base = planned(start)
        let last = editor.isEasy(editor.rounds) ? editor.rounds - 1 : editor.rounds
        setCounts { round, now in
            guard round >= start else { return now }
            return min(PlanTargets.addingAsYouGo(from: start, last: last, round: round, base: base), max(PlanTargets.mostSets, base))
        }
    }

    private func setCounts(_ count: (Int, Int) -> Int) {
        let rounds = editor.rounds
        editor.edit(exercise: slotId, in: dayId) { $0 = PlanTargets.settingCounts(on: $0, rounds: rounds, count) }
        interactor.playHaptic(option: .selection)
    }

    /// The whole plan's easy round, not this exercise's.
    func onNoEasyRoundPressed() {
        editor.edit { $0.deload = .none }
        interactor.playHaptic(option: .selection)
    }

    // MARK: - What it comes to

    private func trained(_ day: WorkoutTemplateModel) -> WorkoutTemplateModel {
        day.trained(inRound: picked, isEasy: editor.isEasy(picked))
    }

    /// "Full Body A comes to 22 sets, ~65 min"
    var workoutText: String {
        guard let day = editor.day(dayId) else { return "" }
        let now = trained(day)
        let saved = editor.savedDay(dayId).map(trained)
        let minutes = PlanMinutes.text(of: now, saved: saved?.exercises.isEmpty == true ? nil : saved, history: interactor.workoutSessions)
        return String(localized: "\(day.name) comes to \(Format.sets(Double(now.plannedSets))), \(minutes)")
    }

    /// The muscle it trains most, over the whole round.
    private var muscle: (name: String, sets: Double)? {
        let mains = exercise?.exercise.muscleGroups.filter { $0.value == .primary }.keys.map { $0 } ?? []
        let all = MuscleVolume.targetSummaries(exercises: editor.plan.workoutTemplates.flatMap { trained($0).exercises })
        return all.filter { mains.contains($0.muscle) }
            .max { ($0.weightedTargetSets, $1.muscle.name) < ($1.weightedTargetSets, $0.muscle.name) }
            .map { ($0.muscle.name, $0.weightedTargetSets) }
    }

    /// "Chest gets 18 sets in this round"
    var muscleTitle: String? {
        muscle.map { String(localized: "\($0.name) gets \(Format.sets($0.sets)) in this round") }
    }

    /// The band is for a week, so only a round of seven days is held against it.
    var isAWeek: Bool { editor.plan.workoutTemplates.count == 7 }

    var muscleDetail: String? {
        guard isAWeek, let sets = muscle?.sets else { return nil }
        if sets > Self.weeklyBand.upperBound { return String(localized: "Above 20 a week, each one more adds less for most people.") }
        return sets >= Self.weeklyBand.lowerBound ? String(localized: "Inside 10 to 20 a week.") : String(localized: "Under 10 a week.")
    }

    func onDonePressed() { router.dismissScreen() }
}

extension PlanRoundsPresenter {
    enum Event: LoggableEvent {
        case onAppear

        var eventName: String { "PlanRoundsView_Appear" }
        var parameters: [String: Any]? { nil }
        var type: LogType { .analytic }
    }
}
