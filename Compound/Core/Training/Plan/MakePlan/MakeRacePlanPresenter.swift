//
//  MakeRacePlanPresenter.swift
//  Compound
//

import SwiftUI

/// The answers a plan is written from, in four steps, and the plan they give. Changed answers are a new plan, and the weeks
/// already trained stay as they were.
@Observable
@MainActor
final class MakeRacePlanPresenter {

    enum Step: Int, CaseIterable {
        case races, now, days, you, summary

        static let asked = 4
    }

    /// A race being added or changed.
    struct RaceDraft: Identifiable, Equatable {
        let id = UUID()
        /// The one it changes; nil for a new one.
        var original: SeasonRace?
        var date: Date
        var distance: RaceDistance
        var priority: RacePriority
    }

    private let interactor: RacePlanInteractor
    private let router: RacePlanRouter
    private let now: () -> Date
    private let calendar: Calendar
    /// The plan these answers would replace.
    private let old: TrainingPlanRecord?
    private let initial: TrainingSeasonInput
    private(set) var input: TrainingSeasonInput
    private(set) var step = Step.races
    private(set) var season: TrainingSeason?
    private(set) var isSaving = false
    /// Without a race the plan is a year of the sports picked.
    private(set) var isForRace = true
    /// Without a race: it stays at a usual week, rather than building up.
    private(set) var isSteady = false
    /// The answers left behind by changing between the two, so that going back brings them back.
    private var otherRaces: [SeasonRace] = []
    private var otherSports: [PlanSport]?
    private var otherMost: Int?
    var raceDraft: RaceDraft?

    init(
        interactor: RacePlanInteractor, router: RacePlanRouter,
        now: @escaping () -> Date = { Date() }, calendar: Calendar = .current
    ) {
        self.interactor = interactor
        self.router = router
        self.now = now
        self.calendar = calendar
        old = interactor.racePlan?.record
        var start = Self.start(from: old, done: interactor.cardioSessions, today: now().dayKey)
        let wasSteady = start.sports != nil && (old?.input).map { $0.mostMinutes <= $0.usualTotal } ?? false
        if wasSteady { start.mostMinutes = start.usualMinutes }
        initial = start
        input = start
        isForRace = start.sports == nil
        isSteady = wasSteady
    }

    func onViewAppear() {
        interactor.trackScreenEvent(event: AnyLoggableEvent(eventName: "MakeRacePlanView_Appear"))
    }

    var wording: PlanWording { PlanWording(user: interactor.currentUser) }
    private var today: String { now().dayKey }
    private var settings: PlanSettings { old?.planSettings ?? PlanSettings() }

    var isNew: Bool { old == nil }
    var hasChanges: Bool { input != initial }

    // MARK: - What the answers start as

    /// The last answers, with what was really trained in the last four weeks where enough of it is known. Without a plan they
    /// are Compound's own guesses, all there to be changed.
    private static func start(from old: TrainingPlanRecord?, done: [CardioSession], today: String) -> TrainingSeasonInput {
        guard var input = old?.input else {
            return TrainingSeasonInput(
                from: today, races: [], usualMinutes: 300, mostMinutes: 480, longest: BySport(swim: 30, ride: 90, run: 50),
                longRideDay: 6, longRunDay: 7, poolDays: [2, 4], liftDays: [], restDays: [], goal: .finish, racedBefore: false,
                careful: [], afterBreak: false
            )
        }
        let passed = input.races.filter { $0.day < today }
        input.racedBefore = input.racedBefore || passed.contains { $0.distance.isTriathlon }
        input.from = today
        input.races.removeAll { $0.day < today }
        if !input.races.isEmpty { input.sports = nil }
        input.usualMinutes = input.usualTotal
        input.usualBySport = nil
        input.afterBreak = false
        let recent = done.compactMap(\.done).filter { (PlanDay.adding(-PlanProgressRules.longestDays, to: today)..<today).contains($0.day) }
        // Fewer say that they weren't marked here, rather than that they weren't done.
        if recent.count >= fewestSessions {
            input.usualMinutes = max(leastMinutes, PlanRounding.five(Double(recent.reduce(0) { $0 + $1.minutes }) / 4))
            for sport in PlanSport.allCases {
                if let longest = recent.filter({ $0.kind == sport }).map(\.minutes).max() { input.longest[sport] = PlanRounding.five(Double(longest)) }
            }
        }
        input.mostMinutes = max(input.mostMinutes, input.usualMinutes)
        return input
    }

