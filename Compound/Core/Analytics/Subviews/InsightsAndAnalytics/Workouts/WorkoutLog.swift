//
//  WorkoutLog.swift
//  Compound
//
//  What each finished workout came to, and what it usually comes to.
//

import Foundation

/// What a workout is measured in.
enum LoadMeasure: CaseIterable {
    case hardSets, kilos, minutes
}

/// What a figure is held against: `maths/src/usualLoad.ts`. Every number is Compound's own choice.
enum UsualLoad {
    /// How many of the last times the usual is the middle of.
    static let times = 6
    /// How many it takes before there is a usual.
    static let least = 2
    /// How near is "about your usual", as a share of it.
    static let close = 0.05
    /// After this many days without a workout, the first round back isn't compared.
    static let breakDays = 21

    enum Beside { case about, less, more }

    /// The middle of the last times, or nil until there are enough. `past` is in the order they were done.
    static func usual(_ past: [Double]) -> Double? {
        guard past.count >= least else { return nil }
        return VolumeRecommendation.median(past.suffix(times))
    }

    static func beside(_ value: Double, usual: Double) -> Beside {
        if abs(value - usual) <= usual * close { return .about }
        return value < usual ? .less : .more
    }
}

/// The finished workouts, oldest first, with the figures that can't be right left out until they are fixed.
struct WorkoutLog {

    /// A logged weight that looks like a slip: far over anything lifted before in that exercise.
    struct Slip: Equatable {
        let exercise: String
        let weightKg: Double
    }

    /// The clock was left running when it went on this long after the last set. Compound's own choice.
    private static let idle: TimeInterval = 60 * 60
    /// A weight is asked about when it is both this many times the heaviest before and this much over it.
    /// Compound's own choices.
    private static let slipTimes = 3.0
    private static let slipOverKg = 100.0

    let sessions: [WorkoutSessionModel]
    private(set) var slips: [String: Slip] = [:]

    init(sessions: [WorkoutSessionModel]) {
        self.sessions = sessions.filter(\.isFinishedWorkout).sorted { $0.dateCreated < $1.dateCreated }
        var heaviest: [String: Double] = [:]
        for session in self.sessions {
            for exercise in session.exercises {
                guard let top = exercise.loggedWorkingSets.compactMap(\.loadKg).max(), top > 0 else { continue }
                if let before = heaviest[exercise.templateId], top > before * Self.slipTimes, top - before > Self.slipOverKg {
                    slips[session.id] = Slip(exercise: exercise.name, weightKg: top)
                }
                heaviest[exercise.templateId] = max(heaviest[exercise.templateId] ?? 0, top)
            }
        }
    }

    /// The clock ran on long after the last set, so its minutes say nothing.
    static func ranOn(_ session: WorkoutSessionModel) -> Bool {
        guard let endedAt = session.endedAt, let last = session.exercises.flatMap(\.sets).compactMap(\.completedAt).max() else { return false }
        return endedAt.timeIntervalSince(last) > idle
    }

    /// What it came to, or nil when the figure can't be trusted.
    func amount(of session: WorkoutSessionModel, _ measure: LoadMeasure) -> Double? {
        switch measure {
        case .hardSets: return session.exercises.map(MuscleVolume.hardSets).reduce(0, +)
        case .kilos: return slips[session.id] == nil ? session.loggedVolumeKg : nil
        case .minutes: return Self.ranOn(session) ? nil : session.activeDuration.map { $0 / 60 }
        }
    }

    /// Each exercise's share of it. Minutes aren't kept for each exercise.
    func parts(of session: WorkoutSessionModel, _ measure: LoadMeasure) -> [Double] {
        guard let whole = amount(of: session, measure) else { return [] }
        switch measure {
        case .hardSets: return session.exercises.map(MuscleVolume.hardSets).filter { $0 > 0 }
        case .kilos: return session.exercises.map { $0.loggedWorkingSets.compactMap(\.volumeKg).reduce(0, +) }.filter { $0 > 0 }
        case .minutes: return whole > 0 ? [whole] : []
        }
    }

    /// The same workout's earlier times, an easy round's beside easy rounds only, and never ten minutes of it.
    func past(of templateId: String?, isEasy: Bool, before date: Date) -> [WorkoutSessionModel] {
        guard let templateId else { return [] }
        return sessions.filter { $0.workoutTemplateId == templateId && $0.isShort != true && ($0.isDeload ?? false) == isEasy && $0.dateCreated < date }
    }

    func usual(of templateId: String?, isEasy: Bool, before date: Date, _ measure: LoadMeasure) -> Double? {
        UsualLoad.usual(past(of: templateId, isEasy: isEasy, before: date).compactMap { amount(of: $0, measure) })
    }

