//
//  WorkoutSessionManager.swift
//  Compound
//
//  Created by Andrew Coyle on 24/09/2025.
//

import SwiftUI

@Observable
@MainActor
class WorkoutSessionManager {

    private let likeService: any WorkoutSessionLikeService
    private let keptPrivate: KeptPrivateAvailability
    private let activeSessionDraft: AccountDraft<WorkoutSessionModel>

    private let userWorkoutSessionSyncEngine: CollectionSyncEngine<WorkoutSessionModel>
    private let followingWorkoutSessionSyncEngine: CollectionGroupSyncEngine<WorkoutSessionModel>
    
    // MARK: - Observable State

    var activeSession: WorkoutSessionModel?

    /// The last session finished on this device, from the tracker or the Live Activity, so a
    /// tracker that finds its workout gone can tell a finish (show the summary) from a discard.
    private(set) var lastFinishedSession: WorkoutSessionModel?

    /// The last logged set the "Still training?" notification is counted from, so it is moved
    /// only when a set is logged, not on every keystroke.
    private var idleReminderAnchor: Date?

    var workoutSessions: [WorkoutSessionModel] {
        userWorkoutSessionSyncEngine.currentCollection
    }
    
    var followingWorkoutSessions: [WorkoutSessionModel] {
        followingWorkoutSessionSyncEngine.currentCollection
    }

    /// Whether the following feed has answered once since sign-in, so an empty feed can be told
    /// apart from one still loading. `startListening` returns once its bulk load has landed (or
    /// failed, so an offline launch does not spin forever); following nobody answers at once.
    private(set) var hasLoadedFollowingSessions = false

    // MARK: - Init

    init(
        likeService: any WorkoutSessionLikeService,
        activeWorkoutSessionPersistence: any LocalDocumentPersistence<WorkoutSessionModel>,
        userWorkoutSessionSyncEngine: CollectionSyncEngine<WorkoutSessionModel>,
        followingWorkoutSessionSyncEngine: CollectionGroupSyncEngine<WorkoutSessionModel>,
        keptPrivate: KeptPrivateAvailability? = nil
    ) {
        self.keptPrivate = keptPrivate ?? KeptPrivateAvailability(isReady: true)
        self.likeService = likeService
        self.activeSessionDraft = AccountDraft(
            persistence: activeWorkoutSessionPersistence,
            managerKey: Keys.activeWorkoutSessionManagerKey,
            owner: \.authorId
        )
        self.userWorkoutSessionSyncEngine = userWorkoutSessionSyncEngine
        self.followingWorkoutSessionSyncEngine = followingWorkoutSessionSyncEngine
        self.activeSession = activeSessionDraft.current
    }
    
    // MARK: - Lifecycle

    func signIn(userId: String, followingIds: [String] = []) async {
        restoreActiveSession(userId: userId)
        async let userWorkoutsSignIn: () = userWorkoutSessionSyncEngine.startListening { query in
            query.where("author_id", isEqualTo: userId)
        }

        await userWorkoutsSignIn
        await refreshFollowingSync(followingIds: followingIds)
    }

    func refreshFollowingSync(followingIds: [String]) async {
        guard !followingIds.isEmpty else {
            followingWorkoutSessionSyncEngine.stopListening()
            hasLoadedFollowingSessions = true
            return
        }
        await followingWorkoutSessionSyncEngine.startListening { query in
            FollowingQueries.sessions(query, followingIds: followingIds)
        }
        hasLoadedFollowingSessions = true
    }

    /// Assigned only when it differs, so a sign-in retried mid-workout does not disturb the tracker.
    private func restoreActiveSession(userId: String) {
        let session = activeSessionDraft.signIn(userId: userId)
        if session != activeSession { activeSession = session }
    }

    /// The workout under way is put aside for this account's next sign-in.
    func signOut() {
        activeSessionDraft.putAside()
        activeSession = nil
        lastFinishedSession = nil
        idleReminderAnchor = nil
        IdleWorkoutReminder.cancel()
        userWorkoutSessionSyncEngine.stopListening()
        followingWorkoutSessionSyncEngine.stopListening()
        hasLoadedFollowingSessions = false
    }

    /// Removes what a deleted account left on this device.
    func forgetDraft(userId: String) {
        activeSessionDraft.forget(userId: userId)
    }

