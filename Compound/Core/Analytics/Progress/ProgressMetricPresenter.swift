//
//  ProgressMetricPresenter.swift
//  Compound
//

import SwiftUI

struct ProgressMetricDelegate {
    let metric: ProgressMetric
    /// Where the plate it grows out of is.
    var namespace: Namespace.ID?
}

@MainActor
protocol ProgressMetricInteractor: GlobalInteractor, ProgressReading {
    var currentGoal: WeightGoal? { get }
    var draftMeal: MealLogModel? { get }
}

extension CoreInteractor: ProgressMetricInteractor { }

@MainActor
protocol ProgressMetricRouter: GlobalRouter, AskCoachRouter {
    func showLogWeightView()
    func showMeasureView(delegate: MeasureDelegate)
    func showProgressCompareView(delegate: ProgressCompareDelegate)
    func showAddMealView(delegate: AddMealDelegate)

    // Every entry, to read, mend or delete
    func showScaleWeightView(delegate: ScaleWeightDelegate, themeColor: Color?)
    func showExerciseDetailView(templateId: String, name: String, delegate: ExerciseDetailDelegate, themeColor: Color?)
    func showBodyMeasurementDetailView(kind: BodyMeasurementKind, themeColor: Color?)
    func showVisualBodyFatView(delegate: VisualBodyFatDelegate, themeColor: Color?)
    func showExpenditureDetailView(delegate: ExpenditureDetailDelegate, themeColor: Color?)
    func showNutritionMetricDetailView(metric: NutritionMetric, delegate: NutritionMetricDetailDelegate, themeColor: Color?)
    func showStepsView(delegate: StepsDelegate, themeColor: Color?)
}

extension CoreRouter: ProgressMetricRouter { }

/// One figure over the time picked, with the others a tap away.
@Observable
@MainActor
final class ProgressMetricPresenter {
    private let interactor: ProgressMetricInteractor
    private let router: ProgressMetricRouter
    private let defaults: UserDefaults
    private let calendar = Calendar.current

    /// The one the screen was opened on, which stays in the strip.
    private let opened: ProgressMetric
    private(set) var metric: ProgressMetric

    var range: ProgressRange {
        didSet {
            guard range != oldValue else { return }
            range.store(in: defaults)
            interactor.trackEvent(event: Event.rangePicked(range))
        }
    }

    init(
        interactor: ProgressMetricInteractor,
        router: ProgressMetricRouter,
        delegate: ProgressMetricDelegate,
        defaults: UserDefaults = .standard
    ) {
        self.interactor = interactor
        self.router = router
        self.defaults = defaults
        opened = delegate.metric
        metric = delegate.metric
        range = .stored(in: defaults)
    }

    // MARK: - What it shows

    var figures: ProgressFigures { interactor.progressFigures }

    struct Page {
        let series: ProgressSeries
        let strip: [ProgressSeries]
        let note: Note
        var goalKg: Double?
    }

    struct Note: Equatable {
        let title: String
        var detail: String?
        var method: MethodInfo?

        static func == (first: Note, second: Note) -> Bool {
            first.title == second.title && first.detail == second.detail && first.method?.id == second.method?.id
        }
    }

    private struct Shown: Hashable {
        let metric: ProgressMetric
        let range: ProgressRange
    }

    @ObservationIgnored private let remembered = Remembered<Page>()

    /// It goes through every log, so it is kept until one of them changes.
    var page: Page {
        remembered.value(on: Date(), for: Shown(metric: metric, range: range)) { readPage() }
    }

    private func readPage() -> Page {
        let reader = interactor.progressReader(range: range, calendar: calendar)
        let series = reader.series(metric)
        let settings = interactor.analyticsSettings
        let tab = ProgressTab(reader: reader, goal: nil) { settings.hides($0) }
        let isWeightShown = !settings.isWeightHidden || opened == .weight
        var strip = (isWeightShown ? [tab.weight] : []) + tab.big + tab.small
        for wanted in [opened, metric] where !strip.contains(where: { $0.metric == wanted }) {
            strip.insert(reader.series(wanted), at: 0)
        }
        return Page(
            series: series,
            strip: strip.filter { !$0.isEmpty || $0.metric == metric },
            note: note(series, reader: reader),
            goalKg: metric == .weight ? interactor.currentGoal.flatMap { $0.status == .active && !$0.isMaintaining ? $0.targetWeightKg : nil } : nil
        )
    }

