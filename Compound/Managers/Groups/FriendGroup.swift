//
//  FriendGroup.swift
//  Compound
//

import Foundation

/// A named group, at `groups/{id}`: up to eight people who see each other's plates on one bar, whether they
/// follow each other or not. Its owner asks the people who follow them, and each is in it once they say yes.
struct FriendGroup: Codable, Sendable, Identifiable, Equatable {
    let id: String
    var ownerId: String
    var name: String
    var memberIds: [String]
    /// Asked, and not in it yet. Someone who said no stays here, so that nobody is told.
    var invitedIds: [String]
    let dateCreated: Date

    /// The rules refuse more.
    static let mostPeople = SharedBar.mostPeople
    static let nameMaxLength = 30

    init(
        id: String = UUID().uuidString, ownerId: String, name: String, memberIds: [String], invitedIds: [String] = [], dateCreated: Date = .now
    ) {
        self.id = id
        self.ownerId = ownerId
        self.name = name
        self.memberIds = memberIds
        self.invitedIds = invitedIds
        self.dateCreated = dateCreated
    }

    enum CodingKeys: String, CodingKey {
        case id
        case ownerId = "owner_id"
        case name
        case memberIds = "member_ids"
        case invitedIds = "invited_ids"
        case dateCreated = "date_created"
    }

    func asks(_ userId: String) -> Bool { !memberIds.contains(userId) && invitedIds.contains(userId) }

    /// How many more can be asked.
    var room: Int { max(Self.mostPeople - Set(memberIds + invitedIds).count, 0) }
}

/// What one member tells the others, at `groups/{id}/weeks/{uid}`: when they trained this week, and how often
/// they mean to. It says nothing of a workout itself, and one kept to yourself isn't in it.
struct GroupWeek: Codable, Sendable, Equatable {
    var trainedAt: [Date]
    var goal: Int

    /// The rules refuse more.
    private static let mostWorkouts = 50

    enum CodingKeys: String, CodingKey {
        case trainedAt = "trained_at"
        case goal
    }

    /// The reader's own, from their workouts.
    static func make(
        user: UserModel, sessions: [WorkoutSessionModel], inWeekOf date: Date = .now, calendar: Calendar = .current
    ) -> GroupWeek {
        let trained = WorkoutSessionHighlights.sessions(of: user.userId, inWeekOf: date, history: sessions, calendar: calendar)
            .filter { $0.isKeptPrivate != true }
            .map(\.dateCreated)
            .sorted()
        return GroupWeek(trainedAt: Array(trained.suffix(mostWorkouts)), goal: CircleWeek.goal(for: user))
    }

    /// The days it holds can be from a week before, until their app next writes.
    func trained(inWeekOf date: Date, calendar: Calendar = .current) -> [Date] {
        trainedAt.filter { calendar.isDate($0, equalTo: date, toGranularity: .weekOfYear) }.sorted()
    }
}

extension FriendGroup {
    /// One the mock user is in, and one they are asked into. Members match `UserModel.mocks` where they can.
    static var mocks: [FriendGroup] {
        [
            FriendGroup(id: "mock_group_1", ownerId: "user1", name: "Garage Crew", memberIds: ["user1", "user3", "mock_user_123"], invitedIds: ["user4"]),
            FriendGroup(id: "mock_group_2", ownerId: "user3", name: "Early Birds", memberIds: ["user3", "user4"], invitedIds: ["mock_user_123"])
        ]
    }

    static var mockWeeks: [String: [String: GroupWeek]] {
        let week = Calendar.current.dateInterval(of: .weekOfYear, for: .now)?.start ?? .now
        let length = max(Date.now.timeIntervalSince(week), 60)
        func trained(_ count: Int, goal: Int) -> GroupWeek {
            GroupWeek(trainedAt: (1...max(count, 1)).prefix(count).map { week.addingTimeInterval(length * Double($0) / Double(count + 1)) }, goal: goal)
        }
        return ["mock_group_1": ["user1": trained(2, goal: 4), "user3": trained(3, goal: 4)]]
    }
}
