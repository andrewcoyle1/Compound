//
//  PlanHealth.swift
//  Compound
//
//  What a sore spot, an illness or days off change in one week of a plan. It only ever takes training away: a changed week has
//  no more minutes and no more hard work than the planned one. It is no diagnosis, and it says when to have something looked
//  at. The Swift copy of `maths/src/planHealth.ts`.
//

struct SoreSpot: Codable, Hashable, Sendable {
    let area: SoreArea
    /// The worst it gets while training or after, from 0 to 10.
    let pain: Int
    /// It is worse the morning after training, or worse than a week ago.
    let isWorse: Bool
}

struct PlanHealth: Codable, Equatable, Sendable {
    var sore: [SoreSpot]?
    var illness: PlanIllness?
    /// Days in a row with no training, just before this week.
    var daysOff: Int?
}

enum HealthNote: String, Codable, CaseIterable, Sendable {
    /// Hard work and part of the long session were taken out of a sport.
    case eased
    /// A sport was stopped for the week.
    case stopped
    /// A stopped sport's sessions are done as easy rides or swims.
    case swapped
    /// Pain above the limit, or getting worse: have it looked at.
    case getItChecked
    /// Pain in the shin or foot when running can be the bone: have it looked at before running again.
    case boneCheck
    case headCold
    case noTraining
    case comingBack
    /// Too long off for this week to be eased: write the plan again from today.
    case planAgain
    /// There is a race this week and the week was changed.
    case raceInDoubt
}

struct AdjustedWeek: Codable, Equatable, Sendable {
    let week: PlanWeek
    let notes: [HealthNote]
}

/// Everything here is Compound's own choice, except where a comment names a source.
enum PlanHealthRules {

    /// The sports that load each area.
    static func loads(_ area: SoreArea) -> [PlanSport] {
        switch area {
        case .foot, .ankle, .shin, .calf: [.run]
        case .knee, .thigh, .hip, .back: [.run, .ride]
        case .shoulder: [.swim]
        }
    }

    /// Where running pain can be a bone stress injury, which is not trained through (Warden 2014).
    static let bone: [SoreArea] = [.foot, .shin]
    /// Up to `fine` a sport goes on as planned. Up to `most` it goes on eased, as long as the pain is no worse the next morning
    /// or week to week: the pain-monitoring model of Silbernagel 2007, which let runners with a sore Achilles tendon keep
    /// running. Above it, the sport stops.
    static let finePain = 2
    static let mostPain = 5
    /// An eased long session keeps this share.
    static let easedLong = 0.75

    /// What takes a stopped sport's place, first choice first. Nothing takes a swim's.
    static let instead = BySport<[PlanSport]>(swim: [], ride: [.swim], run: [.ride, .swim])
    /// The longest session that stands in for another. A long run is not made up for in the pool.
    static let insteadMost = BySport(swim: 60, ride: 90, run: 0)
    /// With a head cold: easy only, and no session longer than the 40 minutes of Weidner 1998.
    static let headColdMost = 40
    static let shortest = 20

    struct Back: Equatable, Sendable {
        let upTo: Int
        let share: Double
        let hard: Bool
    }

    /// After days off: the share of each session that is kept, and whether hard work comes back yet. Past the last, plan again.
    static let daysOff = [
        Back(upTo: 2, share: 1, hard: true), Back(upTo: 6, share: 0.85, hard: false), Back(upTo: 13, share: 0.7, hard: false),
        Back(upTo: 27, share: 0.5, hard: false)
    ]
}

private enum SoreLevel {
    case asPlanned, eased, stopped
}

private extension SoreSpot {
    var stops: Bool { pain > PlanHealthRules.mostPain || isWorse }
    var counts: Bool { pain > PlanHealthRules.finePain }
}

private extension [SoreSpot] {
    /// What the sore spots do to each sport. One that only eases never undoes another that stops.
    var levels: BySport<SoreLevel> {
        var levels = BySport(swim: SoreLevel.asPlanned, ride: .asPlanned, run: .asPlanned)
        for spot in self where spot.counts {
            for sport in PlanHealthRules.loads(spot.area) {
                let isStopped = spot.stops || (sport == .run && PlanHealthRules.bone.contains(spot.area))
                if isStopped || levels[sport] == .asPlanned { levels[sport] = isStopped ? .stopped : .eased }
            }
        }
        return levels
    }
}

