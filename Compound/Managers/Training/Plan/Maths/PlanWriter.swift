//
//  PlanWriter.swift
//  Compound
//

/// Writes the weeks to one race, or a year without one, from what someone does now.
struct PlanWriter {

    /// The minutes of a week before they are sessions.
    private struct Amounts {
        var swim: Double
        var ride: Double
        var run: Double
        var longRide: Double
        var longRun: Double

        var total: Double { swim + ride + run }

        func mixed(with other: Self, _ part: Double) -> Self {
            func between(_ path: KeyPath<Self, Double>) -> Double { self[keyPath: path] + (other[keyPath: path] - self[keyPath: path]) * part }
            return Self(
                swim: between(\.swim), ride: between(\.ride), run: between(\.run), longRide: between(\.longRide), longRun: between(\.longRun)
            )
        }

        func scaled(by share: Double, longRun longRunShare: Double) -> Self {
            Self(swim: swim * share, ride: ride * share, run: run * share, longRide: longRide * share, longRun: longRun * longRunShare)
        }
    }

    private struct WeekFacts {
        /// From 1. 0 for a week after a race.
        let number: Int
        /// The weeks of the plan.
        let count: Int
        let phase: PlanPhase
        let isEasier: Bool
        let monday: String
        /// The most minutes it may come to.
        let most: Double
    }

    private struct RaceWeekSession {
        let before: Int
        let sport: PlanSport
        let share: Double
    }

    /// The last days before a race: short, with two days off before the last easy day. No lifting.
    private static let raceWeek = [
        RaceWeekSession(before: 5, sport: .ride, share: 0.075), RaceWeekSession(before: 4, sport: .swim, share: 0.05),
        RaceWeekSession(before: 4, sport: .run, share: 0.05), RaceWeekSession(before: 3, sport: .ride, share: 0.045),
        RaceWeekSession(before: 1, sport: .swim, share: 0.03), RaceWeekSession(before: 1, sport: .run, share: 0.03)
    ]
    private static let runningRaceWeek = [
        RaceWeekSession(before: 5, sport: .run, share: 0.11), RaceWeekSession(before: 3, sport: .run, share: 0.1),
        RaceWeekSession(before: 1, sport: .run, share: 0.07)
    ]

    private let input: TrainingSeasonInput
    /// Nil in a plan without a race.
    private let race: SeasonRace?
    private let settings: PlanSettings
    private let distance: DistanceSettings
    private let share: BySport<Double>
    private let legDay: Int?

    init(_ input: TrainingSeasonInput, race: SeasonRace, settings: PlanSettings) {
        self.init(input, race: race, distance: settings[race.distance], settings: settings)
    }

    init(_ input: TrainingSeasonInput, sports: [PlanSport], settings: PlanSettings) {
        var input = input
        input.crossTrain = nil
        self.init(input, race: nil, distance: settings.withoutRace(sports), settings: settings)
    }

    private init(_ input: TrainingSeasonInput, race: SeasonRace?, distance: DistanceSettings, settings: PlanSettings) {
        self.input = input
        self.race = race
        self.distance = distance
        self.settings = settings
        let share = input.crossTrain == true ? distance.crossShare ?? distance.share : distance.share
        self.share = share.shifted(to: input.weakSport, by: settings.weakShift)
        legDay = input.legDay(settings)
    }

    // MARK: - The plan

    /// The first Monday from the day it starts.
    private var start: String { PlanDay.adding((8 - PlanDay.weekday(input.from)) % 7, to: input.from) }

