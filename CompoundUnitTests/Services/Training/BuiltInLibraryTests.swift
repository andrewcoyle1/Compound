//
//  BuiltInLibraryTests.swift
//  CompoundUnitTests
//

import Foundation
import Observation
import Testing
@testable import Compound

@MainActor
struct BuiltInLibraryTests {

    private func exercises(_ count: Int) -> [ExerciseModel] { Array(PrebuiltSeedData.exercises.prefix(count)) }

    @Test("Test The Library Is Read From Disk Once")
    func testReadOnce() throws {
        let store = MockLocalCollectionPersistence(collection: exercises(3))
        let library = BuiltInLibrary(persistence: store, managerKey: "library")
        #expect(library.items.count == 3)

        // Changed behind its back, which nothing in the app does: what is held is what is answered.
        try store.saveDocument(managerKey: "library", exercises(1)[0])

        #expect(library.items.count == 3)
    }

    @Test("Test Replacing The Library Shows, Is Kept And Redraws")
    func testReplacing() async throws {
        let store = MockLocalCollectionPersistence(collection: exercises(3))
        let library = BuiltInLibrary(persistence: store, managerKey: "library") { $0.id > $1.id }
        try await confirmation("told that it changed") { told in
            withObservationTracking { _ = library.items } onChange: { told() }
            try await library.replace(with: exercises(2))
        }

        #expect(library.items.map(\.id) == exercises(2).map(\.id).sorted(by: >))
        #expect(try store.getCollection(managerKey: "library").count == 2)
    }

    @Test("Test The Real Store Keeps A Replaced Library")
    func testRealStore() async throws {
        let key = TestManagers.key("library")
        let store = SwiftDataCollectionPersistence<ExerciseModel>(managerKey: key)
        let library = BuiltInLibrary(persistence: store, managerKey: key)
        try await library.replace(with: exercises(5))
        try await library.replace(with: exercises(2))

        let opened = try SwiftDataCollectionPersistence<ExerciseModel>(managerKey: key).getCollection(managerKey: key)
        #expect(Set(opened.map(\.id)) == Set(exercises(2).map(\.id)))
        try await store.saveCollection(managerKey: key, [])
    }
}
