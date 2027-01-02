//
//  PlanWords.swift
//  Compound
//
//  The words a training plan is described in, spelled as `maths/` and the stored documents spell them.
//

enum PlanSport: String, Codable, CaseIterable, Sendable {
    case swim, ride, run
}

enum RaceDistance: String, Codable, CaseIterable, Sendable {
    case sprint, olympic, half, full, tenK, halfMarathon, marathon
}

enum RacePriority: String, Codable, CaseIterable, Sendable {
    /// A race the plan is written for.
    case main = "A"
    /// A race that gets a few easy days.
    case eased = "B"
    /// A race in the middle of training.
    case training = "C"
}

enum PlanGoal: String, Codable, CaseIterable, Sendable {
    case finish, time
}

enum PlanProfile: String, Codable, CaseIterable, Sendable {
    case standard, gentle, littleTime
}

enum SoreArea: String, Codable, CaseIterable, Sendable {
    case foot, ankle, shin, calf, knee, thigh, hip, back, shoulder
}

/// A head cold is a runny nose, sneezing or a sore throat and nothing else. Anything in the chest or stomach, aches or a
/// fever is the other.
enum PlanIllness: String, Codable, CaseIterable, Sendable {
    case headCold, feverOrChest
}

enum PlanStatus: String, Codable, CaseIterable, Sendable {
    case active, replaced, finished, abandoned
}

/// Why a plan was replaced by another.
enum PlanEndReason: String, Codable, CaseIterable, Sendable {
    /// The person changed their answers.
    case answers
    /// Much less was done than planned.
    case behind
    /// Training stopped, or a sore spot stopped a sport.
    case `break`
    case race
    /// A newer version of Compound writes the weeks differently.
    case generator
}

enum CardioSource: String, Codable, CaseIterable, Sendable {
    case health, manual
}

enum PlanEffort: String, Codable, CaseIterable, Sendable {
    case easy, hard
}