    /// Every week to the race. None when it is too close to write a plan for.
    func plan() -> (weeks: [PlanWeek], warnings: [PlanWarning]) {
        guard let race else { return ([], []) }
        let untilRace = PlanDay.days(from: start, to: race.day)
        let count = Int((Double(untilRace) / 7).rounded(.down)) + 1
        guard count >= distance.leastWeeks else { return ([], []) }

        let taper = distance.longTaper && count >= settings.longTaperFrom ? settings.longTaper : settings.shortTaper
        let lastFull = count - taper.count - 1
        let easier = Set((1...lastFull).filter { isEasier($0, lastFull: lastFull) })
        let full = (1...lastFull).filter { !easier.contains($0) }
        let now = self.now()
        let peak = self.peak(from: now, steps: full.count - 2)

        var runs = [max(input.longest.run, settings.shortest)]
        var weeks: [PlanWeek] = []
        for number in 1..<count {
            // The first two full weeks are the same, and the last is the biggest.
            let step = Double(max(0, full.filter { $0 <= number }.count - 2)) / Double(max(1, full.count - 2))
            var amounts = now.mixed(with: peak, step)
            var most = fits(now)
            if easier.contains(number) { amounts = amounts.scaled(by: settings.easier, longRun: settings.easierLongRun) }
            let limit = longRunLimit(after: runs)
            if number > lastFull {
                // The taper is a share of the biggest week as it was reached, which a slow start can leave short of the aim.
                let left = taper[number - lastFull - 1]
                var reached = peak
                reached.longRun = Double(runs[lastFull])
                amounts = reached.scaled(by: left, longRun: left)
                most *= left
            }
            let longRun = min(max(PlanRounding.five(amounts.longRun), settings.shortest), limit)
            amounts.longRun = Double(longRun)
            runs.append(longRun)
            let facts = WeekFacts(
                number: number, count: count, phase: phase(number, lastFull: lastFull), isEasier: easier.contains(number),
                monday: PlanDay.adding(7 * (number - 1), to: start), most: most
            )
            weeks.append(week(facts, amounts))
        }
        end(&weeks, with: race, monday: PlanDay.adding(7 * (count - 1), to: start), biggest: peak.total, longestRun: runs.max() ?? 0)
        return (weeks, warnings(weeks, steps: full.count - 2))
    }

    /// The weeks of a plan without a race. They grow to the biggest week and stay there, with an easier one every few weeks.
    /// Someone who gives no more than a usual week stays where they are, long sessions and all.
    func ongoing() -> (weeks: [PlanWeek], warnings: [PlanWarning]) {
        let rules = settings.ongoing
        let now = self.now()
        let wanted = Int(((fits(now) - now.total) / (rules.growth * now.total) - 1e-9).rounded(.up))
        // Someone who wants many times what they do now still gets there within the year, and is told that it is fast.
        let steps = min(max(wanted, rules.leastSteps), rules.weeks / 2)
        let peak = input.mostMinutes > input.usualTotal ? self.peak(from: now, steps: steps) : now

        var runs = [max(input.longest.run, settings.shortest)]
        var weeks: [PlanWeek] = []
        var full = 0
        for number in 1...rules.weeks {
            let isEasier = (number == 1 && input.afterBreak) || number % settings.easierEvery == 0
            if !isEasier { full += 1 }
            // The first two full weeks are the same, as in a plan for a race.
            var amounts = now.mixed(with: peak, min(1, Double(max(0, full - 2)) / Double(steps)))
            if isEasier { amounts = amounts.scaled(by: settings.easier, longRun: settings.easierLongRun) }
            if has(.run) {
                let longRun = min(max(PlanRounding.five(amounts.longRun), settings.shortest), longRunLimit(after: runs))
                amounts.longRun = Double(longRun)
                runs.append(longRun)
            }
            let facts = WeekFacts(
                number: number, count: rules.weeks, phase: number > rules.baseWeeks ? .build : .base, isEasier: isEasier,
                monday: PlanDay.adding(7 * (number - 1), to: start), most: fits(now)
            )
            weeks.append(week(facts, amounts))
        }
        return (weeks, warnings(weeks, steps: steps))
    }

    /// The longest run the last few weeks allow.
    private func longRunLimit(after runs: [Int]) -> Int {
        Int((Double(runs.suffix(settings.longRunWeeks).max() ?? 0) * settings.longRunStep + 1e-9).rounded(.down))
    }

    /// A week after a race: a share of where the plan starts, all of it easy.
    func easyWeek(_ monday: String, share: Double) -> PlanWeek {
        let now = self.now()
        var amounts = now.scaled(by: share, longRun: share)
        amounts.longRun = Double(max(PlanRounding.five(amounts.longRun), settings.shortest))
        return week(WeekFacts(number: 0, count: 0, phase: .recovery, isEasier: true, monday: monday, most: fits(now)), amounts)
    }

