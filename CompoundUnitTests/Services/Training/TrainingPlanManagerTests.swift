//
//  TrainingPlanManagerTests.swift
//  CompoundUnitTests
//

import Foundation
import Testing
@testable import Compound

@MainActor
@Suite("The saved training plan")
struct TrainingPlanManagerTests {

    private func manager(
        plans: [TrainingPlanRecord] = [],
        sessions: [CardioSession] = [],
        weeks: [PlanWeekRecord] = [],
        mayKeepData: Bool = true,
        isReleased: Bool = true
    ) async -> TrainingPlanManager {
        let manager = TrainingPlanManager(
            planSyncEngine: TestManagers.collectionEngine(plans, key: "race-plans", firestoreSaves: true),
            sessionSyncEngine: TestManagers.collectionEngine(sessions, key: "cardio-sessions", firestoreSaves: true),
            weekSyncEngine: TestManagers.collectionEngine(weeks, key: "plan-weeks", firestoreSaves: true),
            mayKeepData: { mayKeepData },
            isReleased: isReleased
        )
        await manager.signIn()
        if isReleased {
            await TestManagers.eventually {
                manager.plans.count == plans.count && manager.sessions.count == sessions.count && manager.weeks.count == weeks.count
            }
        }
        return manager
    }

    private func plan(_ id: String, createdAt: Date = Date(timeIntervalSince1970: 1_800_000_000)) -> TrainingPlanRecord {
        let mock = TrainingPlanRecord.mock
        return TrainingPlanRecord(
            id: id, userId: mock.userId, createdAt: createdAt, from: "2027-02-01", generator: mock.generator, status: .known(.active),
            races: mock.races, answers: mock.answers, profile: mock.profile, thresholds: mock.thresholds
        )
    }

    @Test("The switch is off")
    func switchIsOff() {
        #expect(!TrainingPlanAccess.isReleased)
    }

    @Test("Switched off, nothing is read and nothing is saved")
    func switchedOff() async {
        let manager = await manager(plans: [.mock], isReleased: false)
        #expect(manager.plans.isEmpty)
        await #expect(throws: TrainingPlanManager.SaveError.notReleased) { try await manager.start(plan("new"), on: "2027-02-01") }
        await #expect(throws: TrainingPlanManager.SaveError.notReleased) { try await manager.saveSession(.mock) }
        await #expect(throws: TrainingPlanManager.SaveError.notReleased) { try await manager.saveWeek(.mock) }
    }

    @Test("Without the yes to keeping health data, nothing is saved")
    func withoutPermission() async {
        let manager = await manager(mayKeepData: false)
        await #expect(throws: TrainingPlanManager.SaveError.noPermission) { try await manager.start(.mock, on: "2027-01-04") }
        await #expect(throws: TrainingPlanManager.SaveError.noPermission) { try await manager.saveSession(.mock) }
        await #expect(throws: TrainingPlanManager.SaveError.noPermission) { try await manager.saveWeek(.mock) }
    }

    @Test("A new plan replaces the one before, which keeps its answers and says why it ended")
    func replaces() async throws {
        let manager = await manager(plans: [.mock])
        try await manager.start(plan("new"), on: "2027-02-01", because: .behind)
        #expect(await TestManagers.eventually { manager.plans.first { $0.id == "plan-1" }?.status == .known(.replaced) })
        let old = try #require(manager.plans.first { $0.id == "plan-1" })
        #expect(old.endedOn == "2027-02-01")
        #expect(old.reason == .known(.behind))
        #expect(old.answers == TrainingPlanRecord.mock.answers)
        #expect(manager.activePlan?.id == "new")
        #expect(manager.activePlan?.replacesPlanId == "plan-1")
    }

    // MARK: - Light lifts

    private var block: MesocycleSchedule.Run {
        let days = ["upper", "legs"].map { id in
            WorkoutTemplateModel(id: id, authorId: "me", name: id, exercises: [
                WorkoutTemplateExercise(exercise: .mock, setTargets: [.standard(setNumber: 1)], setRestTimers: false)
            ])
        }
        return MesocycleSchedule.Run(mesocycle: Mesocycle(
            id: "block", authorId: "me", name: "Block", icon: "dumbbell", colour: "#FF0000", numMicrocycles: 4, workoutTemplates: days
        ), startedAt: .distantPast)
    }

    private struct LightLift {
        let key: String
        let noon: Date
        let monday: String
        let index: Int
    }

