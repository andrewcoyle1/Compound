//
//  PlanWording.swift
//  Compound
//
//  How a training plan is said: its sessions, their targets, its races and its days.
//

import Foundation

struct PlanWording: Equatable {
    var distance: DistanceUnitPreference = .kilometers
    var locale: Locale = .autoupdatingCurrent

    init(distance: DistanceUnitPreference = .kilometers, locale: Locale = .autoupdatingCurrent) {
        self.distance = distance
        self.locale = locale
    }

    init(user: UserModel?, locale: Locale = .autoupdatingCurrent) {
        self.init(distance: SettingUnits(user: user, locale: locale).distance, locale: locale)
    }

    // MARK: - Time

    /// "8:05", hours and minutes.
    func hours(_ minutes: Int) -> String {
        Duration.seconds(minutes * 60).formatted(.time(pattern: .hourMinute).locale(locale))
    }

    /// A session's own length: "45", or "1:15" from an hour up.
    func length(_ minutes: Int) -> String {
        minutes < 60 ? minutes.formatted(.number.locale(locale)) : hours(minutes)
    }

    /// "1 hour, 15 minutes"
    func spoken(_ minutes: Int) -> String {
        Duration.seconds(minutes * 60).formatted(.units(allowed: [.hours, .minutes], width: .wide).locale(locale))
    }

    /// "Mar 22"
    func date(_ day: String) -> String {
        Date(dayKey: day)?.formatted(.dateTime.month(.abbreviated).day().locale(locale)) ?? day
    }

    /// "Jan 4, 2027 to Jan 2, 2028"
    func span(from first: String, to last: String) -> String {
        let withYear = Date.FormatStyle.dateTime.month(.abbreviated).day().year().locale(locale)
        // A date stays whole where the line breaks.
        let ends = [first, last].map { (Date(dayKey: $0)?.formatted(withYear) ?? $0).replacingOccurrences(of: " ", with: "\u{00A0}") }
        return String(localized: "\(ends[0]) to \(ends[1])")
    }

    /// "Sunday, July 11"
    func fullDate(_ day: String) -> String {
        Date(dayKey: day)?.formatted(.dateTime.weekday(.wide).month(.wide).day().locale(locale)) ?? day
    }

    /// "Wednesday"
    func weekday(_ day: String) -> String {
        Date(dayKey: day)?.formatted(.dateTime.weekday(.wide).locale(locale)) ?? day
    }

    /// "Wed"
    func shortWeekday(_ day: String) -> String {
        Date(dayKey: day)?.formatted(.dateTime.weekday(.abbreviated).locale(locale)) ?? day
    }

    // MARK: - Sessions

    /// "Ride, threshold repeats"
    func name(_ session: PlanSession, _ workout: PlanWorkout?) -> String {
        guard let sport = session.kind.sport else {
            return session.effort == .light ? String(localized: "Lift, light") : String(localized: "Lift")
        }
        guard let workout else { return sport.title }
        switch workout.name {
        case .long: return sport.longTitle
        case .longRacePace: return String(localized: "\(sport.longTitle), with race effort")
        default:
            let detail = workout.name.title
            return "\(sport.title), \(detail.prefix(1).lowercased(with: locale) + detail.dropFirst())"
        }
    }

    /// What the session comes down to: "3 × 8 min at 182 to 210 W".
    func line(_ session: PlanSession, _ workout: PlanWorkout?, _ thresholds: PlanThresholds) -> String {
        guard let sport = session.kind.sport, let workout else { return String(localized: "From your program") }
        let steps = steps(workout, of: sport, thresholds)
        if workout.name == .test, let test = steps.first(where: { $0.kind == .allOut }) {
            return String(localized: "\(test.amount) all out")
        }
        if let hard = steps.first(where: { $0.zone.isHard }) { return String(localized: "\(hard.amount) at \(hard.target)") }
        return steps.last?.target ?? ""
    }

    struct Step: Equatable, Identifiable {
        let id: Int
        let kind: PlanStepKind
        let zone: PlanZone
        /// "3 × 8 min"
        let amount: String
        let target: String
        /// "Warm up", or "2 min easy between".
        let detail: String
    }

