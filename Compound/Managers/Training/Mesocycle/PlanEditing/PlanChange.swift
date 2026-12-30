//
//  PlanChange.swift
//  Compound
//
//  What differs between the saved plan and the one being edited, one change at a time. Each names
//  what it is about, and taking it back copies that one thing from the saved plan, so nothing has to
//  remember how a change was made. Pure.
//

import Foundation

struct PlanChange: Identifiable, Equatable {

    /// What a change is about.
    enum Subject: Hashable {
        case exercise(dayId: String, slotId: String)
        /// The order of a workout's exercises.
        case order(dayId: String)
        /// A workout or rest day added, taken out or renamed.
        case day(String)
        case dayOrder
        case rounds
        case easyRound
        case phases
        case name
        case look
    }

    let subject: Subject
    /// What it is about: "T-Bar Row".
    let title: String
    /// What it is now: "4 × 8–12".
    let now: String
    /// "was 3 × 8–12", or "round 3 only, was 3 × 8–12".
    let detail: String

    var id: Subject { subject }
}

enum PlanChanges {

    /// Everything in `edited` that differs from `saved`, workouts in order and then the plan itself.
    /// `round` is the first round a workout's changes show in.
    static func changes(from saved: Mesocycle, to edited: Mesocycle, round: (_ dayId: String) -> Int) -> [PlanChange] {
        var changes: [PlanChange] = []
        for day in edited.workoutTemplates {
            guard let before = saved.workoutTemplates.first(where: { $0.id == day.id }) else {
                changes.append(added(day))
                continue
            }
            changes += self.changes(from: before, to: day, round: round(day.id), rounds: edited.numMicrocycles)
        }
        for day in saved.workoutTemplates where !edited.workoutTemplates.contains(where: { $0.id == day.id }) {
            changes.append(PlanChange(
                subject: .day(day.id), title: day.name, now: String(localized: "Taken out"), detail: contents(of: day)
            ))
        }
        return changes + planChanges(from: saved, to: edited)
    }

    /// `target` with what `subject` is about as it is in `source`.
    ///
    /// From the saved plan onto the edited one, this takes a change back. From the edited plan onto a
    /// newer saved one, it makes the change again.
    static func copying(_ subject: PlanChange.Subject, from source: Mesocycle, to target: Mesocycle) -> Mesocycle {
        var result = target
        switch subject {
        case .exercise(let dayId, let slotId):
            guard let from = source.workoutTemplates.first(where: { $0.id == dayId }),
                  let index = result.workoutTemplates.firstIndex(where: { $0.id == dayId }) else { return target }
            let copied = copying(slotId, from: from.exercises, to: result.workoutTemplates[index].exercises)
            let exercises = rejoining(slotId, from: from.exercises, in: copied)
            result.workoutTemplates[index].exercises = DefineWorkoutRules.dissolvingLoneGroups(exercises)
        case .order(let dayId):
            guard let from = source.workoutTemplates.first(where: { $0.id == dayId }),
                  let index = result.workoutTemplates.firstIndex(where: { $0.id == dayId }) else { return target }
            result.workoutTemplates[index].exercises = ordered(result.workoutTemplates[index].exercises, like: from.exercises)
        case .day(let dayId):
            result.workoutTemplates = copyingDay(dayId, from: source.workoutTemplates, to: result.workoutTemplates)
        case .dayOrder:
            result.workoutTemplates = ordered(result.workoutTemplates, like: source.workoutTemplates)
        case .rounds, .easyRound, .phases, .name, .look:
            copyPlan(subject, from: source, to: &result)
        }
        return result
    }
}

// MARK: - Finding changes

private extension PlanChanges {

    static func changes(from saved: WorkoutTemplateModel, to edited: WorkoutTemplateModel, round: Int, rounds: Int) -> [PlanChange] {
        var changes: [PlanChange] = []
        if saved.name != edited.name, !PlanDayNames.isDefault(edited.name) {
            changes.append(PlanChange(
                subject: .day(edited.id), title: edited.name, now: String(localized: "New name"), detail: was(saved.name)
            ))
        }
        for exercise in edited.exercises {
            let subject = PlanChange.Subject.exercise(dayId: edited.id, slotId: exercise.id)
            guard let before = saved.exercises.first(where: { $0.id == exercise.id }) else {
                changes.append(PlanChange(
                    subject: subject,
                    title: exercise.exercise.name,
                    now: PlanTargets.text(exercise.setTargets(forMicrocycle: round)),
                    detail: String(localized: "added to \(edited.name)")
                ))
                continue
            }
            if let change = change(subject, from: before, to: exercise, round: round, rounds: rounds) { changes.append(change) }
        }
        for exercise in saved.exercises where !edited.exercises.contains(where: { $0.id == exercise.id }) {
            changes.append(PlanChange(
                subject: .exercise(dayId: edited.id, slotId: exercise.id),
                title: exercise.exercise.name,
                now: String(localized: "Taken out"),
                detail: was(PlanTargets.text(exercise.setTargets(forMicrocycle: round)))
            ))
        }
        if isReordered(saved.exercises, edited.exercises) {
            changes.append(PlanChange(
                subject: .order(dayId: edited.id),
                title: edited.name,
                now: String(localized: "New order"),
                detail: edited.exercises.map(\.exercise.name).joined(separator: ", ")
            ))
        }
        return changes
    }

