//
//  FriendStatusManager.swift
//  Compound
//
//  Who is on a break, as each person tells the people who may see their workouts.
//

@preconcurrency import FirebaseFirestore
import SwiftUI

/// `users/{uid}/shared/status`. It says when someone is back, and never why they are away.
struct FriendStatus: Codable, Sendable, Equatable {
    var awayUntil: Date?

    enum CodingKeys: String, CodingKey {
        case awayUntil = "away_until"
    }
}

@MainActor
protocol FriendStatusService {
    /// Nil where they have said nothing.
    func status(of userId: String) async throws -> FriendStatus?
    /// Nil takes it back. Queued on the phone, like any other save.
    func share(_ status: FriendStatus?, userId: String) throws
}

@Observable
@MainActor
final class FriendStatusManager {
    private let service: FriendStatusService
    private var statuses: [String: FriendStatus] = [:]

    /// Read for this many people at most: a bar holds eight, and each is one document.
    private static let mostRead = 30

    init(service: FriendStatusService) {
        self.service = service
    }

    func awayUntil(_ userId: String, now: Date = .now) -> Date? {
        statuses[userId]?.awayUntil.flatMap { $0 > now ? $0 : nil }
    }

    /// Someone whose status can't be read keeps the one they had.
    func refresh(_ userIds: [String]) async {
        for userId in userIds.prefix(Self.mostRead) {
            guard let status = try? await service.status(of: userId) else { continue }
            if statuses[userId] != status { statuses[userId] = status }
        }
    }

    func share(awayUntil date: Date?, userId: String) throws {
        try service.share(date.map { FriendStatus(awayUntil: $0) }, userId: userId)
    }
}

struct FirebaseFriendStatusService: FriendStatusService {

    private func document(_ userId: String) -> DocumentReference {
        Firestore.firestore().collection("users").document(userId).collection("shared").document("status")
    }

    func status(of userId: String) async throws -> FriendStatus? {
        let snapshot = try await document(userId).getDocument()
        return snapshot.exists ? try snapshot.data(as: FriendStatus.self) : FriendStatus()
    }

    func share(_ status: FriendStatus?, userId: String) throws {
        if let status {
            document(userId).queueSet(try Firestore.Encoder().encode(status))
        } else {
            document(userId).queueDelete()
        }
    }
}

@MainActor
final class MockFriendStatusService: FriendStatusService {
    private(set) var statuses: [String: FriendStatus]

    init(statuses: [String: FriendStatus] = [:]) {
        self.statuses = statuses
    }

    func status(of userId: String) async throws -> FriendStatus? { statuses[userId] ?? FriendStatus() }

    func share(_ status: FriendStatus?, userId: String) throws { statuses[userId] = status }
}
