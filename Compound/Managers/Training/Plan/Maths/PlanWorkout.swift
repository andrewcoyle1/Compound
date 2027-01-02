//
//  PlanWorkout.swift
//  Compound
//
//  What a planned session is made of, and how hard each part is for one person. The Swift copy of `maths/src/planWorkout.ts`.
//

/// Zones 1 and 2 are easy, 3 is steady, 4 is at the threshold and 5 is above it.
enum PlanZone: Int, Codable, CaseIterable, Sendable {
    case one = 1, two, three, four, five

    var isHard: Bool { rawValue >= 3 }
}

/// What someone can hold for about an hour. Each is optional: without any, a target is an effort from 1 to 10.
struct PlanThresholds: Codable, Equatable, Sendable {
    /// Seconds for a kilometre.
    var runPace: Double?
    /// Watts.
    var ftp: Double?
    /// Seconds for 100 m.
    var swimPace: Double?
    var heartRate: HeartRates?

    struct HeartRates: Codable, Equatable, Sendable {
        let rest: Double
        let max: Double
    }
}

/// From one number to another, written as a pair.
struct PlanRange<Value: Codable & Equatable & Sendable>: Codable, Equatable, Sendable {
    let first: Value
    let last: Value

    init(_ first: Value, _ last: Value) {
        self.first = first
        self.last = last
    }

    init(from decoder: Decoder) throws {
        var pair = try decoder.unkeyedContainer()
        first = try pair.decode(Value.self)
        last = try pair.decode(Value.self)
    }

    func encode(to encoder: Encoder) throws {
        var pair = encoder.unkeyedContainer()
        try pair.encode(first)
        try pair.encode(last)
    }
}

/// What to hold in a zone: a pace or power where the threshold is known, a heart rate where that is, and always an effort.
struct ZoneTarget: Codable, Equatable, Sendable {
    /// How hard it feels, from 1 to 10.
    let effort: PlanRange<Int>
    /// Seconds for a kilometre, or for 100 m in the pool, slower end first.
    var pace: PlanRange<Int>?
    var watts: PlanRange<Int>?
    var heartRate: PlanRange<Int>?

    init(_ sport: PlanSport, _ zone: PlanZone, _ thresholds: PlanThresholds = PlanThresholds()) {
        func scaled(_ share: PlanRange<Double>, _ value: (Double) -> Double) -> PlanRange<Int> {
            PlanRange(PlanRounding.whole(value(share.first)), PlanRounding.whole(value(share.last)))
        }
        effort = PlanZones.effort[zone.rawValue - 1]
        let share = PlanZones.shares[sport][zone.rawValue - 1]
        let threshold = thresholds[sport]
        if let threshold, threshold > 0 {
            if sport == .ride {
                watts = scaled(share) { threshold * $0 }
            } else {
                // A pace is time for a distance, so a share of the speed divides it.
                pace = scaled(share) { threshold / $0 }
            }
        }
        if let heart = thresholds.heartRate, heart.max > heart.rest, heart.rest > 0 {
            heartRate = scaled(PlanZones.heartRate[zone.rawValue - 1]) { heart.rest + (heart.max - heart.rest) * $0 }
        }
    }
}

extension PlanThresholds {
    subscript(sport: PlanSport) -> Double? {
        switch sport {
        case .swim: swimPace
        case .ride: ftp
        case .run: runPace
        }
    }
}

/// Where each zone starts and ends, zone 1 first. The three thresholds come from tests with published methods. The shares of
/// them are Compound's own choice, close to the tables coaches use: no trial sets them.
enum PlanZones {
    static let effort = [PlanRange(2, 3), PlanRange(3, 4), PlanRange(5, 6), PlanRange(7, 8), PlanRange(9, 9)]
    /// Of threshold speed in the water and on foot, and of threshold power on the bike.
    static let shares = BySport(
        swim: [PlanRange(0.8, 0.88), PlanRange(0.88, 0.94), PlanRange(0.94, 0.98), PlanRange(0.98, 1.02), PlanRange(1.02, 1.08)],
        ride: [PlanRange(0.45, 0.55), PlanRange(0.56, 0.75), PlanRange(0.76, 0.9), PlanRange(0.91, 1.05), PlanRange(1.06, 1.2)],
        run: [PlanRange(0.65, 0.78), PlanRange(0.78, 0.88), PlanRange(0.88, 0.95), PlanRange(0.95, 1.02), PlanRange(1.02, 1.12)]
    )
    /// Of the way from resting to the highest heart rate (Karvonen).
    static let heartRate = [PlanRange(0.5, 0.6), PlanRange(0.6, 0.7), PlanRange(0.7, 0.8), PlanRange(0.8, 0.9), PlanRange(0.9, 1.0)]
}

enum PlanWorkoutName: String, Codable, CaseIterable, Sendable {
    case easy, long, offTheBike, steady, threshold, short, racePace, longRacePace, test
}

enum PlanStepKind: String, Codable, Sendable {
    case warmUp, steady, work, recover, allOut, coolDown
}

