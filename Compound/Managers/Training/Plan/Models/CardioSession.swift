//
//  CardioSession.swift
//  Compound
//

import Foundation

/// One swim, ride or run that was done, in `users/{uid}/cardio_sessions`. Only its owner can read it. It holds what a
/// training plan needs to adapt: no route, no laps and no heart-rate trace.
struct CardioSession: DataSyncModelProtocol, Equatable, ReplacesClearedFields {
    let id: String
    let userId: String
    let createdAt: Date
    /// "YYYY-MM-DD", in the person's own calendar.
    var day: String
    var kind: StoredWord<PlanSport>
    var minutes: Int
    var distanceMeters: Double?
    var climbedMeters: Double?
    /// The average, in beats a minute.
    var heartRate: Double?
    /// How hard it felt, from 1 to 10.
    var effort: Int?
    let source: StoredWord<CardioSource>
    /// The Apple Health workout it came from, which is never saved twice.
    var healthId: String?
    /// The planned session it stands for: the plan, and its place among its week's sessions.
    var planId: String?
    var plannedIndex: Int?
    /// A threshold test's result: watts for a ride, seconds for a kilometre or for 100 m otherwise.
    var testResult: Double?

    enum CodingKeys: String, CodingKey, CaseIterable {
        case id = "session_id"
        case userId = "user_id"
        case createdAt = "created_at"
        case day
        case kind
        case minutes
        case distanceMeters = "distance_m"
        case climbedMeters = "climbed_m"
        case heartRate = "heart_rate"
        case effort
        case source
        case healthId = "health_id"
        case planId = "plan_id"
        case plannedIndex = "planned_index"
        case testResult = "test_result"
    }

    var eventParameters: [String: Any] {
        ["cardio_session_id": id]
    }

    static var mock: Self {
        CardioSession(
            id: "cardio-1",
            userId: UserModel.mock.userId,
            createdAt: Date(timeIntervalSince1970: 1_799_000_000),
            day: "2027-01-05",
            kind: .known(.swim),
            minutes: 40,
            effort: 4,
            source: .known(.manual),
            planId: "plan-1",
            plannedIndex: 1
        )
    }
}
