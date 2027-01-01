//
//  BuiltInLibrary.swift
//  Compound
//

import Foundation
import SwiftfulDataManagers

/// What the app ships with and keeps on disk, such as its exercises. Read once and then held: each read fetches and
/// decodes every one of them, and screens ask for them on every drawing.
@Observable
@MainActor
final class BuiltInLibrary<T: DataSyncModelProtocol> {

    private let persistence: any LocalCollectionPersistence<T>
    private let managerKey: String
    private let areInOrder: ((T, T) -> Bool)?

    @ObservationIgnored private var kept: [T]?
    /// Read by whoever asks, so that a screen showing the library is told when it is replaced.
    private var revision = 0

    init(persistence: any LocalCollectionPersistence<T>, managerKey: String, sortedBy areInOrder: ((T, T) -> Bool)? = nil) {
        self.persistence = persistence
        self.managerKey = managerKey
        self.areInOrder = areInOrder
    }

    var items: [T] {
        _ = revision
        if let kept { return kept }
        // A failed read isn't held, so the next one tries again.
        guard let read = try? persistence.getCollection(managerKey: managerKey) else { return [] }
        let items = sorted(read)
        kept = items
        return items
    }

    /// In one save, off the main thread, so that closing the app part way leaves the old library whole.
    func replace(with items: [T]) async throws {
        try await persistence.saveCollection(managerKey: managerKey, items)
        kept = sorted(items)
        revision += 1
    }

    private func sorted(_ items: [T]) -> [T] {
        areInOrder.map { items.sorted(by: $0) } ?? items
    }
}