    private func isEasier(_ number: Int, lastFull: Int) -> Bool {
        (number == 1 && input.afterBreak)
            || (number > settings.easierEvery - 1 && number <= lastFull - 2 && (lastFull - 2 - number) % settings.easierEvery == 0)
    }

    private func phase(_ number: Int, lastFull: Int) -> PlanPhase {
        let specificFrom = lastFull - distance.specificWeeks
        if number > lastFull { return .taper }
        if number > specificFrom { return .specific }
        return number > Int((Double(specificFrom) / 2).rounded(.up)) ? .build : .base
    }

    // MARK: - How much

    private func has(_ sport: PlanSport) -> Bool {
        share[sport] > 0
    }

    /// The swims a week has room for: one on each day with a pool or a swim that is fixed.
    private var pools: Int {
        guard has(.swim) else { return 0 }
        let fixed = (input.fixed ?? []).filter { $0.kind == .swim }.map(\.day)
        return min((input.poolDays + fixed).weekdaysInOrder.count, distance.sessions.swim)
    }

    private func now() -> Amounts {
        let known = input.usualBySport
        let all = Double(max(input.usualTotal, 3 * settings.shortest))
        let pools = Double(pools)
        func long(_ sport: PlanSport, _ longShare: Double) -> Double {
            guard has(sport) else { return 0 }
            let room = known.map { Double($0[sport]) } ?? all * (longShare + settings.longShareStartExtra)
            return max(Double(settings.shortest), min(Double(input.longest[sport]), room))
        }
        let longRun = long(.run, distance.longShare.run)
        let longRide = long(.ride, distance.longShare.ride)
        let swim = known.map { min(Double($0.swim), pools * Double(settings.most.swim)) }
            ?? pools * min(Double(max(input.longest.swim, settings.shortest)), (all * share.swim) / max(pools, 1))
        let run = max(known.map { Double($0.run) } ?? all * share.run, longRun)
        let ride = has(.ride) ? max(known.map { Double($0.ride) } ?? all - swim - run, longRide) : 0
        return fitted(Amounts(swim: swim, ride: ride, run: run, longRide: longRide, longRun: longRun))
    }

    /// The biggest week. `steps` is how many weeks grow on the way to it.
    private func peak(from now: Amounts, steps: Int) -> Amounts {
        let all = fits(now)
        func isStill(_ sport: PlanSport) -> Bool { input.careful.contains(sport) || !has(sport) }
        let swim = isStill(.swim) ? now.swim : max(now.swim, min(all * share.swim, Double(pools * settings.most.swim)))
        let run = isStill(.run) ? now.run : max(now.run, min(all * share.run, now.run * (1 + settings.runGrowth * Double(steps))))
        let ride = isStill(.ride) ? now.ride : max(now.ride, all - run - swim)
        // A sport that is already past its share stays there, and the others then grow less, so that the week still fits.
        let grown = swim + ride + run - now.total
        let kept = grown > 0 ? max(0, 1 - max(0, swim + ride + run - all) / grown) : 1
        func fit(_ aim: Double, _ start: Double) -> Double { start + (aim - start) * kept }
        func long(_ sport: PlanSport, _ start: Double, longest: Int, longShare: Double) -> Double {
            isStill(sport) ? start : max(start, min(Double(longest), all * longShare))
        }
        return fitted(Amounts(
            swim: fit(swim, now.swim), ride: fit(ride, now.ride), run: fit(run, now.run),
            longRide: long(.ride, now.longRide, longest: distance.longest.ride, longShare: distance.longShare.ride),
            longRun: long(.run, now.longRun, longest: distance.longest.run, longShare: distance.longShare.run)
        ))
    }

    /// No more riding and running than the long one and the other sessions can hold.
    private func fitted(_ amounts: Amounts) -> Amounts {
        func room(_ long: Double, _ sport: PlanSport) -> Double {
            long + Double(distance.sessions[sport]) * min(Double(settings.most[sport]), long)
        }
        var amounts = amounts
        amounts.ride = min(amounts.ride, room(amounts.longRide, .ride))
        amounts.run = min(amounts.run, room(amounts.longRun, .run))
        return amounts
    }

