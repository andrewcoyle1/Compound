//
//  AfterWorkoutPresenter.swift
//  Compound
//

import SwiftUI

@MainActor
protocol AfterWorkoutInteractor: GlobalInteractor, TrainingBreaking, LightDayReading {
    var offersTrainingDays: Bool { get }
    /// The bar shared with friends.
    var currentUser: UserModel? { get }
    var followingUsers: [UserModel] { get }
    var privateUserSettings: PrivateUserSettings { get }
    var workoutSessions: [WorkoutSessionModel] { get }
    var followingWorkoutSessions: [WorkoutSessionModel] { get }
    func wholeWorkout(after session: WorkoutSessionModel) async -> (exercise: String, detail: String)?
}

extension CoreInteractor: AfterWorkoutInteractor { }

@MainActor
protocol AfterWorkoutRouter: GlobalRouter {
    func pushHabitOffer()
}

extension CoreRouter: AfterWorkoutRouter { }

struct AfterWorkoutDelegate {
    let after: AfterWorkout
}

/// The plate goes on, then whatever it brought with it, one at a time.
@Observable
@MainActor
final class AfterWorkoutPresenter {

    let after: AfterWorkout
    private(set) var place = 0
    /// After a lighter day, what the whole workout takes up at: "Squat" at "100 kg × 6".
    private(set) var whole: (exercise: String, detail: String)?
    /// The workout was made lighter for its day, and not by its round.
    let isLighterDay: Bool
    /// The day back, for someone who trained on their break.
    let breakUntil: Date?

    private let interactor: AfterWorkoutInteractor
    private let router: AfterWorkoutRouter

    init(interactor: AfterWorkoutInteractor, router: AfterWorkoutRouter, delegate: AfterWorkoutDelegate) {
        self.interactor = interactor
        self.router = router
        after = delegate.after
        breakUntil = interactor.breakUntil
        isLighterDay = delegate.after.session.isDeload == true && interactor.lighterAsk.map { ask in
            ask.covers(
                templateId: delegate.after.session.workoutTemplateId ?? "", round: ask.round,
                mesocycleId: delegate.after.session.mesocycleId, now: delegate.after.session.dateCreated
            )
        } == true
    }

    var step: AfterWorkout.Step { after.steps[place] }

    private var next: AfterWorkout.Step? {
        after.steps.indices.contains(place + 1) ? after.steps[place + 1] : nil
    }

    func onViewAppear() {
        interactor.trackScreenEvent(event: Event.onAppear)
        interactor.playHaptic(option: .success)
        Task { await interactor.refreshFriendStatuses() }
    }

    func onWholeTask() async { whole = await interactor.wholeWorkout(after: after.session) }

    /// On the first page, where the break is asked about.
    var asksAboutBreak: Bool { step == .bar && breakUntil != nil }

    func onBackPressed() {
        Task {
            do {
                try await interactor.endBreak()
            } catch {
                interactor.trackEvent(event: Event.endBreakFail(error: error))
            }
        }
        onNextPressed()
    }

    func onNextPressed() {
        guard next == nil else {
            withReducedMotionAnimation(.plate) { place += 1 }
            interactor.playHaptic(option: .success)
            interactor.trackEvent(event: Event.step(step))
            return
        }
        if interactor.offersTrainingDays {
            router.pushHabitOffer()
        } else {
            router.dismissEnvironment()
        }
    }

    // MARK: - Words

    private var streak: WeeklyStreak { after.streak }

    var goalText: String { String(localized: "of \(streak.goal) workouts") }
    var barSpoken: String { "\(streak.sessionsThisWeek) \(goalText)" }

    var barTitle: String {
        if after.isWeekDone { return String(localized: "That's your week") }
        if after.isShort { return String(localized: "A small plate. It counts.") }
        return streak.sessionsThisWeek == 1 ? String(localized: "The first one is on") : String(localized: "Another one on")
    }

    var barDetail: String? {
        guard after.isWeekDone else { return String(localized: "\(streak.sessionsRemaining) more make your week.") }
        if isLighterDay { return String(localized: "A lighter day fills it like any other.") }
        return after.identity.map { String(localized: "You're someone \($0).") }
    }

