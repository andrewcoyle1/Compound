//
//  CoreInteractor+ScheduledPush.swift
//  Compound
//

extension CoreInteractor {
    func updatePrivateUserSettings(_ change: (inout PrivateUserSettings) -> Void) async throws {
        let own = ownSettings { change(&$0.alerts) }
        try await userManager.updatePrivateSettings(change)
        own?.keep()
    }
}
