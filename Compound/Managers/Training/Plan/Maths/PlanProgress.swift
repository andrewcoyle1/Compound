//
//  PlanProgress.swift
//  Compound
//
//  When a plan should be written again, from what was really done. It only ever proposes: the person accepts a new plan or
//  keeps theirs. A missed session is never made up, and a plan never grows because someone did extra. The Swift copy of
//  `maths/src/planProgress.ts`.
//

struct DoneSession: Codable, Hashable, Sendable {
    let day: String
    let kind: PlanSport
    let minutes: Int
}

/// How one week went.
struct PlanWeekState: Codable, Equatable, Sendable {
    let monday: String
    /// The day a proposal was turned down.
    var declinedOn: String?
    var sore: [SoreSpot]?
    var illness: PlanIllness?
    var daysOff: Int?

    var health: PlanHealth { PlanHealth(sore: sore, illness: illness, daysOff: daysOff) }
}

/// A new plan to propose. Why it is written again is `behind` or `break`.
struct PlanProposal: Equatable, Sendable {
    let reason: PlanEndReason
    let answers: TrainingSeasonInput
}

/// Every number here is Compound's own choice. None has a study behind it.
enum PlanProgressRules {
    /// A week with less than this share of its minutes done is behind.
    static let behind = 0.7
    /// How many weeks in a row it takes.
    static let weeks = 2
    /// Days with no session before the plan is written again. A week is eased up to the day before.
    static let breakDays = 28
    /// Days before another proposal once one was turned down.
    static let quietDays = 14
    /// A new plan looks this far back for the longest session of each sport: the long run's own four weeks.
    static let longestDays = 28
    /// A new plan starts from at least this share of the weeks before training fell away: what an eased week keeps after 14 to
    /// 27 days off.
    static let afterBreak = 0.5
}

/// What is known of a plan today.
struct PlanProgress {
    private typealias Rules = PlanProgressRules

    private let answers: TrainingSeasonInput
    private let weeks: [PlanWeek]
    private let done: [DoneSession]
    private let states: [PlanWeekState]
    private let today: String
    private let settings: PlanSettings

    /// `weeks` are the plan's own, as `TrainingSeason` writes them from `answers`. `done` may reach back before the plan started.
    init(
        answers: TrainingSeasonInput,
        weeks: [PlanWeek],
        done: [DoneSession],
        states: [PlanWeekState],
        today: String,
        settings: PlanSettings = PlanSettings()
    ) {
        self.answers = answers
        self.weeks = weeks
        self.done = done.filter { $0.day <= today }
        self.states = states
        self.today = today
        self.settings = settings
    }

    /// The new plan to propose today, or nil when the plan should go on.
    var proposal: PlanProposal? {
        // The next week that isn't for getting over a race. With none left, the season is over.
        guard let from = weeks.first(where: { $0.monday >= today && $0.phase != .recovery })?.monday else { return nil }
        let isQuiet = states.contains { state in
            state.declinedOn.map { PlanDay.days(from: $0, to: today) < Rules.quietDays } ?? false
        }
        guard !isQuiet else { return nil }
        let season = self.season(from: from)
        return afterStopping(season) ?? afterSoreness(season) ?? afterFallingBehind(season)
    }

    /// The answers for what is left of the season. A later race keeps what an earlier one gave its plan.
    private func season(from: String) -> TrainingSeasonInput {
        var season = answers
        season.from = from
        season.races = answers.races.filter { $0.day >= from }
        if !answers.races.isEmpty { season.crossTrain = answers.keepsCrossTraining(settings) }
        season.racedBefore = answers.racedBefore || answers.mainRaces.contains { $0.day < from && settings[$0.distance].bricks }
        return season
    }

    private var finished: [PlanWeek] {
        weeks.filter { $0.sunday < today }
    }

    /// The last two finished weeks, or none when there aren't two.
    private var recent: [PlanWeek] {
        let recent = self.finished.suffix(Rules.weeks)
        return recent.count == Rules.weeks ? Array(recent) : []
    }

    private func sessions(in week: PlanWeek) -> [DoneSession] {
        done.filter { PlanDay.monday(of: $0.day) == week.monday }
    }

    private func health(in week: PlanWeek) -> PlanHealth {
        states.first { $0.monday == week.monday }?.health ?? PlanHealth()
    }

    // MARK: - The three reasons

    /// Four weeks with nothing done, or two weeks ill.
    private func afterStopping(_ season: TrainingSeasonInput) -> PlanProposal? {
        guard let first = weeks.first else { return nil }
        let lastDay = max(PlanDay.adding(-1, to: first.monday), done.map(\.day).max() ?? "")
        let isIdle = PlanDay.days(from: lastDay, to: today) >= Rules.breakDays
        let wasIll = !recent.isEmpty && recent.allSatisfy { health(in: $0).illness != nil && sessions(in: $0).isEmpty }
        guard isIdle || wasIll else { return nil }
        var season = starting(season, after: isIdle ? [] : recent)
        season.afterBreak = true
        return PlanProposal(reason: .break, answers: season)
    }

