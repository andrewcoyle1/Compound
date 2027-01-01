//
//  LiveFirestoreTests.swift
//  CompoundUnitTests
//
//  Saving with no connection, against the development Firebase and its deployed rules. Skipped
//  unless asked for: docs/specs/swiftui/building.md, "Tests against the development Firebase".
//

@preconcurrency import FirebaseFirestore
import Foundation
import Testing
@testable import Compound

@MainActor
@Suite("Live Firestore", .serialized, .enabled(if: LiveFirebase.mode != nil))
struct LiveFirestoreTests {

    private struct Saved: Codable {
        var session: WorkoutSessionModel
        var comment: WorkoutSessionComment
        var workoutId: String
        var mealId: String
        var weighInId: String
    }

    /// Everything a person might do on a train: like, comment, follow, finish a workout, log a meal
    /// and a weigh-in. Each has to return at once.
    private func saveEverything(on app: LiveFirebase.App, as live: LiveFirebase, about session: WorkoutSessionModel) async throws -> Saved {
        let workout = WorkoutSessionModel(authorId: live.reader, name: "Offline", dateCreated: Date(), endedAt: Date(), exercises: [])
        let meal = MealLogModel(authorId: live.reader, dayKey: Date().dayKey, date: Date(), items: [])
        let weighIn = BodyMeasurementEntry(authorId: live.reader, weightKg: 80, date: Date())
        let comment = WorkoutSessionComment(
            id: UUID().uuidString, sessionId: session.id, sessionAuthorId: live.friend, authorId: live.reader, authorName: "Me",
            authorImageUrl: nil, text: "From a train", dateCreated: Date()
        )
        let started = ContinuousClock.now
        try await app.interactor.likeSession(sessionId: session.id, authorId: live.friend, userId: live.reader)
        try await app.interactor.addComment(comment, replyingTo: nil)
        try await app.sessions.saveWorkoutSession(workout)
        try await app.meals.saveMeal(meal)
        try await app.measurements.saveBodyMeasurement(bodyMeasurement: weighIn)
        #expect(started.duration(to: .now) < .seconds(2), "A save waited for the server")
        // Its writes are first; the feed reload after them may take longer.
        try await app.interactor.followUser(userId: live.friend)
        return Saved(session: session, comment: comment, workoutId: workout.id, mealId: meal.id, weighInId: weighIn.id)
    }

    private func expectOnServer(_ saved: Saved, _ live: LiveFirebase) async throws {
        let session = try await live.onServer("users/\(live.friend)/workout_sessions/\(saved.session.id)")
        #expect(session?["liked_by_user_ids"] as? [String] == [live.reader])
        #expect(try await live.onServer("workout_session_comments/\(saved.comment.id)")?["text"] as? String == saved.comment.text)
        for id in ["like_\(saved.session.id)_\(live.reader)", "comment_\(saved.comment.id)", "follow_\(live.reader)"] {
            #expect(try await live.onServer("users/\(live.friend)/notifications/\(id)") != nil, "No notification \(id)")
        }
        let following = try await live.myProfileOnServer()?["following_ids"] as? [String]
        #expect(following?.contains(live.friend) == true)
        #expect(try await live.mineOnServer("workout_sessions/\(saved.workoutId)") != nil)
        #expect(try await live.mineOnServer("meal_logs/\(saved.mealId)") != nil)
        #expect(try await live.mineOnServer("body_measurements/\(saved.weighInId)") != nil)
    }

    /// Asked as a query naming the workout's author: the rules refuse a comment that isn't there, read by its id.
    private func commentsOnServer(about session: WorkoutSessionModel, _ live: LiveFirebase) async throws -> [String] {
        try await live.friendsFirestore.collection("workout_session_comments")
            .whereField("session_author_id", isEqualTo: session.authorId)
            .whereField("session_id", isEqualTo: session.id)
            .getDocuments(source: .server).documents.map(\.documentID)
    }

    // MARK: - One launch

