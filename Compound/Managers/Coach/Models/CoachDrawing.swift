//
//  CoachDrawing.swift
//  Compound
//
//  What the coach draws under an answer: the catalog `compound.coach.v1`, sent as A2UI v0.9
//  messages (docs/specs/ai-coach.md). Every figure is the server's. The rules are the React Native
//  app's `features/coach/blocks.ts`.
//

import Foundation

enum CoachDrawing: Equatable, Sendable {
    case trend(Trend)
    case targets(Targets)
    case stats([Stat])
    case actions([Action])
    case followUps([String])

    struct Trend: Equatable, Sendable {
        let metric: TrendMetric
        let points: [Point]
        /// The smoothed line, when there is one.
        let trend: [Point]?
        let unit: Unit
        let exerciseName: String?
    }

    /// `day` is a local day key.
    struct Point: Equatable, Sendable {
        let day: String
        let value: Double
    }

    struct Targets: Equatable, Sendable {
        /// The day the coach drew it on when nil.
        let day: String?
        let rows: [TargetRow]
    }

    /// A missing value is one the coach didn't have.
    struct TargetRow: Equatable, Sendable {
        let nutrient: Nutrient
        let value: Double?
        let target: Double?
        let unit: Unit
    }

    struct Stat: Equatable, Sendable {
        let key: StatKey
        let value: Double?
        let unit: Unit
        let exerciseName: String?
    }

    enum Action: Equatable, Sendable {
        case logWeight
        case logMeal
        case startWorkout
        case openCheckIn
        case openDietPlan
        case openExercise(id: String, name: String?)
        case openMetric(OpenMetric)
    }

    enum TrendMetric: String, Sendable {
        case weight, expenditure, steps
        case exerciseOneRepMax = "exercise_e1rm"
    }

    enum OpenMetric: String, Sendable {
        case weight, expenditure, steps
    }

    enum Unit: String, Sendable {
        case kilograms = "kg"
        case pounds = "lb"
        case kilogramsPerWeek = "kg_per_week"
        case poundsPerWeek = "lb_per_week"
        case kcal
        case grams = "g"
        case steps
    }

    enum Nutrient: String, Sendable {
        case calories, protein, carbs, fat
    }

    enum StatKey: String, Sendable {
        case weightTrend = "weight_trend"
        case weightRatePerWeek = "weight_rate_per_week"
        case goalWeight = "goal_weight"
        case expenditure
        case calorieTarget = "calorie_target"
        case proteinTarget = "protein_target"
        case todayCalories = "today_calories"
        case todayProtein = "today_protein"
        case stepsAverage = "steps_average"
        case exerciseOneRepMax = "exercise_e1rm"
    }
}

// MARK: - Reading a block

extension CoachDrawing {

    /// Nil for a block this app can't draw. Its `fallback` is then shown in its place.
    init?(block: CoachBlock) {
        guard let drawing = try? Self.read(CoachSurface(messages: block.messages)) else { return nil }
        self = drawing
    }

    private static func read(_ surface: CoachSurface) throws -> CoachDrawing {
        switch surface.component {
        case "TrendChart":
            let trend = try surface.optional("trend")?.asArray().map(Point.init)
            return .trend(Trend(
                metric: try surface.required("metric").asOne(TrendMetric.self),
                points: try surface.required("points").asArray().map(Point.init),
                // The server sends an empty one when it has none.
                trend: trend?.isEmpty == false ? trend : nil,
                unit: try surface.required("unit").asOne(Unit.self),
                exerciseName: try surface.optional("exerciseName")?.asString()
            ))
        case "TargetBars":
            let day = try surface.optional("day")?.asString()
            return .targets(Targets(
                day: try day.flatMap { $0 == "today" ? nil : try CoachSurface.day($0) },
                rows: try surface.required("rows").asArray().map(TargetRow.init)
            ))
        case "StatRow":
            return .stats(try surface.required("stats").asArray().map(Stat.init))
        case "Actions":
            return .actions(try surface.required("actions").asArray().map(Action.init))
        case "FollowUps":
            return .followUps(try surface.required("questions").asArray().map { try $0.asString() })
        default:
            throw CoachSurface.Unreadable()
        }
    }
}

private extension CoachDrawing.Point {
    init(_ json: CoachJSON) throws {
        day = try CoachSurface.day(json.required("x").asString())
        value = try json.required("y").asNumber()
    }
}

private extension CoachDrawing.TargetRow {
    init(_ json: CoachJSON) throws {
        nutrient = try json.required("nutrient").asOne(CoachDrawing.Nutrient.self)
        value = try json.optional("value")?.asNumber()
        target = try json.optional("target")?.asNumber()
        unit = try json.required("unit").asOne(CoachDrawing.Unit.self)
    }
}

private extension CoachDrawing.Stat {
    init(_ json: CoachJSON) throws {
        let parts = try json.required("key").asString().split(separator: ":", maxSplits: 1)
        guard let name = parts.first, let key = CoachDrawing.StatKey(rawValue: String(name)),
              // An estimated 1RM names its exercise, and nothing else does.
              (key == .exerciseOneRepMax) == (parts.count > 1) else { throw CoachSurface.Unreadable() }
        self.key = key
        value = try json.optional("value")?.asNumber()
        unit = try json.required("unit").asOne(CoachDrawing.Unit.self)
        exerciseName = try json.optional("exerciseName")?.asString()
    }
}