    /// "Next Leg Day: Squat at 100 kg × 6"
    var wholeTitle: String? {
        whole.map { String(localized: "Next \(after.session.name): \($0.exercise) at \($0.detail)") }
    }

    /// "4 sets in 10 minutes"
    var sessionNote: (title: String, detail: String) {
        let sets = Format.sets(Double(after.session.loggedSetCount))
        let minutes = max(1, Int(((after.session.activeDuration ?? 0) / 60).rounded()))
        let summary = String(localized: "\(sets) in \(minutes) minutes")
        if after.isShort {
            return (
                String(localized: "It fills 1 of your \(streak.goal), like any other"),
                String(localized: "Saved as short: \(summary).")
            )
        }
        return (summary, isLighterDay ? String(localized: "\(after.session.name), lighter") : after.session.name)
    }

    var weeksText: String { streak.weeks == 1 ? String(localized: "week on the bar") : String(localized: "weeks in a row") }

    /// "2 whole and 1 short"
    var weekDetail: String {
        let short = after.plates.count(where: \.isShort)
        guard short > 0 else { return String(localized: "All of them whole") }
        let whole = after.plates.count - short
        return whole == 0 ? String(localized: "Short ones, and they count") : String(localized: "\(whole) whole and \(short) short")
    }

    var weekIdentity: String? {
        after.identity.map { String(localized: "You're someone \($0). You did it again.") }
    }

    var sparesText: String { String(localized: "\(streak.spares) spare weeks") }

    var sparesDetail: String {
        streak.weeksToNextSpare.map { String(localized: "The next comes at \(streak.weeks + $0) weeks.") }
            ?? String(localized: "Two is the most you can hold.")
    }

    var milestoneDetail: String? {
        after.identity.map { String(localized: "You said you were becoming someone \($0). You are.") }
    }

    var actionTitle: String {
        switch (step, next) {
        case (.bar, .week?): String(localized: "See Your Week")
        case (.week, .spare?): String(localized: "See What You Earned")
        case (_, .milestone?): String(localized: "A New Plate")
        case (.spare, _): String(localized: "Keep It")
        case (.milestone, _): String(localized: "Rack It")
        default: String(localized: "Done")
        }
    }

    // MARK: - The friends' bar

    /// Nil with no friend on it.
    var friendsBar: FriendsBar? {
        // Away, the reader's plates are off it.
        guard breakUntil == nil, let reader = interactor.currentUser else { return nil }
        // The workout may still be on its way into the saved ones.
        let sessions = interactor.workoutSessions.filter { $0.id != after.session.id } + [after.session] + interactor.followingWorkoutSessions
        let friends = SharedBar.friends(
            from: SharedBar.whoFollowBack(reader, among: interactor.followingUsers).filter { interactor.friendAwayUntil($0.userId) == nil },
            settings: interactor.privateUserSettings, sessions: sessions
        )
        guard !friends.isEmpty else { return nil }
        let bar = SharedBar.make(users: friends + [reader], readerId: reader.userId, sessions: sessions, inWeekOf: after.session.dateCreated)
        return FriendsBar(bar: bar, session: after.session, friends: friends)
    }

    enum Event: LoggableEvent {
        case onAppear
        case step(AfterWorkout.Step)
        case endBreakFail(error: Error)

        var eventName: String {
            switch self {
            case .onAppear: "AfterWorkoutView_Appear"
            case .step: "AfterWorkoutView_Step"
            case .endBreakFail: "AfterWorkoutView_EndBreak_Fail"
            }
        }

        var parameters: [String: Any]? {
            if case .endBreakFail(let error) = self { return error.eventParameters }
            guard case .step(let step) = self else { return nil }
            switch step {
            case .bar: return ["step": "bar"]
            case .week: return ["step": "week"]
            case .spare: return ["step": "spare"]
            case .milestone: return ["step": "milestone"]
            }
        }

        var type: LogType {
            if case .endBreakFail = self { return .severe }
            return .analytic
        }
    }
}
