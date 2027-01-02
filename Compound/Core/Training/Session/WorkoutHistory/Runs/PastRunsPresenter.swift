//
//  PastRunsPresenter.swift
//  Compound
//

import SwiftUI

@MainActor
protocol PastRunsInteractor: GlobalInteractor {
    var currentUser: UserModel? { get }
    var workoutSessions: [WorkoutSessionModel] { get }
    func canRequestHealthDataAuthorisation() -> Bool
    func requestHealthKitAuthorisation(for scope: HealthDataScope) async throws
    func readHealthActivities() async throws -> [HealthActivity]
    func healthActivityChanges() -> AsyncStream<Void>
}

extension CoreInteractor: PastRunsInteractor { }

/// Runs, rides and swims, read from Apple Health each time. Only the choice to read them, and which copies are
/// really two runs, is kept, on this phone.
@Observable
@MainActor
final class PastRunsPresenter {
    private let interactor: PastRunsInteractor
    private let router: GlobalRouter
    private let defaults: UserDefaults
    private let calendar: Calendar
    private let locale: Locale

    enum Stage: Equatable {
        /// Not asked for yet.
        case connect
        case loading
        /// Health has none, and never had.
        case none
        /// There were some, and Health now gives us nothing.
        case stopped
        case failed
        case list
    }

    private(set) var isConnected: Bool
    private(set) var isConnecting = false
    private(set) var openId: UUID?
    /// "Only you see these" is open.
    var isShowingWhoSees = false

    private var activities: [HealthActivity]?
    private var hasFailed = false
    private var apart: Set<UUID>
    private var lastSeen: Date?

    init(
        interactor: PastRunsInteractor, router: GlobalRouter,
        defaults: UserDefaults = .standard, calendar: Calendar = .current, locale: Locale = .current
    ) {
        self.interactor = interactor
        self.router = router
        self.defaults = defaults
        self.calendar = calendar
        self.locale = locale
        let userId = interactor.currentUser?.userId ?? ""
        isConnected = Self.isConnected(userId, in: defaults)
        apart = Set((defaults.stringArray(forKey: Self.apartKey(userId)) ?? []).compactMap(UUID.init))
        lastSeen = defaults.object(forKey: Self.lastSeenKey(userId)) as? Date
    }

    /// Whether this account chose to have them read from Apple Health, on this phone.
    static func isConnected(_ userId: String, in defaults: UserDefaults = .standard) -> Bool {
        defaults.bool(forKey: connectedKey(userId))
    }

    private static func connectedKey(_ userId: String) -> String { "pastRuns.connected.\(userId)" }
    private static func apartKey(_ userId: String) -> String { "pastRuns.apart.\(userId)" }
    private static func lastSeenKey(_ userId: String) -> String { "pastRuns.lastSeen.\(userId)" }

    private var userId: String { interactor.currentUser?.userId ?? "" }

    // MARK: - What to show

    /// A device without Apple Health has none of this.
    var isOffered: Bool { interactor.canRequestHealthDataAuthorisation() }

    var stage: Stage {
        guard isConnected else { return .connect }
        guard let activities else { return hasFailed ? .failed : .loading }
        guard activities.isEmpty else { return .list }
        return lastSeen == nil ? .none : .stopped
    }

    private var log: HealthActivityLog {
        HealthActivityLog(activities: activities ?? [], workouts: interactor.workoutSessions, apart: apart)
    }

    func entries(in month: Date) -> [HealthActivityLog.Entry] {
        log.entries.filter { calendar.isDate($0.activity.start, equalTo: month, toGranularity: .month) }
    }

    /// Lifts aren't runs, so the month's count leaves them out.
    func count(of entries: [HealthActivityLog.Entry]) -> Int {
        entries.count { $0.activity.kind != .lift }
    }

    // MARK: - Words

    func title(_ activity: HealthActivity) -> String {
        let hour = calendar.component(.hour, from: activity.start)
        switch activity.kind {
        case .lift: return String(localized: "Weight Training")
        case .run:
            if hour < 12 { return String(localized: "Morning Run") }
            return hour < 17 ? String(localized: "Afternoon Run") : String(localized: "Evening Run")
        case .ride:
            if hour < 12 { return String(localized: "Morning Ride") }
            return hour < 17 ? String(localized: "Afternoon Ride") : String(localized: "Evening Ride")
        case .swim:
            if hour < 12 { return String(localized: "Morning Swim") }
            return hour < 17 ? String(localized: "Afternoon Swim") : String(localized: "Evening Swim")
        }
    }

