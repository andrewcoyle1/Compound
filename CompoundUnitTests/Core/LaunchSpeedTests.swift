//
//  LaunchSpeedTests.swift
//  CompoundUnitTests
//
//  What a launch costs before the first screen, with two years of logs on the phone: opening each store, reading it,
//  and taking in the cloud's first answer. Off unless asked for, like ScreenSpeedTests:
//  docs/specs/swiftui/performance.md has the command.
//

import Foundation
import Testing
@testable import Compound

@MainActor
@Suite(.serialized, .enabled(if: ProcessInfo.processInfo.environment["COMPOUND_SPEED"] != nil))
struct LaunchSpeedTests {

    private typealias Logs = ScreenSpeedTests

    private func store<T: DataSyncModelProtocol>(_ key: String, _ documents: [T]) async throws {
        try await SwiftDataCollectionPersistence<T>(managerKey: key).saveCollection(managerKey: key, documents)
    }

    private func engine<T: DataSyncModelProtocol>(_ key: String, cloud: [T] = []) -> CollectionSyncEngine<T> {
        CollectionSyncEngine<T>(remote: MockRemoteCollectionService(collection: cloud), managerKey: key)
    }

    @Test("Time Opening What Is Kept On The Phone")
    func testStores() async throws {
        let (meals, sessions) = (Logs.meals(), Logs.sessions())
        try await store("speed_meals", meals)
        try await store("speed_sessions", sessions)
        try await store("speed_body", Logs.measurements())
        try await store("speed_steps", Logs.steps())
        try await store("speed_empty", [StepsModel]())

        Logs.time("LAUNCH an empty store") { _ = engine("speed_empty") as CollectionSyncEngine<StepsModel> }
        Logs.time("LAUNCH 2,920 meals") { _ = engine("speed_meals") as CollectionSyncEngine<MealLogModel> }
        Logs.time("LAUNCH 365 workouts") { _ = engine("speed_sessions") as CollectionSyncEngine<WorkoutSessionModel> }
        Logs.time("LAUNCH 730 weigh-ins") { _ = engine("speed_body") as CollectionSyncEngine<BodyMeasurementEntry> }
        Logs.time("LAUNCH 730 days of steps") { _ = engine("speed_steps") as CollectionSyncEngine<StepsModel> }
    }

    @Test("Time The Built-In Exercises")
    func testLibrary() async throws {
        let library = try await Logs.exerciseLibrary()
        Logs.time("LAUNCH allExercises, read once") { _ = library.allExercises }
        Logs.time("LAUNCH six exercises looked up", runs: 3) {
            for index in 0..<6 { _ = library.allExercises.first { $0.id == "none-\(index)" } }
        }
        // The first launch ever, and the first after an update that changes the library.
        Logs.time("LAUNCH the library written", runs: 2) { try? library.resetAndReseed() }
    }

    @Test("Time Making Every Manager")
    func testDependencies() {
        Logs.time("LAUNCH every manager, Mock samples", runs: 3) {
            _ = CoreInteractor(container: Dependencies(config: .mock(scenario: .existingSignedIn)).container)
        }
    }

    /// How long the main thread is held while the cloud's first answer is taken in and saved.
    @Test("Time The Cloud's First Answer")
    func testFirstAnswer() async throws {
        let meals = Logs.meals()
        try await store("speed_meals", meals)
        let meal = engine("speed_meals", cloud: meals)
        let clock = ContinuousClock()
        let beat = Task { @MainActor in
            var (worst, last) = (Duration.zero, clock.now)
            while !Task.isCancelled {
                await Task.yield()
                worst = max(worst, last.duration(to: clock.now))
                last = clock.now
            }
            return worst
        }
        let taken = await clock.measure { await meal.startListening() }
        try await Task.sleep(for: .seconds(3))
        beat.cancel()
        let worst = await beat.value
        print("SPEED | LAUNCH first answer, 2,920 meals | \(taken / .milliseconds(1)) ms | longest hold \(worst / .milliseconds(1)) ms")
    }
}
