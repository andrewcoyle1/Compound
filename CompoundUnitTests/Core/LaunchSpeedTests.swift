//
//  LaunchSpeedTests.swift
//  CompoundUnitTests
//
//  What a launch costs before the first screen, with years of logs on the phone: opening each store, reading it,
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

        let before = Logs.memory()
        let held = (
            engine("speed_meals") as CollectionSyncEngine<MealLogModel>, engine("speed_sessions") as CollectionSyncEngine<WorkoutSessionModel>,
            engine("speed_body") as CollectionSyncEngine<BodyMeasurementEntry>, engine("speed_steps") as CollectionSyncEngine<StepsModel>
        )
        print("SPEED | LAUNCH memory the logs take, \(Logs.years) years | \(Int(Logs.memory() - before)) MB of \(Int(Logs.memory())) MB")
        #expect(held.0.currentCollection.count == meals.count)

        Logs.time("LAUNCH an empty store") { _ = engine("speed_empty") as CollectionSyncEngine<StepsModel> }
        Logs.time("LAUNCH \(meals.count) meals") { _ = engine("speed_meals") as CollectionSyncEngine<MealLogModel> }
        Logs.time("LAUNCH \(sessions.count) workouts") { _ = engine("speed_sessions") as CollectionSyncEngine<WorkoutSessionModel> }
        Logs.time("LAUNCH \(Logs.days) weigh-ins") { _ = engine("speed_body") as CollectionSyncEngine<BodyMeasurementEntry> }
        Logs.time("LAUNCH \(Logs.days) days of steps") { _ = engine("speed_steps") as CollectionSyncEngine<StepsModel> }
    }

    /// The same four as the app opens them: together, off the main thread.
    @Test("Time Opening Them Together")
    func testOpeningTogether() async throws {
        try await store("speed_meals", Logs.meals())
        try await store("speed_sessions", Logs.sessions())
        try await store("speed_body", Logs.measurements())
        try await store("speed_steps", Logs.steps())
        let logs = KeptLogs()
        let logger = LogManager(services: [])
        let made = ContinuousClock().measure {
            _ = logs.collection(of: MealLogModel.self, remote: MockRemoteCollectionService(), managerKey: "speed_meals", logger: logger)
            _ = logs.collection(of: WorkoutSessionModel.self, remote: MockRemoteCollectionService(), managerKey: "speed_sessions", logger: logger)
            _ = logs.collection(of: BodyMeasurementEntry.self, remote: MockRemoteCollectionService(), managerKey: "speed_body", logger: logger)
            _ = logs.collection(of: StepsModel.self, remote: MockRemoteCollectionService(), managerKey: "speed_steps", logger: logger)
        }
        let (taken, worst) = try await longestHold { await logs.open() }
        print("SPEED | LAUNCH four stores made | \(made / .milliseconds(1)) ms")
        print("SPEED | LAUNCH four stores opened together | \(taken / .milliseconds(1)) ms | longest hold \(worst / .milliseconds(1)) ms")
    }

    @Test("Time The Built-In Exercises")
    func testLibrary() async throws {
        let library = try await Logs.exerciseLibrary()
        Logs.time("LAUNCH allExercises, read once") { _ = library.allExercises }
        Logs.time("LAUNCH six exercises looked up", runs: 3) {
            for index in 0..<6 { _ = library.allExercises.first { $0.id == "none-\(index)" } }
        }
        // The first launch ever, and the first after an update that changes the library.
        let written = try await ContinuousClock().measure { try await library.resetAndReseed() }
        print("SPEED | LAUNCH the library written | \(written / .milliseconds(1)) ms")
    }

    @Test("Time Making Every Manager")
    func testDependencies() {
        Logs.time("LAUNCH every manager, Mock samples", runs: 3) {
            _ = CoreInteractor(container: Dependencies(config: .mock(scenario: .existingSignedIn)).container)
        }
    }

    /// What the managers are asked while the app is in use, rather than once as it opens.
    @Test("Time What The Managers Are Asked")
    func testManagers() async throws {
        let interactor = CoreInteractor(container: try await Logs.container())
        let today = Date().dayKey
        Logs.time("MANAGER userMeals") { _ = interactor.userMeals.count }
        Logs.time("MANAGER one day's meals") { _ = try? interactor.getMeals(for: today) }
        Logs.time("MANAGER one day's totals") { _ = try? interactor.getDailyTotals(dayKey: today) }
        Logs.time("MANAGER workoutSessions") { _ = interactor.workoutSessions.count }
        Logs.time("MANAGER plan progress") { _ = interactor.activeMesocycleRun.map { MesocycleSchedule.progress(of: $0, sessions: interactor.workoutSessions) } }
        Logs.time("MANAGER bodyMeasurements") { _ = interactor.bodyMeasurements.count }

        let clock = ContinuousClock()
        let last = try await clock.measure {
            for index in 0..<6 {
                _ = try await interactor.getLastCompletedSessionsContainingExercise(exerciseTemplateId: "lift-\(index)", authorId: Logs.author)
            }
        }
        print("SPEED | MANAGER six exercises' last times | \(last / .milliseconds(1)) ms")
        let meal = try #require(interactor.userMeals.first)
        // Saving one meal: everything that follows the log is told, and the figures are worked out again.
        let saved = try await clock.measure {
            try await interactor.saveMeal(MealLogModel(mealId: "new", authorId: Logs.author, dayKey: today, date: .now, items: meal.items))
            _ = await TestManagers.eventually { interactor.userMeals.contains { $0.mealId == "new" } }
        }
        print("SPEED | MANAGER one meal saved | \(saved / .milliseconds(1)) ms")
        Logs.time("MANAGER expenditure after a save", runs: 1) { _ = interactor.expenditureHistory }
    }

    /// How long the main thread is held while the cloud's first answer is taken in and saved.
    @Test("Time The Cloud's First Answer")
    func testFirstAnswer() async throws {
        let meals = Logs.meals()
        try await store("speed_meals", meals)
        let meal = engine("speed_meals", cloud: meals)
        let (taken, worst) = try await longestHold(settling: .seconds(3)) { await meal.startListening() }
        print("SPEED | LAUNCH first answer, \(meals.count) meals | \(taken / .milliseconds(1)) ms | longest hold \(worst / .milliseconds(1)) ms")
    }

    /// How long `work` takes, and the longest the main thread is held while it runs.
    private func longestHold(settling: Duration = .zero, _ work: () async -> Void) async throws -> (taken: Duration, worst: Duration) {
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
        let taken = await clock.measure { await work() }
        try await Task.sleep(for: settling)
        beat.cancel()
        return (taken, await beat.value)
    }
}
