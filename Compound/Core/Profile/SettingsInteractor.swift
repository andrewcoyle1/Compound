//
//  SettingsInteractor.swift
//  Compound
//
//  Created by Andrew Coyle on 27/11/2025.
//

@MainActor
protocol SettingsInteractor: SettingChangerInteractor, InviteLinkInteractor, WhatsNewReading {
    var auth: UserAuthInfo? { get }
    var currentGoal: WeightGoal? { get }
    func signOut() async throws
    var currentDietPlan: DietPlan? { get }
    var isPremium: Bool { get }
    var isPaywallOn: Bool { get }
    /// What was logged here and hasn't reached the account.
    func unsentWork() async -> UnsentWork
    /// Every page of settings that is stored has been read.
    var hasReadSettings: Bool { get }
    /// Some are stored and don't open.
    func hasUnreadableSettings() async -> Bool
    func reloadSettings() async
}

extension CoreInteractor: SettingsInteractor { }
