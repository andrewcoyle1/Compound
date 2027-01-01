//
//  RacePlanSessionPresenter.swift
//  Compound
//

import SwiftUI

/// One planned swim, ride or run: what to do, and that it is done.
@Observable
@MainActor
final class RacePlanSessionPresenter {

    private let interactor: RacePlanInteractor
    private let router: RacePlanRouter
    private let delegate: RacePlanSessionDelegate
    private let now: () -> Date
    private(set) var isSaving = false

    init(
        interactor: RacePlanInteractor, router: RacePlanRouter, delegate: RacePlanSessionDelegate,
        now: @escaping () -> Date = { Date() }
    ) {
        self.interactor = interactor
        self.router = router
        self.delegate = delegate
        self.now = now
    }

    private var today: String { now().dayKey }
    var wording: PlanWording { PlanWording(user: interactor.currentUser) }

    var content: RacePlanWeek? {
        guard let plan = interactor.racePlan, let week = plan.weeks.first(where: { $0.id == delegate.weekId }) else { return nil }
        return interactor.shownWeek(week, of: plan)
    }

    /// Nil once the plan, or how someone is, has taken it away.
    var planned: PlanMatches.Planned? { content?.planned(at: delegate.index) }
    var workout: PlanWorkout? { content?.workouts[delegate.index] }

    private var record: TrainingPlanRecord? { interactor.racePlan?.record }

    func onViewAppear() {
        interactor.trackScreenEvent(event: AnyLoggableEvent(eventName: "RacePlanSessionView_Appear"))
    }

    // MARK: - Words

    /// "Wednesday's ride"
    func title(of session: PlanSession) -> String {
        let day = wording.weekday(session.day)
        switch session.kind {
        case .swim: return String(localized: "\(day)’s swim")
        case .ride: return String(localized: "\(day)’s ride")
        case .run: return String(localized: "\(day)’s run")
        case .lift: return String(localized: "\(day)’s workout")
        }
    }

    func steps(of session: PlanSession) -> [PlanWording.Step] {
        guard let sport = session.kind.sport, let workout else { return [] }
        return wording.steps(workout, of: sport, record?.thresholds?.planThresholds ?? PlanThresholds())
    }

    /// What the targets come from: a threshold and its last test, or how hard it feels.
    func zones(of session: PlanSession) -> ToldZones? {
        guard let sport = session.kind.sport else { return nil }
        guard let value = record?.thresholds?[sport] else {
            return ToldZones(
                title: String(localized: "By feel, until your first test"),
                detail: String(localized: "1 of 10 is a walk, and 10 is all out.")
            )
        }
        let threshold = wording.threshold(value, of: sport)
        let test = record?.thresholdTests?.last { $0.kind.known == sport }
        return ToldZones(
            title: String(localized: "Your zones come from \(threshold)"),
            detail: test.map { Self.setBy(sport, on: wording.date($0.day)) } ?? String(localized: "Your next test sets it again.")
        )
    }

    struct ToldZones: Equatable {
        let title: String
        let detail: String
    }

    private static func setBy(_ sport: PlanSport, on day: String) -> String {
        switch sport {
        case .swim: String(localized: "Set by your last swim test, on \(day).")
        case .ride: String(localized: "Set by your last ride test, on \(day).")
        case .run: String(localized: "Set by your last run test, on \(day).")
        }
    }

    // MARK: - Done, or not

    var isTest: Bool { workout?.name == .test }

    /// Nothing is done before its week has begun.
    var canFinish: Bool {
        guard let content, planned?.done == nil else { return false }
        return content.week.week.monday <= today
    }

    /// Only the days still left in its week can take it.
    var canMove: Bool {
        guard let content, planned?.done == nil else { return false }
        return content.week.week.sunday >= today
    }

    func onDonePressed() async {
        guard let content, let planned, let sport = planned.session.kind.sport, canFinish, !isSaving else { return }
        if isTest {
            router.showRacePlanTestView(delegate: delegate)
            return
        }
        guard let userId = interactor.userId else { return }
        isSaving = true
        defer { isSaving = false }
        let session = CardioSession(doing: planned, sport, in: content.week, userId: userId, now: now())
        let isSaved = await router.saving("Done", for: interactor) { try await interactor.saveCardioSession(session) }
        if isSaved { router.dismissScreen() }
    }

    func onNotDonePressed() async {
        guard let done = planned?.done, !isSaving else { return }
        isSaving = true
        defer { isSaving = false }
        _ = await router.saving("NotDone", for: interactor) { try await interactor.deleteCardioSession(id: done.id) }
    }

    func onMovePressed() { router.showRacePlanMoveView(delegate: delegate) }

    /// Left out, or put back. It is never made up on another day.
    func onLeaveOutPressed() async {
        guard let content, let planned, !isSaving else { return }
        isSaving = true
        defer { isSaving = false }
        _ = await router.saving("LeaveOut", for: interactor) {
            try await interactor.changePlanWeek(content.week) { record in
                var skipped = (record.skipped ?? []).filter { $0 != planned.index }
                if !planned.isSkipped { skipped.append(planned.index) }
                record.skipped = skipped.isEmpty ? nil : skipped
            }
        }
    }
}

extension CardioSession {
    /// A planned session marked done by hand: on its own day, or today when that is still to come.
    init(doing planned: PlanMatches.Planned, _ sport: PlanSport, in week: RacePlan.Week, userId: String, now: Date, testResult: Double? = nil) {
        self.init(
            id: UUID().uuidString, userId: userId, createdAt: now, day: min(planned.session.day, now.dayKey), kind: .known(sport),
            minutes: planned.session.minutes, source: .known(.manual), planId: week.planId, plannedIndex: planned.index,
            testResult: testResult
        )
    }
}
