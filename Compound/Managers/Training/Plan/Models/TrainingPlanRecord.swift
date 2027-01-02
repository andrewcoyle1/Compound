//
//  TrainingPlanRecord.swift
//  Compound
//

import Foundation

/// A training plan as it is saved, in `users/{uid}/race_plans`: the answers it is written from, and never its weeks, which
/// the phone works out again each time.
///
/// Other answers make another plan, whose `replacesPlanId` names this one. Only the thresholds and how the plan ended
/// change in place.
struct TrainingPlanRecord: DataSyncModelProtocol, Equatable, ReplacesClearedFields {

    /// The number of the rules this version writes plans with: `PLAN_GENERATOR` in `maths/`.
    static let currentGenerator = 1

    let id: String
    let userId: String
    let createdAt: Date
    /// The day the plan is written from, "YYYY-MM-DD". Its first week starts on the first Monday from it.
    let from: String
    /// The number of the rules the plan was written with.
    let generator: Int
    var status: StoredWord<PlanStatus>
    let races: [PlanRace]
    let answers: PlanAnswers
    let profile: StoredWord<PlanProfile>
    /// The settings changed from the profile's, by their path in `PLAN_LIMITS`.
    var settings: [String: Double]?
    var thresholds: PlanThresholdsRecord?
    var thresholdTests: [ThresholdTest]?
    var replacesPlanId: String?
    var endedOn: String?
    /// Why this plan was replaced.
    var reason: StoredWord<PlanEndReason>?

    enum CodingKeys: String, CodingKey, CaseIterable {
        case id = "plan_id"
        case userId = "user_id"
        case createdAt = "created_at"
        case from
        case generator
        case status
        case races
        case answers
        case profile
        case settings
        case thresholds
        case thresholdTests = "threshold_tests"
        case replacesPlanId = "replaces_plan_id"
        case endedOn = "ended_on"
        case reason
    }

    var eventParameters: [String: Any] {
        ["training_plan_id": id, "training_plan_generator": generator]
    }

    /// Whether this version can work out the plan's weeks. A plan that a newer version wrote can only be read.
    var isReadable: Bool {
        generator <= Self.currentGenerator && profile.known != nil && answers.isReadable
            && races.allSatisfy { $0.distance.known != nil && $0.priority.known != nil }
    }
}

struct PlanRace: Codable, Hashable, Sendable {
    let day: String
    let distance: StoredWord<RaceDistance>
    let priority: StoredWord<RacePriority>
}

/// What someone answered when the plan was made. Weekdays are numbered from 1, Monday.
struct PlanAnswers: Codable, Hashable, Sendable {
    /// Minutes in a usual week, and in the biggest that fits.
    var usualMinutes: Int
    var mostMinutes: Int
    var usualBySport: BySport<Int>?
    /// The longest of each in the last four weeks.
    var longest: BySport<Int>
    var longRideDay: Int
    var longRunDay: Int
    var poolDays: [Int] = []
    var liftDays: [Int] = []
    var restDays: [Int] = []
    var goal: StoredWord<PlanGoal>
    var racedBefore = false
    /// Sports that hurt: they stay where they are, and easy.
    var careful: [StoredWord<PlanSport>] = []
    var afterBreak = false
    var weakSport: StoredWord<PlanSport>?
    /// Sessions that happen every week whatever the plan says.
    var fixed: [PlanFixedSession]?
    /// A plan for a running race keeps some riding and swimming.
    var crossTrain: Bool?
    /// The sports of a plan without a race. It is used only when `races` is empty.
    var sports: [StoredWord<PlanSport>]?

    enum CodingKeys: String, CodingKey {
        case usualMinutes = "usual_minutes"
        case mostMinutes = "most_minutes"
        case usualBySport = "usual_by_sport"
        case longest
        case longRideDay = "long_ride_day"
        case longRunDay = "long_run_day"
        case poolDays = "pool_days"
        case liftDays = "lift_days"
        case restDays = "rest_days"
        case goal
        case racedBefore = "raced_before"
        case careful
        case afterBreak = "after_break"
        case weakSport = "weak_sport"
        case fixed
        case crossTrain = "cross_train"
        case sports
    }

    var isReadable: Bool {
        goal.known != nil && careful.allSatisfy { $0.known != nil } && (weakSport.map { $0.known != nil } ?? true)
            && (sports ?? []).allSatisfy { $0.known != nil }
            && (fixed ?? []).allSatisfy { $0.kind.known != nil && $0.effort.known != nil }
    }
}