    /// `minutes` in as few sessions as `most` allows. What is under the shortest session is dropped, not padded.
    private func split(_ minutes: Double, most: Int, into sessions: Int) -> [Int] {
        guard minutes >= Double(settings.shortest), sessions >= 1 else { return [] }
        let count = min(sessions, Int((minutes / Double(most)).rounded(.up)))
        return Array(repeating: min(most, max(settings.shortest, PlanRounding.five(minutes / Double(count)))), count: count)
    }

    // MARK: - One week

    private func week(_ week: WeekFacts, _ amounts: Amounts) -> PlanWeek {
        let longRun = Int(amounts.longRun)
        let longRide = has(.ride) ? max(PlanRounding.five(amounts.longRide), settings.shortest) : 0
        // The run off the bike is never longer than the long run.
        let brick = hasBrick(week, amounts) ? min(settings.brick, longRun) : 0

        // The sessions someone does anyway come out of the week first.
        var left = BySport(swim: amounts.swim, ride: amounts.ride - Double(longRide), run: amounts.run - amounts.longRun - Double(brick))
        let fixed = fixedSessions(week, longRun: longRun, left: &left)
        func room(_ sport: PlanSport) -> Int { distance.sessions[sport] - fixed.filter { $0.session.kind.sport == sport }.count }
        let pools = input.poolDays.weekdaysInOrder
        let swims = has(.swim) ? max(0, min(pools.count, room(.swim), Int((left.swim / Double(settings.shortest)).rounded(.down)))) : 0
        let most = BySport(swim: 0, ride: min(settings.most.ride, longRide), run: min(settings.most.run, max(longRun, settings.shortest)))
        var loose = BySport(
            swim: (0..<swims).map { _ in easy(.swim, PlanRounding.five(left.swim / Double(swims))) },
            ride: split(left.ride, most: most.ride, into: room(.ride)).map { easy(.ride, $0) },
            run: split(left.run, most: most.run, into: room(.run)).map { easy(.run, $0) }
        )
        func sum() -> Int { (loose.ride + loose.run + loose.swim + fixed.map(\.session)).reduce(longRide + longRun + brick) { $0 + $1.minutes } }
        // Each session is rounded by itself, and together they can come to more than the person has.
        trim(&loose, by: Double(sum()) - week.most)
        let all = sum()
        harden(&loose, week, hard: fixed.reduce(settings.hardShare[week.phase] * Double(all)) {
            $0 - ($1.session.effort == .hard ? Double($1.session.minutes) * settings.hardPart : 0)
        })

        var days = PlanDays(restDays: input.restDays, monday: week.monday, legDay: legDay)
        for day in input.liftDays.weekdaysInOrder.prefix(week.phase == .taper ? 1 : 7) {
            let isLight = week.phase == .taper || week.isEasier
            days.put(PlanSession(day: "", kind: .lift, effort: isLight ? .light : .full, minutes: settings.liftMinutes), on: day)
        }
        if has(.ride) { days.put(easy(.ride, longRide, isLong: true), on: input.longRideDay) }
        if has(.run) { days.put(easy(.run, longRun, isLong: true), on: input.longRunDay) }
        if brick > 0 { days.put(easy(.run, brick, isBrick: true), on: input.longRideDay) }
        for (day, session) in fixed { days.put(session, on: day) }
        for swim in loose.swim { days.place(swim, among: pools) }
        // Hard ones first, while there is the most room.
        let others = loose.ride + loose.run
        for session in others.filter({ $0.effort == .hard }) + others.filter({ $0.effort != .hard }) { days.place(session) }
        return PlanWeek(
            number: week.number, monday: week.monday, phase: week.phase, toward: race?.distance, isEasier: week.isEasier, minutes: all,
            sessions: days.sorted()
        )
    }

    /// The biggest week that fits: what was asked for, or what is done already where that is more.
    private func fits(_ now: Amounts) -> Double { max(Double(input.mostMinutes), now.total) }

    /// Takes five minutes at a time off the longest session, the last of them first, until `minutes` are gone or none can give.
    private func trim(_ loose: inout BySport<[PlanSession]>, by minutes: Double) {
        var over = minutes
        while over > 0 {
            var longest: (sport: PlanSport, index: Int)?
            for sport in [PlanSport.ride, .run, .swim] {
                for (index, session) in loose[sport].enumerated()
                where session.minutes >= longest.map({ loose[$0.sport][$0.index].minutes }) ?? 0 {
                    longest = (sport, index)
                }
            }
            guard let longest, loose[longest.sport][longest.index].minutes - 5 >= settings.shortest else { return }
            loose[longest.sport][longest.index].minutes -= 5
            over -= 5
        }
    }

