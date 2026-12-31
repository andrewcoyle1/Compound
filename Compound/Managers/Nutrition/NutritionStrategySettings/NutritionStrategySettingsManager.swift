//
//  NutritionStrategySettingsManager.swift
//  Compound
//

import Foundation

@Observable
@MainActor
class NutritionStrategySettingsManager {

    private let document: SettingsDocument<NutritionStrategySettings>
    private var userId: String?

    var nutritionStrategySettings: NutritionStrategySettings {
        document.current ?? NutritionStrategySettings(authorId: userId ?? "")
    }

    init(settingsSyncEngine: DocumentSyncEngine<NutritionStrategySettings>) {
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
            try await document.create(NutritionStrategySettings(authorId: userId))
        }
        try await document.startListening(documentId: "nutrition_strategy_settings")
    }

    var hasRead: Bool { document.current != nil }

    func signOut() {
        document.stopListening()
    }

    func saveSettings(_ settings: NutritionStrategySettings) async throws {
        try await document.save(settings, defaults: NutritionStrategySettings(authorId: userId ?? ""))
    }
}

extension CoreInteractor {
    // MARK: NutritionStrategySettingsManager

    var nutritionStrategySettings: NutritionStrategySettings {
        nutritionStrategySettingsManager.nutritionStrategySettings
    }

    func saveNutritionStrategySettings(_ settings: NutritionStrategySettings) async throws {
        let own = ownSettings { $0.week = settings }
        try await nutritionStrategySettingsManager.saveSettings(settings)
        own?.keep()
    }
}