    func updateActiveSession(_ session: WorkoutSessionModel) throws {
        try activeSessionDraft.save(session)
        self.activeSession = session
        rescheduleIdleReminder(for: session)
    }

    /// Every save of the active session comes through here, the phone's and the Live Activity's,
    /// so this is where "Still training?" follows the last logged set, or the start while there is none.
    private func rescheduleIdleReminder(for session: WorkoutSessionModel) {
        let lastLog = ActiveWorkout.latestCompletedSet(in: session.exercises)?.completedAt ?? session.dateCreated
        guard lastLog != idleReminderAnchor else { return }
        idleReminderAnchor = lastLog
        IdleWorkoutReminder.schedule(after: lastLog)
    }

    func endWorkoutSession(_ session: WorkoutSessionModel) async throws {
        try await self.saveWorkoutSession(session)
        lastFinishedSession = session
        try clearActiveSession()
    }
    
    func deleteActiveSession() throws {
        try clearActiveSession()
    }
    
    private func clearActiveSession() throws {
        try activeSessionDraft.save(nil)
        self.activeSession = nil
        idleReminderAnchor = nil
        IdleWorkoutReminder.cancel()
    }
    
    func getLastWorkoutSessionForTemplate(templateId: String) async throws -> WorkoutSessionModel? {
        let sessions = try await userWorkoutSessionSyncEngine.getDocumentsAsync { session in
            session.workoutTemplateId == templateId
        }
        return Self.wholeOrAny(sessions.sortedByKeyPath(keyPath: \.dateCreated, ascending: false)).first
    }

    /// Without the ten-minute and lighter ones, whose sets and weights say little about the whole workout.
    /// Where there is nothing else, their weights are still better than a blank.
    private static func wholeOrAny(_ sessions: [WorkoutSessionModel]) -> [WorkoutSessionModel] {
        let whole = sessions.filter(\.isWholeEffort)
        return whole.isEmpty ? sessions : whole
    }

    // MARK: - Write

    func saveWorkoutSession(_ session: WorkoutSessionModel) async throws {
        try await userWorkoutSessionSyncEngine.saveDocument(session)
    }

    /// Whether a workout can be kept from everyone else yet. Offer the choice only when it can.
    var canKeepWorkoutsPrivate: Bool { keptPrivate.isReady }

    /// Keeps a finished workout to its author, or shows it to friends again. Saves the copy given, so give it
    /// the newest.
    func setKeptPrivate(_ isKept: Bool, _ session: WorkoutSessionModel) async throws {
        var changed = session
        changed.isKeptPrivate = isKept ? true : nil
        try await KeptPrivateSessionService.$isSharing.withValue(!isKept) {
            try await userWorkoutSessionSyncEngine.saveDocument(changed)
        }
    }

    func deleteWorkoutSession(id: String) async throws {
        try await userWorkoutSessionSyncEngine.deleteDocument(id: id)
    }

    /// A field write rather than a save of the whole session, so it cannot undo an edit made on
    /// the summary while Strava was still processing.
    func setStravaActivityId(_ activityId: Int, sessionId: String) async throws {
        try await userWorkoutSessionSyncEngine.updateDocument(
            id: sessionId,
            data: [WorkoutSessionModel.CodingKeys.stravaActivityId.rawValue: activityId]
        )
    }

    /// The weekly streak as of finishing, for followers. A field write for the same reason.
    func setWeekStreakCount(_ weeks: Int, sessionId: String) async throws {
        try await userWorkoutSessionSyncEngine.updateDocument(
            id: sessionId,
            data: [WorkoutSessionModel.CodingKeys.weekStreakCount.rawValue: weeks]
        )
    }
    
    // MARK: - Read

    func getWorkoutSession(id: String) async throws -> WorkoutSessionModel {
        try await userWorkoutSessionSyncEngine.getDocumentAsync(id: id)
    }

    func getWorkoutSessions(ids: [String], limitTo: Int = 20) -> [WorkoutSessionModel] {
        let results = userWorkoutSessionSyncEngine.getDocuments(where: { ids.contains($0.id) })
        return Array(results.prefix(limitTo))
    }

