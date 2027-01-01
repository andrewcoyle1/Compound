//
//  DataPermissionManager.swift
//  Compound
//
//  The yes to keeping somebody's health data, and the separate choice about usage statistics. Nothing is
//  saved, and nobody is signed in, before the yes. Both are kept on this phone, because they are needed
//  before there is an account; the yes is copied to the profile once there is one.
//

import Foundation

/// What was agreed to, and when.
struct DataPermission: Codable, Equatable, Sendable {
    let version: String
    let date: Date
}

@Observable
@MainActor
final class DataPermissionManager {

    nonisolated static let permissionKey = "data_permission"
    nonisolated static let statisticsKey = "shares_statistics"

    /// Read by the log services, which aren't on the main actor, and before Firebase starts.
    nonisolated static var storedSharesStatistics: Bool { UserDefaults.standard.bool(forKey: statisticsKey) }

    /// Nil keeps both in memory only.
    private let defaults: UserDefaults?
    private let onStatisticsChanged: (Bool) -> Void
    private var onPermissionChanged: ((Bool) -> Void)?

    private(set) var permission: DataPermission?
    private(set) var sharesStatistics: Bool
    /// While an account is being deleted, and until it has said that it is gone: nothing is kept, and nobody is asked.
    private var isHeldBack = false

    init(defaults: UserDefaults?, permission: DataPermission? = nil, onStatisticsChanged: @escaping (Bool) -> Void = { _ in }) {
        self.defaults = defaults
        self.onStatisticsChanged = onStatisticsChanged
        self.permission = permission
            ?? defaults?.data(forKey: Self.permissionKey).flatMap { try? JSONDecoder().decode(DataPermission.self, from: $0) }
        sharesStatistics = defaults?.bool(forKey: Self.statisticsKey) ?? false
    }

    /// A yes to earlier words isn't a yes to these.
    var mayKeepData: Bool { !isHeldBack && hasAgreed }

    var isAsking: Bool { !isHeldBack && !hasAgreed }

    private var hasAgreed: Bool { permission?.version == UserModel.currentHealthPrivacyPolicyVersion }

    /// Called now with the answer so far, and again each time it changes.
    func follow(_ action: @escaping (Bool) -> Void) {
        onPermissionChanged = action
        action(mayKeepData)
    }

    func agree(sharesStatistics: Bool, now: Date = .now) {
        save(DataPermission(version: UserModel.currentHealthPrivacyPolicyVersion, date: now))
        setSharesStatistics(sharesStatistics)
        isHeldBack = false
        onPermissionChanged?(true)
    }

    func setSharesStatistics(_ isOn: Bool) {
        sharesStatistics = isOn
        defaults?.set(isOn, forKey: Self.statisticsKey)
        onStatisticsChanged(isOn)
    }

    /// Whoever uses the phone next answers for themselves.
    func forget() {
        save(nil)
        setSharesStatistics(false)
        onPermissionChanged?(false)
    }

    /// Not for somebody who is still being asked: they would lose the screen they are on.
    func holdBack() {
        isHeldBack = hasAgreed
    }

    func stopHoldingBack() {
        isHeldBack = false
    }

    private func save(_ permission: DataPermission?) {
        self.permission = permission
        defaults?.set(permission.flatMap { try? JSONEncoder().encode($0) }, forKey: Self.permissionKey)
    }
}

extension DataPermissionManager {
    /// For the Mock scheme, previews and tests, which start with the yes given.
    static func mock(isGiven: Bool = true) -> DataPermissionManager {
        DataPermissionManager(
            defaults: nil,
            permission: isGiven ? DataPermission(version: UserModel.currentHealthPrivacyPolicyVersion, date: .now) : nil
        )
    }
}

extension CoreInteractor {

    var mayKeepData: Bool { dataPermissionManager.mayKeepData }
    var isAskingToKeepData: Bool { dataPermissionManager.isAsking }
    var dataPermission: DataPermission? { dataPermissionManager.permission }
    var sharesStatistics: Bool { dataPermissionManager.sharesStatistics }

    func agreeToKeepData(sharesStatistics: Bool) {
        dataPermissionManager.agree(sharesStatistics: sharesStatistics)
    }

    func setSharesStatistics(_ isOn: Bool) {
        dataPermissionManager.setSharesStatistics(isOn)
        // Switched on long after signing in: what is sent is found by this id when the account is deleted.
        if isOn, let userId = auth?.uid { logManager.identifyUser(userId: userId, name: nil, email: nil) }
    }

    func askToKeepDataAgain() {
        dataPermissionManager.stopHoldingBack()
    }

    /// Kept with the account, so that it can be shown that they were asked. The first date stays.
    func recordDataPermission() async {
        guard let permission = dataPermission, mayKeepData, let userId = auth?.uid,
              let user = await userManager.currentUserOrFetched(userId: userId),
              user.acceptedHealthPrivacyPolicyVersion != permission.version else { return }
        do {
            try await userManager.updateDataPermission(permission)
        } catch {
            trackEvent(eventName: "DataPermission_Record_Fail", parameters: error.eventParameters, type: .severe)
        }
    }
}