extension PlanHealth {
    /// The sports that sore spots stop for the week.
    var stoppedSports: [PlanSport] {
        let levels = (sore ?? []).levels
        return PlanSport.allCases.filter { levels[$0] == .stopped }
    }
}

extension PlanWeek {
    /// The week changed for how someone is. Its workouts are made from the changed week, not the planned one.
    func adjusted(for health: PlanHealth) -> AdjustedWeek {
        var change = WeekChange(health)
        guard health.illness != .feverOrChest else {
            change.note(.noTraining)
            return change.done(with: [], from: self)
        }
        change.noteSoreSpots()
        guard let back = PlanHealthRules.daysOff.first(where: { health.daysOff ?? 0 <= $0.upTo }) else {
            change.note(.planAgain)
            return change.done(with: [], from: self)
        }
        if back.share < 1 { change.note(.comingBack) }
        if change.hasCold { change.note(.headCold) }
        return change.done(with: sessions.compactMap { change.session($0, back: back) }, from: self)
    }
}

/// One week being changed, with what to say about it in the order it came up.
private struct WeekChange {
    let sore: [SoreSpot]
    let levels: BySport<SoreLevel>
    let hasCold: Bool
    private var notes: [HealthNote] = []

    init(_ health: PlanHealth) {
        sore = (health.sore ?? []).filter(\.counts)
        levels = sore.levels
        hasCold = health.illness == .headCold
    }

    mutating func note(_ note: HealthNote) {
        if !notes.contains(note) { notes.append(note) }
    }

    mutating func noteSoreSpots() {
        for spot in sore {
            if spot.stops { note(.getItChecked) }
            if PlanHealthRules.bone.contains(spot.area) { note(.boneCheck) }
        }
    }

    /// The session as it is now, or nil when it is left out.
    mutating func session(_ planned: PlanSession, back: PlanHealthRules.Back) -> PlanSession? {
        let isGentle = hasCold || !back.hard
        guard let sport = planned.kind.sport else {
            var lift = planned
            if planned.effort == .full, isGentle || !sore.isEmpty { lift.effort = .light }
            return lift
        }
        let changed: PlanSession? = switch levels[sport] {
        case .asPlanned: planned
        case .stopped: standIn(for: planned, of: sport)
        case .eased: eased(planned)
        }
        guard var session = changed else { return nil }
        if isGentle { session.effort = .easy }
        let kept = max(PlanHealthRules.shortest, PlanRounding.five(Double(session.minutes) * back.share))
        session.minutes = min(session.minutes, hasCold ? PlanHealthRules.headColdMost : .max, kept)
        return session
    }

    /// An easy session of another sport. A run off the bike has none that stands for it.
    private mutating func standIn(for planned: PlanSession, of sport: PlanSport) -> PlanSession? {
        note(.stopped)
        guard let instead = PlanHealthRules.instead[sport].first(where: { levels[$0] != .stopped }), !planned.isBrick else { return nil }
        note(.swapped)
        var session = planned
        session.kind = PlanSessionKind(instead)
        session.effort = .easy
        session.isLong = false
        session.minutes = min(planned.minutes, PlanHealthRules.insteadMost[instead])
        return session
    }

    private mutating func eased(_ planned: PlanSession) -> PlanSession? {
        guard !planned.isBrick else { return nil }
        guard planned.effort == .hard || planned.isLong else { return planned }
        note(.eased)
        var session = planned
        session.effort = .easy
        if planned.isLong { session.minutes = PlanRounding.five(Double(planned.minutes) * PlanHealthRules.easedLong) }
        return session
    }

    mutating func done(with sessions: [PlanSession], from week: PlanWeek) -> AdjustedWeek {
        guard sessions != week.sessions else { return AdjustedWeek(week: week, notes: notes) }
        // A lift made lighter for a sore spot is a change too.
        if notes.isEmpty { note(.eased) }
        if !week.races.isEmpty { note(.raceInDoubt) }
        return AdjustedWeek(week: week.with(sessions), notes: notes)
    }
}