    func getWorkoutSessionsByTemplateAndAuthor(templateId: String, authorId: String, limitTo: Int) async throws -> [WorkoutSessionModel] {
        try await userWorkoutSessionSyncEngine.getDocumentsAsync { query in
            query
                .where("workout_template_id", isEqualTo: templateId)
                .where("author_id", isEqualTo: authorId)
                .limit(to: limitTo)
        }
    }

    /// Anyone's sessions, newest first. The user engine's path is the *reader's* own
    /// `users/{uid}/workout_sessions`, so querying it for another author always came back empty; the
    /// following engine's remote reads the author's own. A private account the reader does not follow
    /// answers with none.
    /// The filter repeats the query's because the mock remote ignores query filters.
    func getWorkoutSessionsForAuthor(authorId: String, limitTo: Int = 20) async throws -> [WorkoutSessionModel] {
        try await followingWorkoutSessionSyncEngine.getDocumentsAsync { query in
            query
                .where("author_id", isEqualTo: authorId)
                .order(by: "date_created", descending: true)
                .limit(to: limitTo)
        }
        .filter { $0.authorId == authorId }
    }

    /// Anyone's sessions from `since` on, newest first. A count falls short for someone who trains often: thirty
    /// workouts are ten weeks at three a week, and six at five.
    func getWorkoutSessionsForAuthor(authorId: String, since: Date) async throws -> [WorkoutSessionModel] {
        try await followingWorkoutSessionSyncEngine.getDocumentsAsync { query in
            query
                .where("author_id", isEqualTo: authorId)
                .where("date_created", isGreaterThanOrEqualTo: since)
                .order(by: "date_created", descending: true)
        }
        .filter { $0.authorId == authorId && $0.dateCreated >= since }
    }

    /// One session by anyone, for a notification tap. Already-synced sessions (the reader's own and
    /// those of people they follow) answer straight away; anything else is read through the same
    /// remote as `getWorkoutSessionsForAuthor`. The filter repeats the query's because the mock remote ignores it.
    func fetchWorkoutSession(id: String, authorId: String) async throws -> WorkoutSessionModel {
        if let synced = (workoutSessions + followingWorkoutSessions).first(where: { $0.id == id }) {
            return synced
        }
        let found = try await followingWorkoutSessionSyncEngine.getDocumentsAsync { query in
            query
                .where("author_id", isEqualTo: authorId)
                .where("id", isEqualTo: id)
                .limit(to: 1)
        }
        .first { $0.id == id }
        guard let found else { throw URLError(.fileDoesNotExist) }
        return found
    }

    func likeSession(sessionId: String, authorId: String, userId: String) async throws {
        try await likeService.likeSession(sessionId: sessionId, authorId: authorId, userId: userId)
    }

    func unlikeSession(sessionId: String, authorId: String, userId: String) async throws {
        try await likeService.unlikeSession(sessionId: sessionId, authorId: authorId, userId: userId)
    }

    /// `inMesocycleId` narrows the search to one mesocycle's sessions; `nil` searches them
    /// all, which is what every caller wanted before `previousWorkoutReference` was honoured.
    func getLastCompletedSessionForTemplate(
        templateId: String,
        authorId: String,
        inMesocycleId: String? = nil
    ) async throws -> WorkoutSessionModel? {
        try await getLastCompletedSessionsForTemplate(
            templateId: templateId,
            authorId: authorId,
            inMesocycleId: inMesocycleId,
            limit: 1
        ).first
    }

    /// The last `limit` completed sessions for a template, most recent first.
    ///
    /// Smart progression needs more than one: a single missed session is a bad day, and only the
    /// second one in a row is a signal to deload.
    func getLastCompletedSessionsForTemplate(
        templateId: String,
        authorId: String,
        inMesocycleId: String? = nil,
        limit: Int = 3
    ) async throws -> [WorkoutSessionModel] {
        // Check the already-loaded collection first (current user's sessions)
        let cached = userWorkoutSessionSyncEngine.currentCollection
            .filter { $0.workoutTemplateId == templateId && $0.endedAt != nil && $0.deletedAt == nil }
            .filter { inMesocycleId == nil || $0.mesocycleId == inMesocycleId }
            .sorted { ($0.endedAt ?? .distantPast) > ($1.endedAt ?? .distantPast) }

        return Array(Self.wholeOrAny(cached).prefix(max(limit, 0)))
    }