    /// "in 3 months"
    var rangeText: String {
        switch range {
        case .fourWeeks: return String(localized: "in 4 weeks")
        case .threeMonths: return String(localized: "in 3 months")
        case .year: return String(localized: "in a year")
        }
    }

    /// What a daily mean is compared with.
    var rangeBeforeText: String {
        switch range {
        case .fourWeeks: return String(localized: "on the 4 weeks before")
        case .threeMonths: return String(localized: "on the 3 months before")
        case .year: return String(localized: "on the year before")
        }
    }

    // MARK: - What it means

    private func note(_ series: ProgressSeries, reader: ProgressReader) -> Note {
        switch series.metric {
        case .weight: return weightNote(series)
        case .lift: return liftNote(series)
        case .tape, .bodyFat: return measuredNote(series)
        case .expenditure: return expenditureNote(series, latest: reader.expenditure.last)
        case .eaten, .protein, .steps: return dailyNote(series, reader: reader)
        }
    }

    private func weightText(_ kilograms: Double) -> String {
        "\(figures.figure(abs(kilograms), .bodyWeight)) \(figures.label(.bodyWeight))"
    }

    private func weightNote(_ series: ProgressSeries) -> Note {
        guard let first = series.points.first, let last = series.points.last, let change = series.change else {
            return Note(title: String(localized: "One more weigh-in draws the line"), method: .weightTrend)
        }
        let giveOrTake = ExpenditureEstimate.eightyPercentZ * WeighInNoise.variance(levelKg: last.value).squareRoot()
        if let reading = series.readings.last, calendar.isDateInToday(reading.date), abs(reading.value - last.value) > giveOrTake {
            let moved = last.value - series.points[series.points.count - 2].value
            return Note(
                title: String(localized: "The scale said \(figures.figure(reading.value, .bodyWeight))"),
                detail: figures.figure(abs(moved), .bodyWeight) == figures.figure(0, .bodyWeight)
                    ? String(localized: "A jump from one day to the next is mostly water and food. The line barely moved.")
                    : String(localized: "A jump from one day to the next is mostly water and food. The line moved by \(weightText(moved))."),
                method: .weightTrend
            )
        }
        let weeks = max(last.date.timeIntervalSince(first.date) / (7 * 86_400), 1)
        let title: String
        if series.verdict == .level {
            title = String(localized: "Level: no real change")
        } else if change < 0 {
            title = String(localized: "\(weightText(change / weeks)) a week down")
        } else {
            title = String(localized: "\(weightText(change / weeks)) a week up")
        }
        return Note(
            title: title,
            detail: String(localized: "Most weigh-ins land within \(weightText(giveOrTake)) of the line. The dots are weigh-ins, the line is the trend."),
            method: series.verdict == .level ? .realChange : .weightTrend
        )
    }

    private func liftNote(_ series: ProgressSeries) -> Note {
        if series.lacksMax {
            let most = Int(ExerciseOneRMAggregator.maxRepsToFailure)
            return Note(
                title: String(localized: "Your latest sets were too long for a max"),
                detail: String(localized: "A max is estimated from sets of \(most) reps or fewer, counting the reps you had left. At RPE 8, that's \(most - 2) reps or fewer. Longer sets still count toward your muscles."),
                method: .estimatedOneRepMax
            )
        }
        let isLoaded = series.unit != .reps
        let detail = isLoaded
            ? String(localized: "One rep, estimated from your best set each workout.")
            : String(localized: "The most reps in a set, each workout.")
        guard let best = series.points.max(by: { $0.value < $1.value }), let last = series.points.last, series.points.count > 1 else {
            return Note(title: String(localized: "One more workout draws the line"), detail: detail, method: isLoaded ? .estimatedOneRepMax : nil)
        }
        let bestText = best.value <= last.value
            ? String(localized: "Your latest is your best here")
            : String(localized: "Your best here is \(figures.figure(best.value, series.unit)), on \(day(best.date))")
        switch series.verdict {
        case .moved:
            return Note(
                title: bestText,
                detail: String(localized: "The change is your last three workouts against your first three. It's bigger than a lift varies by itself."),
                method: .realChange
            )
        case .level:
            return Note(
                title: String(localized: "Level: no real change"),
                detail: String(localized: "Your last three workouts are too close to your first three to tell them apart."),
                method: .realChange
            )
        case .needs(let count):
            return Note(title: bestText, detail: String(localized: "\(count) more workouts in this time will show whether it moved."), method: .realChange)
        case .unjudged:
            return Note(title: bestText, detail: detail, method: isLoaded ? .estimatedOneRepMax : nil)
        }
    }

