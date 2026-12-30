//
//  WorkoutHistoryPresenter.swift
//  Compound
//
//  Created by Andrew Coyle on 20/10/2025.
//

import SwiftUI

/// A line of the history: a workout, or a run or ride that came from Strava.
enum PastWorkout: Identifiable, Equatable {
    case workout(WorkoutSessionModel)
    case strava(StravaImportedActivity)

    var id: String {
        switch self {
        case .workout(let session): session.id
        case .strava(let activity): "strava-\(activity.id)"
        }
    }

    var name: String {
        switch self {
        case .workout(let session): session.name
        case .strava(let activity): activity.name
        }
    }

    var date: Date {
        switch self {
        case .workout(let session): session.dateCreated
        case .strava(let activity): activity.startDate
        }
    }

    func matches(_ search: String) -> Bool {
        if name.localizedStandardContains(search) { return true }
        guard case .workout(let session) = self else { return false }
        return session.exercises.contains { $0.name.localizedStandardContains(search) }
    }
}

@Observable
@MainActor
class WorkoutHistoryPresenter {
    private let interactor: WorkoutHistoryInteractor
    private let router: WorkoutHistoryRouter

    private(set) var isLoading = false
    
    var currentUser: UserModel? {
        interactor.currentUser
    }
    
    var selectedSession: WorkoutSessionModel?

    /// The list is headed "Completed Workouts", so only finished workouts belong in it.
    ///
    /// `interactor.workoutSessions` is everything the sync engine holds, which includes the
    /// workout currently in progress (started sessions are saved straight away, with no
    /// `endedAt`), workouts deleted since, and rest days, which are sessions only so the mesocycle can count them done.
    var workoutSessions: [WorkoutSessionModel] {
        interactor.workoutSessions
            .filter(\.isFinishedWorkout)
            .sorted { ($0.dateCreated) > ($1.dateCreated) }
    }
    
    let calendar: Calendar
    let now: Date
    /// The month on the calendar, whose workouts are listed under it.
    private(set) var month: HabitMonth
    var searchText = ""
    /// "What did you do?" is open.
    var isAddingMissed = false

    init(
        interactor: WorkoutHistoryInteractor,
        router: WorkoutHistoryRouter,
        now: Date = Date(),
        calendar: Calendar = .current
    ) {
        self.interactor = interactor
        self.router = router
        self.now = now
        self.calendar = calendar
        month = HabitMonth(containing: now, now: now, calendar: calendar)
    }

    // MARK: - The calendar

    var weekdays: [String] {
        let names = calendar.veryShortStandaloneWeekdaySymbols
        return (0..<names.count).map { names[($0 + calendar.firstWeekday - 1) % names.count] }
    }

    var trainedDays: Set<Date> {
        Set(workoutSessions.map { calendar.startOfDay(for: $0.dateCreated) })
    }

    var isThisMonth: Bool { calendar.isDate(month.start, equalTo: now, toGranularity: .month) }

    func isToday(_ day: Date) -> Bool { calendar.isDate(day, inSameDayAs: now) }

    func isAhead(_ day: Date) -> Bool { day > now }

    func onMonthPressed(by months: Int) {
        guard let date = calendar.date(byAdding: .month, value: months, to: month.start), date <= now else { return }
        interactor.playHaptic(option: .selection)
        month = HabitMonth(containing: date, now: now, calendar: calendar)
    }

    /// Opens that day's workout, the last one when there were two.
    func onDayPressed(_ day: Date) {
        guard let session = workoutSessions.first(where: { calendar.isDate($0.dateCreated, inSameDayAs: day) }) else { return }
        open(session)
    }

    // MARK: - The list

    /// The month's workouts, or every one whose name or exercises match a search.
    var listed: [PastWorkout] {
        let search = searchText.trimmingCharacters(in: .whitespaces)
        let workouts = workoutSessions.map(PastWorkout.workout)
        let runs = interactor.stravaImportedActivities.map(PastWorkout.strava)
        return (workouts + runs)
            .filter { search.isEmpty ? calendar.isDate($0.date, equalTo: month.start, toGranularity: .month) : $0.matches(search) }
            .sorted { $0.date > $1.date }
    }

