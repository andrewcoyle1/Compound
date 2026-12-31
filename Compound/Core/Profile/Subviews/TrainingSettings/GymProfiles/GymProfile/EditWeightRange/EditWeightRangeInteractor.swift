import SwiftUI

@MainActor
protocol EditWeightRangeInteractor: GlobalInteractor {
    /// For the machine's picture.
    var allExercises: [ExerciseModel] { get }
}

extension CoreInteractor: EditWeightRangeInteractor { }