    static func change(
        _ subject: PlanChange.Subject,
        from saved: WorkoutTemplateExercise,
        to edited: WorkoutTemplateExercise,
        round: Int,
        rounds: Int
    ) -> PlanChange? {
        guard !PlanTargets.isSame(saved, edited) else { return nil }
        let now = edited.setTargets(forMicrocycle: round)
        let before = saved.setTargets(forMicrocycle: round)
        let nowText = PlanTargets.text(now)
        guard saved.exercise.id == edited.exercise.id else {
            return PlanChange(subject: subject, title: edited.exercise.name, now: nowText, detail: String(localized: "instead of \(saved.exercise.name)"))
        }
        guard !PlanTargets.isSame(now, before) else {
            return PlanChange(subject: subject, title: edited.exercise.name, now: nowText, detail: otherDetail(from: saved, to: edited))
        }
        let detail: String
        if nowText == PlanTargets.text(before) {
            detail = String(localized: "how its sets are done")
        } else if isOnly(round, from: saved, to: edited, rounds: rounds) {
            detail = String(localized: "round \(round) only, was \(PlanTargets.text(before))")
        } else {
            detail = was(PlanTargets.text(before))
        }
        return PlanChange(subject: subject, title: edited.exercise.name, now: nowText, detail: detail)
    }

    /// The targets this round are as they were, so it is a later round or something beside them.
    static func otherDetail(from saved: WorkoutTemplateExercise, to edited: WorkoutTemplateExercise) -> String {
        if saved.supersetGroupId != edited.supersetGroupId {
            return edited.supersetGroupId == nil ? String(localized: "no longer a superset") : String(localized: "as a superset")
        }
        if saved.restSeconds != edited.restSeconds { return String(localized: "a new rest time") }
        if saved.notes != edited.notes { return String(localized: "a new note") }
        if saved.setTargetsByMicrocycle.count != edited.setTargetsByMicrocycle.count { return String(localized: "new targets in later rounds") }
        return String(localized: "how its sets are done")
    }

    static func planChanges(from saved: Mesocycle, to edited: Mesocycle) -> [PlanChange] {
        var changes: [PlanChange] = []
        if isReordered(saved.workoutTemplates, edited.workoutTemplates) {
            changes.append(PlanChange(
                subject: .dayOrder,
                title: String(localized: "Workouts"),
                now: String(localized: "New order"),
                detail: edited.workoutTemplates.map(\.name).joined(separator: ", ")
            ))
        }
        if saved.numMicrocycles != edited.numMicrocycles {
            changes.append(PlanChange(
                subject: .rounds,
                title: String(localized: "How long"),
                now: String(localized: "\(edited.numMicrocycles) rounds"),
                detail: was(saved.numMicrocycles.formatted())
            ))
        }
        if saved.deload != edited.deload {
            changes.append(PlanChange(
                subject: .easyRound, title: String(localized: "The easy round"), now: edited.deload.planTitle, detail: was(saved.deload.planTitle)
            ))
        }
        if saved.periodisation != edited.periodisation {
            changes.append(PlanChange(
                subject: .phases,
                title: String(localized: "Phases"),
                now: edited.periodisation ? String(localized: "On") : String(localized: "Off"),
                detail: was(saved.periodisation ? String(localized: "On") : String(localized: "Off"))
            ))
        }
        if saved.name != edited.name {
            changes.append(PlanChange(subject: .name, title: edited.name, now: String(localized: "New name"), detail: was(saved.name)))
        }
        if saved.icon != edited.icon || saved.colour != edited.colour {
            changes.append(PlanChange(
                subject: .look, title: edited.name, now: String(localized: "New look"), detail: String(localized: "its color and icon")
            ))
        }
        return changes
    }

