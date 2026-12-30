//
//  OwnArtTests.swift
//  CompoundUnitTests
//

import Foundation
import SwiftUI
import Testing
import UIKit
@testable import Compound

/// The app's own drawings: the muscle map, the food pictures and the weight plates.
@MainActor
struct OwnArtTests {

    // MARK: - The muscle map

    /// Serratus is the one muscle with no shape of its own.
    @Test("Test Every Muscle But One Is Drawn")
    func testMusclesDrawn() {
        let drawn = Set(BodySide.allCases.flatMap { $0.muscles.keys })
        #expect(Set(Muscles.allCases).subtracting(drawn) == [.serratus])
    }

    @Test("Test Every Shape Is Inside Its Side")
    func testInside() {
        let box = CGRect(origin: .zero, size: BodySide.size)
        for side in BodySide.allCases {
            #expect(box.contains(side.silhouette.boundingRect))
        }
    }

    @Test("Test A Tap Finds The Muscle Under It")
    func testTap() {
        let sides = BodySide.allCases
        #expect(MuscleMap.muscle(at: CGPoint(x: 97, y: 108), sides: sides) == .chest)
        #expect(MuscleMap.muscle(at: CGPoint(x: 63, y: 108), sides: sides) == .chest)
        #expect(MuscleMap.muscle(at: CGPoint(x: 160 + 100, y: 230), sides: sides) == .glutes)
        #expect(MuscleMap.muscle(at: CGPoint(x: 5, y: 5), sides: sides) == nil)
        #expect(MuscleMap.muscle(at: CGPoint(x: -1, y: 108), sides: sides) == nil)
        #expect(MuscleMap.muscle(at: CGPoint(x: 400, y: 108), sides: sides) == nil)
    }

    @Test("Test A Close-Up Shows The Side With The Main Muscles")
    func testFocus() throws {
        let row = try #require(MuscleFocus([.lats: .primary, .biceps: .secondary]).frame)
        #expect(row.side == .back)
        let press = try #require(MuscleFocus([.chest: .primary, .triceps: .secondary]).frame)
        #expect(press.side == .front)
        #expect(press.square.minY >= 4 && press.square.maxY <= BodySide.size.height)
        #expect(MuscleFocus([:]).frame == nil)
        #expect(MuscleFocus([.serratus: .primary]).frame == nil)
    }

    // MARK: - Food

    @Test("Test Every Food Picture Is In The App")
    func testAssets() {
        for picture in FoodPicture.allCases {
            #expect(UIImage(named: picture.assetName) != nil, "\(picture.rawValue)")
        }
    }

    @Test("Test A Food Gets Its Picture By Its Name", arguments: [
        ("Chicken Breast, grilled", FoodPicture.chicken),
        ("Peanut Butter", .nuts),
        ("Almond Milk", .milk),
        ("Whey Protein", .shake),
        ("Plátano", .banana),
        ("Huevos revueltos", .eggs),
        ("Sweet Potato", .potato)
    ])
    func testNames(name: String, picture: FoodPicture) {
        #expect(FoodPicture(named: name) == picture)
    }

    /// No picture beats a wrong one.
    @Test("Test Something Else With The Same Word Gets None", arguments: ["Apple Juice", "Chocolate Milk", "Eggplant", "Tomato", "", "Rice Pudding Ice Cream"])
    func testNoPicture(name: String) {
        #expect(FoodPicture(named: name) == nil)
    }

    // MARK: - Weight plates

    @Test("Test The Rack Holds What Is Earned And The Next One")
    func testRack() {
        let rack = Milestone.rack(.workouts, done: 27)
        #expect(rack.map(\.count) == [1, 10, 25, 50])
        #expect(rack.map(\.isEarned) == [true, true, true, false])
        #expect(Milestone.rack(.weeks, done: 0).map(\.count) == [4])
        #expect(Milestone.rack(.weeks, done: 500).allSatisfy { $0.isEarned })
    }

    @Test("Test Only A Round Number Earns A Plate")
    func testEarned() throws {
        let lifts = [ProgressLogs.Lift("bench", 80, 5)]
        let sessions = (0..<10).map { ProgressLogs.session($0, lifts) }
        let latest = try #require(sessions.first)
        #expect(Milestone.earned(by: latest, in: sessions)?.count == 10)
        #expect(Milestone.earned(by: latest, in: [])?.count == 1)
        #expect(Milestone.earned(by: latest, in: Array(sessions.prefix(3))) == nil)
        #expect(Milestone.earned(by: ProgressLogs.session(0, lifts, isFinished: false), in: []) == nil)
        // A deleted workout doesn't count.
        #expect(Milestone.earned(by: latest, in: [ProgressLogs.session(3, lifts, isDeleted: true)])?.count == 1)
    }
}
