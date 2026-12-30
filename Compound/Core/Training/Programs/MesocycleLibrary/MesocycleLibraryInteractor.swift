//
//  MesocycleLibraryInteractor.swift
//  Compound
//
//  Created by Andrew Coyle on 27/11/2025.
//

@MainActor
protocol MesocycleLibraryInteractor: GlobalInteractor {
    var activeMesocycle: Mesocycle? { get }
    var mesocycles: [Mesocycle] { get }
    var prebuiltMesocycles: [Mesocycle] { get }
    var workoutSessions: [WorkoutSessionModel] { get }
    var activeMesocycleRun: MesocycleSchedule.Run? { get }
    var currentMacrocycle: Macrocycle? { get }
    var finishedBlocks: [FinishedBlock] { get }
    func deleteMesocycle(mesocycleId: String) async throws
}

extension CoreInteractor: MesocycleLibraryInteractor { }