    private func easy(_ sport: PlanSport, _ minutes: Int, isLong: Bool = false, isBrick: Bool = false) -> PlanSession {
        PlanSession(day: "", kind: PlanSessionKind(sport), effort: .easy, minutes: minutes, isLong: isLong, isBrick: isBrick)
    }

    private func hasBrick(_ week: WeekFacts, _ amounts: Amounts) -> Bool {
        let toRace = week.count - week.number
        let isClose = !input.racedBefore || toRace < settings.brickWeeksWhenRaced
        let isBuilding = (week.phase == .build || week.phase == .specific) && !week.isEasier
        return isBuilding && distance.bricks && toRace % 2 == 1 && isClose && !input.careful.contains(.run)
            && amounts.run - amounts.longRun >= 2 * min(Double(settings.brick), amounts.longRun)
    }

    private func fixedSessions(_ week: WeekFacts, longRun: Int, left: inout BySport<Double>) -> [(day: Int, session: PlanSession)] {
        var fixed: [(day: Int, session: PlanSession)] = []
        for asked in input.fixed ?? [] where has(asked.kind) {
            let most = asked.kind == .run ? Double(max(longRun, settings.shortest)) : .infinity
            let minutes = PlanRounding.downToFive(min(Double(asked.minutes), left[asked.kind], most))
            guard minutes >= settings.shortest else { continue }
            left[asked.kind] -= Double(minutes)
            var session = easy(asked.kind, minutes)
            if asked.effort == .hard, !week.isEasier, !input.careful.contains(asked.kind) { session.effort = .hard }
            session.isFixed = true
            fixed.append((asked.day, session))
        }
        return fixed
    }

    /// Makes sessions hard until `hard` minutes are used.
    private func harden(_ loose: inout BySport<[PlanSession]>, _ week: WeekFacts, hard: Double) {
        var hard = hard
        func harden(_ index: Int?, of sport: PlanSport, in loose: inout BySport<[PlanSession]>) {
            guard let index, !week.isEasier, !input.careful.contains(sport) else { return }
            let minutes = Double(loose[sport][index].minutes) * settings.hardPart
            guard minutes <= hard else { return }
            loose[sport][index].effort = .hard
            hard -= minutes
        }
        let first = distance.hardFirst
        let second: PlanSport = first == .ride || !has(.ride) ? .run : .ride
        harden(loose[first].indices.first, of: first, in: &loose)
        if input.goal == .time, week.phase != .base {
            harden(loose[second].firstIndex { $0.effort == .easy }, of: second, in: &loose)
        }
        // The pool comes last: a hard swim is the least risky, and takes only what the ride and the run have left.
        if distance.share.swim > 0 { harden(loose.swim.indices.first, of: .swim, in: &loose) }
    }

    // MARK: - The race, and what to say

    /// Adds race week. Before a midweek race its first days fall in the week before, and take their place there.
    private func end(_ weeks: inout [PlanWeek], with race: SeasonRace, monday: String, biggest: Double, longestRun: Int) {
        let last = (has(.ride) ? Self.raceWeek : Self.runningRaceWeek).compactMap { planned -> PlanSession? in
            if planned.sport == .swim, !has(.swim) || input.poolDays.isEmpty { return nil }
            let minutes = min(PlanRounding.five(biggest * planned.share), planned.sport == .run ? longestRun : .max)
            guard Double(minutes) >= Double(settings.shortest) / 2 else { return nil }
            var session = easy(planned.sport, minutes)
            session.day = PlanDay.adding(-planned.before, to: race.day)
            return session
        }
        guard let before = weeks.popLast() else { return }
        let firstDay = PlanDay.adding(-Self.raceWeek[0].before, to: race.day)
        weeks.append(before.with(before.sessions.filter { $0.day < firstDay } + last.filter { $0.day < monday }))
        let raceWeek = PlanWeek(
            number: before.number + 1, monday: monday, phase: .taper, toward: race.distance, isEasier: false, minutes: 0, sessions: [],
            races: [SeasonRace(day: race.day, distance: race.distance, priority: .main)]
        )
        weeks.append(raceWeek.with(last.filter { $0.day >= monday }))
    }

