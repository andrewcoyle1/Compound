//
//  BarcodeScannerPresenterTests+Closing.swift
//  CompoundUnitTests
//

import Testing
@testable import Compound

/// The scanner is part of the screen it is on, so it says when it is done and what it is reading.
extension BarcodeScannerPresenterTests {

    @Test("Test It Closes Once It Has What It Was Opened For")
    func testItClosesOnceItHasWhatItWasOpenedFor() async {
        var steps: [String] = []
        let screen = makeScreen(delegate: BarcodeScannerDelegate(onFoodFound: { _ in steps.append("found") }, onClose: { steps.append("closed") }))
        await detect("5012345678900", on: screen)
        #expect(steps == ["found", "closed"])

        steps = []
        let digits = makeScreen(delegate: BarcodeScannerDelegate(onBarcodeScanned: { _ in steps.append("read") }, onClose: { steps.append("closed") }))
        digits.presenter.onBarcodeDetected("5012345678900")
        #expect(steps == ["read", "closed"])
    }

    /// With Quick Add on. The code is still in front of the camera, and mustn't be found again and again.
    @Test("Test Staying Open Looks Past The Code Just Read")
    func testStayingOpenLooksPastTheCodeJustRead() async {
        var found = 0
        var closed = 0
        let screen = makeScreen(delegate: BarcodeScannerDelegate(onFoodFound: { _ in found += 1 }, onClose: { closed += 1 }, staysOpen: true))
        screen.presenter.onViewAppear(delegate: screen.delegate)
        await detect("5012345678900", on: screen)

        #expect(closed == 0)
        #expect(screen.presenter.isScanning)
        #expect(screen.presenter.scannedCode == nil)
        #expect(screen.presenter.isRead("5012345678900"))
        #expect(!screen.presenter.isRead("4000000000000"))
        await detect("5012345678900", on: screen)
        #expect(found == 1)
        await detect("4000000000000", on: screen)
        #expect(found == 2)
    }

    /// The food would land on the plate, and ask for its amount, after the camera was closed.
    @Test("Test An Answer After It Has Gone Is Dropped")
    func testAnAnswerAfterItHasGoneIsDropped() async {
        var found = 0
        let screen = makeScreen(delegate: BarcodeScannerDelegate(onFoodFound: { _ in found += 1 }))
        screen.presenter.onBarcodeDetected("5012345678900")
        screen.presenter.onViewDisappear(delegate: screen.delegate)
        await TestManagers.eventually { !screen.presenter.isLookingUpBarcode }
        #expect(found == 0)
    }

    @Test("Test Turning To A Label And Back Is Told")
    func testTurningToALabelAndBackIsTold() {
        var told: [Bool] = []
        let screen = makeScreen(delegate: BarcodeScannerDelegate(onReadsLabel: { told.append($0) }))
        screen.presenter.onModePressed(.label)
        screen.presenter.onModePressed(.barcode)
        screen.presenter.onScanLabelPressed()
        #expect(told == [true, false, true])
        #expect(screen.presenter.recognisedTypes == [.text()])
    }
}
