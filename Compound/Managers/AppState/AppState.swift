//
//  AppState.swift
//  Compound
//
//  Created by Andrew Coyle on 13/08/2025.
//

import Foundation

@Observable
@MainActor
class AppState {
    private(set) var startingModuleId: String
    /// Picked on the first screen, and not opened yet.
    var firstLog: FirstLog?
    
    init(startingModuleId: String = UserDefaults.lastModuleId) {
        self.startingModuleId = startingModuleId
    }

    /// The account went before the app itself was shown, so the next person starts at the first screen.
    func startOver() {
        startingModuleId = Constants.onboardingModuleId
        UserDefaults.lastModuleId = Constants.onboardingModuleId
    }
}

extension CoreInteractor {
    var startingModuleId: String {
        appState.startingModuleId
    }

    func startOver() {
        appState.startOver()
    }
}