    /// What the answers leave short. `steps` is how many weeks grow.
    private func warnings(_ weeks: [PlanWeek], steps: Int) -> [PlanWarning] {
        func longest(_ kind: PlanSessionKind) -> Int {
            weeks.flatMap(\.sessions).filter { $0.kind == kind && $0.isLong }.map(\.minutes).max() ?? .min
        }
        let usual = Double(max(input.usualTotal, 3 * settings.shortest))
        let growth = (Double(input.mostMinutes) - usual) / Double(steps)
        let found: [(PlanWarning, Bool)] = [
            (.longRunStaysShort, has(.run) && longest(.run) < distance.enough.run),
            (.longRideStaysShort, has(.ride) && longest(.ride) < distance.enough.ride),
            (.hoursGrowFast, growth > settings.steep * usual),
            (.hoursLeftOver, input.mostMinutes - (weeks.map(\.minutes).max() ?? 0) > settings.leftOver),
            (.fewPoolDays, has(.swim) && pools < 2),
            (.legDayNearLongRun, has(.run) && !input.liftDays.isEmpty && legDay == nil),
            (.longDaysTogether, has(.ride) && has(.run) && input.longRideDay == input.longRunDay)
        ]
        return found.filter(\.1).map(\.0)
    }
}

private extension BySport<Double> {
    /// The same with some of the week moved to a weak sport, taken from the others in proportion.
    func shifted(to weak: PlanSport?, by shift: Double) -> Self {
        guard let weak, self[weak] != 0 else { return self }
        let others = 1 - self[weak]
        guard others > 0 else { return self }
        let moved = min(shift, others)
        return .each { $0 == weak ? self[$0] + moved : self[$0] - (moved * self[$0]) / others }
    }
}

/// Puts a week's sessions on days: the days someone chose first, then wherever it costs least.
private struct PlanDays {
    let restDays: [Int]
    let monday: String
    let legDay: Int?
    private var placed: [(weekday: Int, session: PlanSession)] = []

    init(restDays: [Int], monday: String, legDay: Int?) {
        self.restDays = restDays
        self.monday = monday
        self.legDay = legDay
    }

    mutating func put(_ session: PlanSession, on weekday: Int) {
        placed.append((weekday, session))
    }

    mutating func place(_ session: PlanSession, among days: [Int] = Array(1...7)) {
        let open = days.filter { !restDays.contains($0) }
        // The first of those that cost the same.
        let best = (open.isEmpty ? days : open).map { (day: $0, cost: cost(of: session, on: $0)) }.min { $0.cost < $1.cost }
        if let best { put(session, on: best.day) }
    }

    /// How badly a session fits a day. The weights only put the rules in order.
    private func cost(of session: PlanSession, on day: Int) -> Double {
        let today = sessions(on: day)
        let near = sessions(on: (day + 5) % 7 + 1) + sessions(on: day % 7 + 1)
        var cost = Double(today.reduce(0) { $0 + $1.minutes }) / 60
        if today.contains(where: { $0.kind == session.kind }) { cost += 8 }
        if near.contains(where: { $0.kind == session.kind }) { cost += 1 }
        if today.contains(where: \.isLong) { cost += 3 }
        if today.count >= 2 { cost += 2 }
        guard session.effort == .hard else { return cost }
        if today.contains(where: { $0.effort == .hard || $0.isLong }) { cost += 4 }
        if near.contains(where: { $0.effort == .hard || $0.isLong }) { cost += 2 }
        // Running costs more for a day or two after leg training.
        if session.kind == .run, let legDay, (day - legDay + 7) % 7 <= 1 { cost += 4 }
        return cost
    }

    private func sessions(on weekday: Int) -> [PlanSession] {
        placed.filter { $0.weekday == weekday }.map(\.session)
    }

    func sorted() -> [PlanSession] {
        placed.stablySorted(by: \.weekday).map { weekday, session in
            var session = session
            session.day = PlanDay.adding(weekday - 1, to: monday)
            return session
        }
    }
}
