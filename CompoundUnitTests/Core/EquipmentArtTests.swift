//
//  EquipmentArtTests.swift
//  CompoundUnitTests
//

import Testing
import UIKit
@testable import Compound

@MainActor
struct EquipmentArtTests {

    @Test("Everything in the equipment catalogue has its picture, in light and dark")
    func everythingIsDrawn() throws {
        #expect(EquipmentArt.drawn.count == 171)
        for type in EquipmentArt.drawn.sorted() {
            let name = try #require(EquipmentArt.picture(of: type))
            let light = UIImage(named: name, in: .main, compatibleWith: UITraitCollection(userInterfaceStyle: .light))
            let dark = UIImage(named: name, in: .main, compatibleWith: UITraitCollection(userInterfaceStyle: .dark))
            #expect(light != nil, "\(type)")
            #expect(dark != nil, "\(type)")
        }
    }

    @Test func aSecondMachineShowsTheOneItWorksAs() throws {
        var machine = try #require(PinLoadedMachine.catalogue.first { $0.typeId == "pec_deck" })
        machine.id = "another"
        machine.name = "Pec Deck 2"
        #expect(machine.picture == "EquipmentArt/pec_deck")
        #expect(AnyEquipment(machine).picture == "EquipmentArt/pec_deck")
    }

    @Test func aMachineLikeNoneInTheCatalogueHasNone() throws {
        var machine = try #require(PinLoadedMachine.catalogue.first)
        machine.id = "mine"
        machine.typeId = "mine"
        #expect(machine.picture == nil)
    }

    @Test func aPictureSavedByAnOlderAppGivesWayToOurs() throws {
        let barbell = try #require(LoadableBars.defaultLoadableBars.first { $0.typeId == "barbell" })
        #expect(barbell.imageName == "barbell_icon")
        #expect(barbell.picture == "EquipmentArt/barbell")
    }
}
