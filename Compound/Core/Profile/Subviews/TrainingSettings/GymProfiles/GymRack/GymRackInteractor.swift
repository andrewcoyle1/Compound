import SwiftUI

@MainActor
protocol GymRackInteractor: GlobalInteractor {
    var currentUser: UserModel? { get }
    /// For the exercises done on each machine.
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

/// The picture of a machine: its own, or for one like none in the catalogue, an exercise done on it.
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

    func image(for ref: EquipmentRef) -> String? { EquipmentArt.picture(of: ref.equipmentId) ?? images[ref] }

    /// A pictured exercise is done on it.
    func isUsed(_ ref: EquipmentRef) -> Bool { images[ref] != nil }
}