    /// The workout in order, its repeats as one.
    func steps(_ workout: PlanWorkout, of sport: PlanSport, _ thresholds: PlanThresholds) -> [Step] {
        var steps: [Step] = []
        var parts = workout.parts[...]
        while let part = parts.popFirst() {
            guard let first = part.steps.first else { continue }
            let minutes = Self.minutes(first.minutes)
            let amount: String
            let detail: String
            if part.steps.count > 1 {
                // The last repeat is a part of its own, because nothing easy comes after it.
                let count = part.repeat + 1
                parts = parts.dropFirst()
                amount = String(localized: "\(count) × \(minutes)")
                detail = String(localized: "\(Self.minutes(part.steps[1].minutes)) easy between")
            } else {
                amount = minutes
                detail = first.kind.title
            }
            steps.append(Step(
                id: steps.count, kind: first.kind, zone: first.zone, amount: amount,
                target: first.kind == .allOut ? Self.toNote(sport) : target(sport, first.zone, thresholds), detail: detail
            ))
        }
        return steps
    }

    private static func minutes(_ minutes: Int) -> String { String(localized: "\(minutes) min") }

    private static func toNote(_ sport: PlanSport) -> String {
        sport == .ride ? String(localized: "note the average power") : String(localized: "note how far you go")
    }

    /// What to hold: a pace or power where the threshold is known, then a heart rate, else how hard it feels.
    func target(_ sport: PlanSport, _ zone: PlanZone, _ thresholds: PlanThresholds) -> String {
        let target = ZoneTarget(sport, zone, thresholds)
        if let watts = target.watts { return String(localized: "\(watts.first) to \(watts.last) W") }
        if let pace = target.pace { return String(localized: "\(self.pace(pace.last, sport, hasUnit: false)) to \(self.pace(pace.first, sport))") }
        if let beats = target.heartRate { return String(localized: "heart rate \(beats.first) to \(beats.last)") }
        if target.effort.first == target.effort.last { return String(localized: "effort \(target.effort.first) of 10") }
        return String(localized: "effort \(target.effort.first) to \(target.effort.last) of 10")
    }

    /// "4:54 /km" for a run, in the person's own unit, and "2:05 /100 m" in the pool.
    func pace(_ seconds: Int, _ sport: PlanSport, hasUnit: Bool = true) -> String {
        let isMiles = sport == .run && distance == .miles
        let figure = Format.duration((Double(seconds) * (isMiles ? 1.609_344 : 1)).rounded(), locale: locale)
        guard hasUnit else { return figure }
        return "\(figure) \(paceUnit(sport))"
    }

    func paceUnit(_ sport: PlanSport) -> String {
        sport == .swim ? "/100 m" : "/\(distance.abbreviation)"
    }

    /// A threshold as it is said: "200 W", "5:00 /km".
    func threshold(_ value: Double, of sport: PlanSport) -> String {
        sport == .ride ? "\(Int(value.rounded()).formatted(.number.locale(locale))) W" : pace(Int(value.rounded()), sport)
    }
}

// MARK: - The words themselves

extension PlanSport {
    var title: String {
        switch self {
        case .swim: String(localized: "plan.sport.swim", defaultValue: "Swim")
        case .ride: String(localized: "plan.sport.ride", defaultValue: "Ride")
        case .run: String(localized: "plan.sport.run", defaultValue: "Run")
        }
    }

    var longTitle: String {
        switch self {
        case .swim: String(localized: "Long swim")
        case .ride: String(localized: "Long ride")
        case .run: String(localized: "Long run")
        }
    }

    var symbol: String {
        switch self {
        case .swim: Symbol.swim
        case .ride: Symbol.ride
        case .run: Symbol.cardio
        }
    }
}

extension PlanSessionKind {
    var symbol: String { sport?.symbol ?? Symbol.equipment }
}

extension PlanWorkoutName {
    var title: String {
        switch self {
        case .easy: String(localized: "plan.workout.easy", defaultValue: "Easy")
        case .long: String(localized: "plan.workout.long", defaultValue: "Long and easy")
        case .offTheBike: String(localized: "Straight off the bike")
        case .steady: String(localized: "Steady repeats")
        case .threshold: String(localized: "Threshold repeats")
        case .short: String(localized: "Short hard repeats")
        case .racePace: String(localized: "Race effort")
        case .longRacePace: String(localized: "Long, with race effort")
        case .test: String(localized: "Threshold test")
        }
    }
}

extension PlanStepKind {
    var title: String {
        switch self {
        case .warmUp: String(localized: "Warm up")
        case .steady: String(localized: "plan.step.steady", defaultValue: "Steady")
        case .work: String(localized: "plan.step.hard", defaultValue: "Hard")
        case .recover: String(localized: "plan.step.easy", defaultValue: "Easy")
        case .allOut: String(localized: "All out")
        case .coolDown: String(localized: "Cool down")
        }
    }
}

