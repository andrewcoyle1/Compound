import SwiftUI

@MainActor
protocol EditPlateLoadedMachineInteractor: GlobalInteractor {
    /// For the machine's picture.
    var allExercises: [ExerciseModel] { get }
}

extension CoreInteractor: EditPlateLoadedMachineInteractor { }
