//
//  ProgressLibrary.swift
//  Compound
//
//  What Everything You Track shows for the time picked: what is worth a look, and every figure in the group
//  it belongs to, the biggest change first. Pure: what it is worked out from is passed in.
//
//  Two of its choices are kept in one place each, to be easy to change: which figures that moved are put first
//  (`ProgressLibrary.moved`), and what makes one change bigger than another (`ProgressRow.size`).
//

import Foundation

/// One figure, and what it did.
struct ProgressRow: Identifiable, Equatable {
    enum Subject: Hashable {
        case metric(ProgressMetric)
        case habit(Habit)
    }

    enum Change: Equatable {
        /// Bigger than its give or take, for a figure that has one.
        case real(Double)
        /// Inside it.
        case level
        /// Nothing says how much it wobbles by itself, so it is shown and not judged.
        case plain(Double)
        /// Too small to write.
        case same
        /// This many more readings before there is a change, or nil where the days before were too few.
        case none(more: Int?)
        /// A lift whose sets are too long to estimate a one-rep max from.
        case lacksMax
    }

    let subject: Subject
    let name: String
    /// Nil for a habit, which counts times or days a week.
    let unit: ProgressUnit?
    var points: [TrendPoint]
    /// Where it stands now, or its mean. Nil for a lift that never had a set short enough for one.
    let figure: Double?
    let change: Change
    /// What the change is ranked by.
    let size: Double
    var isOnTab = false
    /// When it was last logged, for one with nothing in the range.
    var lastLogged: Date?

    var id: Subject { subject }

    /// A change as a share of the figure it started from, so that kilos, centimeters and steps can stand in one
    /// list. Compound's own choice (`MethodInfo.worthALook`).
    static func size(_ change: Change, from start: Double) -> Double {
        switch change {
        case .real(let amount), .plain(let amount): return start > 0 ? abs(amount) / start : 1
        case .level, .same, .none, .lacksMax: return 0
        }
    }

    private var place: Int {
        switch change {
        case .real, .plain: return 0
        case .level, .same: return 1
        case .none, .lacksMax: return 2
        }
    }

    /// Whether it has a change to show.
    var hasMoved: Bool { place == 0 }

    static func isBefore(_ first: ProgressRow, _ second: ProgressRow) -> Bool {
        if first.place != second.place { return first.place < second.place }
        if first.size != second.size { return first.size > second.size }
        return first.name.localizedStandardCompare(second.name) == .orderedAscending
    }

    /// Nil with nothing ever logged.
    init?(_ series: ProgressSeries, figures: ProgressFigures, isOnTab: Bool) {
        guard series.figure != nil || series.latest != nil else { return nil }
        subject = .metric(series.metric)
        name = series.name
        unit = series.unit
        points = series.points
        figure = series.figure
        self.isOnTab = isOnTab
        if series.points.isEmpty, !series.lacksMax { lastLogged = series.latest }
        switch series.verdict {
        case .needs(let count): change = series.lacksMax ? .lacksMax : .none(more: count)
        case .level: change = .level
        case .moved: change = series.change.map(Change.real) ?? .none(more: nil)
        case .unjudged:
            change = series.change.map { figures.isNothing($0, series.unit) ? .same : .plain($0) } ?? .none(more: nil)
        }
        size = Self.size(change, from: series.start ?? 0)
    }

    /// The least a week's count can differ by and still be written.
    private static let leastCount = 0.05

    /// How often a habit was kept in a week, over the whole weeks of the range, and against those of the range
    /// before it. Weeks before it was first kept, and weeks away, say nothing. Nil when it was never kept.
    init?(_ habit: Habit, log: HabitLog, range: ProgressRange, now: Date, calendar: Calendar) {
        let length = range.days / 7
        guard let first = log.first(habit), let lastWeek = calendar.date(byAdding: .weekOfYear, value: -1, to: now) else { return nil }
        let weeks = log.weeks(habit, endingWith: lastWeek, count: 2 * length)
        // The week it began in is whole only when it began on the week's first day.
        func counts(_ week: HabitWeek) -> Bool { week.id >= first && !week.isAway }
        let within = weeks.suffix(length).filter(counts)
        let before = weeks.prefix(length).filter(counts)
        guard !within.isEmpty, (within + before).contains(where: { !$0.isEmpty }) else { return nil }
        func mean(_ weeks: [HabitWeek]) -> Double { Double(weeks.map(\.count).reduce(0, +)) / Double(weeks.count) }

        subject = .habit(habit)
        name = habit == .loggedFood ? String(localized: "Food Logged") : habit.name
        unit = nil
        points = within.map { TrendPoint(date: $0.id, value: Double($0.count)) }
        figure = mean(within)
        let least = ProgressReader.comparableShare * Double(length)
        if Double(before.count) >= least, Double(within.count) >= least {
            let amount = mean(within) - mean(before)
            change = abs(amount) < Self.leastCount ? .same : .plain(amount)
            size = Self.size(change, from: mean(before))
        } else {
            change = .none(more: nil)
            size = 0
        }
    }
}

