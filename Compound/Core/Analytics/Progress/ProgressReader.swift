//
//  ProgressReader.swift
//  Compound
//
//  Turns the logs into the series Progress draws, in the units they are stored in. Pure: the day and
//  the calendar are passed in.
//
//  - A day with nothing logged is left out, never counted as zero.
//  - Today is left out of the daily means until it is over.
//  - A change is judged wherever a published error or the log itself says how far the figure wobbles
//    (`RealChange`), and the change shown is the one that was judged.
//

import Foundation

struct ProgressSeries: Identifiable, Equatable {
    /// What a figure may be off by either way, on one day.
    struct BandPoint: Identifiable, Equatable {
        let date: Date
        let low: Double
        let high: Double
        var id: Date { date }
    }

    let metric: ProgressMetric
    var name: String
    var unit: ProgressUnit
    /// The line, oldest first.
    var points: [TrendPoint] = []
    /// What was logged, where the line is worked out from it.
    var readings: [TrendPoint] = []
    var band: [BandPoint] = []
    /// Where it stands now, or the mean over the range's days.
    var figure: Double?
    var change: Double?
    /// Where the change is counted from.
    var start: Double?
    /// Moved by enough to be picked out of many.
    var isClear = false
    var verdict: ProgressVerdict = .needs(2)
    /// How many days the mean was taken over.
    var days: Int?
    /// How many weeks' means it is the mean of, for steps that could be judged.
    var weeks: Int?
    /// How many days each point stands for: a day, or a week's mean when there are too many days to draw.
    var pointDays = 1
    /// The longest time with nothing logged, when it is long enough to say so.
    var gap: ClosedRange<Date>?
    /// When it was last logged, in the range or before it. Nil for a mean over days.
    var latest: Date?
    /// A lift whose latest workout in the range had only sets too long to estimate a one-rep max from.
    var lacksMax = false
    /// A lift's best of all time, once it has beaten an earlier one.
    var record: Record?

    struct Record: Equatable {
        let best: TrendPoint
        /// The best until then.
        let before: TrendPoint
        /// How many days it had been trained on until then.
        let earlierDays: Int
    }

    var id: String { metric.id }
    var isEmpty: Bool { figure == nil }
}

struct ProgressReader {
    let now: Date
    let calendar: Calendar
    let range: ProgressRange
    var measurements: [BodyMeasurementEntry] = []
    var sessions: [WorkoutSessionModel] = []
    var meals: [MealLogModel] = []
    var steps: [StepsModel] = []
    var expenditure: [ExpenditureEstimate] = []
    /// Which days say what was eaten. Without it, any with calories do.
    var food: FoodDays?

    /// This long with nothing logged is drawn as time away.
    static let gapDays = 21
    /// A daily mean is compared with the one before it only when each covers this share of its days.
    static let comparableShare = 0.25

    var today: Date { calendar.startOfDay(for: now) }

    var start: Date { day(-range.days) }

    private func day(_ offset: Int, from date: Date? = nil) -> Date {
        calendar.date(byAdding: .day, value: offset, to: date ?? today) ?? today
    }

    func series(_ metric: ProgressMetric) -> ProgressSeries {
        switch metric {
        case .weight: return weight
        case .lift(let templateId): return lift(templateId)
        case .tape(let kind): return tape(kind)
        case .bodyFat: return bodyFat
        case .expenditure: return spent
        case .eaten: return eaten
        case .protein: return protein
        case .steps: return walked
        }
    }

    // MARK: - The body

    var weight: ProgressSeries {
        let trend = GoalTimeline.trend(of: measurements)
        let within = trend.filter { $0.entry.date >= start }
        var series = ProgressSeries(metric: .weight, name: String(localized: "Weight"), unit: .bodyWeight)
        series.points = onePerDay(within.map { TrendPoint(date: $0.entry.date, value: $0.trendKg) })
        series.readings = within.compactMap { point in point.entry.weightKg.map { TrendPoint(date: point.entry.date, value: $0) } }
        series.settle(gapDays: Self.gapDays)
        if let first = series.points.first, let last = series.points.last, first != last {
            series.verdict = RealChange.isRealWeight(firstKg: first.value, lastKg: last.value) ? .moved : .level
            series.isClear = RealChange.isRealWeight(firstKg: first.value, lastKg: last.value, limit: RealChange.clearZ)
        }
        series.figure = series.figure ?? trend.last?.trendKg
        series.latest = trend.last?.entry.date
        return series
    }

    var bodyFat: ProgressSeries {
        measured(.bodyFat, name: String(localized: "Body Fat"), unit: .percent, \.bodyFatPercentage)
    }

