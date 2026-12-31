//
//  TrainingAccessoryInteractor.swift
//  Compound
//
//  Created by Andrew Coyle on 27/11/2025.
//

import SwiftUI

@MainActor
protocol TrainingAccessoryInteractor: GlobalInteractor {
    var activeSession: WorkoutSessionModel? { get }
    var restEndTime: Date? { get }
    var restStartedAt: Date? { get }
    func loadScreenState(sessionId: String) -> ActiveWorkoutScreenState
}

extension CoreInteractor: TrainingAccessoryInteractor { }
