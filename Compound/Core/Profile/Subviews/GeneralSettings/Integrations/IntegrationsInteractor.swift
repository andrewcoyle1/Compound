import SwiftUI

@MainActor
protocol IntegrationsInteractor: GlobalInteractor, SleepReading {
    var stravaAthlete: StravaAthlete? { get }
    var stravaPendingUploadCount: Int { get }
    var stravaBackfillCount: Int { get }
    func stravaAuthenticate() async throws
    func stravaDisconnect() async throws
    func stravaRefreshConnection() async
    func stravaQueueBackfill() -> Int
    func stravaSyncPendingUploads() async
    func stravaTestUpload() async throws
    var stravaLetGoAt: Date? { get }
    /// Workouts that are on Strava.
    var stravaPostedCount: Int { get }

    // MARK: - Apple Health
    var stepsHistory: [StepsModel] { get }
    func syncStepsFromHealthKit(fromScratch: Bool) async
    func canRequestHealthDataAuthorisation() -> Bool
    func requestHealthKitAuthorisation(for scope: HealthDataScope) async throws
}

extension CoreInteractor: IntegrationsInteractor {
    var stravaIsConnected: Bool { stravaManager.isConnected }
    var stravaAthlete: StravaAthlete? { stravaManager.athlete }
    var stravaPendingUploadCount: Int { stravaManager.pendingSessionIds.count }
    var stravaLetGoAt: Date? { stravaManager.letGoAt }
    var stravaPostedCount: Int { workoutSessions.count { $0.stravaActivityId != nil } }
    var stravaBackfillCount: Int { stravaManager.backfillCandidates.count }

    func stravaAuthenticate() async throws {
        try await stravaManager.authenticate()
    }

    func stravaDisconnect() async throws {
        try await stravaManager.disconnect()
    }

    /// Best-effort: offline, the last known state stands.
    func stravaRefreshConnection() async {
        try? await stravaManager.refreshConnection()
    }

    func stravaQueueBackfill() -> Int {
        stravaManager.queueBackfill()
    }

    func stravaSyncPendingUploads() async {
        await stravaManager.syncPendingUploads()
    }

    func stravaTestUpload() async throws {
        try await stravaManager.uploadTestActivity()
    }
}
