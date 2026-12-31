//
//  CameraPanelTests.swift
//  CompoundUnitTests
//

import Testing
import UIKit
@testable import Compound

struct CameraPanelTests {

    // MARK: - Pulling it

    @Test("Test A Pull Makes It Tall Or Closes It A Step At A Time")
    func testAPullMovesItAStep() {
        #expect(CameraPanelStop.low.after(pulled: 200) == .tall)
        #expect(CameraPanelStop.tall.after(pulled: 200) == .tall)
        #expect(CameraPanelStop.tall.after(pulled: -200) == .low)
        #expect(CameraPanelStop.low.after(pulled: -200) == .closed)
    }

    @Test("Test A Small Pull Leaves It Where It Was")
    func testASmallPullLeavesIt() {
        #expect(CameraPanelStop.low.after(pulled: 40) == .low)
        #expect(CameraPanelStop.low.after(pulled: -40) == .low)
        #expect(CameraPanelStop.tall.after(pulled: -40) == .tall)
    }

    @Test("Test Its Height Follows The Pull And Never Fills The Screen")
    func testItsHeightFollowsThePull() {
        let low = CameraPanelStop.low.height(in: 700)
        let tall = CameraPanelStop.tall.height(in: 700)
        #expect(low < tall)
        #expect(tall < 700)
        #expect(CameraPanelStop.low.height(in: 700, pulled: 50) == low + 50)
        #expect(CameraPanelStop.low.height(in: 700, pulled: 5_000) == tall)
        #expect(CameraPanelStop.low.height(in: 700, pulled: -5_000) > 0)
    }

    @Test("Test At Its Tallest There Is Room For The Row Over It", arguments: [(709, 108), (590, 108), (709, 270), (590, 270)])
    func testThereIsRoomForTheRowOverIt(length: CGFloat, row: CGFloat) {
        #expect(CameraPanelStop.tall.height(in: length, under: row) + row <= length)
        #expect(CameraPanelStop.tall.height(in: length, under: row) > CameraPanelStop.low.height(in: length, under: row))
    }

    // MARK: - What a photo keeps

    /// Its middle, cut to the panel's shape, at the photo's own size along one side.
    @Test("Test A Photo Keeps What The Panel Showed", arguments: [
        (CGSize(width: 400, height: 300), CGRect(x: 0, y: 875, width: 3_000, height: 2_250)),
        (CGSize(width: 300, height: 600), CGRect(x: 500, y: 0, width: 2_000, height: 4_000))
    ])
    func testAPhotoKeepsWhatThePanelShowed(panel: CGSize, kept: CGRect) {
        let visible = CameraCrop.visible(of: CGSize(width: 3_000, height: 4_000), in: panel)
        #expect(abs(visible.minX - kept.minX) < 0.01)
        #expect(abs(visible.minY - kept.minY) < 0.01)
        #expect(abs(visible.width - kept.width) < 0.01)
        #expect(abs(visible.height - kept.height) < 0.01)
    }

    @Test("Test A Photo Is Kept Whole When The Panel Has No Size Yet")
    func testAPhotoIsKeptWholeWithNoPanel() {
        #expect(CameraCrop.visible(of: CGSize(width: 30, height: 40), in: .zero) == CGRect(x: 0, y: 0, width: 30, height: 40))
    }

    @Test("Test A Large Photo Is Made Smaller")
    func testALargePhotoIsMadeSmaller() async throws {
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        let photo = UIGraphicsImageRenderer(size: CGSize(width: 3_000, height: 4_000), format: format).image {
            $0.fill(CGRect(x: 0, y: 0, width: 3_000, height: 4_000))
        }
        let data = try #require(photo.jpegData(compressionQuality: 0.5))
        let image = try #require(await CameraCrop.image(from: data, shownIn: CGSize(width: 400, height: 300)))
        #expect(abs(image.size.width - 2_048) <= 1)
        #expect(abs(image.size.height - 1_536) <= 1)
        #expect(await CameraCrop.image(from: Data(), shownIn: .zero) == nil)
    }
}
