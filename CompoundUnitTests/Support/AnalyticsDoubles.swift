//
//  AnalyticsDoubles.swift
//  CompoundUnitTests
//
//  Created by Andrew Coyle on 20/09/2026.
//

import Foundation
import SwiftUI
@testable import Compound

/// Progress's interactor and router doubles, for the tab, a metric's screen and Everything You Track.
/// Observable, as the managers are: the screens keep what they worked out until a log changes.
@Observable
@MainActor
final class AnalyticsInteractorDouble: SpyGlobalInteractor, AnalyticsInteractor, ProgressMetricInteractor, ProgressLibraryInteractor, ProgressCompareInteractor {
    var analyticsSettings: AnalyticsSettings = AnalyticsSettings(authorId: "author-1")
    var userImageUrl: String?
    var currentUser: UserModel? = UserModel(userId: "author-1")
    var bodyMeasurements: [BodyMeasurementEntry] = []
    var currentGoal: WeightGoal?
    var workoutSessions: [WorkoutSessionModel] = []
    var userMeals: [MealLogModel] = []
    var stepsHistory: [StepsModel] = []
    var expenditureHistory: [ExpenditureEstimate] = []
    var foodDays: FoodDays { FoodDays(meals: userMeals) { _ in 2_400 } }
    var openLoggingBreak: LoggingBreak?
    var activeSession: WorkoutSessionModel?
    var draftMeal: MealLogModel?
    var allExercises: [ExerciseModel] = []
    var currentDietPlan: DietPlan?
    var preferences: [String: ExerciseUnitPreference] = [:]
    private(set) var savedSettings: [AnalyticsSettings] = []
    private(set) var blankWorkouts = 0

    func getPreference(templateId: String) -> ExerciseUnitPreference {
        preferences[templateId] ?? ExerciseUnitPreference(exerciseModelId: templateId)
    }

    func saveAnalyticsSettings(_ settings: AnalyticsSettings) async throws {
        analyticsSettings = settings
        savedSettings.append(settings)
    }

    func endLoggingBreak() async throws { openLoggingBreak = nil }
    func startBlankWorkout() async throws { blankWorkouts += 1 }
    func syncStepsFromHealthKit(fromScratch: Bool) async { }
}

@MainActor
final class AnalyticsRouterDouble: AnalyticsRouter, ProgressMetricRouter, ProgressLibraryRouter {
    let router: AnyRouter = TestRouting.anyRouter
    private(set) var shown: [String] = []

    // Deliberately not behind `#if DEV || MOCK` the way the protocol's requirement is. The app
    // target gets `DEV` from `-DDEV` in its Debug build settings; the unit test target does not, so
    // under the Development scheme the requirement existed and the stub did not, and the test
    // target stopped compiling. An extra method in a configuration that does not require it is
    // harmless; a missing one is not.
    func showDevSettingsView() { shown.append("devSettings") }
    func showCoach(context: CoachContext) { shown.append("coach") }
    func showProfileViewZoom(transitionId: String?, namespace: Namespace.ID) { shown.append("profile") }
    func showProgressMetricView(delegate: ProgressMetricDelegate) { shown.append("metric-\(delegate.metric.id)") }
    func showProgressLibraryView() { shown.append("library") }
    func showLogWeightView() { shown.append("logWeight") }
    func showMeasureView(delegate: MeasureDelegate) { shown.append("measure-\(delegate.kind?.rawValue ?? "all")") }
    func showProgressCompareView(delegate: ProgressCompareDelegate) { shown.append("compare-\(delegate.first.id)") }
    func showProgressPhotosView() { shown.append("photos") }
    func showGoalReachedView() { shown.append("goalReached") }
    func showYourPlanView(delegate: YourPlanDelegate) { shown.append(delegate.opensGoal ? "goal" : "yourPlan") }
    func showSettingPageView(delegate: SettingPageDelegate) { shown.append("settings \(delegate.page.rawValue)") }
    func showIntegrationsView(delegate: IntegrationsDelegate) { shown.append("integrations") }
    func showWorkoutsView(delegate: WorkoutsDelegate) { shown.append("workouts") }
    func showWorkoutTrackerView() { shown.append("tracker") }
    func showAddMealView(delegate: AddMealDelegate) { shown.append("addMeal") }
    func showYourWeeksView() { shown.append("yourWeeks") }
    func showThisWeekView() { shown.append("thisWeek") }
    func showScaleWeightView(delegate: ScaleWeightDelegate, themeColor: Color?) { shown.append("scaleWeight") }
    func showGoalProgressView(delegate: GoalProgressDelegate, themeColor: Color?) { shown.append("goalProgress") }
    func showEnergyBalanceView(delegate: EnergyBalanceDelegate) { shown.append("energyBalance") }
    func showWorkoutView(delegate: WorkoutDelegate, themeColor: Color?) { shown.append("workout") }
    func showExpenditureDetailView(delegate: ExpenditureDetailDelegate, themeColor: Color?) { shown.append("expenditure") }
    func showStepsView(delegate: StepsDelegate, themeColor: Color?) { shown.append("steps") }
    func showVisualBodyFatView(delegate: VisualBodyFatDelegate, themeColor: Color?) { shown.append("visualBodyFat") }
    func showBodyMeasurementDetailView(kind: BodyMeasurementKind, themeColor: Color?) { shown.append("measurement-\(kind.rawValue)") }
    func showNutritionAnalyticsView(delegate: NutritionAnalyticsDelegate) { shown.append("nutrition") }
    func showNutritionMetricDetailView(metric: NutritionMetric, delegate: NutritionMetricDetailDelegate, themeColor: Color?) {
        shown.append("nutritionMetric-\(metric)")
    }
    func showHabitsView(delegate: HabitsDelegate) { shown.append("habits") }
    func showBodyMetricsView(delegate: BodyMetricsDelegate) { shown.append("bodyMetrics") }
    func showMuscleGroupsView(delegate: MuscleGroupsDelegate) { shown.append("muscleGroups") }
    func showExerciseAnalyticsView(delegate: ExerciseAnalyticsDelegate) { shown.append("exercises") }
    func showExerciseDetailView(templateId: String, name: String, delegate: ExerciseDetailDelegate, themeColor: Color?) {
        shown.append("exerciseDetail")
    }
    func showCustomiseAnalyticsView(delegate: CustomiseAnalyticsDelegate) { shown.append("customiseAnalytics") }
}
