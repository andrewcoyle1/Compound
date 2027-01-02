//
//  TodayRouter.swift
//  Compound
//

import SwiftUI

@MainActor
protocol TodayRouter: AskCoachRouter, BlockEndEntryRouter, YourPlanEntryRouter, RacePlanEntryRouter {
    #if DEV || MOCK
    func showDevSettingsView()
    #endif
    func showProfileViewZoom(transitionId: String?, namespace: Namespace.ID)
    func showWorkoutTrackerView()
    func showWeekNoteView(delegate: WeekNoteDelegate)
    func showHabitSetUpView(delegate: HabitSetUpDelegate)
    func showMesocycleLibraryView()
    func showMesocycleLibraryView(delegate: MesocycleLibraryDelegate)
    func showAddMealView(delegate: AddMealDelegate)
    func showMealDetailView(delegate: MealDetailDelegate)
    func showShortDayView(presenter: TodayPresenter, reading: ShortDayReading, onGone: @escaping () -> Void)
    func showLogWeightView()
    func showScaleWeightView(delegate: ScaleWeightDelegate, themeColor: Color?)
    func showWeekStoryView(delegate: WeekStoryDelegate)
    func showWorkoutSessionDetailView(delegate: WorkoutSessionDetailDelegate)
    func showWorkoutTemplateDetailView(delegate: WorkoutTemplateDetailDelegate)
    func showStepsView(delegate: StepsDelegate, themeColor: Color?)
    func showAboutYouView()
    func showGymPickView()
    func showAuthView()
    func showTrainingOnlyView()
    func showWhatsNewView(delegate: WhatsNewDelegate)
    func showAddWidgetView()
    func showIntegrationsView(delegate: IntegrationsDelegate)
}

extension CoreRouter: TodayRouter { }
