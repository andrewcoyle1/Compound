//
//  ChallengeModel.swift
//  Compound
//

import Foundation

/// `challenges/{id}`: a circle challenge — "train N times between these dates". The owner creates
/// it, in it alone, and asks a set of mutuals, who are in it once they say yes; any member may leave. It is
/// either a race, everyone to the same number, or together, one number between everyone. The running counts live in `challenges/{id}/progress/{uid}`, written only by the
/// `onWorkoutSessionEndedForChallenges` Cloud Function.
struct ChallengeModel: Codable, Identifiable, Sendable, Equatable {
    let id: String
    let ownerId: String
    var title: String
    let targetSessions: Int
    let startsAt: Date
    let endsAt: Date
    var memberIds: [String]
    let dateCreated: Date
    /// `together`, or nil for a race. An older version of the app shows both as a race.
    var kind: String?
    /// Who was asked and hasn't joined. Someone who said no stays here, so that nobody is told.
    var invitedIds: [String]?

    static let together = "together"
    /// The lengths the create screen offers.
    static let durations: [Int] = [7, 14, 30]
    static let titleMaxLength = 60
    static let targetRange = 1...100

    init(
        id: String = UUID().uuidString,
        ownerId: String,
        title: String,
        targetSessions: Int,
        startsAt: Date,
        endsAt: Date,
        memberIds: [String],
        dateCreated: Date = .now,
        kind: String? = nil,
        invitedIds: [String]? = nil
    ) {
        self.id = id
        self.ownerId = ownerId
        self.title = title
        self.targetSessions = targetSessions
        self.startsAt = startsAt
        self.endsAt = endsAt
        self.memberIds = memberIds
        self.dateCreated = dateCreated
        self.kind = kind
        self.invitedIds = invitedIds
    }

    enum CodingKeys: String, CodingKey {
        case id
        case ownerId = "owner_id"
        case title
        case targetSessions = "target_sessions"
        case startsAt = "starts_at"
        case endsAt = "ends_at"
        case memberIds = "member_ids"
        case dateCreated = "date_created"
        case kind
        case invitedIds = "invited_ids"
    }

    /// One target between everyone, and no ranking.
    var isTogether: Bool { kind == Self.together }

    func asks(_ userId: String) -> Bool { !memberIds.contains(userId) && invitedIds?.contains(userId) == true }

    /// Whole days from the first to the last.
    var lengthInDays: Int { max(Int((endsAt.timeIntervalSince(startsAt) / 86_400).rounded()), 1) }

    func isActive(at date: Date) -> Bool {
        startsAt <= date && date < endsAt
    }

    /// Whole days left, counting today; zero once it has ended.
    func daysLeft(from date: Date, calendar: Calendar = .current) -> Int {
        guard date < endsAt else { return 0 }
        let start = calendar.startOfDay(for: date)
        let end = calendar.startOfDay(for: endsAt)
        return max((calendar.dateComponents([.day], from: start, to: end).day ?? 0), 1)
    }
}

/// `challenges/{id}/progress/{uid}`. The document id is the member; a member with no document has
/// not trained since the challenge began.
struct ChallengeProgressModel: Codable, Sendable, Equatable {
    let sessions: Int
    let updatedAt: Date?

    enum CodingKeys: String, CodingKey {
        case sessions
        case updatedAt = "updated_at"
    }
}

/// What the New Challenge screen asks for.
struct ChallengePlan: Equatable, Sendable {
    let title: String
    let targetSessions: Int
    let durationDays: Int
    let isTogether: Bool
    let askedIds: [String]
}

extension ChallengeModel {
    /// Challenges for the mock signed-in user (`mock_user_123`) and their mutuals.
    static var mocks: [ChallengeModel] {
        let now = Date()
        let day: TimeInterval = 86_400
        return [
            ChallengeModel(
                id: "mock_challenge_1",
                ownerId: "mock_user_123",
                title: "October Grind",
                targetSessions: 12,
                startsAt: now.addingTimeInterval(-10 * day),
                endsAt: now.addingTimeInterval(20 * day),
                memberIds: ["mock_user_123", "user1", "user3", "user4", "user5"],
                dateCreated: now.addingTimeInterval(-10 * day)
            ),
            ChallengeModel(
                id: "mock_challenge_2",
                ownerId: "user1",
                title: "Two-Week Kickstart",
                targetSessions: 6,
                startsAt: now.addingTimeInterval(-4 * day),
                endsAt: now.addingTimeInterval(10 * day),
                memberIds: ["user1", "mock_user_123", "user3"],
                dateCreated: now.addingTimeInterval(-4 * day)
            ),
            ChallengeModel(
                id: "mock_challenge_3",
                ownerId: "mock_user_123",
                title: "24 Together",
                targetSessions: 24,
                startsAt: now.addingTimeInterval(-9 * day),
                endsAt: now.addingTimeInterval(5 * day),
                memberIds: ["mock_user_123", "user1", "user3"],
                dateCreated: now.addingTimeInterval(-9 * day),
                kind: ChallengeModel.together
            ),
            ChallengeModel(
                id: "mock_challenge_4",
                ownerId: "user3",
                title: "18 Together",
                targetSessions: 18,
                startsAt: now.addingTimeInterval(-day),
                endsAt: now.addingTimeInterval(13 * day),
                memberIds: ["user3"],
                dateCreated: now.addingTimeInterval(-day),
                kind: ChallengeModel.together,
                invitedIds: ["mock_user_123", "user4"]
            )
        ]
    }

    static var mock: ChallengeModel { mocks[0] }

    /// Sessions per member, keyed by challenge id, for the mocks above.
    static var mockProgress: [String: [String: Int]] {
        [
            "mock_challenge_1": ["mock_user_123": 5, "user1": 7, "user3": 4, "user4": 2],
            "mock_challenge_2": ["user1": 3, "mock_user_123": 6, "user3": 1],
            "mock_challenge_3": ["user1": 6, "mock_user_123": 4, "user3": 4]
        ]
    }
}
