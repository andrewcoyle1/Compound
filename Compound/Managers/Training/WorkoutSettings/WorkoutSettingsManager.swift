import Foundation

@Observable
@MainActor
class WorkoutSettingsManager {

    private let document: SettingsDocument<WorkoutSettings>
    private var userId: String?

    var workoutSettings: WorkoutSettings {
        document.current ?? WorkoutSettings(authorId: userId ?? "")
    }

    init(workoutSettingsSyncEngine: DocumentSyncEngine<WorkoutSettings>) {
        document = SettingsDocument(syncEngine: workoutSettingsSyncEngine)
    }

    // MARK: - Public Methods

    func signIn(userId: String, isNewUser: Bool) async throws {
        self.userId = userId
        if isNewUser {
            try await document.create(WorkoutSettings(authorId: userId))
        }
        try await document.startListening(documentId: "workout_settings")
    }

    var hasRead: Bool { document.current != nil }

    func signOut() {
        document.stopListening()
    }

    func saveSettings(_ settings: WorkoutSettings) async throws {
        try await document.save(settings, defaults: WorkoutSettings(authorId: userId ?? ""))
    }
}

extension CoreInteractor {
    // MARK: WorkoutSettingsManager

    var workoutSettings: WorkoutSettings {
        workoutSettingsManager.workoutSettings
    }

    func saveWorkoutSettings(_ settings: WorkoutSettings) async throws {
        let own = ownSettings { $0.workout = settings }
        try await workoutSettingsManager.saveSettings(settings)
        own?.keep()
    }
}
