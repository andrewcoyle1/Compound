//
//  QueuedSocialWriteTests.swift
//  CompoundUnitTests
//
//  Social writes on a device whose writes are only queued: the server has not answered, and the
//  profile's listener has not delivered the change. `LiveFirestoreTests` runs the same paths against
//  the development Firebase.
//

import Foundation
import Testing
import SwiftfulDataManagers
@testable import Compound

@MainActor
@Suite("Queued social writes")
struct QueuedSocialWriteTests {

    // MARK: - Doubles

    private struct Update {
        let fields: Set<String>
        let listChanges: [String: FirestoreFieldWrite.ListChange]
    }

    private final class Writer: FirestoreWriting {
        private(set) var updates: [Update] = []

        func set(_ data: [String: Any], mergeFields: [String]?, path: String, id: String) { }
        func update(_ data: [String: Any], listChanges: [String: FirestoreFieldWrite.ListChange], path: String, id: String) {
            updates.append(Update(fields: Set(data.keys), listChanges: listChanges))
        }
        func delete(path: String, id: String) { }
        func deleteOnServer(path: String, id: String) async throws { }
        func stored(path: String, id: String) async -> FirestoreFieldWrite.StoredDocument { .present }
    }

    /// Delivers the profile once and takes updates through the app's own Firestore service, so the
    /// profile on the device never shows them.
    private struct QueuingProfileRemote: RemoteDocumentService {
        let profile: UserModel
        let service: FirestoreDocumentService<UserModel>

        init(profile: UserModel, writer: Writer) {
            self.profile = profile
            service = FirestoreDocumentService(collectionPath: { "users" }, writer: writer)
        }

        func getDocument(id: String) async throws -> UserModel { profile }
        func saveDocument(_ model: UserModel) async throws { try await service.saveDocument(model) }
        func updateDocument(id: String, data: [String: any DMCodableSendable]) async throws {
            try await service.updateDocument(id: id, data: data)
        }
        func deleteDocument(id: String) async throws { }
        func streamDocument(id: String) -> AsyncThrowingStream<UserModel?, Error> {
            let profile = profile
            return AsyncThrowingStream { $0.yield(profile) }
        }
    }

    private final class Notifications: ActivityNotificationService {
        private(set) var added: [(userId: String, notification: ActivityNotificationModel)] = []
        private(set) var deleted: [String] = []

        func fetchNotifications(userId: String) async throws -> [ActivityNotificationModel] { [] }
        func addNotification(_ notification: ActivityNotificationModel, userId: String) async throws {
            added.append((userId, notification))
        }
        func deleteNotification(id: String, userId: String) async throws { deleted.append(id) }
        func markAllRead(userId: String) async throws { }
        func startListening(userId: String, onNew: @escaping (ActivityNotificationModel) -> Void) { }
        func stopListening() { }
        func fetchNotifications(userId: String, before: Date) async throws -> [ActivityNotificationModel] { [] }
        func markRead(ids: [String], userId: String) async throws { }
    }

    /// A feed whose first load does not finish until `finish()`, as it does not offline.
    private final class SlowFeedRemote: RemoteCollectionGroupService {
        private(set) var queries: [QueryBuilder] = []
        private var waiting: [CheckedContinuation<Void, Never>] = []
        var isFinished = false

        func finish() {
            isFinished = true
            waiting.forEach { $0.resume() }
            waiting = []
        }

        func getDocuments(query: QueryBuilder) async throws -> [WorkoutSessionModel] {
            queries.append(query)
            if !isFinished { await withCheckedContinuation { waiting.append($0) } }
            return []
        }

        func streamCollection(query: QueryBuilder) -> AsyncThrowingStream<[WorkoutSessionModel], Error> {
            AsyncThrowingStream { _ in }
        }

        func streamCollectionUpdates(query: QueryBuilder) -> (
            updates: AsyncThrowingStream<WorkoutSessionModel, Error>,
            deletions: AsyncThrowingStream<String, Error>
        ) {
            (AsyncThrowingStream { _ in }, AsyncThrowingStream { _ in })
        }
    }

    private struct UnreachableComments: CommentsManagerService {
        func fetchComments(sessionId: String, sessionAuthorId: String) async throws -> [WorkoutSessionComment] { throw URLError(.notConnectedToInternet) }
        func addComment(_ comment: WorkoutSessionComment) async throws { }
        func deleteComment(id: String) async throws { }
        func toggleCommentLike(id: String, userId: String, isLiked: Bool) async throws { }
    }

    // MARK: - Setup

    private struct Device {
        let interactor: CoreInteractor
        let users: UserManager
        let writer: Writer
        let feed: SlowFeedRemote
        let notifications: Notifications
    }

