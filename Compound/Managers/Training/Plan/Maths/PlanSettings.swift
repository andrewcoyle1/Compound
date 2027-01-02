//
//  PlanSettings.swift
//  Compound
//

enum PlanPhase: String, Codable, CaseIterable, Sendable {
    case base, build, specific, taper, recovery
}

/// A value for the long ride and one for the long run.
struct RideAndRun<Value: Codable & Hashable & Sendable>: Codable, Hashable, Sendable {
    var ride: Value
    var run: Value
}

/// What differs from one race distance to another. All of it is Compound's own choice.
struct DistanceSettings: Codable, Equatable, Sendable {
    /// Where the week's time heads. A sport at 0 is not trained.
    var share: BySport<Double>
    /// The same for a running race whose plan keeps some riding and swimming.
    var crossShare: BySport<Double>?
    var longest: RideAndRun<Int>
    /// The long session as a share of the biggest week.
    var longShare: RideAndRun<Double>
    /// Below these the plan says that the race will be much longer than anything trained for.
    var enough: RideAndRun<Int>
    /// Sessions a week beside the long one. For swimming, all of them.
    var sessions: BySport<Int>
    var leastWeeks: Int
    /// The weeks before the taper that are closest to the race.
    var specificWeeks: Int
    var longTaper: Bool
    /// Easy weeks after the race, before the next plan starts.
    var recoveryWeeks: Int
    /// A short run straight after the long ride.
    var bricks: Bool
    /// The sport of the week's first hard session.
    var hardFirst: PlanSport
}

/// The most of a week that is hard, in each phase.
struct HardShare: Codable, Equatable, Sendable {
    var base: Double
    var build: Double
    var specific: Double
    var taper: Double
    var recovery: Double

    subscript(phase: PlanPhase) -> Double {
        switch phase {
        case .base: base
        case .build: build
        case .specific: specific
        case .taper: taper
        case .recovery: recovery
        }
    }
}

/// How a plan without a race goes. All of it is Compound's own choice.
struct OngoingSettings: Codable, Equatable, Sendable {
    /// How many weeks are written. Then the person is asked again.
    var weeks = 52
    /// The weeks before the harder ones start.
    var baseWeeks = 8
    /// Weekly hours grow by about this share of a usual week, each week that grows.
    var growth = 0.05
    /// The biggest week is reached after at least this many weeks that grow.
    var leastSteps = 8
    /// The long session's share of the week when there is one sport.
    var aloneLongShare = 0.4
}

/// The numbers a plan is written with. `docs/specs/training-plan.md` has the sources; `maths/src/trainingPlan.ts` is the
/// reference, and `PlanParityTests` holds this copy to it.
struct PlanSettings: Codable, Equatable, Sendable {
    /// A long run is at most this much longer than the longest of the four weeks before (Frandsen 2025).
    var longRunStep = 1.1
    var longRunWeeks = 4
    /// The most time above easy. The taper keeps its hard sessions (Sellés-Pérez 2019, Wang 2023).
    var hardShare = HardShare(base: 0.12, build: 0.16, specific: 0.22, taper: 0.22, recovery: 0)
    /// A leg day is at least this many days before the long run (Doma 2019).
    var legDayGap = 2
    /// What is left of the biggest week in each week of the taper: 41 to 60% less in all (Wang 2023).
    var longTaper = [0.75, 0.55]
    var shortTaper = [0.6]

    // Everything below is Compound's own choice.
    /// A plan shorter than this has the short taper.
    var longTaperFrom = 12
    var easierEvery = 4
    var easier = 0.65
    var easierLongRun = 0.75
    /// The share of a hard session that is hard: the rest is warming up, resting and cooling down.
    var hardPart = 0.4
    /// The long session may be this much more of the first week than of the biggest.
    var longShareStartExtra = 0.05
    var shortest = 20
    var most = BySport(swim: 75, ride: 90, run: 70)
    var brick = 20
    /// Someone who has raced before practises the change from ride to run only this close to the race.
    var brickWeeksWhenRaced = 7
    /// Weekly hours that grow by more than this a week, as a share of a usual week, get a warning.
    var steep = 0.1
    /// Weekly running grows by at most this share of the first week, each week that grows.
    var runGrowth = 0.1
    /// How much of the week moves to a weak sport.
    var weakShift = 0.05
    /// What is left of the biggest week when the next plan of a season starts.
    var carry = 0.75
    /// Each week after a race, as a share of the next plan's first week.
    var recovery = [0.4, 0.6, 0.75, 0.9]
    var leftOver = 60
    var liftMinutes = 50
    var ongoing = OngoingSettings()
    var distances = Dictionary(uniqueKeysWithValues: RaceDistance.allCases.map { ($0, DistanceSettings.standard(for: $0)) })

    subscript(distance: RaceDistance) -> DistanceSettings {
        get { distances[distance] ?? .standard(for: distance) }
        set { distances[distance] = newValue }
    }
}

/// So that a dictionary by distance is stored under the distances' own words.
extension RaceDistance: CodingKeyRepresentable {}