    /// A sore spot that stopped a sport for two weeks.
    private func afterSoreness(_ season: TrainingSeasonInput) -> PlanProposal? {
        guard !recent.isEmpty else { return nil }
        let stopped = PlanSport.allCases.filter { sport in
            !answers.careful.contains(sport)
                && weeks.contains { $0.sessions.contains { $0.kind.sport == sport } }
                && recent.allSatisfy { health(in: $0).stoppedSports.contains(sport) }
        }
        guard !stopped.isEmpty else { return nil }
        let lately = done.filter { PlanDay.days(from: $0.day, to: today) < Rules.longestDays }.longest
        var season = season
        season.careful = answers.careful + stopped
        season.longest = .each { stopped.contains($0) ? min(answers.longest[$0], lately[$0]) : answers.longest[$0] }
        return PlanProposal(reason: .break, answers: season)
    }

    private func afterFallingBehind(_ season: TrainingSeasonInput) -> PlanProposal? {
        let counted = lastCounted
        guard counted.count == Rules.weeks else { return nil }
        let isBehind = counted.allSatisfy { week in
            let health = self.health(in: week)
            guard health.illness == nil, (health.sore ?? []).isEmpty else { return false }
            // What counts as planned is the week as it was shown, which days off had already made smaller.
            let planned = week.adjusted(for: health).week.minutes
            return Double(sessions(in: week).bySport.total) < Double(planned) * Rules.behind
        }
        guard isBehind else { return nil }
        var season = starting(season, after: counted)
        season.afterBreak = counted.allSatisfy { sessions(in: $0).isEmpty }
        return PlanProposal(reason: .behind, answers: season)
    }

    /// The last finished weeks of this build that say how training goes: not an easier week, nor one with a race.
    private var lastCounted: [PlanWeek] {
        let finished = self.finished
        let lastBreak = finished.lastIndex { $0.phase == .recovery || $0.races.contains { $0.priority == .main } }
        return finished.dropFirst((lastBreak ?? -1) + 1).filter { !$0.isEasier && $0.races.isEmpty }.suffix(Rules.weeks)
    }

    // MARK: - Where the new plan starts

    /// From the average of the `low` weeks, and no less than half of the two trained weeks before them, because two weeks off
    /// would otherwise start someone fit from nothing. It is never more than the old plan started from.
    private func starting(_ season: TrainingSeasonInput, after low: [PlanWeek]) -> TrainingSeasonInput {
        let start = low.first?.monday ?? today
        let trained = Set(done.filter { $0.day < start }.map { PlanDay.monday(of: $0.day) }).sorted().suffix(Rules.weeks)
        let asked = answers.usualBySport ?? BySport(swim: 0, ride: answers.usualMinutes, run: 0)
        let before = trained.isEmpty ? BySport.each { Double(asked[$0]) } : average(Array(trained))
        let half = BySport.each { before[$0] * Rules.afterBreak }
        let lately = low.isEmpty ? half : average(low.map(\.monday))
        let usual = lately.total >= half.total ? lately : half

        let most = Double(asked.total)
        let share = usual.total > most ? most / usual.total : 1
        var season = season
        if answers.usualBySport != nil {
            let bySport = BySport.each { PlanRounding.downToFive(usual[$0] * share) }
            season.usualBySport = bySport
            season.usualMinutes = bySport.total
        } else {
            season.usualMinutes = PlanRounding.downToFive(usual.total * share)
        }
        season.longest = longest
        return season
    }

    private func average(_ mondays: [String]) -> BySport<Double> {
        let all = done.filter { mondays.contains(PlanDay.monday(of: $0.day)) }.bySport
        return .each { Double(all[$0]) / Double(mondays.count) }
    }

    /// The longest of each in the last four weeks. With nothing in them, half of the longest before that, or of the answers
    /// when nothing was ever done.
    private var longest: BySport<Int> {
        func fourWeeks(to day: String) -> [DoneSession] {
            done.filter { $0.day <= day && PlanDay.days(from: $0.day, to: day) < Rules.longestDays }
        }
        let lastFour = fourWeeks(to: today)
        guard lastFour.isEmpty else { return lastFour.longest }
        let longest = done.map(\.day).max().map { fourWeeks(to: $0).longest } ?? answers.longest
        return .each { PlanRounding.downToFive(Double(longest[$0]) * Rules.afterBreak) }
    }
}

private extension [DoneSession] {
    var bySport: BySport<Int> {
        .each { sport in reduce(0) { $0 + ($1.kind == sport ? $1.minutes : 0) } }
    }

    var longest: BySport<Int> {
        .each { sport in filter { $0.kind == sport }.map(\.minutes).max() ?? 0 }
    }
}
