//
//  AnalyticsSettingsManager.swift
//  Compound
//

import Foundation

@Observable
@MainActor
class AnalyticsSettingsManager {

    private let document: SettingsDocument<AnalyticsSettings>
    private var userId: String?

    var analyticsSettings: AnalyticsSettings {
        document.current ?? AnalyticsSettings(authorId: userId ?? "")
    }

    init(settingsSyncEngine: DocumentSyncEngine<AnalyticsSettings>) {
        document = SettingsDocument(syncEngine: settingsSyncEngine)
    }

    // MARK: - Public Methods

    /// `isNewUser` — not a fetch-and-check — is what decides whether a default document gets
    /// created, matching `UserManager.signIn(auth:isNewUser:)`. See `FoodLogSettingsManager.signIn`
    /// for why: `startListening` does not wait for its listener's first emission, so reading
    /// `currentDocument` right after it returns races the listener, and `RemoteDocumentService`
    /// gives no way to catch "not found" separately from any other fetch failure.
    func signIn(userId: String, isNewUser: Bool) async throws {
        self.userId = userId
        if isNewUser {
            try await document.create(AnalyticsSettings(authorId: userId))
        }
        try await document.startListening(documentId: "analytics_settings")
    }

    func signOut() {
        document.stopListening()
    }

    func saveSettings(_ settings: AnalyticsSettings) async throws {
        try await document.save(settings, defaults: AnalyticsSettings(authorId: userId ?? ""))
    }
}

extension CoreInteractor {
    // MARK: AnalyticsSettingsManager

    var analyticsSettings: AnalyticsSettings {
        analyticsSettingsManager.analyticsSettings
    }

    func saveAnalyticsSettings(_ settings: AnalyticsSettings) async throws {
        try await analyticsSettingsManager.saveSettings(settings)
    }
}
