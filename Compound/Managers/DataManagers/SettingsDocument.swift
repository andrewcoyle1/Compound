//
//  SettingsDocument.swift
//  Compound
//

import Foundation

/// A document the user edits one value at a time, such as a page of settings.
///
/// Each save writes only what changed. The whole document used to be written, built from the
/// defaults whenever the stored one had not loaded or could not be read, so changing one setting
/// put every other one back to its default. It also undid a change made on another device since.
@Observable
@MainActor
final class SettingsDocument<T: DataSyncModelProtocol> {

    private let syncEngine: DocumentSyncEngine<T>
    /// Whether some of the fields alone make a document every client can read.
    private let canStandAlone: Bool
    /// The last save, shown until the listener delivers the document.
    private var lastSaved: T?

    var current: T? { syncEngine.currentDocument ?? lastSaved }

    init(syncEngine: DocumentSyncEngine<T>, canStandAlone: Bool = false) {
        self.syncEngine = syncEngine
        self.canStandAlone = canStandAlone
    }

    func startListening(documentId: String) async throws {
        try await syncEngine.startListening(documentId: documentId)
    }

    func stopListening() {
        lastSaved = nil
        syncEngine.stopListening()
    }

    /// Writes the whole document, for a new account that has none.
    func create(_ document: T) async throws {
        try await syncEngine.saveDocument(document)
    }

    /// Writes the fields of `edited` that differ from what is stored. `defaults` is what was shown
    /// if nothing has loaded.
    func save(_ edited: T, defaults: T) async throws {
        let loaded = syncEngine.currentDocument
        // Compared with the last save as well, because two quick ones can both come before the
        // listener delivers the first: turning a switch on and off again has to write both.
        var fields = try Self.changedFields(from: loaded ?? lastSaved ?? defaults, to: edited)
        if let lastSaved { fields.formUnion(try Self.changedFields(from: lastSaved, to: edited)) }
        guard !fields.isEmpty else { return }

        let changes = FieldChanges(fields: fields, isLoaded: loaded != nil, canStandAlone: canStandAlone)
        try await FirestoreFieldWrite.$changes.withValue(changes) {
            try await syncEngine.saveDocument(edited)
        }
        lastSaved = edited
    }

    /// Adds or removes one entry of a list that no model holds, because every device changes its own.
    func change(list field: String, _ change: FirestoreFieldWrite.ListChange) async throws {
        let list: [String] = if case .adding(let entry) = change { [entry] } else { [] }
        try await FirestoreFieldWrite.$listChanges.withValue([field: change]) {
            try await syncEngine.updateDocument(data: [field: list])
        }
    }

    private static func changedFields(from old: T, to new: T) throws -> Set<String> {
        let old = try stored(old)
        let new = try stored(new)
        return Set(old.keys).union(new.keys).filter { old[$0] != new[$0] }
    }

    private static func stored(_ document: T) throws -> [String: NSObject] {
        try JSONSerialization.jsonObject(with: JSONEncoder().encode(document)) as? [String: NSObject] ?? [:]
    }
}