    private func measuredNote(_ series: ProgressSeries) -> Note {
        guard let last = series.points.last else {
            return Note(title: String(localized: "Nothing measured in this time"))
        }
        switch series.verdict {
        case .moved:
            return Note(
                title: String(localized: "Last measured \(day(last.date))"),
                detail: String(localized: "It changed by more than a tape is usually off by. Measure the same way and at the same time of day."),
                method: .realChange
            )
        case .level:
            return Note(
                title: String(localized: "Level: no real change"),
                detail: String(localized: "A tape can be off by this much by itself. Measure the same way and at the same time of day."),
                method: .realChange
            )
        case .needs, .unjudged: break
        }
        return Note(
            title: String(localized: "Last measured \(day(last.date))"),
            detail: String(localized: "This is the change as measured. Measure the same way and at the same time of day to compare like with like.")
        )
    }

    private func expenditureNote(_ series: ProgressSeries, latest: ExpenditureEstimate?) -> Note {
        guard let latest, let range = latest.likelyRange, !series.points.isEmpty else {
            let days = min(latest?.loggedDays ?? 0, ExpenditureEngine.Constants.minDays)
            let weighIns = min(latest?.weighInCount ?? 0, ExpenditureEngine.Constants.minWeighIns)
            return Note(
                title: String(localized: "Still learning yours"),
                detail: String(localized: "\(days) of \(ExpenditureEngine.Constants.minDays) days of food and \(weighIns) of \(ExpenditureEngine.Constants.minWeighIns) weigh-ins so far. Until then the app uses your profile's estimate."),
                method: .adaptiveExpenditure
            )
        }
        return Note(
            title: String(localized: "Likely \(figures.figure(range.lowerBound, .kcal)) to \(figures.figure(range.upperBound, .kcal))"),
            detail: series.verdict == .moved
                ? String(localized: "Worked out from what you logged and what your weight did. It moved by more than it can be off by.")
                : String(localized: "Worked out from what you logged and what your weight did. Any change here is smaller than it can be off by."),
            method: .adaptiveExpenditure
        )
    }

    private func dailyNote(_ series: ProgressSeries, reader: ProgressReader) -> Note {
        let days = series.days ?? 0
        let missing = max(0, reader.range.days - days)
        if series.metric == .steps, let weeks = series.weeks {
            return Note(
                title: series.verdict == .level ? String(localized: "Level: no real change") : String(localized: "The mean of \(weeks) weeks"),
                detail: series.verdict == .level
                    ? String(localized: "The difference is no bigger than your own weeks differ by.")
                    : String(localized: "It moved by more than your own weeks differ by. Weeks with under 4 days of steps are left out."),
                method: .realChange
            )
        }
        if series.metric == .steps {
            return Note(
                title: String(localized: "The mean of \(days) days"),
                detail: String(localized: "Today joins in once it's over. Days with no count are left out.")
            )
        }
        guard missing > 0 else {
            return Note(title: String(localized: "Every day logged"), detail: String(localized: "Today joins in once it's over."))
        }
        return Note(
            title: String(localized: "The mean of \(days) days"),
            detail: String(localized: "\(missing) days have nothing logged. They're left out, and never counted as zero.")
        )
    }

    private func day(_ date: Date) -> String {
        date.formatted(.dateTime.month(.abbreviated).day())
    }

    // MARK: - Actions

    func onViewAppear() {
        interactor.trackScreenEvent(event: Event.onAppear(metric))
    }

    func onViewDisappear() {
        interactor.trackEvent(event: Event.onDisappear(metric))
    }

    func onMetricPicked(_ picked: ProgressMetric) {
        guard picked != metric else { return }
        metric = picked
        interactor.trackEvent(event: Event.metricPicked(picked))
    }

