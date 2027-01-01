//
//  WorkoutRouter.swift
//  Compound
//
//  Created by Cursor on 07/02/2026.
//

import SwiftUI

@MainActor
protocol WorkoutRouter: GlobalRouter, AskCoachRouter {
    func showWorkoutsView(delegate: WorkoutsDelegate)
    func showWorkoutHistoryView()
    func showWorkoutSessionDetailView(delegate: WorkoutSessionDetailDelegate)
    func showMuscleGroupsView(delegate: MuscleGroupsDelegate)
    func showWhatCountsView(presenter: WorkoutPresenter)
    func showWorkoutYearView(presenter: WorkoutPresenter)
    /// Both are pages of this presenter, so its own screen stays.
    func dismissLastScreen()
}

extension CoreRouter: WorkoutRouter {

    func showWhatCountsView(presenter: WorkoutPresenter) {
        router.showScreen(.push) { _ in WhatCountsView(presenter: presenter) }
    }

    func showWorkoutYearView(presenter: WorkoutPresenter) {
        router.showScreen(.push) { _ in WorkoutYearView(presenter: presenter) }
    }
}
