//
//  HabitSetUpPresenter.swift
//  Compound
//

import SwiftUI

@MainActor
protocol HabitSetUpInteractor: GlobalInteractor {
    var trainingHabit: TrainingHabit? { get }
    var currentUser: UserModel? { get }
    var workoutSessions: [WorkoutSessionModel] { get }
    func markTrainingDaysOffered()
    func setTrainingHabit(_ habit: TrainingHabit?) async throws
    func keepTrainingHabit() async
    func allowsReminders() async -> Bool
}

extension CoreInteractor: HabitSetUpInteractor { }

@MainActor
protocol HabitSetUpRouter: GlobalRouter {
    func showHabitSetUpPage(_ page: HabitSetUpPage, presenter: HabitSetUpPresenter)
    func dismissLastScreen()
}

extension CoreRouter: HabitSetUpRouter { }

enum HabitSetUpPage: Equatable {
    /// After a finished workout: would they like the next one to be easier to start?
    case offer
    case when
    /// How the days and the plan's order fit together.
    case queue
    case cueWords
    case who
    case identityWords
    /// Two in a row got away: is the moment itself wrong?
    case wrongTime
}

struct HabitSetUpDelegate {
    var page = HabitSetUpPage.when
    /// Opened again over a screen that shows the plan.
    var onDone: (() -> Void)?
}

/// Picking the days, the moment and who they are becoming, and changing any of them later.
@Observable
@MainActor
final class HabitSetUpPresenter {

    enum Identity: CaseIterable {
        case trainsWeekly, stronger, kids
    }

    enum WrongTimeChoice: Hashable {
        case cue(TrainingHabit.Cue), keep, fewerDays
    }

    let page: HabitSetUpPage
    /// There is a plan already, so each page saves on its own.
    let isEditing: Bool
    private(set) var days: Set<Int>
    private(set) var cue: String
    private(set) var minutes: Int
    /// Nil while the words are their own.
    private(set) var identity: Identity?
    private(set) var ownIdentity = ""
    var reminds: Bool
    private(set) var isSaving = false
    private(set) var choice: WrongTimeChoice
    /// What is being typed on one of the two pages for it.
    var draft = ""
    var draftTime: Date

    /// The minute they usually start, where there are enough workouts to tell.
    let usualMinutes: Int?
    private let interactor: HabitSetUpInteractor
    private let router: HabitSetUpRouter
    private let onDone: (() -> Void)?
    private let calendar: Calendar
    private let now: Date

    init(
        interactor: HabitSetUpInteractor, router: HabitSetUpRouter, delegate: HabitSetUpDelegate,
        now: Date = Date(), calendar: Calendar = .current
    ) {
        self.interactor = interactor
        self.router = router
        self.calendar = calendar
        self.now = now
        onDone = delegate.onDone
        page = delegate.page
        let starts = interactor.workoutSessions
            .filter { $0.isFinishedWorkout && $0.authorId == interactor.currentUser?.userId }.map(\.dateCreated)
        let usual = WeighInReminder.usualMinutes(starts, calendar: calendar)
        usualMinutes = usual
        let habit = interactor.trainingHabit
        isEditing = habit != nil
        if let habit {
            days = Set(habit.days)
            cue = habit.cue
            minutes = habit.minutes
            reminds = habit.reminds
            if habit.identityIsItsDays {
                identity = .trainsWeekly
            } else if habit.identity == Self.stronger {
                identity = .stronger
            } else if habit.identity == Self.kids {
                identity = .kids
            } else {
                ownIdentity = habit.identity ?? ""
            }
        } else {
            days = Self.spread(interactor.currentUser.map(CircleWeek.goal(for:)) ?? CircleWeek.defaultGoal)
            let nearest = usual.flatMap { usual in TrainingHabit.Cue.allCases.min { abs($0.minutes - usual) < abs($1.minutes - usual) } } ?? .afterWork
            cue = nearest.words
            minutes = nearest.minutes
            identity = .trainsWeekly
            reminds = true
        }
        draftTime = now
        choice = .keep
        if let first = otherCues.first { choice = .cue(first) }
    }

    func onViewAppear(_ page: HabitSetUpPage) {
        interactor.trackScreenEvent(event: Event.onAppear(page))
        // Seen is answered, so that it is never asked after every workout.
        if page == .offer { interactor.markTrainingDaysOffered() }
    }

