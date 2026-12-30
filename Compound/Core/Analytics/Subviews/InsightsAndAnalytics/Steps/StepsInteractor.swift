//
//  StepsInteractor.swift
//  Compound
//
//  Created by Cursor on 07/02/2026.
//

import SwiftUI

@MainActor
protocol StepsInteractor: GlobalInteractor {
    var userId: String? { get }
    var currentUser: UserModel? { get }
    var stepsHistory: [StepsModel] { get }
    var analyticsSettings: AnalyticsSettings { get }
    func saveAnalyticsSettings(_ settings: AnalyticsSettings) async throws
    func syncStepsFromHealthKit(fromScratch: Bool) async
    func canRequestHealthDataAuthorisation() -> Bool
    func requestHealthKitAuthorisation(for scope: HealthDataScope) async throws
}

extension CoreInteractor: StepsInteractor { }