private extension CoachDrawing.Action {
    init(_ json: CoachJSON) throws {
        switch try json.required("kind").asString() {
        case "log_weight": self = .logWeight
        case "log_meal": self = .logMeal
        case "start_workout": self = .startWorkout
        case "open_check_in": self = .openCheckIn
        case "open_diet_plan": self = .openDietPlan
        case "open_exercise":
            self = .openExercise(id: try json.required("exerciseId").asString(), name: try json.optional("exerciseName")?.asString())
        case "open_metric":
            self = .openMetric(try json.required("metric").asOne(CoachDrawing.OpenMetric.self))
        default:
            throw CoachSurface.Unreadable()
        }
    }
}

// MARK: - The surface

/// The first component a block's messages describe, with its values filled in from their data.
private struct CoachSurface {

    struct Unreadable: Error { }

    private static let version = CoachJSON.string("v0.9")
    private static let catalog = "compound.coach.v1"

    let component: String
    private let props: CoachJSON
    private let data: CoachJSON

    init(messages: [CoachJSON]) throws {
        guard let first = messages.first else { throw Unreadable() }
        let created = try first.required("createSurface")
        guard try first.required("version") == Self.version,
              try created.required("catalogId").asString() == Self.catalog else { throw Unreadable() }
        let surfaceId = try created.required("surfaceId")

        var root: CoachJSON?
        var data = CoachJSON.null
        for message in messages.dropFirst() {
            guard try message.required("version") == Self.version else { throw Unreadable() }
            if let update = try message.optional("updateComponents") {
                guard try update.required("surfaceId") == surfaceId else { throw Unreadable() }
                let components = try update.required("components").asArray()
                root = try components.last { try $0.optional("id") == .string("root") } ?? root
            } else {
                let update = try message.required("updateDataModel")
                guard try update.required("surfaceId") == surfaceId else { throw Unreadable() }
                let path = try update.required("path").asString()
                data = data.writing(try update.optional("value") ?? .null, at: Self.keys(of: path))
            }
        }
        guard let root else { throw Unreadable() }
        component = try root.required("component").asString()
        props = root
        self.data = data
    }

    /// A prop is written in place, or as `{ "path": … }` into the data.
    func optional(_ name: String) throws -> CoachJSON? {
        guard let value = try props.optional(name) else { return nil }
        guard case .object(let object) = value, object.count == 1, let path = object["path"] else { return value }
        let found = Self.keys(of: try path.asString()).reduce(Optional(data)) { $0?[$1] }
        return found == .null ? nil : found
    }

    func required(_ name: String) throws -> CoachJSON {
        guard let value = try optional(name) else { throw Unreadable() }
        return value
    }

    /// A JSON pointer's keys; none for the root.
    private static func keys(of path: String) -> [String] {
        path.split(separator: "/").map {
            $0.replacingOccurrences(of: "~1", with: "/").replacingOccurrences(of: "~0", with: "~")
        }
    }

    /// The day key a date begins with.
    static func day(_ text: String) throws -> String {
        let key = String(text.prefix(10))
        guard key.count == 10, Date(dayKey: key) != nil else { throw Unreadable() }
        return key
    }
}

private extension CoachJSON {

    /// The value under a key, or at an index of a list.
    subscript(key: String) -> CoachJSON? {
        switch self {
        case .object(let object): return object[key]
        case .array(let array):
            guard let index = Int(key), array.indices.contains(index) else { return nil }
            return array[index]
        default: return nil
        }
    }

    func writing(_ value: CoachJSON, at keys: [String]) -> CoachJSON {
        guard let key = keys.first else { return value }
        var object: [String: CoachJSON] = [:]
        if case .object(let current) = self { object = current }
        object[key] = (object[key] ?? .null).writing(value, at: Array(keys.dropFirst()))
        return .object(object)
    }

    /// Nil when it is missing or null.
    func optional(_ key: String) throws -> CoachJSON? {
        guard case .object(let object) = self else { throw CoachSurface.Unreadable() }
        let value = object[key]
        return value == .null ? nil : value
    }

    func required(_ key: String) throws -> CoachJSON {
        guard let value = try optional(key) else { throw CoachSurface.Unreadable() }
        return value
    }

    func asArray() throws -> [CoachJSON] {
        guard case .array(let value) = self else { throw CoachSurface.Unreadable() }
        return value
    }

    func asString() throws -> String {
        guard case .string(let value) = self else { throw CoachSurface.Unreadable() }
        return value
    }

    func asNumber() throws -> Double {
        switch self {
        case .integer(let value): return Double(value)
        case .number(let value): return value
        default: throw CoachSurface.Unreadable()
        }
    }

    func asOne<Known: RawRepresentable>(_ type: Known.Type) throws -> Known where Known.RawValue == String {
        guard let known = Known(rawValue: try asString()) else { throw CoachSurface.Unreadable() }
        return known
    }
}