    // MARK: - The offer

    /// Every workout they finished, and the one just finished, which may not be saved yet.
    var workoutCount: Int {
        max(1, interactor.workoutSessions.count { $0.isFinishedWorkout && $0.authorId == interactor.currentUser?.userId })
    }

    var offerTitle: String {
        workoutCount == 1 ? String(localized: "Your first workout is done") : String(localized: "That's \(workoutCount) workouts")
    }

    // MARK: - The days

    /// A rest day between them where there is room for one.
    private static func spread(_ count: Int) -> Set<Int> {
        switch count {
        case 1: [1]
        case 2: [1, 4]
        case 3: [1, 3, 5]
        case 4: [1, 2, 4, 5]
        default: Set(1...min(max(count, 5), 7))
        }
    }

    /// The days as they are picked, from the first day of their own week.
    var weekdays: [Int] {
        let first = (calendar.firstWeekday + 5) % 7
        return (0..<7).map { ($0 + first) % 7 + 1 }
    }

    /// "M", and "Monday" aloud.
    func letter(_ day: Int) -> String { calendar.veryShortWeekdaySymbols[day % 7] }
    func name(_ day: Int) -> String { calendar.weekdaySymbols[day % 7] }

    /// One day always stays: none is stopping, which has its own button.
    func onDayPressed(_ day: Int) {
        if days.contains(day) {
            guard days.count > 1 else { return }
            days.remove(day)
        } else {
            days.insert(day)
        }
        interactor.playHaptic(option: .selection)
    }

    // MARK: - The moment

    var isOwnCue: Bool { !TrainingHabit.Cue.allCases.contains { $0.words == cue } }

    func isPicked(_ cue: TrainingHabit.Cue) -> Bool { cue.words == self.cue }

    func onCuePressed(_ picked: TrainingHabit.Cue) {
        cue = picked.words
        minutes = picked.minutes
        interactor.playHaptic(option: .selection)
    }

    /// Everything picked so far, as it will be kept.
    var habit: TrainingHabit {
        TrainingHabit(days: Array(days), cue: cue, minutes: minutes, identity: identityWords, reminds: reminds)
    }

    /// "on Mon, Wed, and Fri"
    var daysText: String {
        days.count == 7 ? habit.dayNames(calendar: calendar) : String(localized: "on \(habit.dayNames(calendar: calendar))")
    }

    var timeText: String { habit.timeText(calendar: calendar) }

    func onOwnCuePressed() {
        draft = isOwnCue ? cue : ""
        draftTime = TrainingHabit.date(minutes, on: now, calendar: calendar)
        router.showHabitSetUpPage(.cueWords, presenter: self)
    }

    var trimmedDraft: String { draft.trimmingCharacters(in: .whitespacesAndNewlines) }

    func onCueWordsDone() {
        guard !trimmedDraft.isEmpty else { return }
        cue = String(trimmedDraft.prefix(TrainingHabit.mostCueCharacters))
        minutes = calendar.component(.hour, from: draftTime) * 60 + calendar.component(.minute, from: draftTime)
        router.dismissLastScreen()
    }

    // MARK: - Who

    private static var stronger: String { String(localized: "who gets a little stronger") }
    private static var kids: String { String(localized: "who can keep up with the kids") }

    func words(_ identity: Identity) -> String {
        switch identity {
        case .trainsWeekly: TrainingHabit.trainsWeekly(days.count)
        case .stronger: Self.stronger
        case .kids: Self.kids
        }
    }

    func detail(_ identity: Identity) -> String {
        switch identity {
        case .trainsWeekly: String(localized: "the plan you just made")
        case .stronger: String(localized: "one workout after another")
        case .kids: String(localized: "for years yet")
        }
    }

    private var identityWords: String? { identity.map(words) ?? (ownIdentity.isEmpty ? nil : ownIdentity) }

    /// Their own words, while those are picked.
    var pickedOwnIdentity: String? { identity == nil && !ownIdentity.isEmpty ? ownIdentity : nil }

    func onIdentityPressed(_ picked: Identity) {
        identity = picked
        interactor.playHaptic(option: .selection)
    }

    func onOwnIdentityPressed() {
        draft = ownIdentity.isEmpty ? String(localized: "who", comment: "Starts the person's own words: someone who ...") + " " : ownIdentity
        router.showHabitSetUpPage(.identityWords, presenter: self)
    }

