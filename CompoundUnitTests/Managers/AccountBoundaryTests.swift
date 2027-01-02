//
//  AccountBoundaryTests.swift
//  CompoundUnitTests
//

import Foundation
import SwiftfulDataManagers
import Testing
@testable import Compound

/// What one account leaves on the phone when another signs in: a workout or meal under way, its
/// reminders and its push token.
@MainActor
struct AccountBoundaryTests {

    /// The package's mock holds one document whatever the key, which would hide whose it is.
    private final class KeyedPersistence<T: DataSyncModelProtocol>: LocalDocumentPersistence, @unchecked Sendable {
        private var documents: [String: T] = [:]
        private var ids: [String: String] = [:]
        private var writes: [String: [PendingWrite]] = [:]

        func saveDocument(managerKey: String, _ document: T?) throws { documents[managerKey] = document }
        func getDocument(managerKey: String) throws -> T? { documents[managerKey] }
        func saveDocumentId(managerKey: String, _ id: String?) throws { ids[managerKey] = id }
        func getDocumentId(managerKey: String) throws -> String? { ids[managerKey] }
        func savePendingWrites(managerKey: String, _ writes: [PendingWrite]) throws { self.writes[managerKey] = writes }
        func getPendingWrites(managerKey: String) throws -> [PendingWrite] { writes[managerKey] ?? [] }
        func clearPendingWrites(managerKey: String) throws { writes[managerKey] = nil }
    }

    private func sessions(_ persistence: KeyedPersistence<WorkoutSessionModel>) -> WorkoutSessionManager {
        WorkoutSessionManager(
            likeService: MockWorkoutSessionLikeService(),
            activeWorkoutSessionPersistence: persistence,
            userWorkoutSessionSyncEngine: TestManagers.collectionEngine([]),
            followingWorkoutSessionSyncEngine: CollectionGroupSyncEngine<WorkoutSessionModel>(
                remote: MockRemoteCollectionGroupService(collection: []),
                managerKey: TestManagers.key(),
                enableLocalPersistence: false
            )
        )
    }

    private func workout(of userId: String) -> WorkoutSessionModel {
        WorkoutSessionModel(id: "live", authorId: userId, name: "Upper", dateCreated: Date(timeIntervalSince1970: 1_772_000_000), exercises: [])
    }

    @Test("Test A Workout Under Way Is Its Owner's Alone And Is Back When They Are")
    func testActiveWorkout() async throws {
        let manager = sessions(KeyedPersistence())
        await manager.signIn(userId: "one")
        try manager.updateActiveSession(workout(of: "one"))

        manager.signOut()
        #expect(manager.activeSession == nil)
        await manager.signIn(userId: "two")
        #expect(manager.activeSession == nil)

        manager.signOut()
        await manager.signIn(userId: "one")
        #expect(manager.activeSession?.id == "live")
    }

    /// An older version, or an app closed while signing out, leaves the last account's in place.
    @Test("Test A Workout Left By Another Account Is Not Offered And Not Lost")
    func testWorkoutLeftInPlace() async throws {
        let persistence = KeyedPersistence<WorkoutSessionModel>()
        try persistence.saveDocument(managerKey: Keys.activeWorkoutSessionManagerKey, workout(of: "one"))

        let relaunched = sessions(persistence)
        #expect(relaunched.activeSession?.id == "live")
        await relaunched.signIn(userId: "two")
        #expect(relaunched.activeSession == nil)

        relaunched.signOut()
        await relaunched.signIn(userId: "one")
        #expect(relaunched.activeSession?.id == "live")
    }

    @Test("Test A Meal Being Logged Is Its Owner's Alone And Is Back When They Are")
    func testDraftMeal() async throws {
        let manager = MealLogManager(draftMealLogPersistence: KeyedPersistence(), mealLogSyncEngine: TestManagers.collectionEngine([]))
        await manager.signIn(userId: "one")
        try manager.updateDraftMeal(MealLogModel(mealId: "draft", authorId: "one", dayKey: "2026-12-30", date: .now, items: []))

        manager.signOut()
        await manager.signIn(userId: "two")
        #expect(manager.draftMeal == nil)

        manager.signOut()
        await manager.signIn(userId: "one")
        #expect(manager.draftMeal?.mealId == "draft")
    }

    // MARK: - Reminders and the push token

    private final class Tokens: PushTokenService {
        private(set) var deletions = 0
        func currentToken() async throws -> String { "token-\(deletions)" }
        func deleteToken() async throws { deletions += 1 }
    }

    @Test("Test Signing Out Withdraws Every Reminder And Gives Up The Push Address")
    func testSigningOut() async throws {
        let preview = DevPreview()
        let container = preview.container()
        var withdrawn: [String] = []
        let tokens = Tokens()
        var cleared = 0
        let push = PushManager(tokens: tokens, withdraw: { withdrawn += $0 }, clearDelivered: { cleared += 1 })
        container.register(PushManager.self, service: push)
        let interactor = CoreInteractor(container: container)
        let userId = UserModel.mock.userId
        try await preview.userManager.signIn(auth: UserAuthInfo(uid: userId), isNewUser: false)
        await TestManagers.eventually { preview.userManager.currentUser != nil }
        try await interactor.saveUserFCMToken(token: "token-0")
        await TestManagers.eventually { preview.userManager.privateSettings.fcmToken == "token-0" }

        try await interactor.signOut()

        #expect(Set(withdrawn).isSuperset(of: LocalReminder.allIds + [RestOverNotification.id, IdleWorkoutReminder.notificationId]))
        // Nor does it leave one on the Lock Screen, or a number on the icon.
        #expect(cleared == 1)
        // The next account waits for the old address to go, and gets its own.
        #expect(await push.currentToken() == "token-1")
        #expect(push.savedToken == nil)
    }

    @Test("Test The Account Forgets This Device's Token But Not Another's")
    func testRemovingTheToken() async throws {
        let user = UserModel(userId: "user-1", fcmToken: "here")
        let manager = TestManagers.userManager(user: user, privateSettings: PrivateUserSettings(fcmToken: "here"), firestoreSaves: true)
        try await manager.signIn(auth: UserAuthInfo(uid: "user-1"), isNewUser: false)
        await TestManagers.eventually { manager.privateSettings.fcmToken == "here" && manager.currentUser != nil }

        try await manager.removeUserFCMToken("elsewhere")
        #expect(manager.privateSettings.fcmToken == "here")

        try await manager.removeUserFCMToken("here")
        #expect(await TestManagers.eventually { manager.privateSettings.fcmToken == nil && manager.currentUser?.fcmToken == nil })
    }
}
