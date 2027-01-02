//
//  CoreInteractor+RacePlan.swift
//  Compound
//
//  The saved training plan, for every screen that shows it.
//

import Foundation

/// A screen that reads the training plan. Switched off, there is never one.
@MainActor
protocol RacePlanReading {
    var isRacePlanOffered: Bool { get }
    /// Nil with no plan, and for one a newer version of Compound wrote.
    var racePlan: RacePlan? { get }
    var cardioSessions: [CardioSession] { get }
    var planWeeks: [PlanWeekRecord] { get }
}

extension RacePlanReading {
    // For a conformer that knows of no plan.
    var isRacePlanOffered: Bool { false }
    var racePlan: RacePlan? { nil }
    var cardioSessions: [CardioSession] { [] }
    var planWeeks: [PlanWeekRecord] { [] }

    func shownWeek(_ week: RacePlan.Week, of plan: RacePlan, activities: [HealthActivity] = []) -> RacePlanWeek {
        RacePlanWeek(week, of: plan, record: planWeeks.first { $0.id == week.id }, sessions: cardioSessions, activities: activities)
    }

    /// The new plan to propose today, if there is a reason to.
    func racePlanProposal(today: String) -> PlanProposal? {
        racePlan?.proposal(today: today, done: cardioSessions.compactMap(\.done), states: planWeeks.map(\.state))
    }
}

/// A screen that changes it.
@MainActor
protocol RacePlanInteractor: GlobalInteractor, RacePlanReading {
    var userId: String? { get }
    var currentUser: UserModel? { get }
    /// There is a plan, but a newer version of Compound wrote it.
    var hasUnreadableRacePlan: Bool { get }
    func startRacePlan(_ plan: TrainingPlanRecord, on day: String, because reason: PlanEndReason) async throws
    func endRacePlan(as status: PlanStatus, on day: String) async throws
    func saveThresholdTest(of sport: PlanSport, value: Double, on day: String) async throws
    func saveCardioSession(_ session: CardioSession) async throws
    func deleteCardioSession(id: String) async throws
    func savePlanWeek(_ week: PlanWeekRecord) async throws
}

extension RacePlanInteractor {

    /// Changes how one week goes, and keeps the rest of what is saved of it.
    func changePlanWeek(_ week: RacePlan.Week, _ change: (inout PlanWeekRecord) -> Void) async throws {
        var record = planWeeks.first { $0.id == week.id }
            ?? PlanWeekRecord(planId: week.planId, userId: userId ?? "", monday: week.week.monday)
        change(&record)
        try await savePlanWeek(record)
    }
}

extension CoreInteractor: RacePlanInteractor {
    var isRacePlanOffered: Bool { trainingPlanManager.isOffered }
    var racePlan: RacePlan? { trainingPlanManager.racePlan }
    var hasUnreadableRacePlan: Bool { trainingPlanManager.activePlan.map { !$0.isReadable } ?? false }
    var cardioSessions: [CardioSession] { trainingPlanManager.sessions }
    var planWeeks: [PlanWeekRecord] { trainingPlanManager.weeks }

    func startRacePlan(_ plan: TrainingPlanRecord, on day: String, because reason: PlanEndReason) async throws {
        try await trainingPlanManager.start(plan, on: day, because: reason)
    }

    func endRacePlan(as status: PlanStatus, on day: String) async throws {
        try await trainingPlanManager.endPlan(as: status, on: day)
    }

    func saveThresholdTest(of sport: PlanSport, value: Double, on day: String) async throws {
        try await trainingPlanManager.saveTest(of: sport, value: value, on: day)
    }

    func saveCardioSession(_ session: CardioSession) async throws {
        try await trainingPlanManager.saveSession(session)
    }

    func deleteCardioSession(id: String) async throws {
        try await trainingPlanManager.deleteSession(id: id)
    }

    func savePlanWeek(_ week: PlanWeekRecord) async throws {
        try await trainingPlanManager.saveWeek(week)
    }
}