    func onIdentityWordsDone() {
        guard !trimmedDraft.isEmpty else { return }
        ownIdentity = String(trimmedDraft.prefix(TrainingHabit.mostIdentityCharacters))
        identity = nil
        router.dismissLastScreen()
    }

    // MARK: - When the moment may be wrong

    /// The offered moments that aren't theirs, the nearest to when they usually train first.
    var otherCues: [TrainingHabit.Cue] {
        let others = TrainingHabit.Cue.allCases.filter { $0.words != cue && $0 != .schoolRun }
        guard let usualMinutes else { return others }
        return others.sorted { abs($0.minutes - usualMinutes) < abs($1.minutes - usualMinutes) }
    }

    func detail(ofOther cue: TrainingHabit.Cue) -> String {
        guard let usualMinutes, cue == otherCues.first, abs(cue.minutes - usualMinutes) <= 90 else {
            return TrainingHabit.timeText(cue.minutes, calendar: calendar)
        }
        return String(localized: "you often trained at \(TrainingHabit.timeText(usualMinutes, calendar: calendar))")
    }

    var offersFewerDays: Bool { days.count > 1 }

    func onChoicePressed(_ picked: WrongTimeChoice) {
        choice = picked
        interactor.playHaptic(option: .selection)
    }

    func onWrongTimeDone() async {
        switch choice {
        case .cue(let picked):
            cue = picked.words
            minutes = picked.minutes
            await save()
        case .keep:
            guard !isSaving else { return }
            isSaving = true
            defer { isSaving = false }
            await interactor.keepTrainingHabit()
            finish()
        case .fewerDays:
            router.showHabitSetUpPage(.when, presenter: self)
        }
    }

    // MARK: - Moving on

    func onPickDaysPressed() { router.showHabitSetUpPage(.when, presenter: self) }

    func onNotNowPressed() {
        interactor.trackEvent(event: Event.notNow)
        router.dismissEnvironment()
    }

    func onQueuePressed() { router.showHabitSetUpPage(.queue, presenter: self) }

    func onQueueDone() { router.dismissLastScreen() }

    func onWhenDone() async {
        if isEditing { await save() } else { router.showHabitSetUpPage(.who, presenter: self) }
    }

    /// The days are kept even when a notification can't be shown; the switch goes off and says why.
    func save() async {
        guard !isSaving else { return }
        isSaving = true
        defer { isSaving = false }
        if reminds, await !interactor.allowsReminders() {
            reminds = false
            router.showSimpleAlert(
                title: String(localized: "Notifications Are Off"),
                subtitle: String(localized: "Turn them on for Compound in iPhone Settings, then try again.")
            )
            return
        }
        do {
            try await interactor.setTrainingHabit(habit)
        } catch {
            fail(error)
            return
        }
        interactor.trackEvent(event: Event.saved(reminds: reminds))
        finish()
    }

    func onStopPressed() async {
        guard !isSaving else { return }
        isSaving = true
        defer { isSaving = false }
        do {
            try await interactor.setTrainingHabit(nil)
        } catch {
            fail(error)
            return
        }
        interactor.trackEvent(event: Event.stopped)
        finish()
    }

    private func finish() {
        interactor.playHaptic(option: .success)
        onDone?()
        router.dismissEnvironment()
    }

    private func fail(_ error: Error) {
        interactor.trackEvent(event: Event.saveFail(error))
        router.showAlert(title: String(localized: "Unable to Save Your Days"), error: error)
    }

    enum Event: LoggableEvent {
        case onAppear(HabitSetUpPage)
        case notNow
        case saved(reminds: Bool)
        case stopped
        case saveFail(Error)

        var eventName: String {
            switch self {
            case .onAppear: "HabitSetUpView_Appear"
            case .notNow: "HabitSetUpView_NotNow_Press"
            case .saved: "HabitSetUpView_Save_Success"
            case .stopped: "HabitSetUpView_Stop_Success"
            case .saveFail: "HabitSetUpView_Save_Fail"
            }
        }

        var parameters: [String: Any]? {
            switch self {
            case .onAppear(let page): ["page": String(describing: page)]
            case .saved(let reminds): ["is_on": reminds]
            case .saveFail(let error): error.eventParameters
            case .notNow, .stopped: nil
            }
        }

        var type: LogType {
            if case .saveFail = self { return .severe }
            return .analytic
        }
    }
}