extension PlanSettings {
    /// What a plan without a race has in place of a distance's settings: an Olympic triathlon's split and longest sessions,
    /// with the time of a sport it doesn't have shared among the others. Running alone has a half marathon's longest run, and
    /// riding alone a 70.3's longest ride.
    func withoutRace(_ sports: [PlanSport]) -> DistanceSettings {
        let isAlone = Set(sports).count == 1
        var distance = self[!isAlone ? .olympic : sports.first == .run ? .halfMarathon : .half]
        let share = distance.share
        let all = PlanSport.allCases.reduce(0) { $0 + (sports.contains($1) ? share[$1] : 0) }
        distance.share = .each { sports.contains($0) ? share[$0] / all : 0 }
        distance.crossShare = nil
        if isAlone { distance.longShare = RideAndRun(ride: ongoing.aloneLongShare, run: ongoing.aloneLongShare) }
        distance.enough = RideAndRun(ride: 0, run: 0)
        distance.bricks = false
        distance.hardFirst = sports.contains(.ride) ? .ride : .run
        return distance
    }
}

extension DistanceSettings {

    static func standard(for distance: RaceDistance) -> Self {
        switch distance {
        case .sprint:
            triathlon(longest: RideAndRun(ride: 90, run: 60), enough: RideAndRun(ride: 45, run: 30), weeks: Weeks(least: 6, specific: 4, recovery: 1))
        case .olympic:
            triathlon(longest: RideAndRun(ride: 150, run: 90), enough: RideAndRun(ride: 90, run: 60), weeks: Weeks(least: 8, specific: 6, recovery: 1))
        case .half:
            triathlon(
                longest: RideAndRun(ride: 210, run: 120), enough: RideAndRun(ride: 150, run: 90),
                weeks: Weeks(least: 8, specific: 6, recovery: 2, longTaper: true)
            )
        case .full:
            triathlon(
                longest: RideAndRun(ride: 300, run: 150), enough: RideAndRun(ride: 240, run: 120),
                weeks: Weeks(least: 12, specific: 8, recovery: 4, longTaper: true), share: BySport(swim: 0.2, ride: 0.5, run: 0.3)
            )
        case .tenK:
            running(longest: RideAndRun(ride: 90, run: 75), enough: 45, weeks: Weeks(least: 6, specific: 4, recovery: 1))
        case .halfMarathon:
            running(longest: RideAndRun(ride: 120, run: 120), enough: 90, weeks: Weeks(least: 8, specific: 6, recovery: 1))
        case .marathon:
            running(longest: RideAndRun(ride: 120, run: 180), enough: 150, weeks: Weeks(least: 10, specific: 6, recovery: 3, longTaper: true))
        }
    }

    private struct Weeks {
        let least: Int
        let specific: Int
        let recovery: Int
        var longTaper = false
    }

    private static func triathlon(
        longest: RideAndRun<Int>,
        enough: RideAndRun<Int>,
        weeks: Weeks,
        share: BySport<Double> = BySport(swim: 0.25, ride: 0.45, run: 0.3)
    ) -> Self {
        Self(
            share: share, crossShare: nil, longest: longest, longShare: RideAndRun(ride: 0.35, run: 0.25), enough: enough,
            sessions: BySport(swim: 3, ride: 3, run: 3), leastWeeks: weeks.least, specificWeeks: weeks.specific, longTaper: weeks.longTaper,
            recoveryWeeks: weeks.recovery, bricks: true, hardFirst: .ride
        )
    }

    private static func running(longest: RideAndRun<Int>, enough: Int, weeks: Weeks) -> Self {
        Self(
            share: BySport(swim: 0, ride: 0, run: 1), crossShare: BySport(swim: 0.1, ride: 0.25, run: 0.65), longest: longest,
            longShare: RideAndRun(ride: 0.2, run: 0.4), enough: RideAndRun(ride: 0, run: enough), sessions: BySport(swim: 2, ride: 2, run: 4),
            leastWeeks: weeks.least, specificWeeks: weeks.specific, longTaper: weeks.longTaper, recoveryWeeks: weeks.recovery,
            bricks: false, hardFirst: .run
        )
    }
}

// MARK: - Changing them

/// A setting that may be changed, with its least, its most and the step it is rounded to. The limits keep a changed plan
/// inside the published findings: a long run never grows faster, and no more of a week is hard.
struct PlanLimit<Root>: Sendable {
    enum Setting: Sendable {
        case share(WritableKeyPath<Root, Double> & Sendable)
        case whole(WritableKeyPath<Root, Int> & Sendable)
    }

    let setting: Setting
    let least: Double
    let most: Double
    var step = 0.0

    func set(_ value: Double, in root: inout Root) {
        guard !value.isNaN else { return }
        // Held to the limits before it is rounded too, because a number past what an Int holds can't be.
        let near = min(most + step, max(least - step, value))
        let stepped = step > 0 ? Double(PlanRounding.whole(near / step)) * step : near
        let held = min(most, max(least, stepped))
        switch setting {
        case .share(let path): root[keyPath: path] = held
        case .whole(let path): root[keyPath: path] = Int(held)
        }
    }
}

extension PlanSettings {

