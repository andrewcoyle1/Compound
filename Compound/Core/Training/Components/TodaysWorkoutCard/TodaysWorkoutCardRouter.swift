//
//  TodaysWorkoutCardRouter.swift
//  Compound
//
//  Created by Andrew Coyle on 09/03/2026.
//

@MainActor
protocol TodaysWorkoutCardRouter: GlobalRouter {
    func showWorkoutTrackerView()
    func showShorterView(presenter: TodaysWorkoutCardPresenter, onPutOff: @escaping () -> Void)
    func showShortNightView(night: ShortNightReading, onStop: @escaping () -> Void)
    func dismissLastScreen()
    func showWorkoutTemplateDetailView(delegate: WorkoutTemplateDetailDelegate)
    func showWorkoutSessionDetailView(delegate: WorkoutSessionDetailDelegate)
}

extension CoreRouter: TodaysWorkoutCardRouter { }
