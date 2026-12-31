//
//  LivePrivacyTests.swift
//  CompoundUnitTests
//
//  What one person may see of another, against the development Firebase, its deployed rules and its
//  Cloud Functions. Skipped unless asked for: docs/specs/swiftui/building.md, "Tests against the
//  development Firebase". The reader asks, on the app's own managers; the friend is asked about.
//

import FirebaseAuth
@preconcurrency import FirebaseFirestore
@preconcurrency import FirebaseStorage
import Foundation
import Testing
import UIKit
@testable import Compound

@MainActor
@Suite("Live privacy", .serialized, .enabled(if: LiveFirebase.mode == "1"))
struct LivePrivacyTests {

    @Test("A profile is its owner's alone, and others see the public copy and the workouts")
    func publicAccount() async throws {
        let live = try await LiveFirebase.start()
        let session = try await live.friendTrains()
        try await live.friendsFirestore.document("users/\(live.friend)").updateData([
            "email": "friend@example.com", "submitted_weight_kilograms": 80, "blocked_user_ids": ["someone-else"]
        ])
        let app = try await live.app()

        await #expect(throws: LiveFirebase.refusal) { try await live.asReader("users/\(live.friend)") }
        let copy = try #require(try await live.waitFor { try await live.asReader("public_profiles/\(live.friend)") })
        #expect(copy["submitted_first_name"] as? String == "Friend")
        #expect(Set(copy.keys).isDisjoint(with: ["email", "submitted_weight_kilograms", "blocked_user_ids"]))

        #expect(try await app.users.getUser(userId: live.friend).submittedFirstName == "Friend")
        #expect(try await app.sessions.getWorkoutSessionsForAuthor(authorId: live.friend).map(\.id) == [session.id])

        try await live.cleanUp()
    }

    @Test("A private account's workouts are for the followers it accepts, and the feed goes on without them")
    func privateAccount() async throws {
        let live = try await LiveFirebase.start()
        let theirs = try await live.friendTrains()
        var app = try await live.app()
        let mine = WorkoutSessionModel(authorId: live.reader, name: "Mine", dateCreated: Date(), endedAt: Date(), exercises: [])
        try await app.sessions.saveWorkoutSession(mine)
        try await live.goOnline()
        let both = [live.friend, live.reader]

        // Going private, through the friend's own app.
        app.signOut()
        var friends = try await live.swapPlaces()
        var friendsApp = try await friends.app(isNewUser: false)
        try await friendsApp.users.updatePrivacy(isPrivate: true)
        try await friends.goOnline()
        friendsApp.signOut()
        _ = try await friends.swapPlaces()
        app = try await live.app(isNewUser: false)

        await #expect(throws: LiveFirebase.refusal) {
            try await live.asReader("users/\(live.friend)/workout_sessions/\(theirs.id)")
        }
        #expect(try await app.sessions.getWorkoutSessionsForAuthor(authorId: live.friend).isEmpty)
        await app.sessions.refreshFollowingSync(followingIds: both)
        #expect(await TestManagers.eventually { app.sessions.followingWorkoutSessions.map(\.id) == [mine.id] })

        // Asking, then the friend's app accepting.
        #expect(try await live.waitFor { try await app.users.getUser(userId: live.friend).isPrivate == true ? true : nil } == true)
        try await app.users.sendFollowRequest(to: try await app.users.getUser(userId: live.friend))
        try await live.goOnline()
        app.signOut()
        friends = try await live.swapPlaces()
        friendsApp = try await friends.app(isNewUser: false)
        #expect(await TestManagers.eventually { friendsApp.users.incomingFollowRequests.map(\.requesterId) == [live.reader] })
        try await friendsApp.users.respondToFollowRequest(requesterId: live.reader, accept: true)
        try await friends.goOnline()
        friendsApp.signOut()
        _ = try await friends.swapPlaces()
        app = try await live.app(isNewUser: false)

        // The Cloud Function makes the follow.
        #expect(await TestManagers.eventually { app.users.currentUser?.followingIds == [live.friend] })
        #expect(try await live.asReader("users/\(live.friend)/workout_sessions/\(theirs.id)") != nil)
        #expect(try await app.sessions.getWorkoutSessionsForAuthor(authorId: live.friend).map(\.id) == [theirs.id])
        await app.sessions.refreshFollowingSync(followingIds: both)
        #expect(await TestManagers.eventually { Set(app.sessions.followingWorkoutSessions.map(\.id)) == [theirs.id, mine.id] })

        app.signOut()
        try await live.cleanUp()
    }

    @Test("A food's photo is saved under its owner, and nobody else can replace it")
    func foodPhoto() async throws {
        let live = try await LiveFirebase.start()
        let photo = UIGraphicsImageRenderer(size: CGSize(width: 40, height: 40)).image { $0.fill(CGRect(x: 0, y: 0, width: 40, height: 40)) }

        let path = "users/\(live.reader)/foods/\(UUID().uuidString)"
        let link = try await FirebaseImageUploadService().uploadImage(image: photo, path: path)
        #expect(link.absoluteString.removingPercentEncoding?.contains(path) == true)
        let saved = Storage.storage().reference(withPath: path)
        let before = try await saved.getMetadata()

        let theirs = Storage.storage(app: live.friendsFirestore.app).reference(withPath: path)
        let jpeg = StorageMetadata()
        jpeg.contentType = "image/jpeg"
        let error = await #expect(throws: (any Error).self) { _ = try await theirs.putDataAsync(Data([1, 2, 3]), metadata: jpeg) }
        #expect((error as? NSError)?.code == StorageErrorCode.unauthorized.rawValue)
        #expect(try await saved.getMetadata().generation == before.generation)

        try await saved.delete()
        try await live.cleanUp()
    }
}

// MARK: - Support

private extension LiveFirebase {

    static let refusal = NSError(domain: FirestoreErrorDomain, code: FirestoreErrorCode.permissionDenied.rawValue)

    /// A document as the reader may see it, from the server. A refusal is thrown without its message,
    /// so it equals `refusal`.
    @discardableResult
    func asReader(_ path: String) async throws -> [String: Any]? {
        do {
            return try await firestore.document(path).getDocument(source: .server).data()
        } catch {
            throw NSError(domain: (error as NSError).domain, code: (error as NSError).code)
        }
    }

    /// Asks once a second, for up to a minute, until there is an answer: the Cloud Functions take a while.
    func waitFor<T>(_ answer: () async throws -> T?) async throws -> T? {
        for _ in 0..<60 {
            if let found = try? await answer() { return found }
            try await Task.sleep(for: .seconds(1))
        }
        return try await answer()
    }

    /// Hands the app over to the friend, and the friend's connection to the reader. The managers use
    /// the main connection, so this is how the friend uses the app.
    func swapPlaces() async throws -> LiveFirebase {
        let mine = Auth.auth(), friends = Auth.auth(app: friendsFirestore.app)
        let reading = try #require(mine.currentUser), asked = try #require(friends.currentUser)
        try await mine.updateCurrentUser(asked)
        try await friends.updateCurrentUser(reading)
        return LiveFirebase(reader: friend, friend: reader)
    }
}

private extension LiveFirebase.App {
    @MainActor
    func signOut() {
        users.signOut()
        sessions.signOut()
        meals.signOut()
        measurements.signOut()
    }
}