    /// By their path in the saved plan.
    static let limits: [String: PlanLimit<PlanSettings>] = [
        "longRunStep": PlanLimit(setting: .share(\.longRunStep), least: 1, most: 1.1),
        "hardShare.base": PlanLimit(setting: .share(\.hardShare.base), least: 0, most: 0.22),
        "hardShare.build": PlanLimit(setting: .share(\.hardShare.build), least: 0, most: 0.22),
        "hardShare.specific": PlanLimit(setting: .share(\.hardShare.specific), least: 0, most: 0.22),
        "hardShare.taper": PlanLimit(setting: .share(\.hardShare.taper), least: 0, most: 0.22),
        "legDayGap": PlanLimit(setting: .whole(\.legDayGap), least: 1, most: 3, step: 1),
        "easierEvery": PlanLimit(setting: .whole(\.easierEvery), least: 3, most: 5, step: 1),
        "easier": PlanLimit(setting: .share(\.easier), least: 0.5, most: 0.8),
        "easierLongRun": PlanLimit(setting: .share(\.easierLongRun), least: 0.5, most: 0.9),
        "most.swim": PlanLimit(setting: .whole(\.most.swim), least: 30, most: 90, step: 5),
        "most.ride": PlanLimit(setting: .whole(\.most.ride), least: 45, most: 120, step: 5),
        "most.run": PlanLimit(setting: .whole(\.most.run), least: 30, most: 90, step: 5),
        "brick": PlanLimit(setting: .whole(\.brick), least: 20, most: 30, step: 5),
        "brickWeeksWhenRaced": PlanLimit(setting: .whole(\.brickWeeksWhenRaced), least: 3, most: 12, step: 1),
        "steep": PlanLimit(setting: .share(\.steep), least: 0.05, most: 0.15),
        "runGrowth": PlanLimit(setting: .share(\.runGrowth), least: 0.03, most: 0.1),
        "weakShift": PlanLimit(setting: .share(\.weakShift), least: 0, most: 0.1),
        "carry": PlanLimit(setting: .share(\.carry), least: 0.5, most: 0.9),
        "liftMinutes": PlanLimit(setting: .whole(\.liftMinutes), least: 20, most: 90, step: 5)
    ]

    /// By what follows `distance.`, which changes every distance, or `distances.half.`, which changes one.
    static let distanceLimits: [String: PlanLimit<DistanceSettings>] = [
        "longest.ride": PlanLimit(setting: .whole(\.longest.ride), least: 30, most: 360, step: 5),
        "longest.run": PlanLimit(setting: .whole(\.longest.run), least: 30, most: 180, step: 5),
        "sessions.swim": PlanLimit(setting: .whole(\.sessions.swim), least: 1, most: 4, step: 1),
        "sessions.ride": PlanLimit(setting: .whole(\.sessions.ride), least: 1, most: 4, step: 1),
        "sessions.run": PlanLimit(setting: .whole(\.sessions.run), least: 1, most: 4, step: 1),
        "leastWeeks": PlanLimit(setting: .whole(\.leastWeeks), least: 6, most: 16, step: 1),
        "specificWeeks": PlanLimit(setting: .whole(\.specificWeeks), least: 2, most: 12, step: 1),
        "recoveryWeeks": PlanLimit(setting: .whole(\.recoveryWeeks), least: 0, most: 6, step: 1)
    ]

    /// These settings with `changes`, kept by their path as a saved plan keeps them, each held to its limits. A path that
    /// isn't a setting is ignored.
    func changed(by changes: [String: Double]) -> Self {
        var settings = self
        // A change to every distance comes first, so that one distance's own wins.
        for (path, value) in changes where path.hasPrefix("distance.") {
            for distance in RaceDistance.allCases {
                Self.distanceLimits[String(path.dropFirst("distance.".count))]?.set(value, in: &settings[distance])
            }
        }
        for (path, value) in changes {
            let parts = path.split(separator: ".", maxSplits: 2).map(String.init)
            if parts.count == 3, parts[0] == "distances", let distance = RaceDistance(rawValue: parts[1]) {
                Self.distanceLimits[parts[2]]?.set(value, in: &settings[distance])
            } else {
                Self.limits[path]?.set(value, in: &settings)
            }
        }
        return settings
    }

    /// Settings to start from. Each can be changed further.
    static func profile(_ profile: PlanProfile) -> Self {
        switch profile {
        case .standard:
            return PlanSettings()
        case .gentle:
            // For a first race, or after an injury: an easier week every third, less hard work and slower growth.
            return PlanSettings().changed(by: [
                "easierEvery": 3, "hardShare.base": 0.08, "hardShare.build": 0.12, "hardShare.specific": 0.16, "hardShare.taper": 0.16,
                "runGrowth": 0.07, "longRunStep": 1.08
            ])
        case .littleTime:
            // For a full week: one session fewer of each sport, each a little longer.
            var settings = PlanSettings().changed(by: ["most.swim": 60, "most.ride": 100, "most.run": 75])
            for distance in RaceDistance.allCases {
                settings[distance].sessions = .each { settings[distance].sessions[$0] - 1 }
            }
            return settings
        }
    }
}