    /// "4,300 kg", or the distance of a run.
    func figure(of item: PastWorkout) -> String {
        switch item {
        case .workout(let session):
            let kilograms = session.exercises.flatMap(\.loggedWorkingSets).compactMap(\.volumeKg).reduce(0, +)
            let unit = interactor.currentUser?.submittedWeightUnitPreference ?? .kilograms
            guard kilograms > 0 else { return String(localized: "\(session.loggedSetCount) sets") }
            return Format.weight(kg: kilograms, unit: unit, maximumFractionDigits: 0)
        case .strava(let activity):
            return Format.distance(meters: activity.distance, unit: interactor.currentUser?.submittedDistanceUnitPreference ?? .kilometers)
        }
    }

    func detail(of item: PastWorkout) -> String {
        let day = item.date.formatted(.dateTime.weekday(.wide).month(.abbreviated).day())
        switch item {
        case .workout: return day
        case .strava: return String(localized: "\(day), only you see it")
        }
    }

    private func open(_ session: WorkoutSessionModel) {
        selectedSession = session
        router.showWorkoutSessionDetailView(delegate: WorkoutSessionDetailDelegate(workoutSession: session))
    }

    // MARK: - One that was never logged

    /// The workouts done lately, each once, the last time it was done.
    var usualWorkouts: [WorkoutSessionModel] {
        var seen: Set<String> = []
        return Array(workoutSessions.lazy.filter { seen.insert($0.name).inserted }.prefix(6))
    }

    func onAddMissedPressed() {
        interactor.playHaptic(option: .selection)
        isAddingMissed = true
    }

    /// Saved as done then, and opened so that what was different can be put right.
    func onMissedPicked(_ last: WorkoutSessionModel, at start: Date, isFilled: Bool) async {
        let missed = WorkoutFix.missed(like: last, at: start, isFilled: isFilled)
        guard WorkoutFix.canStart(at: start, duration: missed.activeDuration ?? 0, now: Date()) else { return }
        interactor.trackEvent(event: Event.addMissedStart)
        do {
            try await interactor.saveWorkoutSession(missed)
            interactor.trackEvent(event: Event.addMissedSuccess)
            interactor.playHaptic(option: .success)
            month = HabitMonth(containing: start, now: now, calendar: calendar)
            open(missed)
        } catch {
            interactor.trackEvent(event: Event.addMissedFail(error: error))
            router.showSimpleAlert(title: String(localized: "Unable to Save Workout"), subtitle: String(localized: "Please try again."))
        }
    }
    
    func onViewAppear() {
        interactor.trackScreenEvent(event: Event.onAppear)
    }
    
    func onViewDisappear() {
        interactor.trackEvent(event: Event.onDisappear)
    }

    func onWorkoutSessionPressed(session: WorkoutSessionModel, layoutMode: LayoutMode) {
        selectedSession = session
        router.showWorkoutSessionDetailView(delegate: WorkoutSessionDetailDelegate(workoutSession: session))
    }

    /// Manual retry from the empty state. Sessions arrive through a live sync engine, so this
    /// re-runs the remote sync rather than doing a one-off read; `isLoading` and the
    /// `syncSessions*` events were already declared here for it but never wired up.
    func onReloadPressed() {
        guard !isLoading else { return }

        interactor.trackEvent(event: Event.syncSessionsStart)
        isLoading = true

        Task {
            await interactor.syncAllRemoteDataIfLoggedIn()
            isLoading = false
            interactor.trackEvent(event: Event.syncSessionsSuccess)
        }
    }
    
}

extension WorkoutHistoryPresenter {
    enum Event: LoggableEvent {
        case onAppear
        case onDisappear
        case syncSessionsStart
        case syncSessionsSuccess
        case addMissedStart
        case addMissedSuccess
        case addMissedFail(error: Error)

        var eventName: String {
            switch self {
            case .onAppear:             return "WorkoutHistoryView_Appear"
            case .onDisappear:          return "WorkoutHistoryView_Disappear"
            case .syncSessionsStart:    return "WorkoutHistoryView_SyncSessions_Start"
            case .syncSessionsSuccess:  return "WorkoutHistoryView_SyncSessions_Success"
            case .addMissedStart:       return "WorkoutHistoryView_AddMissed_Start"
            case .addMissedSuccess:     return "WorkoutHistoryView_AddMissed_Success"
            case .addMissedFail:        return "WorkoutHistoryView_AddMissed_Fail"
            }
        }

        var parameters: [String: Any]? {
            switch self {
            case .addMissedFail(error: let error):
                return error.eventParameters
            default:
                return nil
            }
        }

        var type: LogType {
            switch self {
            case .addMissedFail:
                return .severe
            default:
                return .analytic
            }
        }
    }
}
