import SwiftUI

@MainActor
protocol GymRackInteractor: GlobalInteractor {
    var currentUser: UserModel? { get }
    /// For each machine's picture: an exercise done on it.
    var allExercises: [ExerciseModel] { get }
    var gymProfiles: [GymProfileModel] { get }
    func saveGymProfile(profile: GymProfileModel, image: PlatformImage?) async throws
}

extension CoreInteractor: GymRackInteractor { }

extension GymRackInteractor {
    var rackUnit: ExerciseWeightUnit {
        currentUser?.submittedWeightUnitPreference == .pounds ? .pounds : .kilograms
    }
}

/// The picture of a machine is the picture of an exercise done on it: there are none of the machines
/// alone.
struct MachineArt {
    private let images: [EquipmentRef: String]

    init(exercises: [ExerciseModel]) {
        var images: [EquipmentRef: String] = [:]
        for exercise in exercises {
            guard let image = Constants.exerciseImageName(for: exercise) else { continue }
            for ref in exercise.equipmentVariations.flatMap(\.resistanceEquipment) where images[ref] == nil {
                images[ref] = image
            }
        }
        self.images = images
    }

    func image(for ref: EquipmentRef) -> String? { images[ref] }
}
