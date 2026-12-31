//
//  DeletedWorkouts.swift
//  Compound
//
//  Workouts the person deleted, kept on this phone for thirty days so that one can be put back. They are
//  gone from the account at once: friends stop seeing them, and no other device can bring them back.
//

import Foundation

struct DeletedWorkout: Codable, Identifiable, Equatable {
    let session: WorkoutSessionModel
    let deletedAt: Date

    var id: String { session.id }

    /// Whole days until it goes for good, the last one included.
    func daysLeft(now: Date) -> Int {
        max(0, Int(((DeletedWorkouts.keptFor - now.timeIntervalSince(deletedAt)) / 86_400).rounded(.up)))
    }
}

struct DeletedWorkouts {
    static let keptFor: TimeInterval = 30 * 86_400

    private let folder: URL

    /// - Parameter root: where every account's folder is.
    init(userId: String, root: URL = .applicationSupportDirectory) {
        folder = root.appending(path: "DeletedWorkouts", directoryHint: .isDirectory)
            .appending(path: userId, directoryHint: .isDirectory)
    }

    /// The last one deleted first. One past its thirty days goes for good.
    func all(now: Date = Date()) -> [DeletedWorkout] {
        // Silent: with no folder yet there are none.
        let files = (try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)) ?? []
        return files.compactMap { file -> DeletedWorkout? in
            guard let data = try? Data(contentsOf: file),
                  let deleted = try? JSONDecoder().decode(DeletedWorkout.self, from: data) else { return nil }
            guard deleted.daysLeft(now: now) > 0 else {
                try? FileManager.default.removeItem(at: file)
                return nil
            }
            return deleted
        }
        .sorted { $0.deletedAt > $1.deletedAt }
    }

    func keep(_ session: WorkoutSessionModel, at date: Date = Date()) throws {
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        try JSONEncoder().encode(DeletedWorkout(session: session, deletedAt: date))
            .write(to: file(session.id), options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
    }

    func remove(id: String) {
        // Silent: one that is gone already is what was asked for.
        try? FileManager.default.removeItem(at: file(id))
    }

    /// For an account that is deleted.
    func removeAll() {
        try? FileManager.default.removeItem(at: folder)
    }

    private func file(_ id: String) -> URL { folder.appending(path: "\(id).json") }
}

extension WorkoutSessionModel {
    /// Saved again after it was deleted. The cheers were other people's to give, and went with it.
    var putBack: WorkoutSessionModel {
        var session = self
        session.likedByUserIds = []
        return session
    }
}
