//
//  PhoneLogs.swift
//  Compound
//

import Foundation

/// What was logged on this phone before signing in to an account that has its own data, so that it can
/// be brought along. Whatever came from Apple Health stays out: the account reads it from there itself.
struct PhoneLogs {
    let userId: String
    let workouts: [WorkoutSessionModel]
    let meals: [MealLogModel]
    let weighIns: [BodyMeasurementEntry]

    init(userId: String, workouts: [WorkoutSessionModel], meals: [MealLogModel], weighIns: [BodyMeasurementEntry]) {
        self.userId = userId
        self.workouts = workouts.filter { $0.isFinishedWorkout && $0.authorId == userId }
        self.meals = meals.filter { !$0.isHealthKitImport && $0.authorId == userId }
        self.weighIns = weighIns.filter { $0.deletedAt == nil && $0.healthKitUUID == nil && $0.authorId == userId }
    }

    var isEmpty: Bool { workouts.isEmpty && meals.isEmpty && weighIns.isEmpty }

    /// "3 workouts, 5 meals"
    var words: String {
        var parts: [String] = []
        if !workouts.isEmpty { parts.append(String(localized: "\(workouts.count) workouts")) }
        if !meals.isEmpty { parts.append(String(localized: "\(meals.count) meals")) }
        if !weighIns.isEmpty { parts.append(String(localized: "\(weighIns.count) weigh-ins")) }
        return parts.formatted(.list(type: .and))
    }

    /// The same logs as another account's own. Each is a new document, so nothing already there is touched.
    func copies(for newUserId: String) throws -> PhoneLogs {
        PhoneLogs(
            userId: newUserId,
            workouts: try workouts.map { try Self.copy($0, id: $0.id, from: userId, to: newUserId) },
            meals: try meals.map { try Self.copy($0, id: $0.mealId, from: userId, to: newUserId) },
            weighIns: try weighIns.map { try Self.copy($0, id: $0.id, from: userId, to: newUserId) }
        )
    }

    private static func copy<Model: Codable>(_ model: Model, id: String, from userId: String, to newUserId: String) throws -> Model {
        let names = [userId: newUserId, id: UUID().uuidString]
        let json = try JSONSerialization.jsonObject(with: JSONEncoder().encode(model))
        let data = try JSONSerialization.data(withJSONObject: renamed(json, names))
        return try JSONDecoder().decode(Model.self, from: data)
    }

    /// Every value that names the old account or the old document, however deep, names the new one.
    private static func renamed(_ json: Any, _ names: [String: String]) -> Any {
        switch json {
        case let text as String: return names[text] ?? text
        case let list as [Any]: return list.map { renamed($0, names) }
        case let map as [String: Any]: return map.mapValues { renamed($0, names) }
        default: return json
        }
    }
}
