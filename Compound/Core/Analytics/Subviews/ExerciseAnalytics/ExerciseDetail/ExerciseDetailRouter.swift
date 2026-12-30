//
//  ExerciseDetailRouter.swift
//  Compound
//
//  Created by Cursor on 07/02/2026.
//

import SwiftUI

@MainActor
protocol ExerciseDetailRouter: GlobalRouter {
    func showWorkoutsView(delegate: WorkoutsDelegate)
    func showWorkoutSessionDetailView(delegate: WorkoutSessionDetailDelegate)
}

extension CoreRouter: ExerciseDetailRouter { }
