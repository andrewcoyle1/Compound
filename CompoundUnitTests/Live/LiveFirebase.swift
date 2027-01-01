//
//  LiveFirebase.swift
//  CompoundUnitTests
//
//  Two throwaway people on the development Firebase, for `LiveFirestoreTests`: the reader, on the
//  app's own managers and services, and a friend on a second connection. See
//  docs/specs/swiftui/building.md, "Tests against the development Firebase".
//

import FirebaseAppCheck
import FirebaseAuth
import FirebaseCore
@preconcurrency import FirebaseFirestore
import Foundation
import Testing
@testable import Compound

@MainActor
struct LiveFirebase {

    /// `1` runs the tests that need one launch. `queue` then `send`, in two launches, runs the one
    /// that closes the app between saving and sending. Anything else runs none of them.
    nonisolated static let mode = ProcessInfo.processInfo.environment["LIVE_FIRESTORE"]

    private static let projectId = "compound-development"
    private static let friendAppName = "friend"

    let reader: String
    let friend: String

    var firestore: Firestore { Firestore.firestore() }
    var friendsFirestore: Firestore { Firestore.firestore(app: Self.friendApp()) }

    // MARK: - Signing in

    /// Two new anonymous accounts, or with `resuming` the two the last launch left signed in.
    static func start(resuming: Bool = false) async throws -> LiveFirebase {
        if FirebaseApp.app() == nil { BuildConfiguration.dev.configure() }
        let options = try #require(FirebaseApp.app()?.options)
        // Nothing here may ever run against another project.
        try #require(options.projectID == projectId)
        if FirebaseApp.app(name: friendAppName) == nil {
            FirebaseApp.configure(name: friendAppName, options: options)
        }
        let mine = Auth.auth(), friends = Auth.auth(app: friendApp())
        if !resuming {
            try mine.signOut()
            try friends.signOut()
            try await mine.signInAnonymously()
            try await friends.signInAnonymously()
        }
        return LiveFirebase(reader: try #require(mine.currentUser?.uid), friend: try #require(friends.currentUser?.uid))
    }

    private static func friendApp() -> FirebaseApp {
        guard let app = FirebaseApp.app(name: friendAppName) else { preconditionFailure("start() was not called") }
        return app
    }

    // MARK: - The network

    func goOffline() async throws { try await firestore.disableNetwork() }

    /// Returns once the server has accepted or refused everything queued.
    func goOnline() async throws {
        try await firestore.enableNetwork()
        try await firestore.waitForPendingWrites()
    }

    // MARK: - The app

    struct App {
        let interactor: CoreInteractor
        let users: UserManager
        let sessions: WorkoutSessionManager
        let meals: MealLogManager
        let measurements: BodyMeasurementsManager
    }

    /// The managers `Dependencies` builds for `.dev`, without their files on disk.
    func app(isNewUser: Bool = true) async throws -> App {
        let reader = reader
        let users = UserManager(
            queryService: FirebaseUserQueryService(),
            userSyncEngine: engine(FirebaseRemoteDocumentService(collectionPath: { "users" }, deletesOnServer: true)),
            followingUsersSyncEngine: engine(FirebaseRemoteCollectionService(collectionPath: { FirebaseUserQueryService.publicProfiles })),
            privateSettingsSyncEngine: engine(FirebaseRemoteDocumentService(collectionPath: { "users/\(reader)/private" }))
        )
        let sessions = sessionManager()
        let meals = MealLogManager(
            draftMealLogPersistence: MockLocalDocumentPersistence<MealLogModel>(),
            mealLogSyncEngine: engine(FirebaseRemoteCollectionService(collectionPath: { "users/\(reader)/meal_logs" })),
            healthKitService: nil
        )
        let measurements = BodyMeasurementsManager(
            bodyMeasurementsSyncEngine: engine(FirebaseRemoteCollectionService(collectionPath: { "users/\(reader)/body_measurements" })),
            healthKitService: MockHealthKitWeightService()
        )
        try await users.signIn(auth: UserAuthInfo(uid: reader), isNewUser: isNewUser)
        await sessions.signIn(userId: reader)
        await meals.signIn(userId: reader)
        await measurements.signIn(userId: reader)
        #expect(await TestManagers.eventually { users.currentUser != nil })

        let container = DevPreview().container()
        container.register(UserManager.self, service: users)
        container.register(WorkoutSessionManager.self, service: sessions)
        container.register(CommentsManager.self, service: CommentsManager(service: FirebaseCommentsService()))
        container.register(
            ActivityNotificationManager.self,
            service: ActivityNotificationManager(service: FirebaseActivityNotificationService())
        )
        return App(
            interactor: CoreInteractor(container: container), users: users, sessions: sessions, meals: meals, measurements: measurements
        )
    }

    private func sessionManager() -> WorkoutSessionManager {
        let reader = reader
        let keptPrivate = KeptPrivateAvailability()
        return WorkoutSessionManager(
            likeService: FirebaseWorkoutSessionLikeService(),
            activeWorkoutSessionPersistence: MockLocalDocumentPersistence<WorkoutSessionModel>(),
            userWorkoutSessionSyncEngine: CollectionSyncEngine(
                remote: PrivateNotesSessionService(
                    sessions: KeptPrivateSessionService(
                        shared: FirebaseRemoteCollectionService(collectionPath: { "users/\(reader)/workout_sessions" }),
                        kept: FirebaseRemoteCollectionService(collectionPath: { "users/\(reader)/private_workouts" }),
                        mover: FirebaseWorkoutMover(userId: { reader }),
                        availability: keptPrivate
                    ),
                    notes: FirebaseRemoteCollectionService(collectionPath: { "users/\(reader)/workout_notes" }),
                    mover: FirebaseWorkoutNotesMover()
                ),
                managerKey: TestManagers.key("live"),
                enableLocalPersistence: false
            ),
            followingWorkoutSessionSyncEngine: CollectionGroupSyncEngine<WorkoutSessionModel>(
                remote: SessionsByAuthorService(),
                managerKey: TestManagers.key("live"),
                enableLocalPersistence: false
            )
        )
    }

    private func engine<T: DataSyncModelProtocol>(_ remote: FirestoreDocumentService<T>) -> DocumentSyncEngine<T> {
        DocumentSyncEngine(remote: remote, managerKey: TestManagers.key("live"), enableLocalPersistence: false)
    }

    private func engine<T: DataSyncModelProtocol>(_ remote: FirestoreCollectionService<T>) -> CollectionSyncEngine<T> {
        CollectionSyncEngine(remote: remote, managerKey: TestManagers.key("live"), enableLocalPersistence: false)
    }

    // MARK: - The friend

    /// The friend's profile and a finished workout of theirs. Returns the workout.
    func friendTrains() async throws -> WorkoutSessionModel {
        try await friendsFirestore.document("users/\(friend)")
            .setData(try Firestore.Encoder().encode(UserModel(userId: friend, submittedFirstName: "Friend")))
        let session = WorkoutSessionModel(authorId: friend, name: "Friend's workout", dateCreated: Date(), endedAt: Date(), exercises: [])
        try await friendsFirestore.document("users/\(friend)/workout_sessions/\(session.id)")
            .setData(try Firestore.Encoder().encode(session))
        return session
    }

    func friendBlocksMe() async throws {
        try await friendsFirestore.document("users/\(friend)").updateData(["blocked_user_ids": [reader]])
    }

    /// What the server holds, read on the friend's connection. Nil when there is no such document.
    func onServer(_ path: String) async throws -> [String: Any]? {
        try await friendsFirestore.document(path).getDocument(source: .server).data()
    }

    /// The reader's own documents, which only they may read.
    func mineOnServer(_ path: String) async throws -> [String: Any]? {
        try await firestore.document("users/\(reader)/\(path)").getDocument(source: .server).data()
    }

    /// The reader's profile, which only they may read.
    func myProfileOnServer() async throws -> [String: Any]? {
        try await firestore.document("users/\(reader)").getDocument(source: .server).data()
    }

    // MARK: - Another device

    /// Follows `userId` for the reader over REST, as their other phone or a Cloud Function would,
    /// while this device is offline.
    func followFromElsewhere(_ userId: String) async throws {
        let user = try #require(Auth.auth().currentUser)
        let root = "projects/\(Self.projectId)/databases/(default)/documents"
        var request = URLRequest(url: try #require(URL(string: "https://firestore.googleapis.com/v1/\(root):commit")))
        request.httpMethod = "POST"
        request.setValue("Bearer \(try await user.getIDToken())", forHTTPHeaderField: "Authorization")
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        if let appCheck = try? await AppCheck.appCheck().token(forcingRefresh: false) {
            request.setValue(appCheck.token, forHTTPHeaderField: "X-Firebase-AppCheck")
        }
        let change: [String: Any] = ["fieldPath": "following_ids", "appendMissingElements": ["values": [["stringValue": userId]]]]
        let write: [String: Any] = ["transform": ["document": "\(root)/users/\(reader)", "fieldTransforms": [change]]]
        request.httpBody = try JSONSerialization.data(withJSONObject: ["writes": [write]])
        let (_, response) = try await URLSession.shared.data(for: request)
        try #require((response as? HTTPURLResponse)?.statusCode == 200)
    }

    // MARK: - Tidying up

    /// Deletes both people and what they wrote. A comment can only be marked deleted: the rules
    /// allow nothing else.
    func cleanUp(comments: [String] = []) async throws {
        try await firestore.enableNetwork()
        for id in comments {
            try? await firestore.document("workout_session_comments/\(id)").updateData(["deleted_at": Timestamp(date: Date())])
        }
        for (uid, database) in [(reader, firestore), (friend, friendsFirestore)] {
            for name in ["workout_sessions", "private_workouts", "workout_notes", "meal_logs", "body_measurements", "notifications", "private"] {
                let documents = try await database.collection("users/\(uid)/\(name)").getDocuments().documents
                for document in documents { try await document.reference.delete() }
            }
            try await database.document("users/\(uid)").delete()
        }
        try await Auth.auth().currentUser?.delete()
        try await Auth.auth(app: Self.friendApp()).currentUser?.delete()
    }
}