    func tape(_ kind: BodyMeasurementKind) -> ProgressSeries {
        var series = measured(.tape(kind), name: kind.localizedName, unit: .length, kind.entryValue)
        if let site = kind.tapeSite, let judged = RealChange.tape(series.points.map(\.value), at: site) { series.take(judged) }
        return series
    }

    /// The places measured in the range, the waist first and then those measured most.
    var tapes: [BodyMeasurementKind] {
        let live = measurements.filter { $0.deletedAt == nil && $0.date >= start }
        let counted = BodyMeasurementKind.allCases.map { kind in
            (kind: kind, count: live.count { $0[keyPath: kind.entryValue] != nil })
        }
        return counted
            .filter { $0.count > 0 }
            .sorted { ($0.kind == .waist ? .max : $0.count) > ($1.kind == .waist ? .max : $1.count) }
            .map(\.kind)
    }

    private func measured(
        _ metric: ProgressMetric,
        name: String,
        unit: ProgressUnit,
        _ value: KeyPath<BodyMeasurementEntry, Double?>
    ) -> ProgressSeries {
        let all = measurements
            .filter { $0.deletedAt == nil }
            .compactMap { entry in entry[keyPath: value].map { TrendPoint(date: entry.date, value: $0) } }
            .sorted { $0.date < $1.date }
        var series = ProgressSeries(metric: metric, name: name, unit: unit)
        series.points = onePerDay(all.filter { $0.date >= start })
        series.settle(gapDays: Self.gapDays)
        series.figure = series.figure ?? all.last?.value
        series.latest = all.last?.date
        return series
    }

    // MARK: - Training

    private var finished: [WorkoutSessionModel] {
        sessions
            .filter(\.isFinishedWorkout)
            .sorted { $0.dateCreated < $1.dateCreated }
    }

    private enum Best {
        case load(Double)
        case reps(Int)
        /// Weight was lifted, for more reps than a one-rep max is estimated from.
        case tooLong
    }

    /// An exercise's best in one workout: its estimated one-rep max, or its most reps when nothing was
    /// lifted but the person.
    private static func best(of exercise: WorkoutExerciseModel) -> Best? {
        let sets = exercise.sets.filter { !$0.isWarmup && $0.completedAt != nil && !$0.isSubSet }
        if let load = sets.compactMap(ExerciseOneRMAggregator.estimated1RM(of:)).max() { return .load(load) }
        if sets.contains(where: { ($0.loadKg ?? 0) > 0 && ($0.reps ?? 0) > 0 }) { return .tooLong }
        guard sets.allSatisfy({ ($0.loadKg ?? 0) == 0 && $0.level == nil }), let reps = sets.compactMap(\.reps).max(), reps > 0 else { return nil }
        return .reps(reps)
    }

    private struct LiftHistory {
        var name = ""
        var loads: [TrendPoint] = []
        var reps: [TrendPoint] = []
        /// The workouts that gave no estimate.
        var tooLong: [Date] = []
    }

    private func liftHistories(of templateId: String? = nil) -> [String: LiftHistory] {
        var histories: [String: LiftHistory] = [:]
        for session in finished {
            for exercise in session.exercises where templateId == nil || exercise.templateId == templateId {
                guard let best = Self.best(of: exercise) else { continue }
                var history = histories[exercise.templateId] ?? LiftHistory()
                // The latest name wins.
                history.name = exercise.name
                switch best {
                case .load(let value): history.loads.append(TrendPoint(date: session.dateCreated, value: value))
                case .reps(let count): history.reps.append(TrendPoint(date: session.dateCreated, value: Double(count)))
                case .tooLong: history.tooLong.append(session.dateCreated)
                }
                histories[exercise.templateId] = history
            }
        }
        return histories
    }

    private func series(_ templateId: String, _ history: LiftHistory) -> ProgressSeries {
        let isLoaded = !history.loads.isEmpty || (history.reps.isEmpty && !history.tooLong.isEmpty)
        let all = isLoaded ? history.loads : history.reps
        var series = ProgressSeries(metric: .lift(templateId), name: history.name, unit: isLoaded ? .load(templateId: templateId) : .reps)
        series.points = onePerDay(all.filter { $0.date >= start }, highest: true)
        series.settle(gapDays: Self.gapDays)
        let bests = series.points.map(\.value)
        if let judged = isLoaded ? RealChange.lift(bests) : RealChange.reps(bests) {
            series.take(judged)
        } else {
            series.change = nil
            series.start = nil
            series.verdict = .needs(RealChange.leastReadings - bests.count)
        }
        series.figure = series.figure ?? all.last?.value
        series.latest = all.last?.date
        if isLoaded, let tooLong = history.tooLong.last, tooLong > all.last?.date ?? .distantPast {
            series.latest = tooLong
            series.lacksMax = tooLong >= start
        }
        series.record = record(in: onePerDay(all, highest: true))
        return series
    }

