//
//  GymRackModelTests.swift
//  CompoundUnitTests
//

import Testing
import Foundation
@testable import Compound

/// What a gym has on its rack, a stack read off its machine, and a weight that can't be made.
@MainActor
struct GymRackModelTests {

    // MARK: - The rack

    @Test("A plate that iron and bumpers share is one thing, and its counts add up")
    func plates() {
        var gym = RackFixtures.gym
        gym.freeWeights.append(FreeWeights(
            id: "bumper_plates", name: "Bumper Plates", needsColour: true, isPlates: true,
            range: [RackFixtures.weight(20, count: 2)], isActive: true
        ))
        gym.setPlateCount(4, of: gym.rack(.plate, unit: .kilograms)[0])

        let plates = gym.rack(.plate, unit: .kilograms)

        #expect(plates.map(\.weight) == [20, 10, 2.5])
        #expect(plates[0].count == 4)
        #expect(plates[1].count == nil)
    }

    @Test("Adding one switches on the catalogue's entry, and adds one it doesn't have")
    func putting() {
        var gym = RackFixtures.gym

        gym.putOnRack(RackDraft(kind: .plate, weight: 5, unit: .kilograms))
        gym.putOnRack(RackDraft(kind: .plate, weight: 0.5, unit: .kilograms))
        gym.putOnRack(RackDraft(kind: .plate, weight: 0.5, unit: .kilograms))

        #expect(gym.rack(.plate, unit: .kilograms).map(\.weight) == [20, 10, 5, 2.5, 0.5])
        #expect(gym.freeWeights[0].range.count == 5)
        #expect(gym.smallestBarStep(unit: .kilograms) == 1)
    }

    @Test("A heavier bar doesn't become the loaded one by itself")
    func bars() {
        var gym = RackFixtures.gym

        gym.putOnRack(RackDraft(kind: .bar, weight: 25, unit: .kilograms))

        #expect(gym.rack(.bar, unit: .kilograms).map(\.weight) == [20, 25])
        #expect(gym.loadableBars[0].loadedBaseWeight?.baseWeight == 20)
    }

    @Test("The first dumbbell in a gym that had none brings only itself")
    func firstDumbbell() {
        var gym = RackFixtures.gym
        gym.freeWeights[1].isActive = false

        gym.putOnRack(RackDraft(kind: .dumbbell, weight: 12, unit: .kilograms))

        #expect(gym.rack(.dumbbell, unit: .kilograms).map(\.weight) == [12])
    }

    @Test("Taken off is switched off, and adding it again brings it back")
    func takingOff() {
        var gym = RackFixtures.gym
        let ten = gym.rack(.dumbbell, unit: .kilograms)[0]

        gym.takeOffRack(ten)
        #expect(gym.rack(.dumbbell, unit: .kilograms).map(\.weight) == [20])
        #expect(gym.freeWeights[1].range.count == 2)

        gym.putOnRack(RackDraft(kind: .dumbbell, weight: 10, unit: .kilograms))
        #expect(gym.rack(.dumbbell, unit: .kilograms).map(\.weight) == [10, 20])
        #expect(gym.freeWeights[1].range.count == 2)
    }

    @Test("Two bands of one name stay two, as sets remember a band by its name")
    func bands() {
        var gym = RackFixtures.gym

        gym.putOnRack(RackDraft(kind: .band, weight: 20, unit: .kilograms, name: "Green Band", colour: "#00FF00"))
        gym.putOnRack(RackDraft(kind: .band, weight: 25, unit: .kilograms, name: "Green Band", colour: "#00FF00"))

        let names = gym.rack(.band, unit: .kilograms).compactMap(\.name)
        #expect(names.count == 2)
        #expect(Set(names).count == 2)
    }

    @Test("What is added is still there after the gym is saved and read back")
    func roundTrip() throws {
        var gym = GymProfileModel.mock
        gym.putOnRack(RackDraft(kind: .plate, weight: 0.75, unit: .kilograms))
        gym.putOnRack(RackDraft(kind: .bar, weight: 13, unit: .kilograms))

        let read = try JSONDecoder().decode(GymProfileModel.self, from: JSONEncoder().encode(gym))

        #expect(read.rack(.plate, unit: .kilograms).contains { $0.weight == 0.75 })
        #expect(read.rack(.bar, unit: .kilograms).contains { $0.weight == 13 })
    }

    // MARK: - A stack