    @Test("Everything saved offline is kept, and reaches the server on reconnecting", .enabled(if: LiveFirebase.mode == "1"))
    func savedOffline() async throws {
        let live = try await LiveFirebase.start()
        let refusals = recordRefusals()
        let session = try await live.friendTrains()
        let app = try await live.app()
        let old = WorkoutSessionModel(authorId: live.reader, name: "Old", dateCreated: Date(), endedAt: Date(), exercises: [])
        let edited = WorkoutSessionModel(authorId: live.reader, name: "Before", dateCreated: Date(), endedAt: Date(), exercises: [])
        try await app.sessions.saveWorkoutSession(old)
        try await app.sessions.saveWorkoutSession(edited)
        try await live.goOnline()

        try await live.goOffline()
        let saved = try await saveEverything(on: app, as: live, about: session)
        var after = edited
        after.name = "After"
        try await app.sessions.saveWorkoutSession(after)
        try await app.sessions.deleteWorkoutSession(id: old.id)
        // Someone this person followed on another phone while this one was offline.
        try await live.followFromElsewhere("someone-else")

        // On the device already, and nowhere else.
        #expect(await TestManagers.eventually { Set(app.sessions.workoutSessions.map(\.id)) == [edited.id, saved.workoutId] })
        #expect(await TestManagers.eventually { app.users.currentUser?.followingIds == [live.friend] })
        #expect(await TestManagers.eventually { app.meals.userMeals.count == 1 && app.measurements.bodyMeasurements.count == 1 })
        #expect(try await app.interactor.fetchComments(sessionId: session.id, sessionAuthorId: session.authorId).map(\.id) == [saved.comment.id])
        #expect(try await commentsOnServer(about: session, live).isEmpty)

        try await live.goOnline()

        try await expectOnServer(saved, live)
        #expect(try await live.mineOnServer("workout_sessions/\(edited.id)")?["name"] as? String == "After")
        #expect(try await live.mineOnServer("workout_sessions/\(old.id)") == nil)
        let following = try await live.myProfileOnServer()?["following_ids"] as? [String]
        #expect(Set(following ?? []) == [live.friend, "someone-else"])
        #expect(refusals.errors.isEmpty)

        try await live.cleanUp(comments: [saved.comment.id])
    }

    @Test("What the server refuses is reported and taken back, and what follows it is still sent", .enabled(if: LiveFirebase.mode == "1"))
    func refused() async throws {
        let live = try await LiveFirebase.start()
        let refusals = recordRefusals()
        let session = try await live.friendTrains()
        let app = try await live.app()
        try await live.goOnline()

        try await live.goOffline()
        try await live.friendBlocksMe()
        let saved = try await saveEverything(on: app, as: live, about: session)
        try await live.goOnline()

        // The like, the comment, and the three notifications.
        #expect(await TestManagers.eventually(timeout: .seconds(10)) { refusals.errors.count == 5 })
        #expect(refusals.errors.allSatisfy { ($0 as NSError).code == FirestoreErrorCode.permissionDenied.rawValue })
        #expect(try await commentsOnServer(about: session, live).isEmpty)
        // Blocked, so the workout's comments are no longer theirs to read.
        let hidden = await #expect(throws: (any Error).self) {
            _ = try await app.interactor.fetchComments(sessionId: session.id, sessionAuthorId: session.authorId)
        }
        #expect((hidden as? NSError)?.code == FirestoreErrorCode.permissionDenied.rawValue)
        let theirs = try await live.onServer("users/\(live.friend)/workout_sessions/\(session.id)")
        #expect(theirs?["liked_by_user_ids"] as? [String] == [])
        // Queued after the refused ones, and none the worse for it.
        #expect(try await live.mineOnServer("workout_sessions/\(saved.workoutId)") != nil)
        #expect(try await live.mineOnServer("meal_logs/\(saved.mealId)") != nil)
        #expect(try await live.mineOnServer("body_measurements/\(saved.weighInId)") != nil)

        try await live.cleanUp()
    }

    // MARK: - Two launches

    private static let savedKey = "live-firestore-saved"

    @Test("Saves everything offline, then the app closes", .enabled(if: LiveFirebase.mode == "queue"))
    func queuedBeforeClosing() async throws {
        let live = try await LiveFirebase.start()
        let session = try await live.friendTrains()
        let app = try await live.app()
        try await live.goOnline()

        try await live.goOffline()
        let saved = try await saveEverything(on: app, as: live, about: session)

        #expect(try await commentsOnServer(about: session, live).isEmpty)
        UserDefaults.standard.set(try JSONEncoder().encode(saved), forKey: Self.savedKey)
    }

    @Test("The next launch sends what the last one saved", .enabled(if: LiveFirebase.mode == "send"))
    func sentAfterReopening() async throws {
        let data = try #require(UserDefaults.standard.data(forKey: Self.savedKey))
        UserDefaults.standard.removeObject(forKey: Self.savedKey)
        let saved = try JSONDecoder().decode(Saved.self, from: data)
        let live = try await LiveFirebase.start(resuming: true)
        let refusals = recordRefusals()

        try await live.goOnline()

        try await expectOnServer(saved, live)
        #expect(refusals.errors.isEmpty)
        try await live.cleanUp(comments: [saved.comment.id])
    }

    // MARK: - Refusals

    private final class Refusals {
        var errors: [Error] = []
    }

    /// Stands in for the error reporter `Dependencies` sets.
    private func recordRefusals() -> Refusals {
        let refusals = Refusals()
        FirestoreWriter.reportRefusal = { refusals.errors.append($0) }
        return refusals
    }
}
