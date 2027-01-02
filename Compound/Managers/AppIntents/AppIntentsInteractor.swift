//
//  AppIntentsInteractor.swift
//  Compound
//
//  What the Siri / Shortcuts intents need from the app, and the sentences they answer with. The
//  intents themselves (`CompoundAppIntents.swift`) only fetch `AppIntentsBridge.interactor` and
//  hand over, so everything here is testable with a stub instead of a running app.
//

import Foundation

@MainActor
protocol AppIntentsInteractor: WorkoutStartInteractor {
    var mayKeepData: Bool { get }
    var currentUser: UserModel? { get }
    var workoutSessions: [WorkoutSessionModel] { get }
    var activeMesocycle: Mesocycle? { get }
    var activeMesocycleRun: MesocycleSchedule.Run? { get }
    var allWorkoutTemplates: [WorkoutTemplateModel] { get }
    /// A launch made for an intent shows no screen, so nothing else has read them yet.
    func openKeptLogs() async
    /// `microcycleIndex` is 1-based; nil for a template started on its own.
    func startWorkout(for template: WorkoutTemplateModel, in mesocycleId: String?, microcycleIndex: Int?) async throws
    func saveBodyMeasurement(bodyMeasurement: BodyMeasurementEntry) async throws
    func updateWeight(userId: String, weight: Double, weightUnitPreference: WeightUnitPreference) async throws
    func openWorkoutTracker()
}

extension CoreInteractor: AppIntentsInteractor {
    /// The widget's `compound://workout`, queued like a tapped push: on a cold launch the intent
    /// finishes before the tab bar exists, and the tab bar takes the link once it is signed in.
    func openWorkoutTracker() {
        pushManager.storePendingDeepLink(.workout)
        NotificationCenter.default.post(name: .pushNotification, object: nil)
    }
}

/// The one route from an intent into the running app. Set by `AppDelegate`, which runs before
/// any `perform()`, even on a launch made for an intent.
@MainActor
enum AppIntentsBridge {
    static var interactor: (any AppIntentsInteractor)?
}

enum AppIntentsError: LocalizedError, Equatable {
    case needsPermission
    case notSignedIn
    case workoutNotFound
    case weightOutOfRange
    case bodyFatOutOfRange

    var errorDescription: String? {
        switch self {
        case .needsPermission: return String(localized: "Open Compound and give your permission first.")
        case .notSignedIn: return String(localized: "Open Compound and sign in first.")
        case .workoutNotFound: return String(localized: "That workout isn't in your library any more.")
        case .weightOutOfRange: return String(localized: "That doesn't look like a body weight. Try again with a number between 20 and 400 kg.")
        case .bodyFatOutOfRange: return String(localized: "That doesn't look like a body fat. Try again with a number between 2 and 75%.")
        }
    }
}

// MARK: - Actions

extension AppIntentsInteractor {

    /// Somebody who is signed in and lets their data be kept.
    private func readyUser() throws -> UserModel {
        guard mayKeepData else { throw AppIntentsError.needsPermission }
        guard let currentUser else { throw AppIntentsError.notSignedIn }
        return currentUser
    }

    /// The library plus the active programme's day plans, which are not always saved as templates.
    /// First id wins, so a library template is preferred over its programme copy.
    var startableWorkoutTemplates: [WorkoutTemplateModel] {
        var seen = Set<String>()
        let mesocycle = activeMesocycle?.workoutTemplates.filter { !$0.exercises.isEmpty } ?? []
        return (allWorkoutTemplates + mesocycle).filter { seen.insert($0.id).inserted }
    }

    /// Starts `templateId` and asks for the tracker. An active session is kept, not replaced:
    /// a voice command should never throw away a half-logged workout.
    func startWorkoutFromIntent(templateId: String) async throws -> String {
        _ = try readyUser()
        if let active = activeSession {
            openWorkoutTracker()
            return AppIntentsPhrasing.alreadyInProgress(name: active.name)
        }
        guard let template = startableWorkoutTemplates.first(where: { $0.id == templateId }) else {
            throw AppIntentsError.workoutNotFound
        }
        let mesocycle = activeMesocycle
        let mesocycleId = mesocycle?.workoutTemplates.contains { $0.id == template.id } == true ? mesocycle?.id : nil
        let round = microcycleIndex(of: template, in: mesocycleId)
        try await startWorkout(
            for: template, in: mesocycleId, microcycleIndex: round,
            isDeloadCycle: lightDay(for: template.id, round: round, of: mesocycleId == nil ? nil : activeMesocycleRun?.mesocycle) != nil
        )
        openWorkoutTracker()
        return AppIntentsPhrasing.started(name: template.name)
    }

