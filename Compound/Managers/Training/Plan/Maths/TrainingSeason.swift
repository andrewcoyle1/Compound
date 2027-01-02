//
//  TrainingSeason.swift
//  Compound
//
//  What a plan is written from, and what it is. `TrainingSeason.swift` and the files beside it are the Swift copy of
//  `maths/src/trainingPlan.ts`, `planWorkout.ts`, `planHealth.ts` and `planProgress.ts`. Change a rule there first.
//

struct SeasonRace: Codable, Hashable, Sendable {
    let day: String
    let distance: RaceDistance
    let priority: RacePriority
}

struct FixedSession: Codable, Hashable, Sendable {
    /// The weekday, from 1, Monday.
    let day: Int
    let kind: PlanSport
    let minutes: Int
    let effort: PlanEffort
}

/// The answers a plan is written from. The same answers and settings always give the same plan.
struct TrainingSeasonInput: Codable, Hashable, Sendable {
    /// The plan starts on the first Monday from this day.
    var from: String
    var races: [SeasonRace]
    /// Training in a usual week now, in the sports the plan has, and in the biggest week that fits.
    var usualMinutes: Int
    var mostMinutes: Int
    /// A usual week by sport, where it is known. It is used in place of `usualMinutes`.
    var usualBySport: BySport<Int>?
    /// The longest of each in the last four weeks.
    var longest: BySport<Int>
    var longRideDay: Int
    var longRunDay: Int
    var poolDays: [Int]
    var liftDays: [Int]
    var restDays: [Int]
    /// `time` adds a second hard session once the first part is over.
    var goal: PlanGoal
    var racedBefore: Bool
    /// Sports that hurt: they stay at what is done now, and easy.
    var careful: [PlanSport]
    /// After a week or more off, the first week is an easier one.
    var afterBreak: Bool
    /// A sport that gets more of the week.
    var weakSport: PlanSport?
    /// Sessions that happen every week whatever the plan says: a run club, a group ride, a swim squad.
    var fixed: [FixedSession]?
    /// A plan for a running race keeps some riding and swimming.
    var crossTrain: Bool?
    /// The sports of a plan without a race: one, two or all three. It is used only when there are no races.
    var sports: [PlanSport]?

    /// Minutes in a usual week, by whichever answer says it best.
    var usualTotal: Int { usualBySport?.total ?? usualMinutes }

    /// The races a season is written for: every A race, or the last race when there is none.
    var mainRaces: [SeasonRace] {
        let sorted = races.stablySorted(by: \.day)
        let chosen = sorted.filter { $0.priority == .main }
        return chosen.isEmpty ? Array(sorted.suffix(1)) : chosen
    }

    /// Whether the running plans keep some riding and swimming: as asked, or because the season has a triathlon.
    func keepsCrossTraining(_ settings: PlanSettings) -> Bool {
        crossTrain ?? mainRaces.contains { settings[$0.distance].bricks }
    }

    /// The lifting day furthest from the long run, for legs, or nil when they are all too near it.
    func legDay(_ settings: PlanSettings) -> Int? {
        func gap(_ day: Int) -> Int { (longRunDay - day + 7) % 7 }
        return liftDays.weekdaysInOrder.filter { gap($0) >= settings.legDayGap }.reduce(nil) { best, day in
            best.map { gap(day) > gap($0) ? day : $0 } ?? day
        }
    }
}

extension Array where Element == Int {
    /// Each weekday once, Monday first.
    var weekdaysInOrder: [Int] { Set(self).sorted() }
}

extension Array {
    /// Sorted by one value, with equals left in the order they were in, as JavaScript sorts.
    func stablySorted<Value: Comparable>(by value: (Element) -> Value) -> [Element] {
        enumerated()
            .sorted { (value($0.element), $0.offset) < (value($1.element), $1.offset) }
            .map(\.element)
    }
}

enum PlanSessionKind: String, Codable, Sendable {
    case swim, ride, run, lift

    init(_ sport: PlanSport) {
        switch sport {
        case .swim: self = .swim
        case .ride: self = .ride
        case .run: self = .run
        }
    }

    var sport: PlanSport? { PlanSport(rawValue: rawValue) }
}

/// A swim, ride or run is easy or hard. A lift is full or light.
enum PlanSessionEffort: String, Codable, Sendable {
    case easy, hard, full, light
}

struct PlanSession: Codable, Hashable, Sendable {
    var day: String
    var kind: PlanSessionKind
    var effort: PlanSessionEffort
    var minutes: Int
    var isLong = false
    /// A short run straight after the long ride.
    var isBrick = false
    /// One of the sessions someone does every week.
    var isFixed = false
}

struct PlanWeek: Codable, Equatable, Sendable {
    var number: Int
    let monday: String
    let phase: PlanPhase
    /// The distance of the race the week builds to. After a race, the next one's. Nil without a race.
    let toward: RaceDistance?
    let isEasier: Bool
    /// Swimming, riding and running. Lifting and races are left out.
    private(set) var minutes: Int
    private(set) var sessions: [PlanSession]
    var races: [SeasonRace] = []

    var sunday: String { PlanDay.adding(6, to: monday) }

    func minutes(of sport: PlanSport) -> [Int] {
        sessions.filter { $0.kind.sport == sport }.map(\.minutes)
    }

    func with(_ sessions: [PlanSession]) -> Self {
        var week = self
        week.sessions = sessions
        week.minutes = sessions.reduce(0) { $0 + ($1.kind == .lift ? 0 : $1.minutes) }
        return week
    }
}

