//
//  HealthKitService+Activities.swift
//  Compound
//

#if canImport(HealthKit)
import HealthKit

extension HealthKitService {
    private nonisolated static let kinds: [HKWorkoutActivityType: HealthActivity.Kind] = [
        .running: .run,
        .cycling: .ride,
        .swimming: .swim,
        .traditionalStrengthTraining: .lift,
        .functionalStrengthTraining: .lift
    ]

    /// Off the main actor: years of runs come back at once.
    @concurrent
    nonisolated func readActivities() async throws -> [HealthActivity] {
        let types = Self.kinds.keys.map { HKQuery.predicateForWorkouts(with: $0) }
        let descriptor = HKSampleQueryDescriptor(
            predicates: [.workout(NSCompoundPredicate(andPredicateWithSubpredicates: [
                NSCompoundPredicate(orPredicateWithSubpredicates: types),
                HKHealthStore.notFromThisApp
            ]))],
            sortDescriptors: [SortDescriptor(\.startDate, order: .reverse)]
        )
        return try await descriptor.result(for: healthStore).compactMap(Self.activity)
    }

    func activityChanges() -> AsyncStream<Void> {
        healthStore.changeNotifications(for: [HKObjectType.workoutType()])
    }

    private nonisolated static func activity(_ workout: HKWorkout) -> HealthActivity? {
        guard let kind = kinds[workout.workoutActivityType] else { return nil }
        let distance: HKQuantityType? = switch kind {
        case .run: HKQuantityType(.distanceWalkingRunning)
        case .ride: HKQuantityType(.distanceCycling)
        case .swim: HKQuantityType(.distanceSwimming)
        case .lift: nil
        }
        let beats = HKUnit.count().unitDivided(by: .minute())
        let climbed = workout.metadata?[HKMetadataKeyElevationAscended] as? HKQuantity
        return HealthActivity(
            id: workout.uuid,
            kind: kind,
            start: workout.startDate,
            end: workout.endDate,
            duration: workout.duration,
            distanceMeters: distance.flatMap { workout.statistics(for: $0)?.sumQuantity()?.doubleValue(for: .meter()) },
            climbedMeters: climbed?.doubleValue(for: .meter()),
            heartRate: workout.statistics(for: HKQuantityType(.heartRate))?.averageQuantity()?.doubleValue(for: beats),
            source: workout.sourceRevision.source.name
        )
    }
}
#endif