extension RaceDistance {
    var title: String {
        switch self {
        case .sprint: String(localized: "Sprint triathlon")
        case .olympic: String(localized: "Olympic triathlon")
        case .half: String(localized: "Half-distance triathlon")
        case .full: String(localized: "Full-distance triathlon")
        case .tenK: String(localized: "10K run")
        case .halfMarathon: String(localized: "Half marathon")
        case .marathon: String(localized: "Marathon")
        }
    }

    /// Under a chart, where there is little room.
    var shortTitle: String {
        switch self {
        case .sprint: String(localized: "Sprint")
        case .olympic: String(localized: "Olympic")
        case .half: "70.3"
        case .full: String(localized: "Full distance")
        case .tenK: "10K"
        case .halfMarathon: String(localized: "Half marathon")
        case .marathon: String(localized: "Marathon")
        }
    }

    /// After a number of weeks: "weeks to the 70.3".
    func toGo(weeks: Int) -> String {
        switch self {
        case .sprint: return weeks == 1 ? String(localized: "week to the sprint") : String(localized: "weeks to the sprint")
        case .olympic: return weeks == 1 ? String(localized: "week to the Olympic race") : String(localized: "weeks to the Olympic race")
        case .half: return weeks == 1 ? String(localized: "week to the 70.3") : String(localized: "weeks to the 70.3")
        case .full: return weeks == 1 ? String(localized: "week to the full distance") : String(localized: "weeks to the full distance")
        case .tenK: return weeks == 1 ? String(localized: "week to the 10K") : String(localized: "weeks to the 10K")
        case .halfMarathon: return weeks == 1 ? String(localized: "week to the half marathon") : String(localized: "weeks to the half marathon")
        case .marathon: return weeks == 1 ? String(localized: "week to the marathon") : String(localized: "weeks to the marathon")
        }
    }
}

extension RacePriority {
    var title: String {
        switch self {
        case .main: String(localized: "Main")
        case .eased: String(localized: "On the way")
        case .training: String(localized: "In training")
        }
    }

    var detail: String {
        switch self {
        case .main: String(localized: "The plan builds up to it, and rests before it")
        case .eased: String(localized: "Two lighter days before it, and a day off after")
        case .training: String(localized: "It takes its own day and changes little else")
        }
    }
}

extension PlanWeek {
    /// What the week is for: "building", "an easier week".
    var phaseTitle: String {
        if !races.isEmpty { return String(localized: "race week") }
        if isEasier { return String(localized: "an easier week") }
        // Without a race it builds to nothing, so the week is named by its hard sessions.
        if toward == nil { return phase == .base ? String(localized: "steady repeats") : String(localized: "harder repeats") }
        switch phase {
        case .base: return String(localized: "plan.phase.base", defaultValue: "first part")
        case .build: return String(localized: "plan.phase.build", defaultValue: "building")
        case .specific: return String(localized: "race ready")
        case .taper: return String(localized: "rest up")
        case .recovery: return String(localized: "recovering")
        }
    }

    /// The longest of one sport, or 0.
    func longest(_ sport: PlanSport) -> Int { minutes(of: sport).max() ?? 0 }
}

extension SoreArea {
    var title: String {
        switch self {
        case .foot: String(localized: "Foot")
        case .ankle: String(localized: "Ankle")
        case .shin: String(localized: "Shin")
        case .calf: String(localized: "Calf")
        case .knee: String(localized: "Knee")
        case .thigh: String(localized: "Thigh")
        case .hip: String(localized: "Hip")
        case .back: String(localized: "plan.area.back", defaultValue: "Back")
        case .shoulder: String(localized: "Shoulder")
        }
    }

    /// Said whole, because the word for "your" changes with the part in some languages.
    var getItChecked: String {
        switch self {
        case .foot: String(localized: "Have your foot looked at")
        case .ankle: String(localized: "Have your ankle looked at")
        case .shin: String(localized: "Have your shin looked at")
        case .calf: String(localized: "Have your calf looked at")
        case .knee: String(localized: "Have your knee looked at")
        case .thigh: String(localized: "Have your thigh looked at")
        case .hip: String(localized: "Have your hip looked at")
        case .back: String(localized: "Have your back looked at")
        case .shoulder: String(localized: "Have your shoulder looked at")
        }
    }
}