extension PlanAnswers {
    /// A list or a yes that isn't there reads as empty or no, so that one missing answer doesn't lose the plan.
    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        func days(_ key: CodingKeys) throws -> [Int] { try container.decodeIfPresent([Int].self, forKey: key) ?? [] }
        func isOn(_ key: CodingKeys) throws -> Bool { try container.decodeIfPresent(Bool.self, forKey: key) ?? false }
        self.init(
            usualMinutes: try container.decode(Int.self, forKey: .usualMinutes),
            mostMinutes: try container.decode(Int.self, forKey: .mostMinutes),
            usualBySport: try container.decodeIfPresent(BySport<Int>.self, forKey: .usualBySport),
            longest: try container.decode(BySport<Int>.self, forKey: .longest),
            longRideDay: try container.decode(Int.self, forKey: .longRideDay),
            longRunDay: try container.decode(Int.self, forKey: .longRunDay),
            poolDays: try days(.poolDays),
            liftDays: try days(.liftDays),
            restDays: try days(.restDays),
            goal: try container.decodeIfPresent(StoredWord<PlanGoal>.self, forKey: .goal) ?? .known(.finish),
            racedBefore: try isOn(.racedBefore),
            careful: try container.decodeIfPresent([StoredWord<PlanSport>].self, forKey: .careful) ?? [],
            afterBreak: try isOn(.afterBreak),
            weakSport: try container.decodeIfPresent(StoredWord<PlanSport>.self, forKey: .weakSport),
            fixed: try container.decodeIfPresent([PlanFixedSession].self, forKey: .fixed),
            crossTrain: try container.decodeIfPresent(Bool.self, forKey: .crossTrain),
            sports: try container.decodeIfPresent([StoredWord<PlanSport>].self, forKey: .sports)
        )
    }
}

struct PlanFixedSession: Codable, Hashable, Sendable {
    let day: Int
    let kind: StoredWord<PlanSport>
    let minutes: Int
    let effort: StoredWord<PlanEffort>
}

/// What someone can hold for about an hour. Each is there only once it is known.
struct PlanThresholdsRecord: Codable, Hashable, Sendable {
    /// Seconds for a kilometre.
    var runPaceSeconds: Double?
    var ftpWatts: Double?
    /// Seconds for 100 m.
    var swimPaceSeconds: Double?
    var restingHeartRate: Double?
    var highestHeartRate: Double?

    enum CodingKeys: String, CodingKey {
        case runPaceSeconds = "run_pace_s"
        case ftpWatts = "ftp_w"
        case swimPaceSeconds = "swim_pace_s"
        case restingHeartRate = "heart_rest"
        case highestHeartRate = "heart_max"
    }
}

/// A test that set a threshold: watts for a ride, seconds for a kilometre or for 100 m otherwise.
struct ThresholdTest: Codable, Hashable, Sendable {
    let day: String
    let kind: StoredWord<PlanSport>
    let value: Double
}

extension PlanThresholdsRecord {
    subscript(sport: PlanSport) -> Double? {
        get {
            switch sport {
            case .swim: swimPaceSeconds
            case .ride: ftpWatts
            case .run: runPaceSeconds
            }
        }
        set {
            switch sport {
            case .swim: swimPaceSeconds = newValue
            case .ride: ftpWatts = newValue
            case .run: runPaceSeconds = newValue
            }
        }
    }
}

extension TrainingPlanRecord {
    /// Someone made up.
    static var mock: Self {
        TrainingPlanRecord(
            id: "plan-1",
            userId: UserModel.mock.userId,
            createdAt: Date(timeIntervalSince1970: 1_798_800_000),
            from: "2027-01-04",
            generator: currentGenerator,
            status: .known(.active),
            races: [PlanRace(day: "2027-06-27", distance: .known(.half), priority: .known(.main))],
            answers: PlanAnswers(
                usualMinutes: 330,
                mostMinutes: 540,
                longest: BySport(swim: 40, ride: 110, run: 65),
                longRideDay: 6,
                longRunDay: 7,
                poolDays: [2, 4],
                liftDays: [1, 4],
                restDays: [5],
                goal: .known(.time)
            ),
            profile: .known(.standard),
            thresholds: PlanThresholdsRecord(runPaceSeconds: 300, ftpWatts: 210, swimPaceSeconds: 115)
        )
    }

    /// The same person, with no race: rides and runs for a year.
    static var mockWithoutRace: Self {
        var answers = mock.answers
        answers.sports = [.known(.ride), .known(.run)]
        answers.goal = .known(.finish)
        return TrainingPlanRecord(
            id: "plan-2",
            userId: mock.userId,
            createdAt: mock.createdAt,
            from: mock.from,
            generator: currentGenerator,
            status: .known(.active),
            races: [],
            answers: answers,
            profile: mock.profile,
            thresholds: mock.thresholds
        )
    }
}
