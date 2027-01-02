//
//  WarmMusclesTests.swift
//  CompoundUnitTests
//

import Foundation
import Testing
@testable import Compound

private struct Fixture: Decodable {
    struct Case<Input: Decodable, Expected: Decodable>: Decodable {
        let name: String
        let input: Input
        let expected: Expected
    }
    struct Exercise: Decodable {
        let name: String
        let mainMuscles: [String]
        let hasWorkingSet: Bool
    }
    struct Order: Decodable {
        let mainMuscles: [String]
        let earlier: [Exercise]
    }
    struct Ramp: Decodable {
        let workingWeightKg: Double?
        let workingReps: Int?
        let exerciseType: String?
        let isWarm: Bool
        let count: Int?
    }

    let warmedBy: [Case<Order, [String]>]
    /// Each the weight, which may not be known, and the reps.
    let warmUps: [Case<Ramp, [[Double?]]>]
}

/// The Swift copy of `maths/src/warmUps.ts` against the cases both read.
@MainActor
struct WarmUpsParityTests {

    private func fixture() throws -> Fixture {
        let url = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
            .deletingLastPathComponent().deletingLastPathComponent()
            .appendingPathComponent("contracts/fixtures/warm-ups-parity.json")
        return try JSONDecoder().decode(Fixture.self, from: Data(contentsOf: url))
    }

    private func muscles(_ names: [String]) throws -> Set<Muscles> {
        Set(try names.map { try #require(Muscles(rawValue: $0)) })
    }

    @Test("The same exercises warm a muscle as in the shared maths")
    func warmedBy() throws {
        let cases = try fixture().warmedBy
        #expect(cases.count > 5)
        for order in cases {
            let warmedBy = WarmMuscles.warmedBy(try muscles(order.input.mainMuscles), earlier: try order.input.earlier.map {
                WarmMuscles.Earlier(name: $0.name, mainMuscles: try muscles($0.mainMuscles), hasWorkingSet: $0.hasWorkingSet)
            })
            #expect(warmedBy == order.expected, "\(order.name)")
        }
    }

    @Test("The same ramps, cold and warm, as in the shared maths")
    func ramps() throws {
        let cases = try fixture().warmUps
        #expect(cases.count > 10)
        for ramp in cases {
            let type = try ramp.input.exerciseType.map { try #require(ExerciseType(rawValue: $0)) }
            let sets = WorkoutSessionModel.generateWarmupSets(
                trackingMode: .weightReps,
                authorId: "author-1",
                workingWeightKg: ramp.input.workingWeightKg,
                workingReps: ramp.input.workingReps,
                setTargets: [],
                exercise: type.map { PushDay.lift("lift", muscles: [.chest], type: $0) },
                count: ramp.input.count,
                isWarm: ramp.input.isWarm
            )
            #expect(sets.count == ramp.expected.count, "\(ramp.name)")
            for (set, expected) in zip(sets, ramp.expected) {
                #expect((set.weightKg == nil) == (expected[0] == nil), "\(ramp.name)")
                #expect(abs((set.weightKg ?? 0) - (expected[0] ?? 0)) < 0.01, "\(ramp.name)")
                #expect(set.reps.map(Double.init) == expected[1], "\(ramp.name)")
            }
        }
    }
}

/// A push day: two chest presses, a shoulder press, a fly and a pushdown.
@MainActor
enum PushDay {

    static let bench = lift("Bench Press", muscles: [.chest], helpers: [.triceps, .frontDelts], type: .compoundUpper)
    static let incline = lift("Incline Press", muscles: [.chest], helpers: [.triceps], type: .compoundUpper)
    static let shoulders = lift("Shoulder Press", muscles: [.frontDelts], helpers: [.triceps], type: .compoundUpper)
    static let fly = lift("Cable Fly", muscles: [.chest], type: .isolationUpper)
    static let pushdown = lift("Pushdown", muscles: [.triceps], type: .isolationUpper)

    static let all = [bench, incline, shoulders, fly, pushdown]

    static func lift(_ name: String, muscles: [Muscles], helpers: [Muscles] = [], type: ExerciseType) -> ExerciseModel {
        var groups: [Muscles: MuscleTargetType] = [:]
        for muscle in helpers { groups[muscle] = .secondary }
        for muscle in muscles { groups[muscle] = .primary }
        return ExerciseModel(
            id: name, authorId: "author-1", name: name, trackableMetrics: [.weight, .reps], type: type,
            laterality: .bilateral, muscleGroups: groups, isBodyweight: false,
            rangeOfMotion: 4, stability: 4, bodyWeightContribution: 0, alternateNames: []
        )
    }

    static func template(_ change: (inout [WorkoutTemplateExercise]) -> Void = { _ in }) -> WorkoutTemplateModel {
        var exercises = all.map { lift in
            WorkoutTemplateExercise(
                id: "slot-\(lift.name)", exercise: lift,
                setTargets: (1...3).map { SetTarget(setNumber: $0, minReps: 5, maxReps: 12) }, setRestTimers: false
            )
        }
        change(&exercises)
        return WorkoutTemplateModel(id: "push", authorId: "author-1", name: "Push Day", exercises: exercises)
    }

    /// The bench press at five reps of 100 kg last time, the rest at eight of 60.
    static func session(from template: WorkoutTemplateModel, lastTime: Bool = true) -> WorkoutSessionModel {
        let previous = WorkoutSessionModel(
            id: "last", authorId: "author-1", name: "Push Day", dateCreated: .now,
            exercises: template.exercises.map { planned in
                let isBench = planned.exercise.id == bench.id
                return WorkoutExerciseModel(
                    id: "last-\(planned.id)", authorId: "author-1", templateId: planned.exercise.id, name: planned.exercise.name,
                    trackingMode: .weightReps, index: 1,
                    sets: (1...3).map {
                        WorkoutSetModel(
                            id: "last-\(planned.id)-\($0)", authorId: "author-1", index: $0, reps: isBench ? 5 : 8,
                            weightKg: isBench ? 100 : 60, isWarmup: false, completedAt: .now, dateCreated: .now
                        )
                    }
                )
            }
        )
        return WorkoutSessionModel(
            id: "session-1", authorId: "author-1", template: template, previousWorkoutSession: lastTime ? previous : nil
        )
    }
}

/// The warm-ups a workout starts with.
@MainActor
struct WarmSessionTests {

    private func counts(_ session: WorkoutSessionModel) -> [Int] { session.exercises.map(\.warmups.count) }

    @Test("A later press on the same muscle keeps one warm-up, and a fly none")
    func laterExercisesGetFewer() {
        let session = PushDay.session(from: PushDay.template())
        #expect(counts(session) == [3, 1, 2, 0, 1])
        // The heaviest is the one that stays.
        #expect(session.exercises[1].warmups.map(\.weightKg) == [45])
        #expect(session.exercises[1].sets.map(\.index) == [1, 2, 3, 4])
    }

    @Test("The plan's own number is never cut")
    func aPlannedNumberStays() {
        let session = PushDay.session(from: PushDay.template { $0[1].warmupSetCount = 3 })
        #expect(counts(session) == [3, 3, 2, 0, 1])
    }

    @Test("Superset partners don't warm each other")
    func supersetPartnersStayCold() {
        let session = PushDay.session(from: PushDay.template {
            $0[0].supersetGroupId = "pair"
            $0[1].supersetGroupId = "pair"
        })
        #expect(counts(session) == [3, 2, 2, 0, 1])
    }
}