    private func record(in days: [TrendPoint]) -> ProgressSeries.Record? {
        // The first of two the same: equalling a best doesn't beat it.
        guard let best = days.max(by: { $0.value < $1.value }), let place = days.firstIndex(where: { $0.value == best.value }),
              let before = days[..<place].max(by: { $0.value < $1.value }) else { return nil }
        return .init(best: days[place], before: before, earlierDays: place)
    }

    func lift(_ templateId: String) -> ProgressSeries {
        series(templateId, liftHistories(of: templateId)[templateId] ?? LiftHistory())
    }

    /// The exercises trained in the range, those with a figure on most days first, then the latest. One whose sets
    /// are all too long for a figure stays, to say so.
    var lifts: [ProgressSeries] { Self.trained(everyLift) }

    /// Every exercise ever trained, in no order.
    var everyLift: [ProgressSeries] {
        liftHistories().map { series($0.key, $0.value) }
    }

    static func trained(_ lifts: [ProgressSeries]) -> [ProgressSeries] {
        lifts
            .filter { !$0.points.isEmpty || $0.lacksMax }
            .sorted { first, second in
                if first.points.count != second.points.count { return first.points.count > second.points.count }
                let (firstDone, secondDone) = (first.latest ?? .distantPast, second.latest ?? .distantPast)
                return firstDone == secondDone ? first.id < second.id : firstDone > secondDone
            }
    }

    // MARK: - Energy

    private var spent: ProgressSeries {
        var series = ProgressSeries(metric: .expenditure, name: String(localized: "Expenditure"), unit: .kcal)
        let learned = expenditure.filter { $0.source == .adaptive && !$0.isProvisional }
        let within = learned.filter { $0.day >= start }
        series.points = within.map { TrendPoint(date: $0.day, value: $0.kcal) }
        series.band = within.compactMap { estimate in
            estimate.likelyRange.map { .init(date: estimate.day, low: $0.lowerBound, high: $0.upperBound) }
        }
        series.settle(gapDays: nil)
        if let first = within.first, let last = within.last, let firstSD = first.sdKcal, let lastSD = last.sdKcal, within.count > 1 {
            let change = last.kcal - first.kcal
            series.verdict = RealChange.isReal(change: change, firstSD: firstSD, lastSD: lastSD) ? .moved : .level
            series.isClear = RealChange.isReal(change: change, firstSD: firstSD, lastSD: lastSD, limit: RealChange.clearZ)
        }
        return series
    }

    private var eaten: ProgressSeries {
        daily(.eaten, name: String(localized: "Eaten"), unit: .kcal, amounts: mealDays.mapValues(\.kcal))
    }

    private var protein: ProgressSeries {
        // A day with calories and no protein at all is a day whose protein isn't known.
        daily(.protein, name: String(localized: "Protein"), unit: .grams, amounts: mealDays.mapValues(\.protein).filter { $0.value > 0 })
    }

    private var walked: ProgressSeries {
        var amounts: [Date: Double] = [:]
        // Two readings for one day are the same steps counted twice over, so the higher stands.
        for entry in steps where entry.deletedAt == nil && entry.number > 0 {
            let day = calendar.startOfDay(for: entry.date)
            amounts[day] = max(amounts[day] ?? 0, Double(entry.number))
        }
        var series = daily(.steps, name: String(localized: "Steps"), unit: .steps, amounts: amounts)
        // Judged by whole weeks or not at all, so that the change shown is never one that wasn't judged.
        series.change = nil
        series.start = nil
        let now = weeks(of: amounts, from: start)
        if let judged = RealChange.steps(before: weeks(of: amounts, from: day(-range.days, from: start)), now: now) {
            series.take(judged)
            series.figure = judged.start + judged.change
            series.weeks = now.count { $0.count >= RealChange.leastStepDays }
        }
        return series
    }

    /// The amounts of each week of a range that starts on `first`.
    private func weeks(of amounts: [Date: Double], from first: Date) -> [[Double]] {
        (0..<range.days / 7).map { week in
            (0..<7).compactMap { amounts[day(7 * week + $0, from: first)] }
        }
    }

