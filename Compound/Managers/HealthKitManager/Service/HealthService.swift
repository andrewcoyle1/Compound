//
//  HealthService.swift
//  Compound
//
//  Created by Andrew Coyle on 06/10/2025.
//

#if canImport(HealthKit)
import HealthKit

/// What one feature needs from Apple Health. Each feature asks for its own scope at the moment
/// it is first used, so the permission sheet lists only what that feature reads and writes.
///
/// The single request this replaces asked for about sixty types, most of which nothing read:
/// every dietary micronutrient, activity summaries, basal energy, BMI, lean mass, height and waist. Add
/// a type here only together with the code that uses it, and keep the two purpose strings
/// (`NSHealthShareUsageDescription`, `NSHealthUpdateUsageDescription`) in step.
enum HealthDataScope: CaseIterable, Sendable {
    /// Starting a workout: saves the workout with its heart rate and active energy, and reads them live.
    case workouts
    /// Runs, rides and swims in Past Workouts: reads workouts other apps saved, with their distance and heart rate.
    case runs
    /// The Steps screen: reads step counts.
    case steps
    /// Logging or viewing weight: reads and writes weight, reads body fat.
    case bodyMeasurements
    /// The Nutrition tab: reads food logged in other apps, as daily energy and macro totals.
    case nutrition
    /// Onboarding's "Fill from Apple Health" buttons: each reads the one value its step asks for.
    case dateOfBirth
    case sex
    case height
    case weight
    /// Today's line after a short night: reads how long somebody slept.
    case sleep

    var typesToShare: Set<HKSampleType> {
        switch self {
        case .workouts: [HKObjectType.workoutType(), HKQuantityType(.activeEnergyBurned), HKQuantityType(.heartRate)]
        case .runs, .steps, .nutrition, .sleep: []
        case .bodyMeasurements: [HKQuantityType(.bodyMass)]
        case .dateOfBirth, .sex, .height, .weight: []
        }
    }

    var typesToRead: Set<HKObjectType> {
        switch self {
        case .workouts: [HKObjectType.workoutType(), HKQuantityType(.activeEnergyBurned), HKQuantityType(.heartRate)]
        case .runs: [
            HKObjectType.workoutType(), HKQuantityType(.distanceWalkingRunning), HKQuantityType(.distanceCycling),
            HKQuantityType(.distanceSwimming), HKQuantityType(.heartRate)
        ]
        case .steps: [HKQuantityType(.stepCount)]
        case .nutrition: Set(ProductionHealthKitNutritionService.types)
        case .bodyMeasurements: [HKQuantityType(.bodyMass), HKQuantityType(.bodyFatPercentage)]
        case .dateOfBirth: [HKCharacteristicType(.dateOfBirth)]
        case .sex: [HKCharacteristicType(.biologicalSex)]
        case .height: [HKQuantityType(.height)]
        case .weight: [HKQuantityType(.bodyMass)]
        case .sleep: [HKCategoryType(.sleepAnalysis)]
        }
    }
}

@MainActor
protocol HealthService {
    func canRequestAuthorisation() -> Bool
    func requestAuthorisation(for scope: HealthDataScope) async throws
    func needsAuthorisationForRequiredTypes() -> Bool
    func getHealthStore() -> HKHealthStore
    // The reads behind onboarding's "Fill from Apple Health". Each returns nil when Apple Health
    // holds nothing or read access was refused: HealthKit does not tell the two apart.
    func readDateOfBirth() -> Date?
    func readSex() -> Gender?
    func readLatestHeightCentimeters() async -> Double?
    func readLatestWeightKilograms() async -> Double?
    /// Whether there is an Apple Health to ask. It doesn't say whether reading sleep is allowed: nothing does.
    func canReadSleep() -> Bool
    /// The stretches asleep in `interval`, from every source. Empty when there are none, or read access is off.
    func readAsleep(in interval: DateInterval) async throws -> [DateInterval]
    /// Every run, ride and lift that something other than this app saved. Empty when read access is off.
    func readActivities() async throws -> [HealthActivity]
    /// Fires when they may have changed. Ends when cancelled.
    func activityChanges() -> AsyncStream<Void>
}
#endif