struct PlanWorkoutStep: Codable, Hashable, Sendable {
    let kind: PlanStepKind
    let minutes: Int
    let zone: PlanZone
}

struct PlanWorkoutPart: Codable, Hashable, Sendable {
    /// How many times the steps are done in a row.
    let `repeat`: Int
    let steps: [PlanWorkoutStep]

    static func once(_ kind: PlanStepKind, _ minutes: Int, _ zone: PlanZone) -> Self {
        Self(repeat: 1, steps: [PlanWorkoutStep(kind: kind, minutes: minutes, zone: zone)])
    }

    var minutes: Int { `repeat` * steps.reduce(0) { $0 + $1.minutes } }
    var hardMinutes: Int { `repeat` * steps.reduce(0) { $0 + ($1.zone.isHard ? $1.minutes : 0) } }
}

struct PlanWorkout: Codable, Hashable, Sendable {
    let name: PlanWorkoutName
    let parts: [PlanWorkoutPart]
    /// The minutes at zone 3 or above.
    let hardMinutes: Int

    private init(_ name: PlanWorkoutName, _ parts: [PlanWorkoutPart]) {
        self.name = name
        self.parts = parts.filter { $0.minutes > 0 }
        hardMinutes = parts.reduce(0) { $0 + $1.hardMinutes }
    }
}

/// Everything here is Compound's own choice, except where a comment names a source.
enum PlanWorkoutRules {
    static let warmUp = 10

    /// Minutes of one repeat. The threshold ride and run are the 8 minutes that did best in Seiler 2013.
    static func repeatMinutes(_ name: PlanWorkoutName) -> BySport<Int> {
        switch name {
        case .threshold: BySport(swim: 4, ride: 8, run: 8)
        case .short: BySport(swim: 2, ride: 3, run: 3)
        case .racePace: BySport(swim: 8, ride: 15, run: 12)
        default: BySport(swim: 6, ride: 10, run: 8)
        }
    }

    /// The short races are at the threshold and the long ones under it.
    static func raceZone(_ distance: RaceDistance) -> PlanZone {
        switch distance {
        case .sprint, .olympic, .tenK: .four
        case .half, .halfMarathon, .full, .marathon: .three
        }
    }

    /// Easy minutes between repeats. After a short repeat, as long as the repeat.
    static let recover = BySport(swim: 1, ride: 2, run: 2)
    /// Before a long race: how often the long session carries the race effort, and the room it needs.
    static let longRaceEvery = 2
    static let longRaceRoom = 3
    static let longRaceCoolDown = 5
    /// Weeks between tests of the thresholds.
    static let testEvery = 6

    struct Test: Sendable {
        let least: Int
        let warmUp: Int
        let efforts: [Int]
        let between: Int
    }

    /// Riding: 20 minutes all out, and 95% of its power is the threshold (Karsten 2021 found that close to critical power on
    /// average, and up to about 30 W off for one rider). Running and swimming: a long and a short effort, which give the
    /// critical speed (Wakayoshi 1992).
    static let test = BySport(
        swim: Test(least: 30, warmUp: 8, efforts: [8, 4], between: 5),
        ride: Test(least: 50, warmUp: 15, efforts: [20], between: 0),
        run: Test(least: 60, warmUp: 10, efforts: [12, 3], between: 30)
    )
}

// MARK: - Making one

private extension PlanWorkout {

    static func easy(_ name: PlanWorkoutName, _ minutes: Int) -> Self {
        let warmUp = min(PlanWorkoutRules.warmUp, minutes / 4)
        return Self(name, [.once(.warmUp, warmUp, .one), .once(.steady, minutes - warmUp, .two)])
    }

    /// Repeats that add up to the hard part of the session, with a warm-up before and a cool-down after in what is left.
    static func repeats(_ sport: PlanSport, _ minutes: Int, _ name: PlanWorkoutName, _ zone: PlanZone, hardPart: Double) -> Self {
        let work = Int((Double(minutes) * hardPart).rounded(.down))
        let count = max(1, work / PlanWorkoutRules.repeatMinutes(name)[sport])
        let each = work / count
        let rest = name == .short ? each : PlanWorkoutRules.recover[sport]
        let around = minutes - count * each - (count - 1) * rest
        let warmUp = Int((Double(around) * 0.6).rounded(.up))
        let set = PlanWorkoutPart(repeat: count - 1, steps: [
            PlanWorkoutStep(kind: .work, minutes: each, zone: zone), PlanWorkoutStep(kind: .recover, minutes: rest, zone: .one)
        ])
        return Self(name, [.once(.warmUp, warmUp, .two), set, .once(.work, each, zone), .once(.coolDown, around - warmUp, .one)])
    }

    static func test(_ sport: PlanSport, _ minutes: Int) -> Self {
        let test = PlanWorkoutRules.test[sport]
        var parts = [PlanWorkoutPart.once(.warmUp, test.warmUp, .two)]
        for (index, effort) in test.efforts.enumerated() {
            if index > 0 { parts.append(.once(.recover, test.between, .one)) }
            parts.append(.once(.allOut, effort, .five))
        }
        return Self(.test, parts + [.once(.coolDown, minutes - parts.reduce(0) { $0 + $1.minutes }, .one)])
    }

