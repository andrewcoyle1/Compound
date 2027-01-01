//
//  ProgressLogs.swift
//  CompoundUnitTests
//

import Foundation
@testable import Compound

/// Logs for Progress's tests, by how many days ago they are from. Nothing here is near midnight.
enum ProgressLogs {
    static let calendar = Calendar.current

    static func date(_ daysAgo: Int, hour: Int = 12) -> Date {
        let day = calendar.date(byAdding: .day, value: -daysAgo, to: calendar.startOfDay(for: .now)) ?? .now
        return calendar.date(byAdding: .hour, value: hour, to: day) ?? day
    }

    static func weighIn(_ weightKg: Double, _ daysAgo: Int, isDeleted: Bool = false) -> BodyMeasurementEntry {
        BodyMeasurementEntry(
            id: "weight-\(daysAgo)",
            authorId: "author-1",
            weightKg: weightKg,
            date: date(daysAgo),
            deletedAt: isDeleted ? .now : nil
        )
    }

    /// A weigh-in every other day for 80 days, along a straight line from one weight to the other.
    static func weighIns(from first: Double, to last: Double) -> [BodyMeasurementEntry] {
        stride(from: 80, through: 0, by: -2).map { weighIn(last + (first - last) * Double($0) / 80, $0) }
    }

    static func waist(_ centimeters: Double, _ daysAgo: Int) -> BodyMeasurementEntry {
        BodyMeasurementEntry(id: "waist-\(daysAgo)", authorId: "author-1", waistCircumference: centimeters, date: date(daysAgo))
    }

    static func neck(_ centimeters: Double, _ daysAgo: Int) -> BodyMeasurementEntry {
        BodyMeasurementEntry(id: "neck-\(daysAgo)", authorId: "author-1", neckCircumference: centimeters, date: date(daysAgo))
    }

    /// One set of an exercise.
    struct Lift {
        let id: String
        let weightKg: Double?
        let reps: Int

        init(_ id: String, _ weightKg: Double?, _ reps: Int) {
            self.id = id
            self.weightKg = weightKg
            self.reps = reps
        }
    }

    /// A finished workout of one set of each exercise.
    static func session(_ daysAgo: Int, _ lifts: [Lift], isFinished: Bool = true, isDeleted: Bool = false) -> WorkoutSessionModel {
        let done = date(daysAgo)
        return WorkoutSessionModel(
            id: "session-\(daysAgo)",
            authorId: "author-1",
            name: "Push Day",
            dateCreated: done,
            endedAt: isFinished ? done : nil,
            exercises: lifts.enumerated().map { index, lift in
                WorkoutExerciseModel(
                    id: "\(lift.id)-\(daysAgo)",
                    authorId: "author-1",
                    templateId: lift.id,
                    name: lift.id.capitalized,
                    trackingMode: lift.weightKg == nil ? .repsOnly : .weightReps,
                    index: index + 1,
                    sets: [
                        WorkoutSetModel(
                            id: "\(lift.id)-\(daysAgo)-1",
                            authorId: "author-1",
                            index: 1,
                            reps: lift.reps,
                            weightKg: lift.weightKg,
                            isWarmup: false,
                            completedAt: done,
                            dateCreated: done
                        )
                    ]
                )
            },
            deletedAt: isDeleted ? .now : nil
        )
    }

    /// A lift done once a week in sets of five, the last of them on `day`. Three at each of two weights are
    /// what a change is told from.
    static func weekly(_ id: String, _ weights: [Double], lastOn day: Int = 2, reps: Int = 5) -> [WorkoutSessionModel] {
        weights.reversed().enumerated().map { place, weight in
            session(day + place * 7, [.init(id, weight, reps)])
        }
    }

    static func meal(_ calories: Double, _ daysAgo: Int, protein: Double = 0) -> MealLogModel {
        let item = MealItemModel(
            itemId: "item-\(daysAgo)",
            sourceType: .ingredient,
            sourceId: "food",
            displayName: "Food",
            amount: 1,
            unit: "serving",
            nutrients: [.calories: calories, .protein: protein]
        )
        return MealLogModel(mealId: "meal-\(daysAgo)", authorId: "author-1", dayKey: date(daysAgo).dayKey, date: date(daysAgo), items: [item])
    }

    static func steps(_ number: Int, _ daysAgo: Int, id: String = "") -> StepsModel {
        StepsModel(id: "steps-\(daysAgo)\(id)", authorId: "author-1", number: number, date: date(daysAgo))
    }

    static func estimate(_ kcal: Double, _ daysAgo: Int, spread: Double = 100, isLearning: Bool = false) -> ExpenditureEstimate {
        ExpenditureEstimate(
            day: calendar.startOfDay(for: date(daysAgo)),
            kcal: kcal,
            source: isLearning ? .prior : .adaptive,
            isProvisional: isLearning,
            trendWeightKg: 80,
            weeklyTrendChangeKg: 0,
            loggedDays: 12,
            weighInCount: 8,
            windowDays: 28,
            stepAdjustmentKcal: 0,
            sdKcal: spread
        )
    }

    static func goal(_ objective: OverarchingObjective, target: Double, rate: Double = 0.5, status: WeightGoal.GoalStatus = .active) -> WeightGoal {
        WeightGoal(
            userId: "author-1",
            objective: objective,
            startingWeightKg: 88,
            targetWeightKg: target,
            weeklyChangeKg: rate,
            createdAt: date(200),
            status: status
        )
    }

    static func reader(_ range: ProgressRange = .threeMonths) -> ProgressReader {
        ProgressReader(now: .now, calendar: calendar, range: range)
    }
}