    private static let fewestSessions = 4
    private static let leastMinutes = 60
    private static let mostMinutes = 1_800
    private static let hoursStep = 15

    // MARK: - Moving between the steps

    var canGoOn: Bool {
        switch step {
        case .races: isForRace ? !input.races.isEmpty : !(input.sports ?? []).isEmpty
        case .now, .days, .you: true
        case .summary: !isSaving && !(season?.weeks.isEmpty ?? true)
        }
    }

    func onNextPressed() {
        guard canGoOn, let next = Step(rawValue: step.rawValue + 1) else { return }
        if next == .summary { season = TrainingSeason(input, settings: settings) }
        step = next
        interactor.playHaptic(option: .selection)
    }

    func onBackPressed() {
        guard let before = Step(rawValue: step.rawValue - 1) else { return }
        step = before
    }

    /// From the plan back to its first answer.
    func onAnswersPressed() { step = .races }

    func onClosePressed() {
        guard hasChanges else {
            router.dismissEnvironment()
            return
        }
        router.showDiscardChangesDialog { Task { @MainActor in self.router.dismissEnvironment() } }
    }

    // MARK: - With or without a race

    func onForRacePressed(_ isRace: Bool) {
        guard isRace != isForRace else { return }
        // What the plan had, or all three for a first one.
        let before = input.races.isEmpty ? PlanSport.allCases : sports
        isForRace = isRace
        if isRace {
            otherSports = input.sports
            input.sports = nil
            input.races = otherRaces
            if isSteady { build() }
        } else {
            otherRaces = input.races
            input.races = []
            input.sports = otherSports ?? before
        }
        interactor.playHaptic(option: .selection)
    }

    /// In the order they are always said in.
    func onSportPressed(_ sport: PlanSport) {
        let picked = input.sports ?? []
        input.sports = PlanSport.allCases.filter { picked.contains($0) != ($0 == sport) }
        interactor.playHaptic(option: .selection)
    }

    func onSteadyPressed(_ steady: Bool) {
        guard steady != isSteady else { return }
        if steady {
            otherMost = input.mostMinutes
            input.mostMinutes = input.usualMinutes
            isSteady = true
        } else {
            build()
        }
        interactor.playHaptic(option: .selection)
    }

    /// Back to the most they said before, or a quarter more than a usual week.
    private func build() {
        isSteady = false
        let quarterMore = stepped(input.usualMinutes * 5 / 4, 1)
        input.mostMinutes = min(Self.mostMinutes, max(input.usualMinutes, otherMost ?? quarterMore))
    }

    // MARK: - Races

    var races: [SeasonRace] { input.races.stablySorted(by: \.day) }

    /// From tomorrow on.
    var raceDates: ClosedRange<Date> {
        let tomorrow = calendar.date(byAdding: .day, value: 1, to: calendar.startOfDay(for: now())) ?? now()
        let last = calendar.date(byAdding: .year, value: 2, to: tomorrow) ?? tomorrow
        return tomorrow...last
    }

    func onAddRacePressed() {
        let date = calendar.date(byAdding: .month, value: 4, to: now()) ?? now()
        // Races are mostly on a Sunday.
        let sunday = calendar.nextDate(after: date, matching: DateComponents(weekday: 1), matchingPolicy: .nextTime) ?? date
        raceDraft = RaceDraft(date: sunday, distance: .half, priority: .main)
    }

    func onRacePressed(_ race: SeasonRace) {
        raceDraft = RaceDraft(original: race, date: Date(dayKey: race.day) ?? now(), distance: race.distance, priority: race.priority)
    }

    func onRaceDone(_ draft: RaceDraft) {
        let race = SeasonRace(day: draft.date.dayKey, distance: draft.distance, priority: draft.priority)
        // One race a day: another on the same day takes its place.
        input.races.removeAll { $0 == draft.original || $0.day == race.day }
        input.races.append(race)
        raceDraft = nil
    }

    func onRaceRemoved(_ draft: RaceDraft) {
        input.races.removeAll { $0 == draft.original }
        raceDraft = nil
    }

    /// The plan has all three sports: for a triathlon, or because someone wants to keep them.
    var keepsAllThree: Bool { sports.count == PlanSport.allCases.count }

    /// Only a plan for running races can leave the other two out.
    var offersCrossTraining: Bool { isForRace && !input.mainRaces.contains { $0.distance.isTriathlon } }

    var sports: [PlanSport] {
        guard isForRace else { return input.sports ?? [] }
        return input.keepsCrossTraining(settings) ? PlanSport.allCases : [.run]
    }