/// One day's protein against its target.
struct ProteinDay: Identifiable, Equatable {
    let day: Date
    /// Nil for a day not logged in full.
    let grams: Double?
    /// Nil for a day without a target.
    let target: Double?
    var id: Date { day }

    /// By the weekly review's rule.
    var isReached: Bool {
        guard let grams, let target else { return false }
        return grams >= target * WeekStory.Day.proteinShare
    }
}

/// Something that happened, and is worth opening.
enum ProgressFinding: Identifiable, Equatable {
    /// A figure that moved by clearly more than its own give or take: 95%, as it is picked out of many.
    case moved(ProgressSeries)
    case best(ProgressSeries, ProgressSeries.Record)
    /// Trained in the last seven days, and under ten sets.
    case shortMuscles([Muscles])
    case protein(ProteinWeek)

    struct ProteinWeek: Equatable {
        let days: [ProteinDay]
        var logged: Int { days.count { $0.grams != nil && $0.target != nil } }
        var reached: Int { days.count(where: \.isReached) }
        var target: Double { days.last { $0.target != nil }?.target ?? 0 }
    }

    static let most = 3
    /// A best is news for this many days.
    static let newsDays = 28
    /// On how many days a lift has to have been trained before a best of it says something.
    static let leastEarlierDays = 3
    /// On how many of the last seven days protein has to be known, and reached, to be left alone.
    static let leastProteinDays = 4
    static let enoughProteinShare = 5.0 / 7

    var id: String {
        switch self {
        case .moved(let series): return "moved-\(series.id)"
        case .best(let series, _): return "best-\(series.id)"
        case .shortMuscles: return "muscles"
        case .protein: return "protein"
        }
    }
}

struct ProgressLibrary {
    enum Group: String, CaseIterable, Identifiable {
        case body, training, food, habits
        var id: String { rawValue }
    }

    struct Section: Identifiable, Equatable {
        let group: Group
        /// Those with something in the range, the biggest change first.
        var rows: [ProgressRow] = []
        /// Those with nothing in it, the latest logged first.
        var stale: [ProgressRow] = []
        var id: Group { group }
        var isEmpty: Bool { rows.isEmpty && stale.isEmpty }
    }

    /// What was looked through for something worth a look.
    enum Looked: CaseIterable {
        case lifts, tape, steps, muscles, protein, expenditure
    }

    /// What the findings are worked out from, beside the logs.
    struct Inputs {
        var figures = ProgressFigures()
        /// Those on the Progress tab.
        var onTab: Set<ProgressMetric> = []
        var isWeightHidden = false
        var habits: HabitLog?
        var hiddenHabits: Set<Habit> = []
        /// Every muscle's sets in the last seven days.
        var muscles: [MuscleLoad] = []
        var proteinTarget: (Date) -> Double? = { _ in nil }
    }

    let sections: [Section]
    let findings: [ProgressFinding]
    let looked: [Looked]

    /// Whether any figure has a change to show, or has one and it came to nothing.
    var hasChanges: Bool {
        sections.contains { $0.rows.contains { switch $0.change {
            case .none, .lacksMax: return false
            default: return true
            } } }
    }

    func section(_ group: Group) -> Section { sections.first { $0.group == group } ?? Section(group: group) }

    init(reader: ProgressReader, tab: ProgressTab, inputs: Inputs) {
        func rows(_ series: [ProgressSeries]) -> [ProgressRow] {
            series.compactMap { ProgressRow($0, figures: inputs.figures, isOnTab: inputs.onTab.contains($0.metric)) }
        }
        func other(_ metric: ProgressMetric) -> [ProgressSeries] { tab.others.filter { $0.metric == metric } }

        let habits = Habit.allCases
            .filter { !inputs.hiddenHabits.contains($0) }
            .compactMap { habit in
                inputs.habits.flatMap { ProgressRow(habit, log: $0, range: reader.range, now: reader.now, calendar: reader.calendar) }
            }
        let body = Self.section(.body, rows([tab.weight] + other(.bodyFat) + BodyMeasurementKind.allCases.map { reader.tape($0) }))
        sections = [
            inputs.isWeightHidden ? Self.weightFirst(body) : body,
            Self.section(.training, rows(tab.everyLift)),
            Self.section(.food, rows(other(.protein) + other(.eaten) + other(.expenditure))),
            Self.section(.habits, habits + rows(other(.steps)))
        ]
        (findings, looked) = Self.look(reader: reader, tab: tab, inputs: inputs)
    }

