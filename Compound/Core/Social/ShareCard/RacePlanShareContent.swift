//
//  RacePlanShareContent.swift
//  Compound
//
//  What a card of one week of the training plan says. Only what was done: never a session that was missed, a sore spot, an
//  illness, a target time or the person's name.
//

import Foundation

/// The three cards of a week, in the order they are offered.
enum RacePlanShareCard: String, CaseIterable, Identifiable {
    /// Every session a plate on a bar.
    case bar
    /// The plan's weeks, and the race at the end of them.
    case road
    /// The hours of each sport.
    case sports

    var id: String { rawValue }

    /// For VoiceOver, before what the card says.
    var title: String {
        switch self {
        case .bar: String(localized: "Your sessions on a bar")
        case .road: String(localized: "Your weeks so far")
        case .sports: String(localized: "Your hours by sport")
        }
    }
}

struct RacePlanShareContent: Equatable {

    /// Something done: a swim, a ride, a run, or a lift when it has no sport.
    struct Session: Equatable {
        let day: String
        let sport: PlanSport?
        let minutes: Int
    }

    struct SportTotal: Equatable, Identifiable {
        let sport: PlanSport
        let minutes: Int
        var id: PlanSport { sport }
    }

    /// Where the plan stands once this week is over.
    enum Countdown: Equatable {
        case weeks(Int, RaceDistance)
        case raceWeek(RaceDistance)
        /// A plan without a race, or a week after the last one.
        case noRace
    }

    struct Headline: Equatable {
        /// Nil in race week, which is said in words.
        let figure: String?
        let words: String
        let detail: String?
    }

    /// Its place among all the weeks trained, from 1, as the plan's own screens count it.
    let number: Int
    let weekCount: Int
    /// By day, lifts first.
    let sessions: [Session]
    let countdown: Countdown
    /// Every week of the plan: what was done up to this one, and what is planned after it.
    let road: [Int]
    /// The race's place on the road.
    let racePlace: Int?
    let wording: PlanWording

    // MARK: - What it says

    /// Swimming, riding and running, as the plan counts its weeks. Lifts are left out.
    var minutes: Int { sports.reduce(0) { $0 + $1.minutes } }

    var sports: [SportTotal] {
        PlanSport.allCases.compactMap { sport in
            let minutes = sessions.filter { $0.sport == sport }.reduce(0) { $0 + $1.minutes }
            return minutes > 0 ? SportTotal(sport: sport, minutes: minutes) : nil
        }
    }

    /// The cards this week can fill. Lifts alone make no hours by sport.
    var cards: [RacePlanShareCard] {
        guard !sessions.isEmpty else { return [] }
        return RacePlanShareCard.allCases.filter { $0 != .sports || minutes > 0 }
    }

    var weekWords: String { String(localized: "Week \(number)") }
    var placeWords: String { String(localized: "Week \(number) of \(weekCount)") }
    var sessionsWord: String { sessions.count == 1 ? String(localized: "session") : String(localized: "sessions") }

    /// "8:05 hours". Nil for a week of lifts alone.
    var hoursWords: String? {
        minutes > 0 ? String(localized: "\(wording.hours(minutes)) hours") : nil
    }

    /// "Week 12, 8:05 hours"
    var weekAndHours: String { [weekWords, hoursWords].compactMap(\.self).joined(separator: ", ") }

    /// "15 weeks to the 70.3". Nil without a race.
    var countdownWords: String? {
        switch countdown {
        case .weeks(let weeks, let distance): "\(written(weeks)) \(distance.toGo(weeks: weeks))"
        case .raceWeek(let distance): "\(String(localized: "Race week")), \(distance.shortTitle)"
        case .noRace: nil
        }
    }

    var headline: Headline {
        switch countdown {
        case .weeks(let weeks, let distance):
            // "weeks to the 70.3", whose first word stands beside the figure, in English as in Spanish.
            let words = distance.toGo(weeks: weeks).split(separator: " ", maxSplits: 1).map(String.init)
            return Headline(figure: written(weeks), words: words.first ?? "", detail: words.count > 1 ? words[1] : nil)
        case .raceWeek(let distance):
            return Headline(figure: nil, words: String(localized: "Race week"), detail: distance.shortTitle)
        case .noRace:
            return Headline(figure: written(number), words: String(localized: "of \(weekCount) weeks"), detail: nil)
        }
    }