    private func lightDay() throws -> LightLift {
        for week in try #require(RacePlan(.mock)).weeks {
            if let index = week.week.sessions.firstIndex(where: { $0.kind == .lift && $0.effort == .light }) {
                let key = week.week.sessions[index].day
                let midnight = try #require(Date(dayKey: key))
                return LightLift(key: key, noon: midnight.addingTimeInterval(12 * 3600), monday: week.week.monday, index: index)
            }
        }
        throw TrainingPlanManager.SaveError.noSuchPlan
    }

    @Test("A light lift lightens the program's next workout, and nothing after it is done")
    func lightWorkouts() async throws {
        let day = try lightDay()
        let manager = await manager(plans: [.mock])
        func today(_ sessions: [WorkoutSessionModel] = []) -> LighterAsk? {
            manager.lightWorkouts(of: block, sessions: sessions, now: day.noon).first { Calendar.current.isDate($0.day, inSameDayAs: day.noon) }
        }
        #expect(today() == LighterAsk(day: day.noon, mesocycleId: "block", round: 1, templateId: "upper"))
        let done = WorkoutSessionModel(
            authorId: "me", name: "upper", workoutTemplateId: "upper", mesocycleId: "block",
            dateCreated: day.noon.addingTimeInterval(-7200), endedAt: day.noon.addingTimeInterval(-3600), exercises: []
        )
        #expect(today([done])?.templateId == "upper")
        #expect(today([done])?.round == 1)
        // The evening before, it is tomorrow's.
        #expect(manager.lightWorkouts(of: block, sessions: [], now: day.noon.addingTimeInterval(-86_400)).contains {
            Calendar.current.isDate($0.day, inSameDayAs: day.noon)
        })
        #expect(manager.lightWorkouts(of: nil, sessions: [], now: day.noon).isEmpty)
    }

    @Test("A lift left out, a full one and a switched-off plan lighten nothing")
    func nothingLighter() async throws {
        let day = try lightDay()
        let skipped = PlanWeekRecord(planId: "plan-1", userId: "me", monday: day.monday, skipped: [day.index])
        let plan = try #require(RacePlan(.mock))
        #expect(plan.hasLightLift(on: day.key, weeks: []))
        #expect(!plan.hasLightLift(on: day.key, weeks: [skipped]))
        #expect(!plan.hasLightLift(on: "2027-01-04", weeks: []))
        #expect(!plan.hasLightLift(on: "2026-12-01", weeks: []))
        #expect(await manager(plans: [.mock], isReleased: false).lightWorkouts(of: block, sessions: [], now: day.noon).isEmpty)
    }

    @Test("With two active plans the newest is followed")
    func newestIsFollowed() async {
        let manager = await manager(plans: [
            plan("newer", createdAt: Date(timeIntervalSince1970: 1_800_000_001)), plan("older")
        ])
        #expect(manager.activePlan?.id == "newer")
    }

    @Test("A test sets its own threshold and keeps the others")
    func testResult() async throws {
        let manager = await manager(plans: [.mock])
        try await manager.saveTest(of: .ride, value: 222.5, on: "2027-02-02")
        #expect(await TestManagers.eventually { manager.activePlan?.thresholds?.ftpWatts == 222.5 })
        #expect(manager.activePlan?.thresholds?.runPaceSeconds == 300)
        #expect(manager.activePlan?.thresholdTests == [ThresholdTest(day: "2027-02-02", kind: .known(.ride), value: 222.5)])
    }

    @Test("A threshold taken out is gone from the saved plan")
    func clearsThreshold() async throws {
        let manager = await manager(plans: [.mock])
        try await manager.setThresholds(PlanThresholdsRecord(ftpWatts: 205))
        #expect(await TestManagers.eventually { manager.activePlan?.thresholds == PlanThresholdsRecord(ftpWatts: 205) })
    }

    @Test("Ending a plan leaves none to follow")
    func ends() async throws {
        let manager = await manager(plans: [.mock])
        try await manager.endPlan(as: .abandoned, on: "2027-02-10")
        #expect(await TestManagers.eventually { manager.activePlan == nil })
        #expect(manager.plans.first?.endedOn == "2027-02-10")
        await #expect(throws: TrainingPlanManager.SaveError.noSuchPlan) { try await manager.endPlan(as: .finished, on: "2027-02-11") }
    }

    @Test("The same Apple Health workout is saved once")
    func sameWorkoutOnce() async throws {
        func session(_ id: String, effort: Int? = nil) -> CardioSession {
            CardioSession(
                id: id, userId: "user", createdAt: Date(timeIntervalSince1970: 1_800_000_000), day: "2027-02-02", kind: .known(.run),
                minutes: 40, effort: effort, source: .known(.health), healthId: "workout"
            )
        }
        let manager = await manager(sessions: [session("one")])
        try await manager.saveSession(session("two"))
        try await manager.saveSession(session("one", effort: 5))
        #expect(await TestManagers.eventually { manager.sessions.first?.effort == 5 })
        #expect(manager.sessions.map(\.id) == ["one"])
        try await manager.deleteSession(id: "one")
        #expect(await TestManagers.eventually { manager.sessions.isEmpty })
    }

    @Test("Getting better clears the sore spot and the illness from the saved week")
    func gettingBetter() async throws {
        var week = PlanWeekRecord.mock
        week.illness = .known(.headCold)
        let manager = await manager(weeks: [week])
        week.sore = nil
        week.illness = nil
        try await manager.saveWeek(week)
        #expect(await TestManagers.eventually { manager.week(of: "plan-1", monday: "2027-01-04")?.sore == nil })
        #expect(manager.weeks == [week])
        #expect(manager.weeks.first?.moved?.count == 1)
    }

    @Test("Signing out forgets everything")
    func signsOut() async {
        let manager = await manager(plans: [.mock], sessions: [.mock], weeks: [.mock])
        manager.signOut()
        #expect(manager.plans.isEmpty && manager.sessions.isEmpty && manager.weeks.isEmpty)
    }
}
