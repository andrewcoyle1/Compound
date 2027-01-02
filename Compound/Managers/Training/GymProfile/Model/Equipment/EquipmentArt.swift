//
//  EquipmentArt.swift
//  Compound
//

import Foundation

/// The picture of each thing a gym can have, by its catalogue type. `scripts/exercise-art/equipment.py` draws them.
///
/// Nothing stores these names: `imageName` is what the older apps saved, and stays as it is.
enum EquipmentArt {
    /// Nil for what isn't in the catalogue: a machine of the user's own that works as nothing in it.
    static func picture(of typeId: String) -> String? {
        drawn.contains(typeId) ? "EquipmentArt/\(typeId)" : nil
    }

    /// Every type the catalogue has. Each has a picture, which `EquipmentArtTests` checks.
    static let drawn: Set<String> = Set(
        types(FreeWeights.defaultFreeWeights) + types(LoadableBars.defaultLoadableBars) + types(FixedWeightBars.defaultFixedWeightBars)
            + types(Bands.defaultBands) + types(BodyWeights.defaultBodyWeights) + types(SupportEquipment.defaultSupportEquipment)
            + types(AccessoryEquipment.defaultAccessoryEquipment) + types(LoadableAccessoryEquipment.defaultLoadableAccessoryEquipment)
            + types(CableMachine.catalogue) + types(PinLoadedMachine.catalogue) + types(PlateLoadedMachine.catalogue)
    )

    private static func types<Item: GymEquipmentItem>(_ items: [Item]) -> [String] { items.map(\.typeId) }
}

extension GymEquipmentItem {
    /// What to show for it.
    var picture: String? { EquipmentArt.picture(of: typeId) ?? imageName }
}

extension AnyEquipment {
    /// What to show for it.
    var picture: String? { EquipmentArt.picture(of: ref.equipmentId) ?? imageName }
}
