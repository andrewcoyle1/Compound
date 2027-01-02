//
//  RacePlanTestDoubles.swift
//  CompoundUnitTests
//

import Foundation
@testable import Compound

/// A plan held in memory, for the training plan's screens. Someone made up follows it, and it is Wednesday of its tenth week:
/// a lift, a threshold swim, today's threshold ride, then a lift, a swim, a run and the long ones.
@MainActor
final class RacePlanSpyInteractor: SpyGlobalInteractor, RacePlanWeekInteractor {
    enum Failure: Error { case refused }

    nonisolated static let today = "2027-03-10"
    nonisolated static let monday = "2027-03-08"

    var userId: String? = "me"
    var currentUser: UserModel?
    var isRacePlanOffered = true
    var hasUnreadableRacePlan = false
    var record: TrainingPlanRecord? = .mock
    var racePlan: RacePlan? { record.flatMap { RacePlan($0) } }
    var cardioSessions: [CardioSession] = []
    var planWeeks: [PlanWeekRecord] = []
    var workoutSessions: [WorkoutSessionModel] = []
    var activities: [HealthActivity] = []
    /// Every save fails while it is set.
    var failure: Failure?
    private(set) var endedAs: PlanStatus?
    private(set) var startedBecause: PlanEndReason?
    private(set) var savedTests: [Double] = []

    func startRacePlan(_ plan: TrainingPlanRecord, on day: String, because reason: PlanEndReason) async throws {
        if let failure { throw failure }
        record = plan
        startedBecause = reason
    }

    func endRacePlan(as status: PlanStatus, on day: String) async throws {
        if let failure { throw failure }
        record = nil
        endedAs = status
    }

    func saveThresholdTest(of sport: PlanSport, value: Double, on day: String) async throws {
        if let failure { throw failure }
        savedTests.append(value)
    }

    func saveCardioSession(_ session: CardioSession) async throws {
        if let failure { throw failure }
        cardioSessions.removeAll { $0.id == session.id }
        cardioSessions.append(session)
    }

    func deleteCardioSession(id: String) async throws {
        if let failure { throw failure }
        cardioSessions.removeAll { $0.id == id }
    }

    func savePlanWeek(_ week: PlanWeekRecord) async throws {
        if let failure { throw failure }
        planWeeks.removeAll { $0.id == week.id }
        planWeeks.append(week)
    }

    func canRequestHealthDataAuthorisation() -> Bool { true }
    func readHealthActivities() async throws -> [HealthActivity] { activities }

    // MARK: - The week it is

    static var now: Date { Date(dayKey: today)?.addingTimeInterval(9 * 3600) ?? .distantPast }

    var weekId: String { PlanWeekRecord.id(planId: TrainingPlanRecord.mock.id, monday: Self.monday) }

    var week: RacePlanWeek? {
        guard let plan = racePlan, let week = plan.week(of: Self.today) else { return nil }
        return shownWeek(week, of: plan)
    }

    func delegate(_ index: Int) -> RacePlanSessionDelegate { RacePlanSessionDelegate(weekId: weekId, index: index) }

    /// Marks a share of each planned week before this one as done.
    func train(_ share: Double, in mondays: ClosedRange<String>) {
        for week in racePlan?.weeks ?? [] where mondays.contains(week.week.monday) {
            for (index, session) in week.week.sessions.enumerated() {
                guard let sport = session.kind.sport else { continue }
                cardioSessions.append(CardioSession(
                    id: "\(week.week.monday)-\(index)", userId: "me", createdAt: Self.now, day: session.day, kind: .known(sport),
                    minutes: Int((Double(session.minutes) * share).rounded()), source: .known(.manual), planId: week.planId, plannedIndex: index
                ))
            }
        }
    }
}

@MainActor
final class RacePlanSpyRouter: SpyScreenRouter, RacePlanRouter {
    private(set) var delegates: [RacePlanSessionDelegate] = []

    func showRacePlanView() { record("plan") }
    func showMakeRacePlanView() { record("make") }
    func showRacePlanWeekView(weekId: String) { record("week \(weekId)") }
    func showRacePlanSessionView(delegate: RacePlanSessionDelegate) { record("session"); delegates.append(delegate) }
    func showRacePlanMoveView(delegate: RacePlanSessionDelegate) { record("move"); delegates.append(delegate) }
    func showRacePlanTestView(delegate: RacePlanSessionDelegate) { record("test"); delegates.append(delegate) }
    func showRacePlanHealthView(weekId: String) { record("health") }
    func showRacePlanShareView(weekId: String) { record("share \(weekId)") }
    private(set) var sharedItems: [Any] = []
    func showShareSheet(items: [Any]) { sharedItems += items }
    func showRacePlanProposalView() { record("proposal") }
}