    private static func section(_ group: Group, _ rows: [ProgressRow]) -> Section {
        Section(
            group: group,
            rows: rows.filter { $0.lastLogged == nil }.sorted(by: ProgressRow.isBefore),
            stale: rows.filter { $0.lastLogged != nil }.sorted { ($0.lastLogged ?? .distantPast) > ($1.lastLogged ?? .distantPast) }
        )
    }

    /// Its place among the others would say how much a hidden weight changed.
    private static func weightFirst(_ section: Section) -> Section {
        var section = section
        let weight = section.rows.filter { $0.subject == .metric(.weight) }
        section.rows = weight + section.rows.filter { $0.subject != .metric(.weight) }
        return section
    }

    // MARK: - Worth a look

    private static func look(reader: ProgressReader, tab: ProgressTab, inputs: Inputs) -> ([ProgressFinding], [Looked]) {
        let (changes, changesLooked) = changes(reader: reader, tab: tab, inputs: inputs)
        let (week, weekLooked) = lastWeek(reader: reader, inputs: inputs)
        return (Array((changes + week).prefix(ProgressFinding.most)), changesLooked + weekLooked)
    }

    /// What moved over the range, and a new best.
    private static func changes(reader: ProgressReader, tab: ProgressTab, inputs: Inputs) -> ([ProgressFinding], [Looked]) {
        var findings: [ProgressFinding] = []
        var looked: [Looked] = []

        if let burned = tab.others.first(where: { $0.metric == .expenditure }), burned.isJudged {
            looked.append(.expenditure)
            if burned.isClear { findings.append(.moved(burned)) }
        }

        var news: ProgressMetric?
        if tab.lifts.contains(where: { $0.points.count > 1 }) {
            looked.append(.lifts)
            if let best = best(among: tab.lifts, reader: reader, figures: inputs.figures) {
                findings.append(best)
                if case .best(let series, _) = best { news = series.metric }
            }
        }

        let steps = tab.others.filter { $0.metric == .steps }
        if tab.tapes.contains(where: \.isJudged) { looked.append(.tape) }
        if steps.contains(where: \.isJudged) { looked.append(.steps) }
        if let moved = moved(among: (tab.lifts + tab.tapes + steps).filter { $0.metric != news }) { findings.append(.moved(moved)) }
        return (findings, looked)
    }

    /// What the last seven days were short of.
    private static func lastWeek(reader: ProgressReader, inputs: Inputs) -> ([ProgressFinding], [Looked]) {
        var findings: [ProgressFinding] = []
        var looked: [Looked] = []

        // The same muscles as the Muscles screen counts, once there was a whole week to train them in.
        let trained = inputs.muscles.filter { $0.sets > 0 }
        if !trained.isEmpty, reader.hasTrainedForAWeek {
            looked.append(.muscles)
            let short = trained.filter(\.isUnderBand).map(\.muscle)
            if !short.isEmpty { findings.append(.shortMuscles(short)) }
        }

        let protein = ProgressFinding.ProteinWeek(days: reader.proteinWeek.map { day, grams in
            .init(day: day, grams: grams, target: inputs.proteinTarget(day).flatMap { $0 > 0 ? $0 : nil })
        })
        if protein.logged >= ProgressFinding.leastProteinDays {
            looked.append(.protein)
            if Double(protein.reached) < ProgressFinding.enoughProteinShare * Double(protein.logged) { findings.append(.protein(protein)) }
        }
        return (findings, looked)
    }

    /// The one that moved most, as a share, of those that clearly did: one place for all of them, so that what
    /// can be done something about isn't crowded out. Weight is left out because the Progress tab already leads
    /// with it. Compound's own choice.
    private static func moved(among all: [ProgressSeries]) -> ProgressSeries? {
        func size(_ series: ProgressSeries) -> Double { ProgressRow.size(.real(series.change ?? 0), from: series.start ?? 0) }
        return all.filter(\.isClear).max { size($0) < size($1) }
    }

    /// The new best of the lift trained most.
    private static func best(among lifts: [ProgressSeries], reader: ProgressReader, figures: ProgressFigures) -> ProgressFinding? {
        let since = reader.calendar.date(byAdding: .day, value: -ProgressFinding.newsDays, to: reader.today) ?? reader.today
        for series in lifts {
            guard let record = series.record, record.best.date >= since, record.earlierDays >= ProgressFinding.leastEarlierDays,
                  !figures.isNothing(record.best.value - record.before.value, series.unit) else { continue }
            return .best(series, record)
        }
        return nil
    }
}

private extension ProgressSeries {
    var isJudged: Bool { verdict == .moved || verdict == .level }
}

private extension ProgressReader {
    /// A first workout a week ago or longer.
    var hasTrainedForAWeek: Bool {
        guard let weekAgo = calendar.date(byAdding: .day, value: -6, to: today) else { return false }
        return sessions.contains { $0.isFinishedWorkout && $0.dateCreated < weekAgo }
    }
}
