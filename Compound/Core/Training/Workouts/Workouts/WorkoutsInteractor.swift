//
//  WorkoutsInteractor.swift
//  Compound
//
//  Created by Andrew Coyle on 27/11/2025.
//

@MainActor
protocol WorkoutsInteractor: GlobalInteractor {
    var workoutSessions: [WorkoutSessionModel] { get }
    var activeMesocycleRun: MesocycleSchedule.Run? { get }
}

extension CoreInteractor: WorkoutsInteractor { }