    private func device(_ profile: UserModel) async throws -> Device {
        let writer = Writer()
        let users = UserManager(
            queryService: MockUserQueryService(),
            userSyncEngine: DocumentSyncEngine<UserModel>(
                remote: QueuingProfileRemote(profile: profile, writer: writer),
                managerKey: TestManagers.key("user"),
                enableLocalPersistence: false
            ),
            followingUsersSyncEngine: TestManagers.collectionEngine([UserModel](), key: "following-users"),
            privateSettingsSyncEngine: TestManagers.documentEngine(nil as PrivateUserSettings?, key: "private-user-settings")
        )
        try await users.signIn(auth: UserAuthInfo(uid: profile.userId), isNewUser: false)
        #expect(await TestManagers.eventually { users.currentUser != nil })

        let feed = SlowFeedRemote()
        let sessions = WorkoutSessionManager(
            likeService: MockWorkoutSessionLikeService(),
            activeWorkoutSessionPersistence: MockLocalDocumentPersistence<WorkoutSessionModel>(),
            userWorkoutSessionSyncEngine: TestManagers.collectionEngine([WorkoutSessionModel](), key: "workout-sessions"),
            followingWorkoutSessionSyncEngine: CollectionGroupSyncEngine<WorkoutSessionModel>(
                remote: feed, managerKey: TestManagers.key("following-sessions"), enableLocalPersistence: false
            )
        )
        let notifications = Notifications()
        let container = DevPreview().container()
        container.register(UserManager.self, service: users)
        container.register(WorkoutSessionManager.self, service: sessions)
        container.register(ActivityNotificationManager.self, service: ActivityNotificationManager(service: notifications))
        container.register(CommentsManager.self, service: CommentsManager(service: UnreachableComments()))
        return Device(
            interactor: CoreInteractor(container: container), users: users, writer: writer, feed: feed, notifications: notifications
        )
    }

    private let following = UserModel.CodingKeys.followingIds.rawValue
    private let blocked = UserModel.CodingKeys.blockedUserIds.rawValue

    // MARK: - Follows and blocks

    /// The whole list, written late, would drop a follow the server added in the meantime.
    @Test("Follows and blocks send only the change, never the whole list")
    func listsAreChangedNotReplaced() async throws {
        let device = try await device(UserModel(userId: "me", blockedUserIds: ["rude"], followingIds: ["old"]))

        try await device.users.followUser(userId: "friend")
        try await device.users.unfollowUser(userId: "old")
        try await device.users.blockUser(userId: "friend")
        try await device.users.unblockUser(userId: "rude")

        #expect(device.writer.updates.map(\.listChanges) == [
            [following: .adding("friend")],
            [following: .removing("old")],
            [blocked: .adding("friend"), following: .removing("friend")],
            [blocked: .removing("rude")]
        ])
        #expect(device.writer.updates.allSatisfy { $0.fields.isEmpty })
    }

    @Test("Other profile updates are still written as values")
    func otherUpdatesAreValues() async throws {
        let device = try await device(UserModel(userId: "me"))

        try await device.users.updatePrivacy(isPrivate: true)

        #expect(device.writer.updates.map(\.fields) == [[UserModel.CodingKeys.isPrivate.rawValue]])
        #expect(device.writer.updates.allSatisfy { $0.listChanges.isEmpty })
    }

    @Test("Following someone loads their workouts before the profile shows the follow, and tells them first")
    func followingWithALateProfile() async throws {
        let device = try await device(UserModel(userId: "me", followingIds: ["old"]))

        let follow = Task { try await device.interactor.followUser(userId: "friend") }
        #expect(await TestManagers.eventually { !device.feed.queries.isEmpty })

        // The feed is still loading, so nothing queued after it would be on the device yet.
        #expect(device.notifications.added.map(\.userId) == ["friend"])
        #expect(device.users.currentUser?.followingIds == ["old"])
        let asked = device.feed.queries.first?.getFilters().first { $0.field == "author_id" }?.value as? [String]
        #expect(Set(asked ?? []) == ["old", "friend"])

        device.feed.finish()
        try await follow.value
    }

    @Test("Unfollowing takes the notification back before the feed reloads")
    func unfollowingWithASlowFeed() async throws {
        let device = try await device(UserModel(userId: "me", followingIds: ["old", "friend"]))

        let unfollow = Task { try await device.interactor.unfollowUser(userId: "friend") }
        #expect(await TestManagers.eventually { !device.feed.queries.isEmpty })

        #expect(device.notifications.deleted == ["follow_me"])

        device.feed.finish()
        try await unfollow.value
    }

    // MARK: - Comments

    @Test("A reply tells the person it answers without reading the comments again")
    func replyNotifiesWithoutAFetch() async throws {
        let device = try await device(UserModel(userId: "me"))
        let parent = comment(id: "parent", authorId: "friend")

        try await device.interactor.addComment(comment(id: "reply", authorId: "me", parentId: "parent"), replyingTo: parent)

        let told = Dictionary(uniqueKeysWithValues: device.notifications.added.map { ($0.userId, $0.notification.isReply) })
        #expect(told == ["friend": true, "author": false])
    }

    private func comment(id: String, authorId: String, parentId: String? = nil) -> WorkoutSessionComment {
        WorkoutSessionComment(
            id: id, sessionId: "session", sessionAuthorId: "author", authorId: authorId, authorName: nil,
            authorImageUrl: nil, text: "Nice", dateCreated: Date(), parentId: parentId
        )
    }
}
