//
//  ProgressCarouselInteractor.swift
//  Compound
//

import Foundation

@MainActor
protocol ProgressCarouselInteractor: GlobalInteractor {
    var userId: String? { get }
    var currentUser: UserModel? { get }
    var workoutSessions: [WorkoutSessionModel] { get }
    var allExercises: [ExerciseModel] { get }
    var activeMesocycle: Mesocycle? { get }
    var foodDays: FoodDays { get }
    func getPreference(templateId: String) -> ExerciseUnitPreference
    func getDailyTotals(dayKey: String) throws -> DailyMacroTarget
    func getDailyTarget(for date: Date, userId: String) async throws -> DailyMacroTarget?
}

extension CoreInteractor: ProgressCarouselInteractor { }