    /// The days without a workout before this one, when they were a break.
    func breakBefore(_ session: WorkoutSessionModel, calendar: Calendar) -> Int? {
        guard let before = sessions.last(where: { $0.dateCreated < session.dateCreated }) else { return nil }
        let days = calendar.dateComponents([.day], from: before.dateCreated, to: session.dateCreated).day ?? 0
        return days >= UsualLoad.breakDays ? days : nil
    }

    /// The usual of the weeks before this one, over those with a workout in them.
    func usualWeek(before week: DateInterval, calendar: Calendar, _ measure: LoadMeasure) -> Double? {
        let earlier = sessions.filter { $0.dateCreated < week.start }
        let weeks = Dictionary(grouping: earlier) { calendar.dateInterval(of: .weekOfYear, for: $0.dateCreated)?.start ?? .distantPast }
        return UsualLoad.usual(weeks.sorted { $0.key < $1.key }.map { week in
            week.value.compactMap { amount(of: $0, measure) }.reduce(0, +)
        })
    }
}

/// What was different from the last time.
struct WorkoutChange: Equatable {
    var leftOut: String?
    var added: String?
    /// The exercise whose first working set went up most, and by how much.
    var heavier: Heavier?

    struct Heavier: Equatable {
        let exercise: String
        let byKg: Double
    }

    init(from last: WorkoutSessionModel, to now: WorkoutSessionModel) {
        let before = last.exercises.filter { !$0.loggedWorkingSets.isEmpty }
        let after = now.exercises.filter { !$0.loggedWorkingSets.isEmpty }
        leftOut = before.first { old in !after.contains { $0.templateId == old.templateId } }?.name
        added = after.first { new in !before.contains { $0.templateId == new.templateId } }?.name
        heavier = after.compactMap { new -> Heavier? in
            guard let old = before.first(where: { $0.templateId == new.templateId }),
                  let was = old.loggedWorkingSets.first?.loadKg, let isNow = new.loggedWorkingSets.first?.loadKg,
                  was > 0, isNow - was > 0.05 else { return nil }
            return Heavier(exercise: new.name, byKg: isNow - was)
        }
        .max { $0.byKg < $1.byKg }
    }
}

/// A year of workouts.
struct WorkoutYear {
    let year: Int
    /// Twelve, January first.
    let months: [Int]
    /// The month under way, from 0. Nil for a year that is over.
    let thisMonth: Int?
    /// The number of workouts most of its weeks had, over the weeks with any.
    let oftenAWeek: Int?
    let hardSets: Double
    let bestMonth: Int?
    let minutes: Double
    let timedWorkouts: Int
    let kilograms: Double

    var count: Int { months.reduce(0, +) }

    init(log: WorkoutLog, now: Date, calendar: Calendar) {
        let year = calendar.component(.year, from: now)
        let sessions = log.sessions.filter { calendar.component(.year, from: $0.dateCreated) == year }
        let byMonth = Dictionary(grouping: sessions) { calendar.component(.month, from: $0.dateCreated) - 1 }
        self.year = year
        months = (0..<12).map { byMonth[$0]?.count ?? 0 }
        thisMonth = calendar.component(.month, from: now) - 1

        let weeks = Dictionary(grouping: sessions) { calendar.dateInterval(of: .weekOfYear, for: $0.dateCreated)?.start ?? .distantPast }
        let sizes = Dictionary(grouping: weeks.values.map(\.count)) { $0 }.mapValues(\.count)
        oftenAWeek = sizes.max { ($0.value, $0.key) < ($1.value, $1.key) }?.key

        let sets = byMonth.mapValues { $0.compactMap { log.amount(of: $0, .hardSets) }.reduce(0, +) }
        hardSets = sets.values.reduce(0, +)
        bestMonth = sets.max { ($0.value, $0.key) < ($1.value, $1.key) }?.key
        let times = sessions.compactMap { log.amount(of: $0, .minutes) }
        minutes = times.reduce(0, +)
        timedWorkouts = times.count
        kilograms = sessions.compactMap { log.amount(of: $0, .kilos) }.reduce(0, +)
    }
}

/// How a workout's sets were counted.
struct SetTally: Equatable {
    var hard = 0.0
    var warmUps = 0
    var easy = 0

    init(_ session: WorkoutSessionModel) {
        for exercise in session.exercises {
            hard += MuscleVolume.hardSets(exercise)
            for set in exercise.sets where set.completedAt != nil && !set.isSubSet {
                if set.isWarmup {
                    warmUps += 1
                } else if !MuscleVolume.isHardSet(set) {
                    easy += 1
                }
            }
        }
    }
}