    static func added(_ day: WorkoutTemplateModel) -> PlanChange {
        PlanChange(subject: .day(day.id), title: day.name, now: String(localized: "Added"), detail: contents(of: day))
    }

    static func contents(of day: WorkoutTemplateModel) -> String {
        day.exercises.isEmpty ? String(localized: "a rest day") : Format.sets(Double(day.plannedSets))
    }

    static func was(_ value: String) -> String {
        String(localized: "was \(value)", comment: "What something in a plan was before it was changed: was 3 × 8–12.")
    }

    /// Whether the round after goes back to what it was.
    static func isOnly(_ round: Int, from saved: WorkoutTemplateExercise, to edited: WorkoutTemplateExercise, rounds: Int) -> Bool {
        guard round < rounds else { return false }
        return PlanTargets.isSame(edited.setTargets(forMicrocycle: round + 1), saved.setTargets(forMicrocycle: round + 1))
    }

    /// Whether what is in both is in another order. Adding and taking out are changes of their own.
    static func isReordered<Item: Identifiable>(_ first: [Item], _ second: [Item]) -> Bool {
        let firstIds = first.map(\.id), secondIds = second.map(\.id)
        return firstIds.filter(secondIds.contains) != secondIds.filter(firstIds.contains)
    }
}

// MARK: - Copying

private extension PlanChanges {

    static func copyPlan(_ subject: PlanChange.Subject, from source: Mesocycle, to target: inout Mesocycle) {
        switch subject {
        case .rounds: target.numMicrocycles = source.numMicrocycles
        case .easyRound: target.deload = source.deload
        case .phases: target.periodisation = source.periodisation
        case .name: target.name = source.name
        case .look:
            target.icon = source.icon
            target.colour = source.colour
        case .exercise, .order, .day, .dayOrder: break
        }
    }

    static func copying(_ slotId: String, from source: [WorkoutTemplateExercise], to target: [WorkoutTemplateExercise]) -> [WorkoutTemplateExercise] {
        var result = target
        let index = result.firstIndex { $0.id == slotId }
        guard let place = source.firstIndex(where: { $0.id == slotId }) else {
            if let index { result.remove(at: index) }
            return result
        }
        if let index {
            result[index] = source[place]
        } else {
            result.insert(source[place], at: self.place(of: place, in: source, among: result))
        }
        return result
    }

    /// Taking one out of a pair ends their superset, so putting it back joins the other to it again.
    static func rejoining(_ slotId: String, from source: [WorkoutTemplateExercise], in target: [WorkoutTemplateExercise]) -> [WorkoutTemplateExercise] {
        guard let group = source.first(where: { $0.id == slotId })?.supersetGroupId else { return target }
        let members = Set(source.filter { $0.supersetGroupId == group }.map(\.id))
        return target.map { exercise in
            guard members.contains(exercise.id), exercise.supersetGroupId == nil else { return exercise }
            var result = exercise
            result.supersetGroupId = group
            return result
        }
    }

    /// Only a day's name is copied when it is in both: its exercises are changes of their own.
    static func copyingDay(_ dayId: String, from source: [WorkoutTemplateModel], to target: [WorkoutTemplateModel]) -> [WorkoutTemplateModel] {
        var result = target
        let index = result.firstIndex { $0.id == dayId }
        guard let place = source.firstIndex(where: { $0.id == dayId }) else {
            if let index { result.remove(at: index) }
            return result
        }
        if let index {
            result[index].name = source[place].name
        } else {
            result.insert(source[place], at: self.place(of: place, in: source, among: result))
        }
        return result
    }

    /// Where something put back goes: after the nearest one that came before it.
    static func place<Item: Identifiable>(of place: Int, in source: [Item], among target: [Item]) -> Int {
        for item in source[..<place].reversed() {
            if let index = target.firstIndex(where: { $0.id == item.id }) { return index + 1 }
        }
        return 0
    }

    /// What `like` also has, in its order, in the places those had. What it doesn't have stays put.
    static func ordered<Item: Identifiable>(_ items: [Item], like: [Item]) -> [Item] {
        let ids = like.map(\.id)
        var known = ids.compactMap { id in items.first { $0.id == id } }.makeIterator()
        return items.map { ids.contains($0.id) ? known.next() ?? $0 : $0 }
    }
}

extension DeloadType {
    /// Where a plan's easy round is.
    var planTitle: String {
        switch self {
        case .none: return String(localized: "None")
        case .start: return String(localized: "First")
        case .end: return String(localized: "Last")
        }
    }
}