    /// What was eaten of protein on each of the last seven days that are over, oldest first. Nil for a day
    /// not logged in full.
    var proteinWeek: [(day: Date, grams: Double?)] {
        let days = mealDays
        return (1...7).reversed().map { back in
            let date = day(-back)
            // Calories and no protein at all: its protein isn't known.
            return (date, days[date].flatMap { $0.protein > 0 ? $0.protein : nil })
        }
    }

    private struct MealTotals {
        var kcal = 0.0
        var protein = 0.0
    }

    /// The days logged in full (`FoodDays`), as far back as the range is compared with.
    private var mealDays: [Date: MealTotals] {
        let earliest = day(-range.days, from: start).dayKey
        var byKey: [String: MealTotals] = [:]
        for meal in meals where meal.dayKey >= earliest {
            byKey[meal.dayKey, default: MealTotals()].kcal += meal.totalCalories
            byKey[meal.dayKey, default: MealTotals()].protein += meal.totalProteinGrams
        }
        var byDay: [Date: MealTotals] = [:]
        for (key, totals) in byKey where totals.kcal > 0 {
            guard let date = Date(dayKey: key) else { continue }
            let day = calendar.startOfDay(for: date)
            if let food, !food.day(day).counts { continue }
            byDay[day] = totals
        }
        return byDay
    }

    private func daily(_ metric: ProgressMetric, name: String, unit: ProgressUnit, amounts: [Date: Double]) -> ProgressSeries {
        var series = ProgressSeries(metric: metric, name: name, unit: unit)
        let within = amounts.filter { $0.key >= start && $0.key < today }.sorted { $0.key < $1.key }
        series.pointDays = range == .fourWeeks ? 1 : 7
        series.points = means(of: within.map { TrendPoint(date: $0.key, value: $0.value) }, everyDays: series.pointDays)
        guard !within.isEmpty else {
            series.verdict = .needs(1)
            return series
        }
        let mean = within.map(\.value).reduce(0, +) / Double(within.count)
        series.figure = mean
        series.days = within.count
        series.verdict = .unjudged
        let earlier = day(-range.days, from: start)
        let before = amounts.filter { $0.key >= earlier && $0.key < start }.values
        let least = Self.comparableShare * Double(range.days)
        if Double(before.count) >= least, Double(within.count) >= least {
            let start = before.reduce(0, +) / Double(before.count)
            series.start = start
            series.change = mean - start
        }
        return series
    }

    // MARK: - Shared

    /// The mean of the days logged in each run of `everyDays`, counted from the range's start. A run with
    /// none has no point.
    private func means(of days: [TrendPoint], everyDays length: Int) -> [TrendPoint] {
        guard length > 1 else { return days }
        let runs = Dictionary(grouping: days) { point in
            (calendar.dateComponents([.day], from: start, to: point.date).day ?? 0) / length
        }
        return runs.keys.sorted().compactMap { run in
            guard let values = runs[run]?.map(\.value), !values.isEmpty else { return nil }
            return TrendPoint(date: day(run * length, from: start), value: values.reduce(0, +) / Double(values.count))
        }
    }

    /// A day's last reading, or its highest.
    private func onePerDay(_ points: [TrendPoint], highest: Bool = false) -> [TrendPoint] {
        var kept: [TrendPoint] = []
        for point in points.sorted(by: { $0.date < $1.date }) {
            guard let last = kept.last, calendar.isDate(last.date, inSameDayAs: point.date) else {
                kept.append(point)
                continue
            }
            if !highest || point.value > last.value { kept[kept.count - 1] = point }
        }
        return kept
    }
}

private extension ProgressSeries {
    /// The change that was judged, in place of the last reading less the first.
    mutating func take(_ judged: RealChange.Judged) {
        start = judged.start
        change = judged.change
        verdict = judged.moved ? .moved : .level
        isClear = judged.isClear
    }

    /// The figure, the change and the time away that the points come to.
    mutating func settle(gapDays: Int?) {
        figure = points.last?.value
        guard let first = points.first, let last = points.last, points.count > 1 else {
            verdict = .needs(2 - points.count)
            return
        }
        start = first.value
        change = last.value - first.value
        verdict = .unjudged
        guard let gapDays else { return }
        let longest = zip(points, points.dropFirst()).max { $0.1.date.timeIntervalSince($0.0.date) < $1.1.date.timeIntervalSince($1.0.date) }
        if let longest, longest.1.date.timeIntervalSince(longest.0.date) >= Double(gapDays) * 86_400 {
            gap = longest.0.date...longest.1.date
        }
    }
}