    private var stack: WeightStack {
        WeightStack(id: "s", name: "Stack", minWeight: 5, maxWeight: 25, increment: 5, unit: .kilograms, isActive: true)
    }

    @Test("The top plate, the step and how many there are, each on its own")
    func evenStack() {
        var stack = stack
        stack.setTopPlate(4)
        #expect(stack.pinPositions == [4, 9, 14, 19, 24])
        stack.setStep(7)
        #expect(stack.pinPositions == [4, 11, 18, 25, 32])
        stack.setSlabCount(3)
        #expect(stack.pinPositions == [4, 11, 18])
        stack.setSlabCount(0)
        #expect(stack.pinPositions == [4])
    }

    @Test("From one plate down the steps can change")
    func unevenStack() {
        var stack = stack
        stack.setStep(7, from: 3)
        #expect(stack.pinPositions == [5, 10, 15, 22, 29])
        #expect(stack.step(at: 3) == 7)
        #expect(stack.step(at: 0) == 5)
        stack.setSlabCount(6)
        #expect(stack.pinPositions.last == 36)
        stack.setStep(5)
        #expect(stack.weights == nil)
        #expect(stack.pinPositions.count == 6)
    }

    // MARK: - A weight that can't be made

    private func unloadable(_ total: Double, _ ref: EquipmentRef, gym: GymProfileModel? = nil) -> UnloadableWeight? {
        let gym = gym ?? RackFixtures.gym
        let step = WeightStepper.steps(for: [ref], profile: gym, unit: .kilograms)
        return UnloadableWeight(total: total, step: step, equipment: [ref], gym: gym, unit: .kilograms)
    }

    @Test("Between two loads: both, and the plate that would make it")
    func missingPlate() throws {
        let weight = try #require(unloadable(81, RackFixtures.barbell))

        #expect(weight.below == 80)
        #expect(weight.above == 85)
        #expect(weight.missing == RackDraft(kind: .plate, weight: 0.5, unit: .kilograms))

        var gym = RackFixtures.gym
        gym.putOnRack(try #require(weight.missing))
        #expect(unloadable(81, RackFixtures.barbell, gym: gym) == nil)
    }

    @Test("Nothing is offered that no plate could be", arguments: [80.3, 12.0])
    func noPlate(total: Double) throws {
        let weight = try #require(unloadable(total, RackFixtures.barbell))
        #expect(weight.missing == nil)
    }

    @Test("A dumbbell the gym hasn't got")
    func missingDumbbell() throws {
        let weight = try #require(unloadable(12, RackFixtures.dumbbells))
        #expect(weight.below == 10)
        #expect(weight.above == 20)
        #expect(weight.missing == RackDraft(kind: .dumbbell, weight: 12, unit: .kilograms))
    }

    @Test("A weight that can be loaded, or that nothing limits, says nothing")
    func loadable() {
        #expect(unloadable(85, RackFixtures.barbell) == nil)
        #expect(unloadable(20, RackFixtures.dumbbells) == nil)
        #expect(unloadable(33.3, EquipmentRef(kind: .loadableBar, id: "none")) == nil)
    }
}

/// A gym with a 20 kg bar, plates of 20, 10 and 2.5 (and a 5 that is off), and dumbbells of 10 and 20.
@MainActor
enum RackFixtures {
    static let barbell = EquipmentRef(kind: .loadableBar, id: "barbell")
    static let dumbbells = EquipmentRef(kind: .freeWeight, id: "dumbbells")

    static func weight(_ weight: Double, isActive: Bool = true, count: Int? = nil) -> FreeWeightsAvailable {
        FreeWeightsAvailable(
            id: "\(weight)-\(count ?? 0)", plateColour: nil, availableWeights: weight, unit: .kilograms, isActive: isActive, count: count
        )
    }

    static var gym: GymProfileModel {
        GymProfileModel(
            id: "gym-1",
            authorId: "author-1",
            name: "My Gym",
            freeWeights: [
                FreeWeights(
                    id: "weight_plates", name: "Plates", needsColour: true, isPlates: true,
                    range: [weight(20), weight(10), weight(5, isActive: false), weight(2.5)], isActive: true
                ),
                FreeWeights(id: "dumbbells", name: "Dumbbells", needsColour: false, range: [weight(10), weight(20)], isActive: true)
            ],
            loadableBars: [GymEquipmentFixtures.loadableBars([GymEquipmentFixtures.barBase(20)])],
            bands: [Bands(id: "bands", name: "Bands", range: [], isActive: true)]
        )
    }
}
