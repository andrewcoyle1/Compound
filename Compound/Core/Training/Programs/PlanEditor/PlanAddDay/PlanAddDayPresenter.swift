//
//  PlanAddDayPresenter.swift
//  Compound
//

import SwiftUI

@Observable
@MainActor
final class PlanAddDayPresenter {

    /// What the new day starts as.
    enum Start: Hashable {
        case copy(dayId: String)
        case template(id: String)
        case empty
    }

    private let interactor: PlanEditorInteractor
    private let router: PlanEditorRouter
    let editor: PlanEditor

    private(set) var picked: Start

    init(interactor: PlanEditorInteractor, router: PlanEditorRouter, delegate: PlanEditorDelegate) {
        self.interactor = interactor
        self.router = router
        self.editor = delegate.editor
        let first = delegate.editor.plan.workoutTemplates.first { !$0.exercises.isEmpty }
        self.picked = first.map { .copy(dayId: $0.id) } ?? .empty
    }

    func onViewAppear() { interactor.trackScreenEvent(event: Event.onAppear) }

    // MARK: - The choices

    /// The plan's own workouts. Two days with the same exercises are one choice.
    var copies: [WorkoutTemplateModel] {
        var seen: Set<[String]> = []
        return editor.plan.workoutTemplates.filter { !$0.exercises.isEmpty && seen.insert($0.exercises.map(\.exercise.id)).inserted }
    }

    var templates: [WorkoutTemplateModel] {
        interactor.userWorkoutTemplates.filter { !$0.exercises.isEmpty }.sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
    }

    var pickedTemplate: WorkoutTemplateModel? {
        guard case .template(let id) = picked else { return nil }
        return templates.first { $0.id == id }
    }

    func onPicked(_ start: Start) {
        picked = start
        interactor.playHaptic(option: .selection)
    }

    // MARK: - What it becomes

    /// The day as it would be added, or nil when nobody is signed in.
    var made: WorkoutTemplateModel? {
        guard let userId = interactor.userId else { return nil }
        let names = editor.plan.workoutTemplates.map(\.name)
        switch picked {
        case .copy(let dayId):
            guard let day = editor.day(dayId) else { return nil }
            return PlanNewDay.copying(editor.next(day), authorId: userId, names: names)
        case .template:
            return pickedTemplate.map { PlanNewDay.copying($0, authorId: userId, names: names) }
        case .empty:
            return WorkoutTemplateModel(authorId: userId, name: PlanDayNames.rest)
        }
    }

    var setsARound: Int { editor.setsARound + (made?.plannedSets ?? 0) }

    var placeTitle: String {
        guard let last = editor.plan.workoutTemplates.last else { return String(localized: "It is the block’s first day.") }
        return String(localized: "It comes after \(last.name).")
    }

    var placeDetail: String {
        editor.hasRoundsBehind
            ? String(localized: "The rounds you’ve done don’t get a gap. Move it anywhere afterwards.")
            : String(localized: "Move it anywhere afterwards.")
    }

    var buttonTitle: String {
        guard picked != .empty, let made else { return String(localized: "Add an Empty Day") }
        return String(localized: "Add \(made.name)")
    }

    func onAddPressed() {
        guard let day = made else { return }
        interactor.trackEvent(event: Event.added(start: picked))
        editor.edit { $0.workoutTemplates.append(day) }
        interactor.playHaptic(option: .success)
        router.dismissScreen()
    }
}

/// A plan's new day made from another workout. Pure but for its new ids.
enum PlanNewDay {

    /// The exercises get ids of their own: two days that shared one would change together. Links between
    /// exercises go by group, so each superset gets a new one too.
    static func copying(_ day: WorkoutTemplateModel, authorId: String, names: [String]) -> WorkoutTemplateModel {
        var groups: [String: String] = [:]
        let exercises = day.exercises.map { exercise in
            var result = exercise
            result.id = UUID().uuidString
            result.setTargets = PlanTargets.withNewIds(exercise.setTargets)
            // Later rounds' own targets belong to the day they were set for.
            result.setTargetsByMicrocycle = []
            if let group = exercise.supersetGroupId {
                let new = groups[group] ?? UUID().uuidString
                groups[group] = new
                result.supersetGroupId = new
            }
            return result
        }
        return WorkoutTemplateModel(authorId: authorId, name: name(like: day.name, taken: names), exercises: exercises)
    }

    /// "Push Day B" after "Push Day A", else "Legs 2". A name no day has yet is kept.
    static func name(like name: String, taken: [String]) -> String {
        guard taken.contains(name) else { return name }
        let words = name.split(separator: " ")
        if words.count > 1, let last = words.last, last.count == 1, let letter = last.unicodeScalars.first, ("A"..."Y").contains(letter) {
            let stem = words.dropLast().joined(separator: " ")
            for value in (letter.value + 1)...UnicodeScalar("Z").value {
                guard let next = UnicodeScalar(value) else { continue }
                let made = "\(stem) \(Character(next))"
                if !taken.contains(made) { return made }
            }
        }
        var number = 2
        while taken.contains("\(name) \(number)") { number += 1 }
        return "\(name) \(number)"
    }
}

extension PlanAddDayPresenter {
    enum Event: LoggableEvent {
        case onAppear
        case added(start: Start)

        var eventName: String {
            switch self {
            case .onAppear: return "PlanAddDayView_Appear"
            case .added: return "PlanAddDayView_Added"
            }
        }

        var parameters: [String: Any]? {
            guard case .added(let start) = self else { return nil }
            switch start {
            case .copy: return ["start": "copy"]
            case .template: return ["start": "template"]
            case .empty: return ["start": "empty"]
            }
        }

        var type: LogType { .analytic }
    }
}