    func day(_ activity: HealthActivity) -> String {
        activity.start.formatted(.dateTime.weekday(.wide).month(.abbreviated).day().locale(locale))
    }

    /// "6.2 km", "1,850 m" for a swim, or how long it took where there is no distance.
    func figure(_ activity: HealthActivity) -> String {
        guard let meters = activity.distanceMeters, meters > 0 else { return length(activity) }
        // A pool is counted in meters.
        if activity.kind == .swim, distanceUnit == .kilometers {
            return Format.distance(meters: meters, exerciseUnit: .meters, locale: locale)
        }
        return Format.distance(meters: meters, unit: distanceUnit, locale: locale)
    }

    /// "33 minutes, 45 m up, heart rate 151"
    func detail(_ activity: HealthActivity) -> String {
        var parts = [length(activity)]
        if let climbed = activity.climbedMeters, climbed >= 1 {
            let isMiles = distanceUnit == .miles
            let height = Int((isMiles ? climbed * Self.feetPerMeter : climbed).rounded())
            parts.append(isMiles ? String(localized: "\(height) ft up") : String(localized: "\(height) m up"))
        }
        if let beats = activity.heartRate { parts.append(String(localized: "heart rate \(Int(beats.rounded()))")) }
        return parts.joined(separator: ", ")
    }

    private static let feetPerMeter = 3.280_84

    private var distanceUnit: DistanceUnitPreference {
        SettingUnits(user: interactor.currentUser, locale: locale).distance
    }

    private func length(_ activity: HealthActivity) -> String {
        let minutes = max(1, Int((activity.duration / 60).rounded()))
        return Duration.seconds(minutes * 60)
            .formatted(.units(allowed: [.hours, .minutes], width: .wide).locale(locale))
    }

    var lastSeenWords: String? {
        lastSeen.map { $0.formatted(.dateTime.weekday(.wide).month(.abbreviated).day().locale(locale)) }
    }

    var workoutCount: Int { interactor.workoutSessions.count(where: \.isFinishedWorkout) }

    // MARK: - Reading

    /// Reads now, then again whenever Health changes, until the screen goes.
    func follow() async {
        guard isConnected, isOffered else { return }
        await read()
        for await _ in interactor.healthActivityChanges() {
            guard !Task.isCancelled else { return }
            await read()
        }
    }

    func read() async {
        do {
            let found = try await interactor.readHealthActivities()
            activities = found
            hasFailed = false
            if let latest = found.map(\.start).max() {
                lastSeen = latest
                defaults.set(latest, forKey: Self.lastSeenKey(userId))
            }
        } catch is CancellationError {
            return
        } catch {
            // What was read before stays on the screen.
            hasFailed = true
            interactor.trackEvent(eventName: "PastRuns_Read_Fail", parameters: error.eventParameters, type: .severe)
        }
    }

    // MARK: - Actions

    func onConnectPressed() async {
        guard !isConnecting else { return }
        isConnecting = true
        defer { isConnecting = false }
        interactor.trackEvent(eventName: "PastRuns_Connect", parameters: nil, type: .analytic)
        do {
            try await interactor.requestHealthKitAuthorisation(for: .runs)
            defaults.set(true, forKey: Self.connectedKey(userId))
            isConnected = true
        } catch {
            interactor.trackEvent(eventName: "PastRuns_Connect_Fail", parameters: error.eventParameters, type: .severe)
            router.showAlert(title: String(localized: "Unable to Access Apple Health"), error: error)
        }
    }

    func onEntryPressed(_ entry: HealthActivityLog.Entry) {
        interactor.playHaptic(option: .selection)
        openId = openId == entry.id ? nil : entry.id
    }

    /// "They're two runs": both are shown from now on.
    func onApartPressed(_ entry: HealthActivityLog.Entry) {
        interactor.playHaptic(option: .selection)
        apart.formUnion(entry.copies.map(\.id))
        defaults.set(apart.map(\.uuidString).sorted(), forKey: Self.apartKey(userId))
    }

    func onWhoSeesPressed() {
        interactor.playHaptic(option: .selection)
        isShowingWhoSees = true
    }

    func onOpenHealthPressed() {
        guard let url = URL(string: "x-apple-health://") else { return }
        UIApplication.shared.open(url)
    }
}
