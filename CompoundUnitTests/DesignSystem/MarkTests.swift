//
//  MarkTests.swift
//  CompoundUnitTests
//
//  The app's mark: that it is the icon's, that its motions start and end where they should, and how full the bar is.
//

import Testing
import SwiftUI
import Foundation
@testable import Compound

/// Every check here asks `cgPath` what is inside: on iOS 26, SwiftUI's own `Path.contains` is wrong along whole rows of points, though it paints them right.
struct MarkShapeTests {

    private static let assets = URL(fileURLWithPath: #filePath)
        .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        .appendingPathComponent("Compound/SupportingFiles/AppIcon.icon/Assets")

    /// The outlines in a file that scripts/app-icon.py wrote: only M, L and Z.
    private static func icon(_ name: String) throws -> Path {
        let text = try String(contentsOf: assets.appendingPathComponent("\(name).svg"), encoding: .utf8)
        let data = try #require(text.firstMatch(of: /\sd="([^"]+)"/)).1
        var path = Path()
        for ring in data.split(separator: "Z") {
            path.addLines(ring.dropFirst().split(separator: "L").map { pair in
                let numbers = pair.split(separator: " ").compactMap { Double($0) }
                return CGPoint(x: numbers[0], y: numbers[1])
            })
            path.closeSubpath()
        }
        return path
    }

    @Test(arguments: ["Plate", "Middle"])
    func isTheIconsOwnShape(name: String) throws {
        let icon = try Self.icon(name).cgPath
        let drawn = (name == "Plate" ? MarkShape.plate : MarkShape.middle).cgPath
        var inside = 0
        var different = 0
        for across in stride(from: 100.0, to: 924, by: 8) {
            for down in stride(from: 100.0, to: 924, by: 8) {
                let point = CGPoint(x: across, y: down)
                let isInIcon = icon.contains(point, using: .evenOdd)
                if isInIcon { inside += 1 }
                if isInIcon != drawn.contains(point) { different += 1 }
            }
        }
        #expect(inside > 500)
        // Points on the very edge can fall either way: cutting one path from another moves an edge by up to half a unit.
        #expect(different <= 20, "\(different) of \(inside) points differ")
    }

    /// The bite takes the third, so a plate that is not bitten yet has to have it.
    @Test(arguments: [98.0, 234, 346])
    func theWholePlateHasThreeHandHoles(degrees: Double) {
        let angle = Angle.degrees(degrees).radians
        let point = CGPoint(x: MarkShape.center.x + 260 * cos(angle), y: MarkShape.center.y + 260 * sin(angle))
        #expect(!MarkShape.wholePlate.cgPath.contains(point))
    }
}

struct MarkPoseTests {

    @Test func aBiteTravelsInAndStays() throws {
        #expect(MarkPose.bite(at: 0.3, start: 0.36) == nil)
        #expect(try #require(MarkPose.bite(at: 0.36 + MarkPose.biteTime, start: 0.36)) < 0.001)
        #expect(MarkPose.bite(at: 5, start: 0.36) == 0)
    }

    @Test func turningRestsLinedUp() {
        #expect(MarkPose.turning(at: 0) == MarkPose())
        for time in [MarkPose.turnTime, 1.8, 2.09] {
            #expect(MarkPose.turning(at: time).middleTurn == .degrees(360))
            #expect(MarkPose.turning(at: time).plateTurn == .degrees(-360))
        }
        #expect(MarkPose.turning(at: MarkPose.turnLength) == MarkPose())
    }

    @Test(arguments: [0.3, 0.8, 1.2])
    func thePlateTurnsAgainstItsMiddle(time: Double) {
        let pose = MarkPose.turning(at: time)
        #expect(pose.middleTurn > .zero)
        #expect(pose.plateTurn == -pose.middleTurn)
        #expect(MarkPose.turning(at: time + 0.1).middleTurn > pose.middleTurn)
    }

    @Test func thePlateIsEatenThenFresh() {
        #expect(MarkPose.eaten(at: 0.5).bites == [nil, nil, nil, nil, nil])
        #expect(MarkPose.eaten(at: 2.4).bites == [0, 0, 0, 0, 0])
        #expect(MarkPose.eaten(at: MarkPose.eatenLength + 0.5).bites == [nil, nil, nil, nil, nil])
    }
}

struct OpeningTimelineTests {

    private static let sizes = [CGSize(width: 393, height: 852), CGSize(width: 1376, height: 1032)]

    @Test(arguments: sizes)
    func startsAsTheLaunchScreensWholePlate(size: CGSize) {
        let start = OpeningTimeline(time: 0, size: size)
        #expect(start.markOpacity == 1)
        #expect(start.holeRadius == nil)
        #expect(start.pose.bites == [nil])
        #expect(start.pose.scale == 1)
        let width = start.scale * 2 * MarkShape.plateRadius
        #expect(abs(width - min(size.width, size.height) * OpeningTimeline.plateShare) < 0.001)
    }

    @Test func theLaunchScreenHasTheSameSize() throws {
        let file = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
            .appendingPathComponent("Compound/Root/LaunchScreen.storyboard")
        let text = try String(contentsOf: file, encoding: .utf8)
        let shares = text.matches(of: /multiplier="([0-9.]+)"/).compactMap { Double($0.1) }
        #expect(shares == [OpeningTimeline.plateShare, OpeningTimeline.plateShare, OpeningTimeline.plateShare])
    }

    @Test(arguments: sizes)
    func endsWithNothingLeftOverTheApp(size: CGSize) throws {
        let end = OpeningTimeline(time: OpeningTimeline.ends, size: size)
        #expect(end.markOpacity == 0)
        #expect(try #require(end.holeRadius) > hypot(size.width, size.height) / 2)
    }

    @Test func isBittenBeforeItOpens() {
        let moment = OpeningTimeline(time: OpeningTimeline.opens, size: Self.sizes[0])
        #expect(moment.pose.bites == [0])
        #expect(moment.holeRadius == nil)
    }
}

@MainActor
struct LoadBarTests {

    @Test func fillsByFifthsAndIsFullOnlyAtTheEnd() {
        #expect(LoadBar.pairs(done: 0, total: 40) == 0)
        #expect(LoadBar.pairs(done: 8, total: 40) == 1)
        #expect(LoadBar.pairs(done: 39, total: 40) == 4)
        #expect(LoadBar.pairs(done: 40, total: 40) == 5)
        #expect(LoadBar.pairs(done: 1, total: 2) == 2)
        #expect(LoadBar.pairs(done: 3, total: 0) == 0)
    }
}
