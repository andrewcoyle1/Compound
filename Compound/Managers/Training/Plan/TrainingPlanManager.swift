//
//  TrainingPlanManager.swift
//  Compound
//

import Foundation

/// The saved training plan, what was done of it and how its weeks went. Each is its owner's alone.
///
/// A plan is never edited into another one: other answers, or an accepted proposal, are a new plan that replaces it.
@Observable
@MainActor
class TrainingPlanManager {

    private let planSyncEngine: CollectionSyncEngine<TrainingPlanRecord>
    private let sessionSyncEngine: CollectionSyncEngine<CardioSession>
    private let weekSyncEngine: CollectionSyncEngine<PlanWeekRecord>
    private let mayKeepData: @MainActor () -> Bool
    private let isReleased: Bool
    /// What `racePlan` was last worked out from, because a season is too much to write on every redraw.
    @ObservationIgnored private var lastRead: (records: [TrainingPlanRecord], plan: RacePlan?)?

    /// The collections' names under `users/{uid}`, and the names of their caches on this device. `training_plans` is taken:
    /// it holds the copies of macrocycles from before they were renamed, which a script may delete.
    enum ManagerKey {
        static let plans = "race_plans"
        static let sessions = "cardio_sessions"
        static let weeks = "plan_weeks"
    }

    enum SaveError: Error {
        /// The training plan is switched off (`TrainingPlanAccess`).
        case notReleased
        /// Nobody has agreed yet to health data being kept.
        case noPermission
        case noSuchPlan
    }

    init(
        planSyncEngine: CollectionSyncEngine<TrainingPlanRecord>,
        sessionSyncEngine: CollectionSyncEngine<CardioSession>,
        weekSyncEngine: CollectionSyncEngine<PlanWeekRecord>,
        mayKeepData: @escaping @MainActor () -> Bool,
        isReleased: Bool = TrainingPlanAccess.isReleased
    ) {
        self.planSyncEngine = planSyncEngine
        self.sessionSyncEngine = sessionSyncEngine
        self.weekSyncEngine = weekSyncEngine
        self.mayKeepData = mayKeepData
        self.isReleased = isReleased
    }

    /// Whether anything of the plan may be shown.
    var isOffered: Bool { isReleased }

    // MARK: - What is saved

    var plans: [TrainingPlanRecord] { planSyncEngine.currentCollection }
    var sessions: [CardioSession] { sessionSyncEngine.currentCollection }
    var weeks: [PlanWeekRecord] { weekSyncEngine.currentCollection }

    /// The plan being followed. The newest, should two devices both have started one.
    var activePlan: TrainingPlanRecord? {
        plans.filter { $0.status == .known(.active) }.max { $0.createdAt < $1.createdAt }
    }

    /// The plan being followed with its weeks, and the weeks trained under the plans it replaced. Nil when there is none, or a
    /// newer version of Compound wrote it.
    var racePlan: RacePlan? {
        guard let activePlan else { return nil }
        let records = [activePlan] + replaced(by: activePlan)
        if let lastRead, lastRead.records == records { return lastRead.plan }
        let plan = RacePlan(activePlan, earlier: Array(records.dropFirst()))
        lastRead = (records, plan)
        return plan
    }

    /// The plans before this one, newest first.
    private func replaced(by plan: TrainingPlanRecord) -> [TrainingPlanRecord] {
        var found: [TrainingPlanRecord] = []
        var next = plan.replacesPlanId
        while let id = next, id != plan.id, !found.contains(where: { $0.id == id }), let older = plans.first(where: { $0.id == id }) {
            found.append(older)
            next = older.replacesPlanId
        }
        return found
    }

    func week(of planId: String, monday: String) -> PlanWeekRecord? {
        weekSyncEngine.getDocument(id: PlanWeekRecord.id(planId: planId, monday: monday))
    }

    // MARK: - Signing in and out

    func signIn() async {
        guard isReleased else { return }
        async let plansSignIn: () = planSyncEngine.startListening()
        async let sessionsSignIn: () = sessionSyncEngine.startListening()
        async let weeksSignIn: () = weekSyncEngine.startListening()
        await plansSignIn
        await sessionsSignIn
        await weeksSignIn
    }

    func signOut() {
        planSyncEngine.stopListening()
        sessionSyncEngine.stopListening()
        weekSyncEngine.stopListening()
    }

    // MARK: - Plans

    /// Saves a new plan and ends the one it replaces, whose `reason` says why.
    func start(_ plan: TrainingPlanRecord, on day: String, because reason: PlanEndReason = .answers) async throws {
        try checkMaySave()
        let replaced = activePlan
        var plan = plan
        plan.replacesPlanId = replaced?.id
        try await planSyncEngine.saveDocument(plan)
        guard var replaced, replaced.id != plan.id else { return }
        replaced.status = .known(.replaced)
        replaced.endedOn = day
        replaced.reason = .known(reason)
        // Best effort: the new plan is the newest, so it is the one followed either way.
        try? await planSyncEngine.saveDocument(replaced)
    }

    /// Ends the plan being followed with nothing in its place.
    func endPlan(as status: PlanStatus, on day: String) async throws {
        try checkMaySave()
        guard var plan = activePlan else { throw SaveError.noSuchPlan }
        plan.status = .known(status)
        plan.endedOn = day
        try await planSyncEngine.saveDocument(plan)
    }

    /// The one part of a plan that changes in place: every later workout's targets follow.
    func setThresholds(_ thresholds: PlanThresholdsRecord) async throws {
        try checkMaySave()
        guard var plan = activePlan else { throw SaveError.noSuchPlan }
        plan.thresholds = thresholds
        try await planSyncEngine.saveDocument(plan)
    }

    /// Takes a test's result as the threshold, and keeps the test.
    func saveTest(of sport: PlanSport, value: Double, on day: String) async throws {
        try checkMaySave()
        guard var plan = activePlan else { throw SaveError.noSuchPlan }
        var thresholds = plan.thresholds ?? PlanThresholdsRecord()
        thresholds[sport] = value
        plan.thresholds = thresholds
        plan.thresholdTests = (plan.thresholdTests ?? []) + [ThresholdTest(day: day, kind: .known(sport), value: value)]
        try await planSyncEngine.saveDocument(plan)
    }

    // MARK: - Sessions and weeks

    /// Saves a session that was done. An Apple Health workout that is saved already isn't saved again.
    func saveSession(_ session: CardioSession) async throws {
        try checkMaySave()
        let isSaved = session.healthId.map { id in sessions.contains { $0.healthId == id && $0.id != session.id } } ?? false
        guard !isSaved else { return }
        try await sessionSyncEngine.saveDocument(session)
    }

    func deleteSession(id: String) async throws {
        try checkMaySave()
        try await sessionSyncEngine.deleteDocument(id: id)
    }

    func saveWeek(_ week: PlanWeekRecord) async throws {
        try checkMaySave()
        try await weekSyncEngine.saveDocument(week)
    }

    private func checkMaySave() throws {
        guard isReleased else { throw SaveError.notReleased }
        guard mayKeepData() else { throw SaveError.noPermission }
    }
}
