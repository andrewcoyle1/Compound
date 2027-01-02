//
//  KeptLogsTests.swift
//  CompoundUnitTests
//

import Foundation
import Testing
@testable import Compound

@MainActor
struct KeptLogsTests {

    private func steps(_ logs: KeptLogs, key: String) -> CollectionSyncEngine<StepsModel> {
        logs.collection(of: StepsModel.self, remote: MockRemoteCollectionService(), managerKey: key, logger: LogManager(services: []))
    }

    /// An engine nobody opened looks empty, which is why the first screen waits for this.
    @Test("Test Nothing Is Read Until It Is Opened")
    func testNothingIsReadUntilItIsOpened() async throws {
        let key = "kept_\(UUID().uuidString)"
        let saved = StepsModel.mocks
        try #require(!saved.isEmpty)
        try await SwiftDataCollectionPersistence<StepsModel>(managerKey: key).saveCollection(managerKey: key, saved)

        let logs = KeptLogs()
        let engine = steps(logs, key: key)
        #expect(!engine.isLoaded)
        #expect(engine.currentCollection.isEmpty)

        await logs.open()
        #expect(engine.isLoaded)
        #expect(Set(engine.currentCollection.map(\.id)) == Set(saved.map(\.id)))
    }

    /// Siri, the Live Activity and the first screen may each ask, so the second time must change nothing.
    @Test("Test Opening Again Keeps What Was Logged Since")
    func testOpeningAgainKeepsWhatWasLoggedSince() async throws {
        let logs = KeptLogs()
        let engine = steps(logs, key: "kept_\(UUID().uuidString)")
        await logs.open()
        await engine.startListening()
        let logged = try #require(StepsModel.mocks.first)
        try await engine.saveDocument(logged)
        #expect(await TestManagers.eventually { engine.currentCollection.map(\.id) == [logged.id] })

        await logs.open()
        #expect(engine.currentCollection.map(\.id) == [logged.id])
    }
}