    /// The sports it has, said once.
    var sportsDetail: String {
        if keepsAllThree { return String(localized: "Swimming, riding and running, without lifting") }
        return sports == [.run] ? String(localized: "Running, without lifting") : String(localized: "In the sports you picked, without lifting")
    }

    var crossTrains: Bool {
        get { input.crossTrain ?? false }
        set { input.crossTrain = newValue }
    }

    // MARK: - Training now

    func canStepUsual(_ step: Int) -> Bool { (Self.leastMinutes...Self.mostMinutes).contains(stepped(input.usualMinutes, step)) }
    func canStepMost(_ step: Int) -> Bool { (input.usualMinutes...Self.mostMinutes).contains(stepped(input.mostMinutes, step)) }

    /// From 6:25, a step up is 6:30.
    private func stepped(_ minutes: Int, _ step: Int) -> Int {
        let whole = Double(minutes) / Double(Self.hoursStep)
        return Int(step > 0 ? whole.rounded(.down) + 1 : whole.rounded(.up) - 1) * Self.hoursStep
    }

    func onUsualStep(_ step: Int) {
        guard canStepUsual(step) else { return }
        input.usualMinutes = stepped(input.usualMinutes, step)
        input.mostMinutes = isSteady ? input.usualMinutes : max(input.mostMinutes, input.usualMinutes)
    }

    func onMostStep(_ step: Int) {
        guard canStepMost(step) else {
            if step < 0 { input.mostMinutes = input.usualMinutes }
            return
        }
        input.mostMinutes = stepped(input.mostMinutes, step)
    }

    func longestStep(_ sport: PlanSport) -> Int { sport == .ride ? 15 : 5 }

    func canStepLongest(_ sport: PlanSport, _ step: Int) -> Bool {
        (0...600).contains(input.longest[sport] + step * longestStep(sport))
    }

    func onLongestStep(_ sport: PlanSport, _ step: Int) {
        guard canStepLongest(sport, step) else { return }
        input.longest[sport] += step * longestStep(sport)
    }

    // MARK: - Days

    enum DayUse: CaseIterable {
        case longRide, longRun, pool, lift, rest
    }

    var dayUses: [DayUse] {
        DayUse.allCases.filter { use in
            switch use {
            case .longRide: sports.contains(.ride)
            case .longRun: sports.contains(.run)
            case .pool: sports.contains(.swim)
            case .lift, .rest: true
            }
        }
    }

    /// 1 is Monday, from the first day of their own week.
    var weekdays: [Int] {
        let first = (calendar.firstWeekday + 5) % 7
        return (0..<7).map { ($0 + first) % 7 + 1 }
    }

    func letter(_ day: Int) -> String { calendar.veryShortWeekdaySymbols[day % 7] }
    func name(_ day: Int) -> String { calendar.weekdaySymbols[day % 7] }

    func days(_ use: DayUse) -> [Int] {
        switch use {
        case .longRide: [input.longRideDay]
        case .longRun: [input.longRunDay]
        case .pool: input.poolDays
        case .lift: input.liftDays
        case .rest: input.restDays
        }
    }

    /// The day picked last wins: the long ride and the long run change places, and a rest day holds nothing.
    func onDayPressed(_ day: Int, _ use: DayUse) {
        interactor.playHaptic(option: .selection)
        switch use {
        case .longRide:
            if day == input.longRunDay { input.longRunDay = input.longRideDay }
            input.longRideDay = day
        case .longRun:
            if day == input.longRideDay { input.longRideDay = input.longRunDay }
            input.longRunDay = day
        case .pool: input.poolDays = toggled(day, in: input.poolDays)
        case .lift: input.liftDays = toggled(day, in: input.liftDays)
        case .rest:
            guard !(sports.contains(.run) && day == input.longRunDay), !(sports.contains(.ride) && day == input.longRideDay) else {
                router.showSimpleAlert(
                    title: String(localized: "\(name(day)) has a long session"),
                    subtitle: String(localized: "Move it to another day first, then rest on this one.")
                )
                return
            }
            input.restDays = toggled(day, in: input.restDays)
            if input.restDays.contains(day) {
                input.poolDays.removeAll { $0 == day }
                input.liftDays.removeAll { $0 == day }
            }
            return
        }
        let taken = days(use)
        input.restDays.removeAll { taken.contains($0) }
    }

    private func toggled(_ day: Int, in days: [Int]) -> [Int] {
        days.contains(day) ? days.filter { $0 != day } : (days + [day]).weekdaysInOrder
    }

    // MARK: - About you