    /// A long session with the race effort in it.
    static func longRacePace(_ minutes: Int, block: Int, zone: PlanZone) -> Self {
        let warmUp = PlanWorkoutRules.warmUp
        let coolDown = PlanWorkoutRules.longRaceCoolDown
        return Self(.longRacePace, [
            .once(.warmUp, warmUp, .one), .once(.steady, minutes - warmUp - block - coolDown, .two), .once(.work, block, zone),
            .once(.coolDown, coolDown, .one)
        ])
    }
}

extension Array where Element == PlanWeek {

    /// The weeks that test the thresholds: the second week of each plan, then the week after an easier one, every six weeks or so.
    var testWeeks: [Bool] {
        var since = 0
        var inPlan = 0
        return indices.map { index in
            let week = self[index]
            let before = index > 0 ? self[index - 1] : nil
            let isFirst = before.map { $0.phase == .recovery || $0.races.contains { $0.priority == .main } } ?? true
            inPlan = isFirst ? 1 : inPlan + 1
            since = isFirst ? PlanWorkoutRules.testEvery + 1 : since + 1
            let isBuilding = week.phase != .taper && week.phase != .recovery && !week.isEasier && week.races.isEmpty
            let isDue = inPlan == 2 || (inPlan > 2 && since > PlanWorkoutRules.testEvery && before?.isEasier == true)
            guard isBuilding, isDue else { return false }
            since = 0
            return true
        }
    }

    /// What each session of a week is made of, in the order of the week's sessions. A lift has none. In a test week the hard
    /// sessions become tests.
    func workouts(ofWeek index: Int, settings: PlanSettings = PlanSettings()) -> [PlanWorkout?] {
        let week = self[index]
        let isTestWeek = testWeeks[index]
        let name = week.hardWorkout
        let zone: PlanZone = switch name {
        // Only the weeks close to a race have race effort, so `toward` is there.
        case .racePace: week.toward.map(PlanWorkoutRules.raceZone) ?? .three
        case .threshold: .four
        case .short: .five
        default: .three
        }
        var tested: Set<PlanSport> = []
        var workouts = week.sessions.map { session -> PlanWorkout? in
            guard let sport = session.kind.sport else { return nil }
            guard session.effort == .hard else {
                return .easy(session.isBrick ? .offTheBike : session.isLong ? .long : .easy, session.minutes)
            }
            if isTestWeek, !session.isFixed, !tested.contains(sport), session.minutes >= PlanWorkoutRules.test[sport].least {
                tested.insert(sport)
                return .test(sport, session.minutes)
            }
            return .repeats(sport, session.minutes, name, zone, hardPart: settings.hardPart)
        }
        if week.phase == .specific, zone == .three, week.number % PlanWorkoutRules.longRaceEvery == 0 {
            week.moveRaceEffort(in: &workouts, zone: zone)
        }
        return workouts
    }
}

private extension PlanWeek {
    /// What a hard session of the week is.
    var hardWorkout: PlanWorkoutName {
        switch phase {
        case .base, .recovery: .steady
        case .build: number % 2 == 0 ? .threshold : .short
        case .specific, .taper: .racePace
        }
    }

    /// Every other week of the last phase before a long race, the race effort moves from the midweek session into the long
    /// one, which is where the race is. The week's hard minutes stay the same.
    func moveRaceEffort(in workouts: inout [PlanWorkout?], zone: PlanZone) {
        for kind in [PlanSessionKind.ride, .run] {
            let hard = sessions.indices.first { sessions[$0].kind == kind && workouts[$0]?.name == .racePace }
            let long = sessions.firstIndex { $0.kind == kind && $0.isLong && $0.effort == .easy && !$0.isFixed }
            guard let hard, let long, let block = workouts[hard]?.hardMinutes,
                  sessions[long].minutes >= block * PlanWorkoutRules.longRaceRoom else { continue }
            workouts[hard] = .easy(.easy, sessions[hard].minutes)
            workouts[long] = .longRacePace(sessions[long].minutes, block: block, zone: zone)
        }
    }
}

// MARK: - Tests

/// The thresholds that a test gives.
enum PlanTests {

    struct Effort: Codable, Equatable, Sendable {
        let meters: Double
        let seconds: Double
    }

    /// 95% of a 20-minute all-out ride's average power.
    static func ftp(fromTwentyMinutes watts: Double) -> Int {
        PlanRounding.whole(watts * 0.95)
    }

    /// The pace that two all-out efforts give, as seconds for `per` metres: the critical speed is the extra distance of the
    /// longer one over its extra time. Nil when the efforts can't give one.
    static func thresholdPace(longer: Effort, shorter: Effort, per meters: Double) -> Int? {
        let speed = (longer.meters - shorter.meters) / (longer.seconds - shorter.seconds)
        guard speed.isFinite, speed > 0, shorter.meters > 0, shorter.seconds > 0 else { return nil }
        return PlanRounding.whole(meters / speed)
    }
}