    /// The last `limit` completed sessions that included a given exercise, whatever workout they
    /// were, most recent first.
    ///
    /// The template lookups above answer "when did I last do this workout"; this one answers "when
    /// did I last do this exercise", which is what `.anyExercise` means and what the other two
    /// scopes fall back to when the template has no history for the exercise.
    func getLastCompletedSessionsContainingExercise(
        exerciseTemplateId: String,
        authorId: String,
        inMesocycleId: String? = nil,
        limit: Int = 3
    ) async throws -> [WorkoutSessionModel] {
        let cached = userWorkoutSessionSyncEngine.currentCollection
            .filter { $0.endedAt != nil && $0.deletedAt == nil }
            .filter { $0.exercises.contains(where: { $0.templateId == exerciseTemplateId }) }
            .filter { inMesocycleId == nil || $0.mesocycleId == inMesocycleId }
            .sorted { ($0.endedAt ?? .distantPast) > ($1.endedAt ?? .distantPast) }

        return Array(Self.wholeOrAny(cached).prefix(max(limit, 0)))
    }
}

extension CoreInteractor {
    // MARK: WorkoutSessionManager

    var activeSession: WorkoutSessionModel? {
        workoutSessionManager.activeSession
    }
    
    func updateActiveSession(_ session: WorkoutSessionModel) throws {
        try workoutSessionManager.updateActiveSession(session)
    }

    /// The user's sessions, without the ones they deleted: a deleted workout is kept as a document
    /// marked `deletedAt`, and no screen counts it.
    var workoutSessions: [WorkoutSessionModel] {
        workoutSessionManager.workoutSessions.filter { $0.deletedAt == nil }
    }

    var followingWorkoutSessions: [WorkoutSessionModel] {
        workoutSessionManager.followingWorkoutSessions.filter { $0.deletedAt == nil }
    }

    var hasLoadedFollowingSessions: Bool {
        workoutSessionManager.hasLoadedFollowingSessions
    }

    /// Every session by `authorId` this device holds: the reader's own history, or what the
    /// following feed has synced of someone they follow.
    func workoutSessions(authoredBy authorId: String) -> [WorkoutSessionModel] {
        authorId == currentUser?.userId ? workoutSessions : followingWorkoutSessions.filter { $0.authorId == authorId }
    }

    var restEndTime: Date? {
        #if canImport(ActivityKit) && !targetEnvironment(macCatalyst)
        return hkWorkoutManager.restEndTime
        #else
        return nil
        #endif
    }

    /// When the rest on screen began, as its owner recorded it, wherever it was started.
    var restStartedAt: Date? {
        #if canImport(ActivityKit) && !targetEnvironment(macCatalyst)
        return hkWorkoutManager.restStartedAt
        #else
        return nil
        #endif
    }

    var lastFinishedSession: WorkoutSessionModel? {
        workoutSessionManager.lastFinishedSession
    }

    func endWorkoutSession(_ session: WorkoutSessionModel) async throws {
        try await workoutSessionManager.endWorkoutSession(session)
    }
    
    func saveWorkoutSession(_ session: WorkoutSessionModel) async throws {
        try await workoutSessionManager.saveWorkoutSession(session)
    }

    var canKeepWorkoutsPrivate: Bool { workoutSessionManager.canKeepWorkoutsPrivate }

    func setKeptPrivate(_ isKept: Bool, _ session: WorkoutSessionModel) async throws {
        try await workoutSessionManager.setKeptPrivate(isKept, session)
    }

    func deleteWorkoutSession(id: String) async throws {
        try await workoutSessionManager.deleteWorkoutSession(id: id)
    }

    func getWorkoutSession(id: String) async throws -> WorkoutSessionModel {
        try await workoutSessionManager.getWorkoutSession(id: id)
    }

    func getLastWorkoutSessionForTemplate(templateId: String) async throws -> WorkoutSessionModel? {
        try await workoutSessionManager.getLastWorkoutSessionForTemplate(templateId: templateId)
    }
    
    func getWorkoutSessions(ids: [String], limitTo: Int = 20) -> [WorkoutSessionModel] {
        workoutSessionManager.getWorkoutSessions(ids: ids, limitTo: limitTo)
    }

