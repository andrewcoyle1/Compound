//
//  ScaleWeightPresenterTests.swift
//  CompoundUnitTests
//

import Testing
import Foundation
import SwiftUI
@testable import Compound

/// Every Weigh-In: the list, the ones far off, and changing, deleting and putting back.
@MainActor
struct ScaleWeightPresenterTests {

    private final class Interactor: SpyGlobalInteractor, ScaleWeightInteractor {
        var currentUser: UserModel? = UserModel(userId: "user-1")
        var bodyMeasurements: [BodyMeasurementEntry] = []
        private(set) var saved: [BodyMeasurementEntry] = []
        private(set) var profileWeights: [Double] = []
        var saveError: Error?

        func saveBodyMeasurement(bodyMeasurement: BodyMeasurementEntry) async throws {
            if let saveError { throw saveError }
            saved.append(bodyMeasurement)
            bodyMeasurements.removeAll { $0.id == bodyMeasurement.id }
            bodyMeasurements.append(bodyMeasurement)
        }

        func updateWeight(userId: String, weight: Double, weightUnitPreference: WeightUnitPreference) async throws {
            profileWeights.append(weight)
        }

        func syncWeightFromHealthKit() async { }
    }

    private final class Router: ScaleWeightRouter {
        let router: AnyRouter = TestRouting.anyRouter
        private(set) var didShowLogWeight = false

        func showLogWeightView() { didShowLogWeight = true }
        func showDevSettingsView() { }
    }

    private let interactor = Interactor()
    private let router = Router()
    private let presenter: ScaleWeightPresenter

    init() {
        presenter = ScaleWeightPresenter(interactor: interactor, router: router)
    }

    private func entry(_ id: String, _ kilograms: Double?, day: Int, month: Int = 3, isDeleted: Bool = false, waistCm: Double? = nil) -> BodyMeasurementEntry {
        let date = Calendar.current.date(from: DateComponents(year: 2026, month: month, day: day, hour: 9)) ?? .distantPast
        return BodyMeasurementEntry(
            id: id,
            authorId: "user-1",
            weightKg: kilograms,
            waistCircumference: waistCm,
            date: date,
            deletedAt: isDeleted ? date : nil
        )
    }

    /// 82.4 typed as 28.4 on the 6th.
    private var withTypo: [BodyMeasurementEntry] {
        [82.6, 82.5, 82.7, 82.4, 82.5, 28.4, 82.3, 82.4].enumerated().map { entry("day-\($0.offset + 1)", $0.element, day: $0.offset + 1) }
    }

    @Test("Test Only Live Weigh Ins Are Listed Newest First")
    func testList() {
        interactor.bodyMeasurements = [
            entry("first", 82, day: 4),
            entry("waist", nil, day: 5, waistCm: 80),
            entry("gone", 99, day: 6, isDeleted: true),
            entry("last", 81, day: 7)
        ]
        #expect(presenter.weighIns.items.map(\.id) == ["last", "first"])
    }

    @Test("Test Weigh Ins Are Grouped By Month Newest First")
    func testMonths() {
        interactor.bodyMeasurements = [entry("feb", 82, day: 27, month: 2), entry("mar-1", 82, day: 1), entry("mar-2", 82, day: 2)]
        #expect(presenter.weighIns.months().map { $0.items.map(\.id) } == [["mar-2", "mar-1"], ["feb"]])
    }

    @Test("Test Weights Are In The Persons Unit")
    func testUnit() {
        #expect(presenter.figure(100) == 100.0.formatted(.number.precision(.fractionLength(1))))
        interactor.currentUser = UserModel(userId: "user-1", submittedWeightUnitPreference: .pounds)
        #expect(presenter.figure(100) == 220.5.formatted(.number.precision(.fractionLength(1))))
    }

    @Test("Test A Typo Is Marked With What Was Likely Meant")
    func testTypo() throws {
        interactor.bodyMeasurements = withTypo
        let weighIns = presenter.weighIns
        #expect(weighIns.items.filter(\.isFarOff).map(\.id) == ["day-6"])
        let typo = try #require(weighIns.items.first { $0.isFarOff })
        #expect(presenter.likelyMeant(typo, in: weighIns) == 82.4)
        let good = try #require(weighIns.items.first)
        #expect(presenter.likelyMeant(good, in: weighIns) == nil)
    }

