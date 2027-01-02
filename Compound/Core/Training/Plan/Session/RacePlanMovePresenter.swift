//
//  RacePlanMovePresenter.swift
//  Compound
//

import SwiftUI

/// Another day of the same week for one session. Nothing else moves.
@Observable
@MainActor
final class RacePlanMovePresenter {

    struct Day: Identifiable, Equatable {
        let day: String
        /// What it holds: "Long run", "Your rest day", or that it is where the session is now.
        let detail: String
        var id: String { day }
    }

    private let interactor: RacePlanInteractor
    private let router: RacePlanRouter
    private let delegate: RacePlanSessionDelegate
    private let now: () -> Date
    private(set) var picked: String?
    private(set) var isSaving = false

    init(
        interactor: RacePlanInteractor, router: RacePlanRouter, delegate: RacePlanSessionDelegate,
        now: @escaping () -> Date = { Date() }
    ) {
        self.interactor = interactor
        self.router = router
        self.delegate = delegate
        self.now = now
        picked = planned?.session.day
    }

    var wording: PlanWording { PlanWording(user: interactor.currentUser) }

    private var content: RacePlanWeek? {
        guard let plan = interactor.racePlan, let week = plan.weeks.first(where: { $0.id == delegate.weekId }) else { return nil }
        return interactor.shownWeek(week, of: plan)
    }

    private var planned: PlanMatches.Planned? { content?.planned(at: delegate.index) }

    func onViewAppear() {
        interactor.trackScreenEvent(event: AnyLoggableEvent(eventName: "RacePlanMoveView_Appear"))
    }

    // MARK: - Words

    var title: String {
        guard let session = planned?.session else { return "" }
        let day = wording.weekday(session.day)
        switch session.kind {
        case .swim: return String(localized: "Move \(day)’s swim")
        case .ride: return String(localized: "Move \(day)’s ride")
        case .run, .lift: return String(localized: "Move \(day)’s run")
        }
    }

    var detail: String {
        guard let session = planned?.session else { return "" }
        return String(localized: "\(wording.spoken(session.minutes)). It stays in this week.")
    }

    var onlyThisMoves: String {
        switch planned?.session.kind {
        case .swim: String(localized: "Only this swim moves")
        case .ride: String(localized: "Only this ride moves")
        default: String(localized: "Only this run moves")
        }
    }

    // MARK: - The days

    /// Every day left in the week, none of them blocked.
    var days: [Day] {
        guard let content, let planned, let plan = interactor.racePlan else { return [] }
        let week = content.week.week
        let today = now().dayKey
        return (0..<7).map { PlanDay.adding($0, to: week.monday) }.filter { $0 >= today || $0 == planned.session.day }.map { day in
            Day(day: day, detail: day == planned.session.day ? String(localized: "Where it is now") : held(on: day, in: content, of: plan))
        }
    }

    private func held(on day: String, in content: RacePlanWeek, of plan: RacePlan) -> String {
        if let race = content.week.week.races.first(where: { $0.day == day }) { return race.distance.title }
        let names = content.matches.planned
            .filter { $0.session.day == day && $0.index != delegate.index && !$0.isSkipped }
            // One to a line: a name can have a comma of its own.
            .map { wording.name($0.session, content.workouts[$0.index]) }
        guard names.isEmpty else { return names.joined(separator: "\n") }
        let isRest = plan.record.answers.restDays.contains(PlanDay.weekday(day))
        return isRest ? String(localized: "Your rest day") : String(localized: "Nothing planned")
    }

    func onDayPressed(_ day: String) {
        picked = day
        interactor.playHaptic(option: .selection)
    }

    var canSave: Bool { !isSaving && picked != nil && picked != planned?.session.day }

    func onSavePressed() async {
        guard canSave, let picked, let content else { return }
        isSaving = true
        defer { isSaving = false }
        let index = delegate.index
        let first = content.week.week.sessions[index].day
        let isSaved = await router.saving("Move", for: interactor) {
            try await interactor.changePlanWeek(content.week) { record in
                var moved = (record.moved ?? []).filter { $0.index != index }
                // Back where the plan had it is no move at all.
                if picked != first { moved.append(PlanMovedSession(index: index, toDay: picked)) }
                record.moved = moved.isEmpty ? nil : moved
                let skipped = (record.skipped ?? []).filter { $0 != index }
                record.skipped = skipped.isEmpty ? nil : skipped
            }
        }
        if isSaved { router.dismissEnvironment() }
    }
}
