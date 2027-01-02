//
//  PlanWeekRecord.swift
//  Compound
//

import Foundation

/// How one week of a plan went, in `users/{uid}/plan_weeks`: what was sore, an illness, days off, and the sessions that
/// were moved or left out. Getting better clears what was there, so a save replaces every field.
struct PlanWeekRecord: DataSyncModelProtocol, Equatable, ReplacesClearedFields {
    var id: String { Self.id(planId: planId, monday: monday) }
    let planId: String
    let userId: String
    /// The week's first day, "YYYY-MM-DD".
    let monday: String
    var sore: [PlanSoreSpot]?
    var illness: StoredWord<PlanIllness>?
    /// Days in a row with no training, just before this week.
    var daysOff: Int?
    var moved: [PlanMovedSession]?
    /// The planned sessions that won't be done, by their place among the week's.
    var skipped: [Int]?
    /// The day a new plan was proposed and turned down.
    var declinedOn: String?

    enum CodingKeys: String, CodingKey, CaseIterable {
        case planId = "plan_id"
        case userId = "user_id"
        case monday
        case sore
        case illness
        case daysOff = "days_off"
        case moved
        case skipped
        case declinedOn = "declined_on"
    }

    static func id(planId: String, monday: String) -> String {
        "\(planId)_\(monday)"
    }

    var eventParameters: [String: Any] {
        ["plan_week_id": id]
    }

    static var mock: Self {
        PlanWeekRecord(
            planId: "plan-1",
            userId: UserModel.mock.userId,
            monday: "2027-01-04",
            sore: [PlanSoreSpot(area: .known(.calf), pain: 4, isWorse: false)],
            moved: [PlanMovedSession(index: 1, toDay: "2027-01-06")]
        )
    }
}

struct PlanSoreSpot: Codable, Hashable, Sendable {
    let area: StoredWord<SoreArea>
    /// The worst it gets while training or after, from 0 to 10.
    let pain: Int
    /// It is worse the morning after training, or worse than a week ago.
    let isWorse: Bool

    enum CodingKeys: String, CodingKey {
        case area
        case pain
        case isWorse = "is_worse"
    }
}

/// A planned session done on another day of its week.
struct PlanMovedSession: Codable, Hashable, Sendable {
    /// Its place among the week's sessions.
    let index: Int
    let toDay: String

    enum CodingKeys: String, CodingKey {
        case index
        case toDay = "to_day"
    }
}
