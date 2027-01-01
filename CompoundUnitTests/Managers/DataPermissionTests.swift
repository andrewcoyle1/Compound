//
//  DataPermissionTests.swift
//  CompoundUnitTests
//

import Foundation
import Synchronization
import Testing
@testable import Compound

@Suite("Permission to keep health data")
@MainActor
struct DataPermissionTests {

    private func makeDefaults() throws -> UserDefaults {
        try #require(UserDefaults(suiteName: "DataPermissionTests-\(UUID().uuidString)"))
    }

    // MARK: - What the phone remembers

    @Test("Nothing is allowed until they say so, and the answer outlives the launch")
    func remembersTheAnswer() throws {
        let defaults = try makeDefaults()
        let first = DataPermissionManager(defaults: defaults)
        #expect(!first.mayKeepData)
        #expect(first.isAsking)
        #expect(!first.sharesStatistics)

        let now = Date(timeIntervalSince1970: 1_800_000_000)
        first.agree(sharesStatistics: false, now: now)

        let next = DataPermissionManager(defaults: defaults)
        #expect(next.mayKeepData)
        #expect(!next.isAsking)
        #expect(!next.sharesStatistics)
        #expect(next.permission == DataPermission(version: UserModel.currentHealthPrivacyPolicyVersion, date: now))
    }

    @Test("A yes to earlier words is asked again")
    func asksAgainAboutNewWords() {
        let manager = DataPermissionManager(defaults: nil, permission: DataPermission(version: "2026.01.01", date: .now))
        #expect(!manager.mayKeepData)
        #expect(manager.isAsking)
    }

    @Test("Statistics can be changed by themselves, and the services are told")
    func changesStatistics() throws {
        let defaults = try makeDefaults()
        var told: [Bool] = []
        let manager = DataPermissionManager(defaults: defaults, onStatisticsChanged: { told.append($0) })
        manager.agree(sharesStatistics: true)
        manager.setSharesStatistics(false)
        #expect(told == [true, false])
        #expect(manager.mayKeepData)
        #expect(!DataPermissionManager(defaults: defaults).sharesStatistics)
    }

    @Test("Whoever comes next answers for themselves")
    func forgets() throws {
        let defaults = try makeDefaults()
        var followed: [Bool] = []
        let manager = DataPermissionManager(defaults: defaults)
        manager.follow { followed.append($0) }
        manager.agree(sharesStatistics: true)
        manager.forget()
        #expect(followed == [false, true, false])
        #expect(manager.isAsking)
        #expect(!DataPermissionManager(defaults: defaults).mayKeepData)
        #expect(!DataPermissionManager(defaults: defaults).sharesStatistics)
    }

    @Test("While an account is being deleted nothing is kept and nobody is asked")
    func holdsBack() {
        let manager = DataPermissionManager.mock()
        manager.holdBack()
        #expect(!manager.mayKeepData)
        #expect(!manager.isAsking)
        // A deletion that failed: the same person is still here.
        manager.stopHoldingBack()
        #expect(manager.mayKeepData)

        // Somebody deleting from the question itself stays on it.
        let asking = DataPermissionManager.mock(isGiven: false)
        asking.holdBack()
        #expect(asking.isAsking)
    }

    // MARK: - With an account

    @Test("Signing out asks the next person")
    func signingOutForgets() async throws {
        let interactor = CoreInteractor(container: DevPreview().container())
        #expect(interactor.mayKeepData)
        try await interactor.signOut()
        #expect(interactor.isAskingToKeepData)
    }

    @Test("Deleting the account asks again only once it has said so")
    func deletingForgets() async throws {
        let interactor = CoreInteractor(container: DevPreview().container())
        try await interactor.deleteAccount()
        #expect(!interactor.mayKeepData)
        #expect(!interactor.isAskingToKeepData)
        interactor.askToKeepDataAgain()
        #expect(interactor.isAskingToKeepData)
    }

    // MARK: - The screen

    private final class Interactor: SpyGlobalInteractor, DataPermissionInteractor {
        var auth: UserAuthInfo?
        private(set) var agreed: [Bool] = []
        func agreeToKeepData(sharesStatistics: Bool) { agreed.append(sharesStatistics) }
    }

    private final class Router: DataPermissionRouter {
        let router: AnyRouter = TestRouting.anyRouter
        private(set) var deletions: [Bool] = []
        func showDeleteAccountView(delegate: DeleteAccountDelegate) { deletions.append(delegate.isBeforePermission) }
    }

    @Test("Both statements are needed, and neither is ticked for them")
    func needsBoth() {
        let interactor = Interactor()
        let presenter = DataPermissionPresenter(interactor: interactor, router: Router())
        #expect(!presenter.isAdult && !presenter.agreesToHealthData && !presenter.sharesStatistics)

        presenter.isAdult = true
        presenter.onContinuePressed()
        presenter.isAdult = false
        presenter.agreesToHealthData = true
        presenter.onContinuePressed()
        #expect(interactor.agreed.isEmpty)

        presenter.isAdult = true
        presenter.onContinuePressed()
        #expect(interactor.agreed == [false])
    }

    @Test("A no saves nothing, and somebody with an account can delete it")
    func saysNo() {
        let interactor = Interactor()
        interactor.auth = UserAuthInfo(uid: "old")
        let router = Router()
        let presenter = DataPermissionPresenter(interactor: interactor, router: router)
        presenter.onNoPressed()
        #expect(presenter.saidNo)
        #expect(presenter.hasAccount)
        #expect(interactor.agreed.isEmpty)
        // No statistics either, before the answer.
        #expect(interactor.trackedEventNames.isEmpty)

        presenter.isAdult = true
        presenter.onAccountChanged()
        #expect(presenter.saidNo && presenter.isAdult)

        presenter.onDeleteAccountPressed()
        #expect(router.deletions == [true])

        // Gone: whoever comes next finds the question as it was.
        interactor.auth = nil
        presenter.onAccountChanged()
        #expect(!presenter.saidNo && !presenter.isAdult)
    }

    // MARK: - Statistics

    private struct Silent: LogService {
        let heard: @Sendable () -> Void
        func identifyUser(userId: String, name: String?, email: String?) { heard() }
        func addUserProperties(dict: [String: Any], isHighPriority: Bool) { heard() }
        func deleteUserProfile() { heard() }
        func trackEvent(event: any LoggableEvent) { heard() }
        func trackScreenView(event: any LoggableEvent) { heard() }
    }

    private final class Counts: Sendable {
        let isOn = Mutex(false)
        let starts = Mutex(0)
        let heard = Mutex(0)
    }

    @Test("A statistics service isn't started while statistics are off, and hears nothing once they stop")
    func statisticsWait() {
        let counts = Counts()
        let service = StatisticsLogService({
            counts.starts.withLock { $0 += 1 }
            return Silent { counts.heard.withLock { $0 += 1 } }
        }, isOn: { counts.isOn.withLock { $0 } })
        let event = AnyLoggableEvent(eventName: "Opened")

        service.trackEvent(event: event)
        service.identifyUser(userId: "u", name: nil, email: nil)
        #expect(counts.starts.withLock { $0 } == 0)

        counts.isOn.withLock { $0 = true }
        service.trackEvent(event: event)
        service.trackScreenView(event: event)
        #expect(counts.starts.withLock { $0 } == 1)
        #expect(counts.heard.withLock { $0 } == 2)

        counts.isOn.withLock { $0 = false }
        service.trackEvent(event: event)
        #expect(counts.heard.withLock { $0 } == 2)
    }
}
