//
//  RunsMomentScreen.swift
//  Compound
//
//  Runs and rides at one moment, for screenshots and previews. Nothing is read from Apple Health.
//

import SwiftUI

/// Named by the launch argument that opens it, which `scripts/screenshots.sh` finds here.
enum RunsMoment: String, CaseIterable {
    case connect = "STARTSCREEN_RUNS_CONNECT"
    case list = "STARTSCREEN_RUNS_LIST"
    case twice = "STARTSCREEN_RUNS_TWICE"
    case lift = "STARTSCREEN_RUNS_LIFT"
    case none = "STARTSCREEN_RUNS_NONE"
    case stopped = "STARTSCREEN_RUNS_STOPPED"
    case whoSees = "STARTSCREEN_RUNS_WHO_SEES"
}

struct RunsMomentScreen: View {
    let builder: CoreBuilder
    let router: AnyRouter
    let moment: RunsMoment

    @State private var runs: PastRunsPresenter?

    var body: some View {
        let coreRouter = CoreRouter(router: router, builder: builder)
        if let runs {
            WorkoutHistoryView(presenter: history(router: coreRouter), runs: runs)
        } else {
            ProgressView().task { await prepare(router: coreRouter) }
        }
    }

    private func history(router: CoreRouter) -> WorkoutHistoryPresenter {
        let presenter = WorkoutHistoryPresenter(interactor: builder.interactor, router: router)
        presenter.tab = .runs
        return presenter
    }

    private func prepare(router: CoreRouter) async {
        guard runs == nil else { return }
        let sample = RunsSample(base: builder.interactor, moment: moment)
        let defaults = UserDefaults(suiteName: "runs-moment") ?? .standard
        defaults.removePersistentDomain(forName: "runs-moment")
        let presenter = PastRunsPresenter(interactor: sample, router: router, defaults: defaults)
        if moment != .connect { await presenter.onConnectPressed() }
        await presenter.read()
        if moment == .stopped {
            sample.activities = []
            await presenter.read()
        }
        let opened = presenter.entries(in: .now).first { entry in
            switch moment {
            case .twice: !entry.copies.isEmpty
            case .lift: entry.activity.kind == .lift
            default: false
            }
        }
        if let opened { presenter.onEntryPressed(opened) }
        presenter.isShowingWhoSees = moment == .whoSees
        runs = presenter
    }
}

@MainActor
private final class RunsSample: PastRunsInteractor {
    private let base: CoreInteractor
    var activities: [HealthActivity] = []

    var currentUser: UserModel? { base.currentUser }
    var workoutSessions: [WorkoutSessionModel] { base.workoutSessions }

    init(base: CoreInteractor, moment: RunsMoment) {
        self.base = base
        guard moment != .none else { return }
        // An hour apart from now, so that every one is in the month on the screen.
        activities = [
            Self.activity(.run, minutesAgo: 60, minutes: 33, meters: 6_200, climbed: 45, beats: 151, source: "Watch"),
            Self.activity(.run, minutesAgo: 59, minutes: 33, meters: 6_180, source: "Strava"),
            Self.activity(.ride, minutesAgo: 240, minutes: 62, meters: 32_400, climbed: 310, beats: 134, source: "Watch"),
            Self.activity(.swim, minutesAgo: 330, minutes: 41, meters: 1_850, source: "Watch"),
            Self.activity(.lift, minutesAgo: 420, minutes: 51, beats: 112, source: "Watch"),
            Self.activity(.run, minutesAgo: 600, minutes: 26, meters: 4_800, climbed: 20, beats: 142, source: "Watch")
        ]
    }

    private static func activity(
        _ kind: HealthActivity.Kind, minutesAgo: Double, minutes: Double,
        meters: Double? = nil, climbed: Double? = nil, beats: Double? = nil, source: String
    ) -> HealthActivity {
        let start = Date.now.addingTimeInterval(-minutesAgo * 60)
        return HealthActivity(
            id: UUID(), kind: kind, start: start, end: start.addingTimeInterval(minutes * 60), duration: minutes * 60,
            distanceMeters: meters, climbedMeters: climbed, heartRate: beats, source: source
        )
    }

    func canRequestHealthDataAuthorisation() -> Bool { true }
    func requestHealthKitAuthorisation(for scope: HealthDataScope) async throws { }
    func readHealthActivities() async throws -> [HealthActivity] { activities }
    func healthActivityChanges() -> AsyncStream<Void> { AsyncStream { $0.finish() } }

    func trackEvent(eventName: String, parameters: [String: Any]?, type: LogType) { }
    func trackEvent(event: AnyLoggableEvent) { }
    func trackEvent(event: LoggableEvent) { }
    func trackScreenEvent(event: LoggableEvent) { }
    func playHaptic(option: HapticOption) { }
    func showAppToast(_ toast: AppToast) { }
}

#Preview("List") {
    RouterView { router in
        RunsMomentScreen(builder: CoreBuilder(interactor: CoreInteractor(container: DevPreview.shared.container())), router: router, moment: .list)
    }
}

#Preview("Connect") {
    RouterView { router in
        RunsMomentScreen(builder: CoreBuilder(interactor: CoreInteractor(container: DevPreview.shared.container())), router: router, moment: .connect)
    }
}