    func getWorkoutSessionsByTemplateAndAuthor(templateId: String, authorId: String, limitTo: Int) async throws -> [WorkoutSessionModel] {
        try await workoutSessionManager.getWorkoutSessionsByTemplateAndAuthor(templateId: templateId, authorId: authorId, limitTo: limitTo)
    }

    func getWorkoutSessionsForAuthor(authorId: String, limitTo: Int = 20) async throws -> [WorkoutSessionModel] {
        try await workoutSessionManager.getWorkoutSessionsForAuthor(authorId: authorId, limitTo: limitTo)
    }

    func fetchWorkoutSession(id: String, authorId: String) async throws -> WorkoutSessionModel {
        try await workoutSessionManager.fetchWorkoutSession(id: id, authorId: authorId)
    }

    /// From a day on, or when there are none since then, the last few: enough to show when they last trained.
    func fetchWorkoutSessions(authorId: String, since: Date) async throws -> [WorkoutSessionModel] {
        let found = try await workoutSessionManager.getWorkoutSessionsForAuthor(authorId: authorId, since: since)
        guard found.isEmpty else { return found }
        return try await workoutSessionManager.getWorkoutSessionsForAuthor(authorId: authorId, limitTo: 5)
    }

    func getLastCompletedSessionForTemplate(
        templateId: String,
        authorId: String,
        inMesocycleId: String? = nil
    ) async throws -> WorkoutSessionModel? {
        try await workoutSessionManager.getLastCompletedSessionForTemplate(
            templateId: templateId,
            authorId: authorId,
            inMesocycleId: inMesocycleId
        )
    }

    func getLastCompletedSessionsForTemplate(
        templateId: String,
        authorId: String,
        inMesocycleId: String? = nil,
        limit: Int = 3
    ) async throws -> [WorkoutSessionModel] {
        try await workoutSessionManager.getLastCompletedSessionsForTemplate(
            templateId: templateId,
            authorId: authorId,
            inMesocycleId: inMesocycleId,
            limit: limit
        )
    }

    func getLastCompletedSessionsContainingExercise(
        exerciseTemplateId: String,
        authorId: String,
        inMesocycleId: String? = nil,
        limit: Int = 3
    ) async throws -> [WorkoutSessionModel] {
        try await workoutSessionManager.getLastCompletedSessionsContainingExercise(
            exerciseTemplateId: exerciseTemplateId,
            authorId: authorId,
            inMesocycleId: inMesocycleId,
            limit: limit
        )
    }

    func likeSession(sessionId: String, authorId: String, userId: String) async throws {
        try await workoutSessionManager.likeSession(sessionId: sessionId, authorId: authorId, userId: userId)
        guard authorId != userId else { return }
        let actor = userManager.currentUser
        let notification = ActivityNotificationModel(
            id: "like_\(sessionId)_\(userId)",
            type: .like,
            actorId: userId,
            actorName: actor?.fullNameCalculated ?? "Someone",
            actorImageUrl: actor?.submittedProfileImage,
            sessionId: sessionId,
            sessionAuthorId: authorId,
            commentText: nil,
            dateCreated: .now,
            isRead: false
        )
        try? await activityNotificationManager.addNotification(notification, userId: authorId)
    }

    func unlikeSession(sessionId: String, authorId: String, userId: String) async throws {
        try await workoutSessionManager.unlikeSession(sessionId: sessionId, authorId: authorId, userId: userId)
        guard authorId != userId else { return }
        let notifId = "like_\(sessionId)_\(userId)"
        try? await activityNotificationManager.deleteNotification(id: notifId, userId: authorId)
    }

    func fetchComments(sessionId: String, sessionAuthorId: String) async throws -> [WorkoutSessionComment] {
        try await commentsManager.fetchComments(sessionId: sessionId, sessionAuthorId: sessionAuthorId)
    }

    func addComment(_ comment: WorkoutSessionComment, replyingTo parent: WorkoutSessionComment?) async throws {
        try await commentsManager.addComment(comment)
        for (recipient, notification) in comment.activityNotifications(parentAuthorId: parent?.authorId) {
            try? await activityNotificationManager.addNotification(notification, userId: recipient)
        }
    }

    func deleteComment(id: String) async throws {
        try await commentsManager.deleteComment(id: id)
    }
}
