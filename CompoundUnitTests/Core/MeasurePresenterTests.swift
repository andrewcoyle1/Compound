//
//  MeasurePresenterTests.swift
//  CompoundUnitTests
//

import Testing
import Foundation
import SwiftUI
@testable import Compound

/// Measuring several places in one go.
@MainActor
struct MeasurePresenterTests {

    private final class Interactor: SpyGlobalInteractor, MeasureInteractor {
        var currentUser: UserModel? = UserModel(userId: "user-1")
        var bodyMeasurements: [BodyMeasurementEntry] = []
        private(set) var saved: [BodyMeasurementEntry] = []
        var saveError: Error?

        /// It doesn't come back into `bodyMeasurements`, as when a listener is slow.
        func saveBodyMeasurement(bodyMeasurement: BodyMeasurementEntry) async throws {
            if let saveError { throw saveError }
            saved.append(bodyMeasurement)
        }
    }

    private final class Router: MeasureRouter {
        let router: AnyRouter = TestRouting.anyRouter
        private(set) var logged: [BodyMeasurementKind] = []

        private(set) var onGone: (() -> Void)?

        func showLogMeasurementView(kind: BodyMeasurementKind, onGone: @escaping () -> Void) {
            logged.append(kind)
            self.onGone = onGone
        }
        func showDevSettingsView() { }
    }

    private let interactor = Interactor()
    private let router = Router()
    private let now = Date(timeIntervalSince1970: 1_798_632_000)

    private func daysAgo(_ days: Int) -> Date { now.addingTimeInterval(Double(-days) * 86_400) }

    private func make(_ kind: BodyMeasurementKind? = nil) -> MeasurePresenter {
        MeasurePresenter(interactor: interactor, router: router, delegate: MeasureDelegate(kind: kind), now: now)
    }

    @Test("Test The First Time Starts With The Waist")
    func testFirstTime() {
        let presenter = make()
        #expect(presenter.places == [.waist, .hips, .chest])
        #expect(presenter.current == .waist)
        #expect(presenter.value == 80)
        #expect(presenter.lastTime(.waist) == nil)
        #expect(!presenter.isSet)
    }

    @Test("Test It Starts With Last Times Places And Figures")
    func testLastTime() {
        interactor.bodyMeasurements = [
            BodyMeasurementEntry(authorId: "user-1", waistCircumference: 86, hipCircumference: 99, date: daysAgo(60)),
            BodyMeasurementEntry(authorId: "user-1", neckCircumference: 39, waistCircumference: 84.6, date: daysAgo(30)),
            BodyMeasurementEntry(authorId: "user-1", weightKg: 82, date: daysAgo(1))
        ]
        let presenter = make()
        #expect(presenter.places == [.neck, .waist])
        presenter.onPlacePicked(.waist)
        #expect(presenter.value == 84.6)
        #expect(presenter.lastTime(.waist) == 84.6)
        #expect(presenter.isSet)
    }

    @Test("Test Where The Ruler Starts Is Not Saved For A Place Never Measured")
    func testNobodysFigure() async {
        let presenter = make()
        await presenter.onSavePressed()
        #expect(interactor.saved.isEmpty)

        presenter.value = 82
        await presenter.onSavePressed()
        #expect(interactor.saved.last?.waistCircumference == 82)
        // The next place has no figure of its own yet.
        #expect(presenter.current == .hips)
        #expect(!presenter.isSet)
    }

    @Test("Test It Can Start At One Place")
    func testStart() {
        #expect(make(.leftBicep).places.first == .leftBicep)
        #expect(make(.hips).current == .hips)
    }

    @Test("Test Each Save Keeps The Ones Before It In The Days Entry")
    func testSaves() async {
        interactor.bodyMeasurements = [BodyMeasurementEntry(id: "today", authorId: "user-1", weightKg: 82, date: now)]
        let presenter = make()
        presenter.value = 84
        await presenter.onSavePressed()
        #expect(presenter.current == .hips)
        #expect(presenter.doneFigure(.waist) == "84")
        presenter.value = 98.5
        await presenter.onSavePressed()

        #expect(interactor.saved.map(\.id) == ["today", "today"])
        #expect(interactor.saved.last?.weightKg == 82)
        #expect(interactor.saved.last?.waistCircumference == 84)
        #expect(interactor.saved.last?.hipCircumference == 98.5)
    }

    @Test("Test Inches Are Stored As Centimeters")
    func testInches() async {
        interactor.currentUser = UserModel(userId: "user-1", submittedLengthUnitPreference: .inches)
        let presenter = make()
        presenter.value = 33
        await presenter.onSavePressed()
        #expect(abs((interactor.saved.last?.waistCircumference ?? 0) - 83.82) < 0.001)
    }

    @Test("Test A Skipped Place Comes Round Again")
    func testSkip() async {
        let presenter = make()
        presenter.onSkipPressed()
        #expect(presenter.current == .hips)
        presenter.value = 98
        await presenter.onSavePressed()
        presenter.value = 101
        await presenter.onSavePressed()
        #expect(presenter.current == .waist)
        #expect(presenter.next == nil)
    }

    @Test("Test Another Place Joins The Round")
    func testAdding() {
        let presenter = make()
        presenter.onPlaceAdded(.neck)
        #expect(presenter.places.last == .neck)
        #expect(presenter.current == .neck)
        #expect(!presenter.others.contains(.neck))
    }

    @Test("Test A Failed Save Stays Where It Is")
    func testFailure() async {
        interactor.saveError = URLError(.cannotWriteToFile)
        let presenter = make()
        presenter.value = 84
        await presenter.onSavePressed()
        #expect(presenter.current == .waist)
        #expect(presenter.done.isEmpty)
        #expect(interactor.trackedEventNames == ["MeasureView_Save_Fail"])
    }

    @Test("Test Another Day Opens The Logger For This Place")
    func testAnotherDay() {
        make(.hips).onAnotherDayPressed()
        #expect(router.logged == [.hips])
    }

    /// The round held on to the day's entry as it was, so the next save put the older figure back.
    @Test("Test A Figure Saved For Today From Another Day Is Kept")
    func testAnotherDaySavedForToday() async {
        interactor.bodyMeasurements = [BodyMeasurementEntry(id: "today", authorId: "user-1", waistCircumference: 74.5, date: now)]
        let presenter = make(.waist)
        presenter.onPlaceAdded(.hips)
        presenter.value = 98
        await presenter.onSavePressed()
        #expect(presenter.current == .waist)
        #expect(presenter.value == 74.5)

        presenter.onAnotherDayPressed()
        interactor.bodyMeasurements = [
            BodyMeasurementEntry(id: "today", authorId: "user-1", waistCircumference: 76.5, hipCircumference: 98, date: now)
        ]
        router.onGone?()
        #expect(presenter.value == 76.5)

        await presenter.onSavePressed()
        #expect(interactor.saved.last?.waistCircumference == 76.5)
        #expect(interactor.saved.last?.hipCircumference == 98)
    }

    @Test("Test Closing Another Day Without Saving Keeps The Figure Being Set")
    func testAnotherDayClosed() {
        let presenter = make()
        presenter.value = 83
        presenter.onAnotherDayPressed()
        router.onGone?()
        #expect(presenter.value == 83)
        #expect(presenter.isSet)
    }
}
