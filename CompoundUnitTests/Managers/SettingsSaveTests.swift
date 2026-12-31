//
//  SettingsSaveTests.swift
//  CompoundUnitTests
//

import Foundation
import Testing
@testable import Compound

/// Changing one setting while the stored document has not loaded, or cannot be read. The screens
/// show the defaults then, and the save used to write every one of them over what the user chose.
/// Saving before signing in is that state: the document is stored and nothing has been read.
@MainActor
struct SettingsSaveTests {

    @Test("Test Changing A Workout Setting Before They Load Keeps The Rest")
    func testWorkoutSettings() async throws {
        var stored = WorkoutSettings(authorId: "user-1")
        stored.defaultRestDurationSeconds = 180
        let manager = WorkoutSettingsManager(workoutSettingsSyncEngine: TestManagers.documentEngine(stored, firestoreSaves: true))

        var edited = manager.workoutSettings
        edited.keepAlive = false
        try await manager.saveSettings(edited)
        try await manager.signIn(userId: "user-1", isNewUser: false)

        #expect(await TestManagers.eventually { manager.workoutSettings.defaultRestDurationSeconds == 180 })
        #expect(!manager.workoutSettings.keepAlive)
    }

    @Test("Test Changing The Step Goal Before Analytics Settings Load Keeps The Hidden Sections")
    func testAnalyticsSettings() async throws {
        let stored = AnalyticsSettings(authorId: "user-1", hiddenSectionIds: ["habits"])
        let manager = AnalyticsSettingsManager(settingsSyncEngine: TestManagers.documentEngine(stored, firestoreSaves: true))

        var edited = manager.analyticsSettings
        edited.dailyStepGoal = 12_000
        try await manager.saveSettings(edited)
        try await manager.signIn(userId: "user-1", isNewUser: false)

        #expect(await TestManagers.eventually { manager.analyticsSettings.hiddenSectionIds == ["habits"] })
        #expect(manager.analyticsSettings.dailyStepGoal == 12_000)
    }

    @Test("Test Changing A Food Setting Before They Load Keeps The Favorites")
    func testFoodLogSettings() async throws {
        var stored = FoodLogSettings(authorId: "user-1")
        stored.favouriteFoodIds = ["oats"]
        let manager = FoodLogSettingsManager(foodLogSettingsSyncEngine: TestManagers.documentEngine(stored, firestoreSaves: true))

        var edited = manager.foodLogSettings
        edited.showOverages = true
        try await manager.saveSettings(edited)
        try await manager.signIn(userId: "user-1", isNewUser: false)

        #expect(await TestManagers.eventually { manager.foodLogSettings.favouriteFoodIds == ["oats"] })
        #expect(manager.foodLogSettings.showOverages)
    }

    /// The second save comes before the listener has delivered the first, so it matches what loaded.
    @Test("Test Turning A Setting On And Off Again Leaves It Off")
    func testQuickReversal() async throws {
        let stored = FoodLogSettings(authorId: "user-1")
        let manager = FoodLogSettingsManager(foodLogSettingsSyncEngine: TestManagers.documentEngine(stored, firestoreSaves: true))
        let off = manager.foodLogSettings
        var turnedOn = off
        turnedOn.showOverages = true

        try await manager.saveSettings(turnedOn)
        #expect(manager.foodLogSettings.showOverages)
        try await manager.saveSettings(off)
        try await manager.signIn(userId: "user-1", isNewUser: false)

        #expect(await TestManagers.eventually { manager.foodLogSettings.id == stored.id })
        #expect(!manager.foodLogSettings.showOverages)
    }

    @Test("Test Adding An Exercise Note Before Its Settings Load Keeps The Rest Override")
    func testExerciseNote() async throws {
        var stored = ExerciseSettingsModel(id: "bench", authorId: "user-1")
        stored.restDurationOverride = 150
        let manager = ExerciseSettingsManager(syncEngine: TestManagers.collectionEngine([stored], firestoreSaves: true))

        try await manager.setNote("Elbows in", for: "bench")
        await manager.signIn(userId: "user-1")

        #expect(await TestManagers.eventually { manager.restOverride(for: "bench") == 150 })
        #expect(manager.note(for: "bench") == "Elbows in")
    }
}

/// What the services ask Firestore to write, and that nothing but the profile's delete waits for it.
@MainActor
struct FirestoreServiceWriteTests {

    private final class Writer: FirestoreWriting {
        var known: FirestoreFieldWrite.StoredDocument = .present
        private(set) var sets: [[String: Any]] = []
        private(set) var calls: [String] = []

        func set(_ data: [String: Any], mergeFields: [String]?, path: String, id: String) {
            sets.append(data)
            calls.append("set")
        }
        func update(_ data: [String: Any], listChanges: [String: FirestoreFieldWrite.ListChange], path: String, id: String) { calls.append("update") }
        func delete(path: String, id: String) { calls.append("delete") }
        func deleteOnServer(path: String, id: String) async throws { calls.append("deleteOnServer") }
        func stored(path: String, id: String) async -> FirestoreFieldWrite.StoredDocument { known }
    }

    private func saveStepGoal(knowing known: FirestoreFieldWrite.StoredDocument) async throws -> Set<String> {
        let writer = Writer()
        writer.known = known
        let service = FirestoreDocumentService<AnalyticsSettings>(collectionPath: { "settings" }, writer: writer)
        var settings = AnalyticsSettings(authorId: "user-1")
        settings.dailyStepGoal = 9_000
        try await FirestoreFieldWrite.$changes.withValue(FieldChanges(fields: ["daily_step_goal"], isLoaded: false, canStandAlone: false)) {
            try await service.saveDocument(settings)
        }
        return Set(writer.sets.flatMap(\.keys))
    }

    @Test("Test One Changed Setting Writes One Field Over A Document That Cannot Be Read")
    func testNarrowedSave() async throws {
        #expect(try await saveStepGoal(knowing: .present) == ["daily_step_goal"])
    }

    @Test("Test The First Change Writes A Whole Document When There Is None")
    func testFirstSave() async throws {
        #expect(try await saveStepGoal(knowing: .missing) == ["id", "author_id", "hidden_section_ids", "daily_step_goal"])
    }

    @Test("Test A Change Is Refused When It Is Not Known What Is Stored")
    func testUnknownDocument() async {
        await #expect(throws: FirestoreFieldWrite.NotLoadedError.self) { try await saveStepGoal(knowing: .unknown) }
    }

    @Test("Test Updates And Deletes Are Queued And Only The Profile's Delete Waits")
    func testQueuedWrites() async throws {
        let writer = Writer()
        let settings = FirestoreDocumentService<AnalyticsSettings>(collectionPath: { "settings" }, writer: writer)
        let foods = FirestoreCollectionService<FoodModel>(collectionPath: { "foods" }, writer: writer)
        let profile = FirestoreDocumentService<UserModel>(collectionPath: { "users" }, deletesOnServer: true, writer: writer)

        try await settings.updateDocument(id: "a", data: ["daily_step_goal": 1])
        try await foods.deleteDocument(id: "b")
        try await profile.deleteDocument(id: "c")

        #expect(writer.calls == ["update", "delete", "deleteOnServer"])
    }
}
