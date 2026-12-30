//
//  PlanEditStore.swift
//  Compound
//
//  What a plan's editor keeps on this iPhone and nowhere else: changes not yet saved, and the plan as
//  it was before the last save. Neither is part of the plan, so neither goes to Firestore.
//

import Foundation

/// Changes waiting to be saved.
struct PlanDraft: Codable, Sendable {
    /// The saved plan they were made to.
    let saved: Mesocycle
    let edited: Mesocycle
    let changedAt: Date
}

/// A plan as it was before a save.
struct PlanVersion: Codable, Sendable {
    /// How long it can be gone back to. Compound's own choice.
    static let daysKept = 30

    let plan: Mesocycle
    let replacedAt: Date

    func isKept(now: Date = Date()) -> Bool {
        now.timeIntervalSince(replacedAt) < Double(Self.daysKept) * 86_400
    }
}

/// One small file for each, under the account's own folder, so another account on this phone never
/// sees them.
@MainActor
struct PlanEditStore {

    let folder: URL

    init(folder: URL = URL.applicationSupportDirectory.appending(path: "PlanEdits")) {
        self.folder = folder
    }

    /// One that nothing else reads, for the mock app and the tests.
    static func temporary() -> PlanEditStore {
        PlanEditStore(folder: URL.temporaryDirectory.appending(path: "PlanEdits-\(UUID().uuidString)"))
    }

    func draft(planId: String, userId: String) -> PlanDraft? {
        read(file("draft", planId, userId))
    }

    /// Nil when there is nothing waiting any more.
    func keep(_ draft: PlanDraft?, planId: String, userId: String) throws {
        try write(draft, to: file("draft", planId, userId))
    }

    func version(planId: String, userId: String, now: Date = Date()) -> PlanVersion? {
        let version: PlanVersion? = read(file("before", planId, userId))
        return version?.isKept(now: now) == true ? version : nil
    }

    func keep(_ version: PlanVersion?, planId: String, userId: String) throws {
        try write(version, to: file("before", planId, userId))
    }

    func standIns(userId: String) -> [StandIn] {
        read(standInsFile(userId)) ?? []
    }

    func keep(_ standIns: [StandIn], userId: String) throws {
        try write(standIns.isEmpty ? nil : standIns, to: standInsFile(userId))
    }

    private func standInsFile(_ userId: String) -> URL {
        folder.appending(path: safe(userId)).appending(path: "stand-ins.json")
    }

    /// For a deleted plan.
    func forget(planId: String, userId: String) {
        try? FileManager.default.removeItem(at: file("draft", planId, userId))
        try? FileManager.default.removeItem(at: file("before", planId, userId))
    }

    /// For a deleted account.
    func forget(userId: String) {
        try? FileManager.default.removeItem(at: folder.appending(path: safe(userId)))
    }

    private func file(_ kind: String, _ planId: String, _ userId: String) -> URL {
        folder.appending(path: safe(userId)).appending(path: "\(safe(planId))-\(kind).json")
    }

    /// An id is part of a file's name, so nothing in it may lead to another folder.
    private func safe(_ id: String) -> String {
        String(id.map { $0.isLetter || $0.isNumber || $0 == "-" || $0 == "_" ? $0 : "_" })
    }

    private func read<Value: Decodable>(_ file: URL) -> Value? {
        guard let data = try? Data(contentsOf: file) else { return nil }
        return try? JSONDecoder().decode(Value.self, from: data)
    }

    private func write<Value: Encodable>(_ value: Value?, to file: URL) throws {
        guard let value else {
            if FileManager.default.fileExists(atPath: file.path()) { try FileManager.default.removeItem(at: file) }
            return
        }
        try FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
        try JSONEncoder().encode(value).write(to: file, options: .atomic)
    }
}
