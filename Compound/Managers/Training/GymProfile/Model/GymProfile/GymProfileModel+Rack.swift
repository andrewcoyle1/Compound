//
//  GymProfileModel+Rack.swift
//  Compound
//
//  What a gym has, as the things on its rack: each plate, bar, dumbbell and band by its weight.
//  Adding one switches on the entry the catalogue has for it, or adds one; taking one off only
//  switches it off, as the catalogue would put a deleted one back.
//

import Foundation

enum RackKind: CaseIterable, Identifiable {
    case plate, bar, dumbbell, band

    var id: Self { self }
}

/// One thing on a gym's rack. The same weight of iron and bumper plate is one thing.
struct RackItem: Identifiable, Equatable {
    let kind: RackKind
    /// The equipment it belongs to: "barbell", "dumbbells".
    let ownerId: String
    let entryId: String
    let weight: Double
    let unit: ExerciseWeightUnit
    /// The bar's or the band's.
    var name: String?
    var colour: String?
    /// How many of this plate there are; `nil` is no limit.
    var count: Int?

    var id: String { "\(ownerId):\(entryId)" }
    var kilograms: Double { UnitConversion.convertWeightToKg(weight, from: unit) }

    func isSame(_ weight: Double, _ unit: ExerciseWeightUnit) -> Bool {
        self.unit == unit && abs(self.weight - weight) < 0.001
    }
}

/// Something to put on the rack.
struct RackDraft: Equatable {
    var kind: RackKind
    var weight: Double
    var unit: ExerciseWeightUnit
    /// Which bar: "barbell", "swiss_bar".
    var barTypeId = GymProfileModel.barbellTypeId
    /// The band's.
    var name: String?
    var colour: String?
}

extension GymProfileModel {

    static let dumbbellsId = "dumbbells"

    /// What is on the rack, lightest first, with those labelled in `unit` before the others: a set in
    /// `unit` uses only its own when there are any (`WeightStepper`). Plates go heaviest first.
    func rack(_ kind: RackKind, unit: ExerciseWeightUnit) -> [RackItem] {
        let items = switch kind {
        case .plate: plateItems
        case .dumbbell: freeWeights.filter { $0.isActive && $0.typeId == Self.dumbbellsId }.flatMap { items(of: $0, as: .dumbbell) }
        case .bar: barItems
        case .band: bandItems
        }
        return items.sorted {
            if $0.unit != $1.unit { return $0.unit == unit }
            return kind == .plate ? $0.kilograms > $1.kilograms : $0.kilograms < $1.kilograms
        }
    }

    /// The one on the rack that `draft` would only repeat.
    func rackItem(like draft: RackDraft) -> RackItem? {
        rack(draft.kind, unit: draft.unit).first {
            guard $0.isSame(draft.weight, draft.unit) else { return false }
            switch draft.kind {
            case .plate, .dumbbell: return true
            case .bar: return $0.ownerId == draft.barTypeId
            case .band: return $0.colour == draft.colour
            }
        }
    }

    mutating func putOnRack(_ draft: RackDraft) {
        // A bar that can't be weighed counts nothing: only its plates are logged.
        guard draft.weight > 0 || (draft.kind == .bar && draft.weight == 0), rackItem(like: draft) == nil else { return }
        switch draft.kind {
        case .plate: putFreeWeight(draft, in: plateOwner)
        case .dumbbell: putFreeWeight(draft, in: freeWeights.firstIndex { $0.typeId == Self.dumbbellsId })
        case .bar: putBar(draft)
        case .band: putBand(draft)
        }
    }

    mutating func takeOffRack(_ item: RackItem) {
        switch item.kind {
        case .plate:
            changePlates(like: item) { $0.isActive = false }
        case .dumbbell:
            guard let owner = freeWeights.firstIndex(where: { $0.id == item.ownerId }) else { return }
            for index in freeWeights[owner].range.indices where item.isSame(freeWeights[owner].range[index].availableWeights, freeWeights[owner].range[index].unit) {
                freeWeights[owner].range[index].isActive = false
            }
        case .bar:
            guard let owner = loadableBars.firstIndex(where: { $0.id == item.ownerId }) else { return }
            for index in loadableBars[owner].baseWeights.indices
            where item.isSame(loadableBars[owner].baseWeights[index].baseWeight, loadableBars[owner].baseWeights[index].unit) {
                loadableBars[owner].baseWeights[index].isActive = false
            }
        case .band:
            for owner in bands.indices {
                for index in bands[owner].range.indices
                where item.isSame(bands[owner].range[index].availableResistance, bands[owner].range[index].unit)
                    && bands[owner].range[index].bandColour == item.colour {
                    bands[owner].range[index].isActive = false
                }
            }
        }
    }

    /// How many of a plate the gym has, iron and bumper together; `nil` is no limit.
    mutating func setPlateCount(_ count: Int?, of item: RackItem) {
        var left = count
        changePlates(like: item) { plate in
            guard plate.isActive else { return }
            plate.count = left
            // The first holds them all: counts are added up wherever they are read.
            if left != nil { left = 0 }
        }
    }

    /// The least a two-sided bar can go up by with these plates, in `unit`.
    func smallestBarStep(unit: ExerciseWeightUnit) -> Double? {
        WeightStepper.availablePlates(profile: self, unit: unit).first.map { $0.weight * 2 }
    }

    // MARK: - Reading