enum PlanWarning: String, Codable, Sendable {
    case longRunStaysShort
    case longRideStaysShort
    case hoursGrowFast
    /// The biggest week is longer than the plan can use.
    case hoursLeftOver
    case fewPoolDays
    case legDayNearLongRun
    case longDaysTogether
}

enum SeasonWarning: String, Codable, Sendable {
    case raceTooSoon
    case raceOutsidePlan
}

/// The weeks that build to one main race.
struct SeasonBlock: Codable, Equatable, Sendable {
    /// Nil in a plan without a race, which is one block.
    let race: SeasonRace?
    /// The number of the block's first week.
    let firstWeek: Int
    let warnings: [PlanWarning]
}

struct TrainingSeason: Codable, Equatable, Sendable {
    /// Every week from the start to the last main race, recovery weeks included. Without a race, a year of them.
    var weeks: [PlanWeek] = []
    /// One for each main race, in order. A race that is too soon has one with no weeks.
    var blocks: [SeasonBlock] = []
    var warnings: [SeasonWarning] = []
    var legDay: Int?

    /// The races it is written for, in order.
    var mainRaces: [SeasonRace] { blocks.compactMap(\.race) }
}

// MARK: - Writing one

extension TrainingSeason {

    /// One plan for every race of a season. Each main race has its own build, with easy weeks after it, and the next
    /// build starts from what the last one reached. Other races are fitted into the weeks they fall in. With no race at all it
    /// is a year of the sports asked for, or nothing where there are none.
    init(_ input: TrainingSeasonInput, settings: PlanSettings = PlanSettings()) {
        legDay = input.legDay(settings)
        let mains = input.mainRaces
        if mains.isEmpty, let sports = input.sports, !sports.isEmpty {
            let plan = PlanWriter(input, sports: sports, settings: settings).ongoing()
            weeks = plan.weeks
            blocks = [SeasonBlock(race: nil, firstWeek: 1, warnings: plan.warnings)]
            return
        }
        var answers = input
        answers.crossTrain = input.keepsCrossTraining(settings)
        for (index, race) in mains.enumerated() {
            let plan = PlanWriter(answers, race: race, settings: settings).plan()
            blocks.append(SeasonBlock(race: race, firstWeek: weeks.count + 1, warnings: plan.warnings))
            guard let last = plan.weeks.last else {
                add(.raceTooSoon)
                continue
            }
            weeks += plan.weeks
            answers.from = PlanDay.adding(7, to: last.monday)
            guard index + 1 < mains.count else { continue }
            let next = mains[index + 1]
            let distance = settings[race.distance]
            answers.carryOn(from: plan.weeks, settings: settings)
            answers.racedBefore = input.racedBefore || distance.bricks
            let after = PlanWriter(answers, race: next, settings: settings)
            for week in 0..<distance.recoveryWeeks where PlanDay.adding(6, to: answers.from) < next.day {
                weeks.append(after.easyWeek(answers.from, share: settings.recovery[min(week, settings.recovery.count - 1)]))
                answers.from = PlanDay.adding(7, to: answers.from)
            }
        }
        for index in weeks.indices { weeks[index].number = index + 1 }
        fitOtherRaces(of: input, settings: settings)
    }

    private mutating func fitOtherRaces(of input: TrainingSeasonInput, settings: PlanSettings) {
        let sorted = input.races.stablySorted(by: \.day)
        let hasMain = sorted.contains { $0.priority == .main }
        for race in hasMain ? sorted.filter({ $0.priority != .main }) : sorted.dropLast() {
            if let index = weeks.firstIndex(where: { race.day >= $0.monday && race.day <= $0.sunday }) {
                weeks[index] = weeks[index].around(race, settings: settings)
            } else {
                add(.raceOutsidePlan)
            }
        }
    }

    private mutating func add(_ warning: SeasonWarning) {
        if !warnings.contains(warning) { warnings.append(warning) }
    }
}

private extension TrainingSeasonInput {
    /// Where the next plan of a season starts: a share of the biggest week of the one before.
    mutating func carryOn(from weeks: [PlanWeek], settings: PlanSettings) {
        guard let top = weeks.last(where: { $0.phase != .taper }) else { return }
        let usual = BySport.each { PlanRounding.five(Double(top.minutes(of: $0).reduce(0, +)) * settings.carry) }
        usualBySport = usual
        usualMinutes = usual.total
        longest = .each { PlanRounding.five(Double(top.minutes(of: $0).max() ?? 0) * settings.carry) }
        afterBreak = false
    }
}

private extension PlanWeek {
    /// A week with a race that the plan is not written for. Nothing else is done on the day. Before a B race the two days
    /// before are halved and the day after is off, and nothing that week is hard. Before a C race only the day before is easy.
    func around(_ race: SeasonRace, settings: PlanSettings) -> PlanWeek {
        let isEased = race.priority == .eased
        let dayAfter = PlanDay.adding(1, to: race.day)
        let kept = sessions.filter { $0.day != race.day && !(isEased && $0.day == dayAfter) }.map { session in
            var session = session
            let before = PlanDay.days(from: session.day, to: race.day)
            if session.effort == .hard, isEased || before == 1 { session.effort = .easy }
            if isEased, session.kind != .lift, before == 1 || before == 2 {
                session.minutes = PlanRounding.downToFive(Double(session.minutes) / 2)
                session.isLong = false
            }
            return session
        }
        var week = with(kept.filter { $0.minutes >= settings.shortest })
        week.races.append(race)
        return week
    }
}
