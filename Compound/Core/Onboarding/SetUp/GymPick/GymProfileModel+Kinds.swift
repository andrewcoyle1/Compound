//
//  GymProfileModel+Kinds.swift
//  Compound
//

import Foundation

/// The three gyms there are to start from.
enum GymKind: String, CaseIterable, Identifiable {
    case full, home, nothing

    var id: Self { self }

    var title: String {
        switch self {
        case .full: return String(localized: "A full gym")
        case .home: return String(localized: "At home")
        case .nothing: return String(localized: "Nothing at all")
        }
    }

    var detail: String {
        switch self {
        case .full: return String(localized: "bars, machines, cables")
        case .home: return String(localized: "pick what you own")
        case .nothing: return String(localized: "your own body and a floor")
        }
    }

    var symbol: String {
        switch self {
        case .full: return Symbol.gym
        case .home: return Symbol.equipment
        case .nothing: return Symbol.exercise
        }
    }

    /// What it is saved as, which can be changed later.
    var name: String {
        switch self {
        case .full: return String(localized: "My Gym")
        case .home: return String(localized: "Home")
        case .nothing: return String(localized: "No Equipment")
        }
    }

    func profile(authorId: String, unit: ExerciseWeightUnit) -> GymProfileModel {
        let gym = GymProfileModel(authorId: authorId, name: name).adaptingDefaults(to: unit)
        return self == .full ? gym : gym.emptied()
    }
}

extension GymProfileModel {
    /// The same list of equipment with all of it switched off.
    func emptied() -> GymProfileModel {
        var gym = self
        for index in gym.freeWeights.indices { gym.freeWeights[index].isActive = false }
        for index in gym.loadableBars.indices { gym.loadableBars[index].isActive = false }
        for index in gym.fixedWeightBars.indices { gym.fixedWeightBars[index].isActive = false }
        for index in gym.bands.indices { gym.bands[index].isActive = false }
        for index in gym.bodyWeights.indices { gym.bodyWeights[index].isActive = false }
        for index in gym.supportEquipment.indices { gym.supportEquipment[index].isActive = false }
        for index in gym.accessoryEquipment.indices { gym.accessoryEquipment[index].isActive = false }
        for index in gym.loadableAccessoryEquipment.indices { gym.loadableAccessoryEquipment[index].isActive = false }
        gym.switchOffMachines()
        return gym
    }

    private mutating func switchOffMachines() {
        for index in cableMachines.indices { cableMachines[index].isActive = false }
        for index in plateLoadedMachines.indices { plateLoadedMachines[index].isActive = false }
        for index in pinLoadedMachines.indices { pinLoadedMachines[index].isActive = false }
    }
}
