//
//  AddMealPresenterTests+Camera.swift
//  CompoundUnitTests
//

import Testing
import UIKit
@testable import Compound

/// The barcode scanner and the meal's camera, which share the logger's foot.
extension AddMealPresenterTests {

    /// The day's barcode button opens the logger with the scanner in its foot, and only once: closing it back to
    /// the tiles must not reopen it.
    @Test("Test Opening On The Barcode Opens The Scanner Once")
    func testOpeningOnTheBarcodeOpensTheScannerOnce() {
        let screen = makeScreen(opensOn: .barcode)

        screen.presenter.onViewAppear()
        #expect(screen.presenter.camera == .barcode)
        screen.presenter.onCameraClosed()
        screen.presenter.onViewAppear()

        #expect(screen.presenter.camera == nil)
        #expect(screen.router.shown.isEmpty)
    }

    /// A scanned food is on the plate at its usual amount, and its keypad takes the camera's place.
    @Test("Test A Scanned Food Is On The Plate And Asks How Much")
    func testAScannedFoodIsOnThePlateAndAsksHowMuch() {
        let screen = makeScreen()
        screen.presenter.onBarcodePressed()

        let scanner = screen.presenter.scannerDelegate
        #expect(!scanner.staysOpen)
        scanner.onFoodFound?(food("oats", authorId: nil))
        scanner.onClose?()
        #expect(names(screen) == ["Food oats"])
        #expect(screen.presenter.editing?.original.displayName == "Food oats")
        #expect(screen.presenter.isAmountOfScan)
        #expect(screen.presenter.camera == nil)

        screen.presenter.onScanAnotherPressed()
        #expect(names(screen) == ["Food oats"])
        #expect(screen.presenter.editing == nil)
        #expect(screen.presenter.camera == .barcode)
    }

    @Test("Test A Tiles Amount Closes The Camera")
    func testATilesAmountClosesTheCamera() {
        let oats = item(id: "a", calories: 100)
        let screen = makeScreen(meal: meal(items: [oats]))
        screen.presenter.onBarcodePressed()
        screen.presenter.onAmountPressed(oats)

        #expect(screen.presenter.camera == nil)
        #expect(screen.presenter.editing != nil)
        #expect(!screen.presenter.isAmountOfScan)
    }

    /// With Quick Add on, the amount isn't asked for, and the camera goes on to the next one.
    @Test("Test Quick Add Leaves A Scanned Foods Amount")
    func testQuickAddLeavesAScannedFoodsAmount() {
        let screen = makeScreen { $0.foodLogSettings.quickAddEnabled = true }
        screen.presenter.onBarcodePressed()

        let scanner = screen.presenter.scannerDelegate
        #expect(scanner.staysOpen)
        scanner.onFoodFound?(food("oats"))

        #expect(names(screen) == ["Food oats"])
        #expect(screen.presenter.editing == nil)
        #expect(screen.presenter.camera == .barcode)
    }

    @Test("Test Just Calories Goes From The Camera To Quick Add")
    func testJustCaloriesGoesFromTheCameraToQuickAdd() {
        let screen = makeScreen()
        screen.presenter.onBarcodePressed()
        screen.presenter.scannerDelegate.onJustCalories?()

        #expect(screen.presenter.camera == nil)
        #expect(screen.router.pickerDelegate?.opensOn == .quickAdd)
    }

    @Test("Test The Two Cameras Take Turns")
    func testTheTwoCamerasTakeTurns() async {
        let screen = makeScreen()
        screen.presenter.onBarcodePressed()
        screen.presenter.scannerDelegate.onReadsLabel?(true)
        #expect(screen.presenter.isReadingLabel)

        await screen.presenter.openMealCamera()
        #expect(screen.presenter.camera == .meal)
        #expect(screen.presenter.cameraAccess == .authorized)
        #expect(!screen.presenter.isReadingLabel)

        screen.presenter.onPhotographPressed()
        #expect(screen.presenter.camera == nil)
    }

    @Test("Test A Photo Taken Closes The Camera")
    func testAPhotoTakenClosesTheCamera() async {
        let screen = makeScreen()
        await screen.presenter.openMealCamera()
        await screen.presenter.onPhotoPicked(UIImage())

        #expect(screen.presenter.camera == nil)
        #expect(screen.presenter.check?.photo != nil)
    }

    /// The panel says so in the camera's place, and describing the meal is one way on.
    @Test("Test A Camera Turned Off Is Said In Its Place")
    func testACameraTurnedOffIsSaidInItsPlace() async {
        let screen = makeScreen { $0.cameraPermission = .denied }
        await screen.presenter.openMealCamera()
        #expect(screen.presenter.camera == .meal)
        #expect(screen.presenter.cameraAccess == .denied)

        screen.presenter.onDescribePressed()
        #expect(screen.presenter.camera == nil)
        #expect(screen.presenter.searchRequests == 1)
    }
}