    struct Action {
        let title: String
        let symbol: String
        let perform: () -> Void
    }

    /// The one thing that adds to the figure. Steps come by themselves, so theirs is what they aim for.
    func action(for series: ProgressSeries) -> Action? {
        switch series.metric {
        case .weight:
            return Action(title: String(localized: "Weigh In"), symbol: Symbol.add) { [router] in router.showLogWeightView() }
        case .lift:
            return Action(title: String(localized: "See Every Set"), symbol: Symbol.set) { [weak self] in self?.onEveryEntryPressed(series) }
        case .tape(let kind):
            return Action(title: String(localized: "Measure Again"), symbol: Symbol.measurement) { [router] in
                router.showMeasureView(delegate: MeasureDelegate(kind: kind))
            }
        case .bodyFat:
            return Action(title: String(localized: "Add a Reading"), symbol: Symbol.add) { [weak self] in self?.onEveryEntryPressed(series) }
        case .expenditure, .eaten, .protein:
            return Action(title: String(localized: "Log Food"), symbol: Symbol.add) { [weak self] in self?.onLogFoodPressed() }
        case .steps:
            return Action(title: String(localized: "Your Step Goal"), symbol: Symbol.goal) { [weak self] in self?.onEveryEntryPressed(series) }
        }
    }

    private func onLogFoodPressed() {
        guard let userId = interactor.currentUser?.userId else { return }
        let now = Date()
        let meal = interactor.draftMeal ?? MealLogModel(authorId: userId, dayKey: now.dayKey, date: now, items: [])
        router.showAddMealView(delegate: AddMealDelegate(mealLog: meal))
    }

    func onComparePressed() {
        router.showProgressCompareView(delegate: ProgressCompareDelegate(first: metric))
    }

    func onEveryEntryPressed(_ series: ProgressSeries) {
        let color = series.metric.color
        switch series.metric {
        case .weight: router.showScaleWeightView(delegate: ScaleWeightDelegate(), themeColor: color)
        case .lift(let templateId):
            router.showExerciseDetailView(templateId: templateId, name: series.name, delegate: ExerciseDetailDelegate(), themeColor: color)
        case .tape(let kind): router.showBodyMeasurementDetailView(kind: kind, themeColor: color)
        case .bodyFat: router.showVisualBodyFatView(delegate: VisualBodyFatDelegate(), themeColor: color)
        case .expenditure: router.showExpenditureDetailView(delegate: ExpenditureDetailDelegate(), themeColor: color)
        case .eaten: router.showNutritionMetricDetailView(metric: .macros, delegate: NutritionMetricDetailDelegate(), themeColor: color)
        case .protein: router.showNutritionMetricDetailView(metric: .protein, delegate: NutritionMetricDetailDelegate(), themeColor: color)
        case .steps: router.showStepsView(delegate: StepsDelegate(), themeColor: color)
        }
    }

    func onAskCoachPressed(_ series: ProgressSeries) {
        switch series.metric {
        case .lift(let templateId):
            router.showCoach(context: CoachContext(kind: .exercise, id: templateId, title: series.name))
        case .expenditure, .eaten, .protein:
            router.showCoach(context: CoachContext(kind: .expenditure, title: series.name))
        case .weight, .tape, .bodyFat, .steps:
            router.showCoach(context: CoachContext(kind: .weightTrend, title: series.name))
        }
    }

    enum Event: LoggableEvent {
        case onAppear(ProgressMetric)
        case onDisappear(ProgressMetric)
        case metricPicked(ProgressMetric)
        case rangePicked(ProgressRange)

        var eventName: String {
            switch self {
            case .onAppear: return "ProgressMetricView_Appear"
            case .onDisappear: return "ProgressMetricView_Disappear"
            case .metricPicked: return "ProgressMetricView_Metric_Picked"
            case .rangePicked: return "ProgressMetricView_Range_Picked"
            }
        }

        var parameters: [String: Any]? {
            switch self {
            case .onAppear(let metric), .onDisappear(let metric), .metricPicked(let metric): return ["metric": metric.eventName]
            case .rangePicked(let range): return ["range": range.rawValue]
            }
        }

        var type: LogType { .analytic }
    }
}