    func onGoalPressed(_ goal: PlanGoal) { input.goal = goal }
    func onRacedBeforePressed(_ isYes: Bool) { input.racedBefore = isYes }
    func onAfterBreakPressed(_ isYes: Bool) { input.afterBreak = isYes }
    func onWeakSportPressed(_ sport: PlanSport?) { input.weakSport = sport }

    func onCarefulPressed(_ sport: PlanSport) {
        if input.careful.contains(sport) { input.careful.removeAll { $0 == sport } } else { input.careful.append(sport) }
    }

    // MARK: - The plan

    /// "42 weeks"
    var weeksWords: String { String(localized: "\(season?.weeks.count ?? 0) weeks") }

    /// "260 hours of swimming, riding and running"
    var hoursWords: String {
        let hours = Int((Double(season?.weeks.reduce(0) { $0 + $1.minutes } ?? 0) / 60).rounded())
        if keepsAllThree { return String(localized: "\(hours) hours of swimming, riding and running") }
        return sports == [.run] ? String(localized: "\(hours) hours of running") : String(localized: "\(hours) hours of training")
    }

    var biggest: PlanWeek? { season?.weeks.max { $0.minutes < $1.minutes } }

    func longest(_ sport: PlanSport) -> Int { season?.weeks.map { $0.longest(sport) }.max() ?? 0 }

    /// What the answers leave short, each said once.
    var warnings: [PlanWarningWords] {
        guard let season else { return [] }
        let distance = season.mainRaces.first?.distance ?? .half
        var words = season.warnings.map { PlanWarningWords($0, leastWeeks: settings[distance].leastWeeks) }
        for warning in season.blocks.flatMap(\.warnings) { words.append(PlanWarningWords(warning)) }
        var seen: Set<String> = []
        return words.filter { seen.insert($0.id).inserted }
    }

    func onSavePressed() async {
        guard step == .summary, canGoOn, let userId = interactor.userId else { return }
        isSaving = true
        defer { isSaving = false }
        let record = TrainingPlanRecord(input, after: old, userId: userId, now: now())
        let isSaved = await router.saving("Start", for: interactor) {
            try await interactor.startRacePlan(record, on: today, because: .answers)
        }
        if isSaved { router.dismissEnvironment() }
    }
}

/// What a plan's answers leave short, and what would mend it.
struct PlanWarningWords: Identifiable, Equatable {
    let id: String
    let title: String
    let detail: String

    private init(id: String, title: String, detail: String) {
        self.id = id
        self.title = title
        self.detail = detail
    }

    init(_ warning: SeasonWarning, leastWeeks: Int) {
        switch warning {
        case .raceTooSoon:
            self.init(
                id: warning.rawValue, title: String(localized: "A race is too soon for a plan"),
                detail: String(localized: "It takes \(leastWeeks) weeks or more to build up to one.")
            )
        case .raceOutsidePlan:
            self.init(
                id: warning.rawValue, title: String(localized: "A race is outside the plan"),
                detail: String(localized: "The plan ends with your last main race, so this one changes nothing.")
            )
        }
    }

    init(_ warning: PlanWarning) {
        switch warning {
        case .longRunStaysShort:
            self.init(
                id: warning.rawValue, title: String(localized: "Your long run stays short for this race"),
                detail: String(localized: "More hours, or a longer run to start from, would take it further.")
            )
        case .longRideStaysShort:
            self.init(
                id: warning.rawValue, title: String(localized: "Your long ride stays short for this race"),
                detail: String(localized: "More hours, or a longer ride to start from, would take it further.")
            )
        case .hoursGrowFast:
            self.init(
                id: warning.rawValue, title: String(localized: "Your hours grow fast"),
                detail: String(localized: "A smaller biggest week would be gentler.")
            )
        case .hoursLeftOver:
            self.init(
                id: warning.rawValue, title: String(localized: "You have hours left over"),
                detail: String(localized: "The plan doesn’t need all the time you can give.")
            )
        case .fewPoolDays:
            self.init(
                id: warning.rawValue, title: String(localized: "Few days in the pool"),
                detail: String(localized: "Two a week or more would keep your swim moving.")
            )
        case .legDayNearLongRun:
            self.init(
                id: warning.rawValue, title: String(localized: "Your lifting is close to your long run"),
                detail: String(localized: "A lifting day earlier in the week leaves fresher legs.")
            )
        case .longDaysTogether:
            self.init(
                id: warning.rawValue, title: String(localized: "Your long ride and long run share a day"),
                detail: String(localized: "Apart, each one gets fresher legs.")
            )
        }
    }
}
