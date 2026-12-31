//
//  AnalyticsInteractor.swift
//  Compound
//
//  Created by Andrew Coyle on 27/11/2025.
//

import Foundation

@MainActor
protocol AnalyticsInteractor: GlobalInteractor, ProgressReading {
    var userImageUrl: String? { get }
    var currentGoal: WeightGoal? { get }
    var openLoggingBreak: LoggingBreak? { get }
    func endLoggingBreak() async throws
    func saveAnalyticsSettings(_ settings: AnalyticsSettings) async throws
    func syncStepsFromHealthKit(fromScratch: Bool) async

    // MARK: - Beginning something
    var activeSession: WorkoutSessionModel? { get }
    func startBlankWorkout() async throws
    var draftMeal: MealLogModel? { get }
}

extension CoreInteractor: AnalyticsInteractor { }