    private var plateItems: [RackItem] {
        var seen: [RackItem] = []
        for item in freeWeights.filter({ $0.isActive && $0.isPlates }).flatMap({ items(of: $0, as: .plate) }) {
            guard let index = seen.firstIndex(where: { $0.isSame(item.weight, item.unit) }) else {
                seen.append(item)
                continue
            }
            // Added up as the plate calculator adds them: no limit on either is no limit.
            seen[index].count = seen[index].count.flatMap { first in item.count.map { first + $0 } }
        }
        return seen
    }

    private func items(of owner: FreeWeights, as kind: RackKind) -> [RackItem] {
        var seen: [RackItem] = []
        for entry in owner.range where entry.isActive && !seen.contains(where: { $0.isSame(entry.availableWeights, entry.unit) }) {
            seen.append(RackItem(
                kind: kind, ownerId: owner.id, entryId: entry.id, weight: entry.availableWeights, unit: entry.unit, colour: entry.plateColour, count: entry.count
            ))
        }
        return seen
    }

    private var barItems: [RackItem] {
        loadableBars.filter(\.isActive).flatMap { bar in
            bar.baseWeights.filter(\.isActive).map {
                RackItem(kind: .bar, ownerId: bar.id, entryId: $0.id, weight: $0.baseWeight, unit: $0.unit, name: bar.name)
            }
        }
    }

    /// Long and short bands of one color and strength are one, as the tracker lists them.
    private var bandItems: [RackItem] {
        var seen: [RackItem] = []
        for band in bands where band.isActive {
            for entry in band.range where entry.isActive
            && !seen.contains(where: { $0.isSame(entry.availableResistance, entry.unit) && $0.colour == entry.bandColour }) {
                seen.append(RackItem(
                    kind: .band, ownerId: band.id, entryId: entry.id, weight: entry.availableResistance, unit: entry.unit, name: entry.name, colour: entry.bandColour
                ))
            }
        }
        return seen
    }

    // MARK: - Writing

    /// The plates a new one joins: iron ones when the gym has them.
    private var plateOwner: Int? {
        freeWeights.firstIndex { $0.id == "weight_plates" && $0.isActive }
            ?? freeWeights.firstIndex { $0.isPlates && $0.isActive }
            ?? freeWeights.firstIndex { $0.isPlates }
    }

    private mutating func putFreeWeight(_ draft: RackDraft, in index: Int?) {
        guard let index else { return }
        if !freeWeights[index].isActive {
            // It was off, so the gym had none of these.
            freeWeights[index].isActive = true
            for entry in freeWeights[index].range.indices { freeWeights[index].range[entry].isActive = false }
        }
        if let entry = freeWeights[index].range.firstIndex(where: { $0.unit == draft.unit && abs($0.availableWeights - draft.weight) < 0.001 }) {
            freeWeights[index].range[entry].isActive = true
            freeWeights[index].range[entry].count = nil
        } else {
            freeWeights[index].range.append(FreeWeightsAvailable(
                id: UUID().uuidString, plateColour: draft.colour, availableWeights: draft.weight, unit: draft.unit, isActive: true
            ))
        }
    }

    private mutating func putBar(_ draft: RackDraft) {
        guard let index = loadableBars.firstIndex(where: { $0.id == draft.barTypeId }) else { return }
        if !loadableBars[index].isActive {
            loadableBars[index].isActive = true
            for entry in loadableBars[index].baseWeights.indices { loadableBars[index].baseWeights[entry].isActive = false }
        }
        // The heaviest bar is loaded until one is chosen, so a heavier one would quietly take over.
        let loaded = loadableBars[index].loadedBaseWeight?.id
        if let entry = loadableBars[index].baseWeights.firstIndex(where: { $0.unit == draft.unit && abs($0.baseWeight - draft.weight) < 0.001 }) {
            loadableBars[index].baseWeights[entry].isActive = true
        } else {
            loadableBars[index].baseWeights.append(LoadableBarsBaseWeight(
                id: UUID().uuidString, baseWeight: draft.weight, unit: draft.unit, isActive: true
            ))
        }
        if let loaded { loadableBars[index].chosenBaseWeightId = loaded }
    }

    private mutating func putBand(_ draft: RackDraft) {
        guard let index = bands.firstIndex(where: \.isActive) ?? bands.indices.first else { return }
        if !bands[index].isActive {
            bands[index].isActive = true
            for entry in bands[index].range.indices { bands[index].range[entry].isActive = false }
        }
        if let entry = bands[index].range.firstIndex(where: {
            $0.unit == draft.unit && $0.bandColour == draft.colour && abs($0.availableResistance - draft.weight) < 0.001
        }) {
            bands[index].range[entry].isActive = true
        } else {
            // Sets remember a band by its name, so no two may share one.
            let taken = Set(bands.flatMap(\.range).map(\.name))
            let name = draft.name ?? ""
            bands[index].range.append(BandsAvailable(
                id: UUID().uuidString,
                name: taken.contains(name) ? Self.nextFreeName(after: name, taken: taken) : name,
                bandColour: draft.colour ?? "",
                availableResistance: draft.weight,
                unit: draft.unit,
                isActive: true
            ))
        }
    }

    private mutating func changePlates(like item: RackItem, _ change: (inout FreeWeightsAvailable) -> Void) {
        for owner in freeWeights.indices where freeWeights[owner].isActive && freeWeights[owner].isPlates {
            for entry in freeWeights[owner].range.indices
            where item.isSame(freeWeights[owner].range[entry].availableWeights, freeWeights[owner].range[entry].unit) {
                change(&freeWeights[owner].range[entry])
            }
        }
    }
}