    /// The 1-based microcycle a programme day starts in: the first where it is still open, as on
    /// the Active Mesocycle screen, or the one under way when it is done in all of them. Nil for a
    /// template outside the programme.
    func microcycleIndex(of template: WorkoutTemplateModel, in mesocycleId: String?) -> Int? {
        guard let mesocycleId, let run = activeMesocycleRun, run.mesocycle.id == mesocycleId else { return nil }
        let progress = MesocycleSchedule.progress(of: run, sessions: workoutSessions)
        let open = progress.cycles.joined().first { $0.isOpenWorkout && $0.dayPlan.id == template.id }
        return (open?.cycleIndex ?? progress.currentCycleIndex) + 1
    }

    /// Writes the entry and the profile's current weight, as the Log Weight screen does.
    /// `unit` nil means the user's own preference.
    func logWeightFromIntent(value: Double, unit: WeightUnitPreference?, bodyFat: Double? = nil, date: Date = Date()) async throws -> String {
        let user = try readyUser()
        let unit = unit ?? user.submittedWeightUnitPreference ?? .kilograms
        let weightKg = UnitConversion.convertWeightToKg(value, from: unit)
        guard (20...400).contains(weightKg) else { throw AppIntentsError.weightOutOfRange }
        guard bodyFat.map(BodyFat.range.contains) ?? true else { throw AppIntentsError.bodyFatOutOfRange }
        try await saveBodyMeasurement(
            bodyMeasurement: BodyMeasurementEntry(authorId: user.userId, weightKg: weightKg, bodyFatPercentage: bodyFat, date: date)
        )
        try await updateWeight(userId: user.userId, weight: weightKg, weightUnitPreference: unit)
        return AppIntentsPhrasing.loggedWeight(value, unit: unit, bodyFat: bodyFat)
    }

    func workoutsThisWeek(now: Date = Date(), calendar: Calendar = .current) throws -> (count: Int, sentence: String) {
        let user = try readyUser()
        let count = CircleWeek.sessionCount(of: user.userId, inWeekOf: now, sessions: workoutSessions, calendar: calendar)
        return (count, AppIntentsPhrasing.workoutsThisWeek(count: count, goal: CircleWeek.goal(for: user)))
    }

    func nextWorkout(now: Date = Date(), calendar: Calendar = .current) throws -> (template: WorkoutTemplateModel?, sentence: String) {
        _ = try readyUser()
        guard let mesocycle = activeMesocycle else { return (nil, AppIntentsPhrasing.noMesocycle) }
        guard let item = MesocycleSchedule.todayItem(run: activeMesocycleRun, sessions: workoutSessions, now: now, calendar: calendar) else {
            return (nil, AppIntentsPhrasing.noMesocycle)
        }
        if item.dayPlan.exercises.isEmpty {
            return (nil, AppIntentsPhrasing.restDay(mesocycle: mesocycle.name))
        }
        if item.isCompleted {
            return (item.dayPlan, AppIntentsPhrasing.alreadyDone(name: item.dayPlan.name))
        }
        return (item.dayPlan, AppIntentsPhrasing.today(name: item.dayPlan.name, exercises: item.dayPlan.exercises.count))
    }
}

// MARK: - Phrasing

enum AppIntentsPhrasing {
    static var noMesocycle: String { String(localized: "You don't have an active mesocycle. Pick one in the Training tab.") }

    static func started(name: String) -> String { String(localized: "Starting \(name).") }

    static func alreadyInProgress(name: String) -> String {
        String(localized: "You already have \(name) in progress, so I've opened that instead.")
    }

    static func loggedWeight(_ value: Double, unit: WeightUnitPreference, bodyFat: Double? = nil) -> String {
        let weight = "\(value.formatted(.number.precision(.fractionLength(1)))) \(unit == .kilograms ? "kg" : "lb")"
        if let bodyFat { return String(localized: "Logged \(weight) and \(BodyFat.words(bodyFat)) body fat.") }
        return String(localized: "Logged \(weight).")
    }

    static func workoutsThisWeek(count: Int, goal: Int) -> String {
        if count == 0 { return String(localized: "You haven't trained yet this week. Your goal is \(goal).") }
        let done = String(localized: "\(count) workouts")
        let remaining = CircleWeek.remaining(sessions: count, goal: goal)
        if remaining == 0 { return String(localized: "You've done \(done) this week, so you've hit your goal of \(goal).") }
        return String(localized: "You've done \(done) this week, \(remaining) to go to hit your goal of \(goal).")
    }

    static func restDay(mesocycle: String) -> String { String(localized: "Today is a rest day in \(mesocycle).") }

    static func alreadyDone(name: String) -> String { String(localized: "You've already done today's workout, \(name).") }

    static func today(name: String, exercises: Int) -> String {
        String(localized: "Today's workout is \(name), \(String(localized: "\(exercises) exercises")).")
    }
}