    /// What a card says, for VoiceOver.
    func spoken(_ card: RacePlanShareCard) -> String {
        var words = [card.title, placeWords]
        switch card {
        case .bar: words.append("\(written(sessions.count)) \(sessionsWord)")
        case .road: if minutes > 0 { words.append(wording.spoken(minutes)) }
        case .sports: words += sports.map { "\($0.sport.title) \(wording.spoken($0.minutes))" }
        }
        if let countdownWords { words.append(countdownWords) }
        return words.joined(separator: ", ")
    }

    private func written(_ value: Int) -> String { value.formatted(.number.locale(wording.locale)) }
}

extension RacePlanShareContent {

    /// Nil when the week isn't in the plan.
    /// - Parameter workouts: the person's own workouts, of any week.
    init?(weekId: String, of plan: RacePlan, cardio: [CardioSession], workouts: [WorkoutSessionModel], wording: PlanWording) {
        guard let place = plan.weeks.firstIndex(where: { $0.id == weekId }) else { return nil }
        let week = plan.weeks[place].week
        let days = week.monday...week.sunday
        let lifts = workouts.filter(\.isFinishedWorkout).compactMap { workout -> Session? in
            let day = workout.dateCreated.dayKey
            guard days.contains(day), let ended = workout.endedAt else { return nil }
            return Session(day: day, sport: nil, minutes: max(1, Int((ended.timeIntervalSince(workout.dateCreated) / 60).rounded())))
        }
        let done = cardio.compactMap { session in
            session.kind.known.map { Session(day: session.day, sport: $0, minutes: session.minutes) }
        }
        let road = plan.weeks.enumerated().map { index, other in
            guard index <= place else { return other.week.minutes }
            return done.filter { (other.week.monday...other.week.sunday).contains($0.day) }.reduce(0) { $0 + $1.minutes }
        }
        let race = plan.nextRace(from: week.monday)
        self.init(
            number: place + 1,
            weekCount: plan.weeks.count,
            sessions: (lifts + done.filter { days.contains($0.day) }).stablySorted(by: \.day),
            countdown: Self.countdown(to: race, after: week),
            road: road,
            racePlace: race.flatMap { race in plan.weeks.firstIndex { ($0.week.monday...$0.week.sunday).contains(race.day) } },
            wording: wording
        )
    }

    /// Counted from the week's last day, so that week 12 of 27 has 15 to go. The plan's own page counts the week someone is
    /// in as one still to go.
    private static func countdown(to race: SeasonRace?, after week: PlanWeek) -> Countdown {
        guard let race else { return .noRace }
        let days = PlanDay.days(from: week.sunday, to: race.day)
        return days <= 0 ? .raceWeek(race.distance) : .weeks((days + 6) / 7, race.distance)
    }
}

extension RacePlanShareContent {
    /// Someone made up, in the twelfth of 27 weeks.
    static var mock: Self { mock(.weeks(15, .half)) }

    static func mock(_ countdown: Countdown, number: Int = 12, count: Int = 27, sessions: [Session]? = nil) -> Self {
        let sessions = sessions ?? [
            Session(day: "2027-03-22", sport: nil, minutes: 50), Session(day: "2027-03-23", sport: .swim, minutes: 60),
            Session(day: "2027-03-24", sport: .ride, minutes: 60), Session(day: "2027-03-25", sport: nil, minutes: 50),
            Session(day: "2027-03-25", sport: .swim, minutes: 60), Session(day: "2027-03-26", sport: .run, minutes: 30),
            Session(day: "2027-03-27", sport: .ride, minutes: 160), Session(day: "2027-03-27", sport: .run, minutes: 20),
            Session(day: "2027-03-28", sport: .run, minutes: 95)
        ]
        let this = sessions.reduce(0) { $0 + ($1.sport == nil ? 0 : $1.minutes) }
        let road = (1...count).map { week in
            if week == number { return this }
            if countdown != .noRace, week > count - 3 { return 360 - 110 * (week - count + 2) }
            return week.isMultiple(of: 4) ? 300 : 380 + week * 8
        }
        return Self(
            number: number, weekCount: count, sessions: sessions, countdown: countdown, road: road,
            racePlace: countdown == .noRace ? nil : count - 1, wording: PlanWording()
        )
    }
}