    @Test("Test Two Alike In A Row Are Believed")
    func testConfirmed() {
        interactor.bodyMeasurements = [82.6, 82.5, 82.7, 82.4, 74.0, 74.2, 74.1].enumerated().map { entry("day-\($0.offset + 1)", $0.element, day: $0.offset + 1) }
        #expect(!presenter.weighIns.items.contains { $0.isFarOff })
    }

    @Test("Test What Was Likely Meant")
    func testLikelyMeant() {
        // Two figures the wrong way round, a point in the wrong place either way, and pounds.
        #expect(WeighIns.likelyMeant(28.4, usual: 82.5) == 82.4)
        #expect(WeighIns.likelyMeant(824, usual: 82.5) == 82.4)
        #expect(WeighIns.likelyMeant(8.2, usual: 82.5) == 82)
        #expect(WeighIns.likelyMeant(181.7, usual: 82.5) == 82.4)
        // Nothing explains this one.
        #expect(WeighIns.likelyMeant(60, usual: 82.5) == nil)
    }

    @Test("Test A Change Keeps The Rest Of The Day")
    func testChange() async throws {
        interactor.bodyMeasurements = [entry("day", 28.4, day: 4, waistCm: 80)]
        let item = try #require(presenter.weighIns.items.first)
        presenter.onPicked(item)
        presenter.onChangePressed(item)
        #expect(presenter.changing == 28.4)

        await presenter.onSavePressed(82.4, for: item)

        #expect(interactor.saved.first?.id == "day")
        #expect(interactor.saved.first?.weightKg == 82.4)
        #expect(interactor.saved.first?.waistCircumference == 80)
        #expect(presenter.changing == nil)
        #expect(presenter.pickedId == nil)
        #expect(interactor.trackedEventNames == ["ScaleWeightView_ChangeEntry_Start", "ScaleWeightView_ChangeEntry_Success"])
    }

    @Test("Test Only The Latest Weigh In Changes The Profile")
    func testProfile() async throws {
        interactor.bodyMeasurements = [entry("first", 82, day: 4), entry("last", 81, day: 7)]
        let items = presenter.weighIns.items
        await presenter.onSavePressed(83, for: try #require(items.last))
        #expect(interactor.profileWeights.isEmpty)
        await presenter.onSavePressed(80, for: try #require(items.first))
        #expect(interactor.profileWeights == [80])
    }

    /// One entry carries the whole day, so deleting a weigh-in clears its weight and no more.
    @Test("Test A Deleted Weigh In Can Be Put Back")
    func testDelete() async throws {
        interactor.bodyMeasurements = [entry("day", 82, day: 4, waistCm: 80)]
        await presenter.onDeletePressed(try #require(presenter.weighIns.items.first))

        #expect(presenter.weighIns.items.isEmpty)
        #expect(interactor.saved.first?.weightKg == nil)
        #expect(interactor.saved.first?.waistCircumference == 80)

        await presenter.onPutBackPressed()

        #expect(presenter.weighIns.items.map(\.kilograms) == [82])
        #expect(presenter.deleted == nil)
    }

    @Test("Test A Failed Delete Keeps The Weigh In And Reports It")
    func testFailedDelete() async throws {
        interactor.bodyMeasurements = [entry("a", 82, day: 4)]
        interactor.saveError = URLError(.cannotWriteToFile)
        await presenter.onDeletePressed(try #require(presenter.weighIns.items.first))

        #expect(presenter.weighIns.items.map(\.id) == ["a"])
        #expect(presenter.deleted == nil)
        #expect(interactor.trackedEventNames == ["ScaleWeightView_DeleteEntry_Start", "ScaleWeightView_DeleteEntry_Fail"])
    }

    @Test("Test A Second Tap Lets Go")
    func testPicking() throws {
        interactor.bodyMeasurements = [entry("a", 82, day: 4)]
        let item = try #require(presenter.weighIns.items.first)
        presenter.onPicked(item)
        #expect(presenter.pickedId == "a")
        presenter.onPicked(item)
        #expect(presenter.pickedId == nil)
    }

    @Test("Test Adding Opens The Weight Logger")
    func testAdding() {
        presenter.onAddPressed()
        #expect(router.didShowLogWeight)
    }
}
