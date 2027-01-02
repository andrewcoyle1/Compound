//
//  FirestoreContractTests+TrainingPlan.swift
//  CompoundUnitTests
//
//  The contract cases for the saved training plan. See FirestoreContractTests.swift.
//

import Foundation
import Testing
import FirebaseFirestore
@testable import Compound

extension FirestoreContractTests {

    /// The named fields are those the rules check.
    static func trainingPlanContracts() throws -> [Contract] {
        [
            try contract(
                TrainingPlanRecord.self, directory: "training_plan",
                full: Samples.fullTrainingPlan, minimal: Samples.minimalTrainingPlan,
                namedFields: ["plan_id", "user_id", "created_at", "from", "generator"]
            ),
            try contract(
                CardioSession.self, directory: "cardio_session",
                full: Samples.fullCardioSession, minimal: Samples.minimalCardioSession,
                namedFields: ["session_id", "user_id", "created_at"]
            ),
            try contract(
                PlanWeekRecord.self, directory: "plan_week",
                full: Samples.fullPlanWeek, minimal: Samples.minimalPlanWeek,
                namedFields: ["plan_id", "user_id", "monday"]
            )
        ]
    }

    /// Stored words, so none may be renamed or taken out. They aren't in `enums.json`, whose list the frozen Flutter test
    /// holds to what that app knows.
    @Test("The training plan's stored words")
    func trainingPlanWords() {
        #expect(PlanSport.allCases.map(\.rawValue) == ["swim", "ride", "run"])
        #expect(RaceDistance.allCases.map(\.rawValue) == ["sprint", "olympic", "half", "full", "tenK", "halfMarathon", "marathon"])
        #expect(RacePriority.allCases.map(\.rawValue) == ["A", "B", "C"])
        #expect(PlanGoal.allCases.map(\.rawValue) == ["finish", "time"])
        #expect(PlanProfile.allCases.map(\.rawValue) == ["standard", "gentle", "littleTime"])
        #expect(PlanEffort.allCases.map(\.rawValue) == ["easy", "hard"])
        #expect(PlanStatus.allCases.map(\.rawValue) == ["active", "replaced", "finished", "abandoned"])
        #expect(PlanEndReason.allCases.map(\.rawValue) == ["answers", "behind", "break", "race", "generator"])
        #expect(CardioSource.allCases.map(\.rawValue) == ["health", "manual"])
        #expect(PlanIllness.allCases.map(\.rawValue) == ["headCold", "feverOrChest"])
        #expect(SoreArea.allCases.map(\.rawValue) == ["foot", "ankle", "shin", "calf", "knee", "thigh", "hip", "back", "shoulder"])
    }

    @Test("A plan from a newer app opens, keeps its words, and can only be read")
    func planFromNewerApp() throws {
        let document = try Self.firestoreDocument("training_plan", "legacy-newer-app")
        let plan = try Firestore.Decoder().decode(TrainingPlanRecord.self, from: document)
        #expect(plan.profile == .newer("heat"))
        #expect(plan.races.first?.distance.rawValue == "ultra")
        #expect(!plan.isReadable)
        #expect(Samples.fullTrainingPlan.isReadable)
    }
}

extension Samples {

    static let fullTrainingPlan = TrainingPlanRecord(
        id: "plan_contract_full",
        userId: "user_contract_full",
        createdAt: date("2027-01-02T09:15:30.250Z"),
        from: "2027-01-04",
        generator: 1,
        status: .known(.replaced),
        races: [
            PlanRace(day: "2027-04-18", distance: .known(.olympic), priority: .known(.eased)),
            PlanRace(day: "2027-06-27", distance: .known(.half), priority: .known(.main))
        ],
        answers: PlanAnswers(
            usualMinutes: 330,
            mostMinutes: 540,
            usualBySport: BySport(swim: 60, ride: 170, run: 100),
            longest: BySport(swim: 40, ride: 110, run: 65),
            longRideDay: 6,
            longRunDay: 7,
            poolDays: [2, 4],
            liftDays: [1, 4],
            restDays: [5],
            goal: .known(.time),
            racedBefore: true,
            careful: [.known(.run)],
            afterBreak: true,
            weakSport: .known(.swim),
            fixed: [PlanFixedSession(day: 3, kind: .known(.ride), minutes: 60, effort: .known(.hard))],
            crossTrain: true,
            sports: [.known(.run), .known(.ride)]
        ),
        profile: .known(.gentle),
        settings: ["hardShare.base": 0.12, "distances.half.longest.ride": 175.5],
        thresholds: PlanThresholdsRecord(
            runPaceSeconds: 301.5, ftpWatts: 210.5, swimPaceSeconds: 115.5, restingHeartRate: 48.5, highestHeartRate: 188.5
        ),
        thresholdTests: [ThresholdTest(day: "2027-02-02", kind: .known(.ride), value: 210.5)],
        replacesPlanId: "plan_contract_minimal",
        endedOn: "2027-03-01",
        reason: .known(.behind)
    )

    static let minimalTrainingPlan = TrainingPlanRecord(
        id: "plan_contract_minimal",
        userId: "user_contract_minimal",
        createdAt: date("2027-01-02T09:00:00.000Z"),
        from: "2027-01-04",
        generator: 1,
        status: .known(.active),
        races: [PlanRace(day: "2027-10-10", distance: .known(.marathon), priority: .known(.main))],
        answers: PlanAnswers(
            usualMinutes: 200,
            mostMinutes: 360,
            longest: BySport(swim: 0, ride: 0, run: 60),
            longRideDay: 6,
            longRunDay: 7,
            goal: .known(.finish)
        ),
        profile: .known(.standard)
    )

    static let fullCardioSession = CardioSession(
        id: "cardio_contract_full",
        userId: "user_contract_full",
        createdAt: date("2027-01-05T18:40:00.500Z"),
        day: "2027-01-05",
        kind: .known(.ride),
        minutes: 92,
        distanceMeters: 41_250.5,
        climbedMeters: 312.5,
        heartRate: 141.5,
        effort: 6,
        source: .known(.health),
        healthId: "5D0F2C1E-0000-4000-8000-000000000001",
        planId: "plan_contract_full",
        plannedIndex: 2,
        testResult: 210.5
    )

    static let minimalCardioSession = CardioSession(
        id: "cardio_contract_minimal",
        userId: "user_contract_minimal",
        createdAt: date("2027-01-06T07:10:00.000Z"),
        day: "2027-01-06",
        kind: .known(.run),
        minutes: 35,
        source: .known(.manual)
    )

    static let fullPlanWeek = PlanWeekRecord(
        planId: "plan_contract_full",
        userId: "user_contract_full",
        monday: "2027-01-11",
        sore: [PlanSoreSpot(area: .known(.calf), pain: 4, isWorse: true)],
        illness: .known(.headCold),
        daysOff: 3,
        moved: [PlanMovedSession(index: 1, toDay: "2027-01-14")],
        skipped: [4],
        declinedOn: "2027-01-13"
    )

    static let minimalPlanWeek = PlanWeekRecord(
        planId: "plan_contract_minimal", userId: "user_contract_minimal", monday: "2027-01-11"
    )
}
