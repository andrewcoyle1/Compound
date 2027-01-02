//
//  AnalyticsBodyMetricsPresenterTests.swift
//  CompoundUnitTests
//
//  Created by Andrew Coyle on 21/09/2026.
//

import Testing
import Foundation
import SwiftUI
@testable import Compound

/// The Body Metrics grid: twenty cards, each a sparkline over the last seven readings.
///
/// Every number on these cards is stored in one unit and shown in another, so the conversions are
/// what most of this file pins. Dates are fixed and none of them is today.
@MainActor
struct AnalyticsBodyMetricsPresenterTests {

    private final class Interactor: SpyGlobalInteractor, BodyMetricsInteractor {
        var currentUser: UserModel? = UserModel(userId: "user-1")
        var bodyMeasurements: [BodyMeasurementEntry] = []

        func backfillBodyFatFromHealthKit() async { }
        func syncWeightFromHealthKit() async { }
        func saveBodyMeasurement(bodyMeasurement: BodyMeasurementEntry) async throws { }
        func uploadImage(image: PlatformImage, path: String) async throws -> URL {
            URL(string: "https://example.invalid/\(path)")!
        }
        func deleteImage(path: String) async throws { }
    }

    private final class Router: BodyMetricsRouter {
        let router: AnyRouter = TestRouting.anyRouter
        private(set) var shown: [String] = []

        func showScaleWeightView(delegate: ScaleWeightDelegate, themeColor: Color?) { shown.append("scaleWeight") }
        func showVisualBodyFatView(delegate: VisualBodyFatDelegate, themeColor: Color?) { shown.append("visualBodyFat") }
        func showBodyRatioView(delegate: BodyRatioDelegate, themeColor: Color?) { shown.append("ratio-\(delegate.kind.rawValue)") }
        func showBodyMeasurementDetailView(kind: BodyMeasurementKind, themeColor: Color?) { shown.append("detail-\(kind)") }
        func showMeasureView(delegate: MeasureDelegate) { shown.append("measure") }
        func showLogMeasurementView(kind: BodyMeasurementKind) { shown.append("log-\(kind)") }
        func showProgressPhotosView() { }
    }

    private struct Screen {
        let presenter: BodyMetricsPresenter
        let interactor: Interactor
        let router: Router
    }

    private func date(day: Int) -> Date {
        Calendar.current.date(from: DateComponents(year: 2026, month: 3, day: day, hour: 9)) ?? Date()
    }

    private func makeScreen(
        measurements: [BodyMeasurementEntry] = [],
        weightUnit: WeightUnitPreference = .kilograms,
        lengthUnit: LengthUnitPreference = .centimeters,
        heightCm: Double? = 180
    ) -> Screen {
        let interactor = Interactor()
        interactor.currentUser = UserModel(
            userId: "user-1",
            submittedHeightCentimeters: heightCm,
            submittedLengthUnitPreference: lengthUnit,
            submittedWeightUnitPreference: weightUnit
        )
        interactor.bodyMeasurements = measurements
        let router = Router()
        return Screen(
            presenter: BodyMetricsPresenter(interactor: interactor, router: router),
            interactor: interactor,
            router: router
        )
    }

    // MARK: - What is on the page

    /// Only a place with a figure gets a plate. The rest wait in one list, and open where one is added.
    @Test("Test What Was Never Measured Waits Apart")
    func testWhatWasNeverMeasuredWaitsApart() {
        let screen = makeScreen(measurements: [BodyMeasurementEntry(authorId: "author-1", neckCircumference: 40, date: date(day: 4))])

        #expect(screen.presenter.measuredSections.flatMap(\.cards).map(\.id) == [.neck])
        #expect(screen.presenter.unmeasured.count == 19)
        #expect(!screen.presenter.unmeasured.contains(.neck))

        screen.presenter.onUnmeasuredPressed(.waist)
        screen.presenter.onUnmeasuredPressed(.scaleWeight)
        #expect(screen.router.shown == ["measure", "scaleWeight"])
    }

    // MARK: - Units

    /// A circumference is stored in centimetres. An imperial user's card has to show the converted
    /// number under the "in" caption — every card used to print centimetres under "in", so a 40cm
    /// neck read as a 40 inch one.
    @Test("Test A Circumference Card Converts To Inches")
    func testACircumferenceCardConvertsToInches() {
        let screen = makeScreen(
            measurements: [BodyMeasurementEntry(authorId: "author-1", neckCircumference: 40.64, date: date(day: 4))],
            lengthUnit: .inches
        )

        let card = screen.presenter.displayModel(for: .neck)

        #expect(card.latestValueText == "16.0")
        #expect(card.unitText == "in")
    }

    @Test("Test A Metric User Sees The Stored Centimetres")
    func testAMetricUserSeesTheStoredCentimetres() {
        let screen = makeScreen(measurements: [BodyMeasurementEntry(authorId: "author-1", neckCircumference: 40.6, date: date(day: 4))])

        let card = screen.presenter.displayModel(for: .neck)

        #expect(card.latestValueText == "40.6")
        #expect(card.unitText == "cm")
    }

    /// Weight is kilograms, not centimetres — a shared conversion for both would put a bodyweight
    /// through the length formula.
    @Test("Test The Weight Card Converts To Pounds")
    func testTheWeightCardConvertsToPounds() {
        let screen = makeScreen(
            measurements: [BodyMeasurementEntry(authorId: "author-1", weightKg: 100, date: date(day: 4))],
            weightUnit: .pounds
        )

        let card = screen.presenter.displayModel(for: .scaleWeight)

        #expect(card.latestValueText == "220.5")
        #expect(card.unitText == "lb")
    }

    /// A body fat percentage is a percentage in every unit system.
    @Test("Test Body Fat Is Never Converted")
    func testBodyFatIsNeverConverted() {
        let screen = makeScreen(
            measurements: [BodyMeasurementEntry(authorId: "author-1", bodyFatPercentage: 18.2, date: date(day: 4))],
            weightUnit: .pounds,
            lengthUnit: .inches
        )

        let card = screen.presenter.displayModel(for: .visualBodyFat)

        #expect(card.latestValueText == "18.2")
        #expect(card.unitText == "%")
    }

    /// The sparkline is drawn in the same unit as the number printed beside it, or the line and the
    /// figure describe different bodies.
    @Test("Test The Sparkline Is In The Same Unit As The Value")
    func testTheSparklineIsInTheSameUnitAsTheValue() {
        let screen = makeScreen(
            measurements: [BodyMeasurementEntry(authorId: "author-1", weightKg: 100, date: date(day: 4))],
            weightUnit: .pounds
        )

        let card = screen.presenter.displayModel(for: .scaleWeight)

        #expect((card.sparklineData.first?.value ?? 0) > 220)
    }

    // MARK: - Which readings a card shows

    /// A card shows its own measurement's history. An entry that recorded a waist says nothing
    /// about a neck.
    @Test("Test A Card Ignores Other Measurements")
    func testACardIgnoresOtherMeasurements() {
        let screen = makeScreen(measurements: [
            BodyMeasurementEntry(authorId: "author-1", waistCircumference: 80, date: date(day: 4))
        ])

        let card = screen.presenter.displayModel(for: .neck)

        #expect(card.latestValueText == Format.placeholder)
        #expect(card.subtitle == "No Entries")
        #expect(card.sparklineData.isEmpty)
    }

    /// Deleted readings leave the card, rather than staying on as the latest value.
    @Test("Test A Deleted Reading Leaves The Card")
    func testADeletedReadingLeavesTheCard() {
        let deletedDay = date(day: 9)
        let screen = makeScreen(measurements: [
            BodyMeasurementEntry(authorId: "author-1", waistCircumference: 80, date: date(day: 4)),
            BodyMeasurementEntry(authorId: "author-1", waistCircumference: 99, date: deletedDay, deletedAt: deletedDay)
        ])

        let card = screen.presenter.displayModel(for: .waist)

        #expect(card.latestValueText == "80.0")
        #expect(card.sparklineData.count == 1)
    }

    /// The card is the last seven readings — the eighth-oldest drops off rather than being
    /// averaged in.
    @Test("Test A Card Keeps Only The Last Seven Readings")
    func testACardKeepsOnlyTheLastSevenReadings() {
        let measurements = (1...9).map { day in
            BodyMeasurementEntry(authorId: "author-1", waistCircumference: Double(70 + day), date: date(day: day))
        }
        let screen = makeScreen(measurements: measurements)

        let card = screen.presenter.displayModel(for: .waist)

        #expect(card.sparklineData.count == 7)
        // The latest reading is day 9's, not day 1's — the suffix must be taken after sorting.
        #expect(card.latestValueText == "79.0")
        #expect(card.subtitle == "Last 7 Entries")
    }

    /// Readings arrive from the sync engine in no particular order, so the "latest" value has to be
    /// the newest by date rather than whichever happened to be last in the array.
    @Test("Test The Latest Value Is The Newest Reading")
    func testTheLatestValueIsTheNewestReading() {
        let screen = makeScreen(measurements: [
            BodyMeasurementEntry(authorId: "author-1", waistCircumference: 84, date: date(day: 2)),
            BodyMeasurementEntry(authorId: "author-1", waistCircumference: 80, date: date(day: 11)),
            BodyMeasurementEntry(authorId: "author-1", waistCircumference: 82, date: date(day: 6))
        ])

        let card = screen.presenter.displayModel(for: .waist)

        #expect(card.latestValueText == "80.0")
    }

    // MARK: - The ratio cards

    /// Waist-to-height is computed from the profile height, so with no height there is no ratio to
    /// show rather than a number divided by nothing.
    @Test("Test Waist To Height Needs A Height")
    func testWaistToHeightNeedsAHeight() throws {
        let screen = makeScreen(
            measurements: [BodyMeasurementEntry(authorId: "author-1", waistCircumference: 80, date: date(day: 4))],
            heightCm: nil
        )

        let card = try #require(screen.presenter.ratioCards.first { $0.id == .waistToHeight })

        #expect(card.latestValueText == Format.placeholder)
        #expect(card.subtitle == "No Entries")
    }

    /// Both sides are centimetres, so the ratio is a straight division — an 80cm waist at 180cm
    /// tall is 0.44, on the healthy side of the 0.5 threshold the ratio exists for.
    @Test("Test Waist To Height Divides Centimetres By Centimetres")
    func testWaistToHeightDividesCentimetresByCentimetres() throws {
        let screen = makeScreen(
            measurements: [BodyMeasurementEntry(authorId: "author-1", waistCircumference: 80, date: date(day: 4))],
            lengthUnit: .inches,
            heightCm: 180
        )

        let card = try #require(screen.presenter.ratioCards.first { $0.id == .waistToHeight })

        #expect(card.latestValueText == "0.44")
    }

    /// Waist over hip needs both measured on the same day: a waist from today over a hip from last
    /// month is not a ratio of anything.
    @Test("Test Waist To Hip Needs Both On One Entry")
    func testWaistToHipNeedsBothOnOneEntry() throws {
        let screen = makeScreen(measurements: [
            BodyMeasurementEntry(authorId: "author-1", waistCircumference: 80, date: date(day: 4)),
            BodyMeasurementEntry(authorId: "author-1", hipCircumference: 100, date: date(day: 6))
        ])

        let card = try #require(screen.presenter.ratioCards.first { $0.id == .waistToHip })

        #expect(card.latestValueText == Format.placeholder)
    }

    @Test("Test Waist To Hip Uses One Days Pair")
    func testWaistToHipUsesOneDaysPair() throws {
        let screen = makeScreen(measurements: [
            BodyMeasurementEntry(authorId: "author-1", waistCircumference: 80, hipCircumference: 100, date: date(day: 4))
        ])

        let card = try #require(screen.presenter.ratioCards.first { $0.id == .waistToHip })

        #expect(card.latestValueText == "0.80")
        #expect(card.subtitle == "Last 1 Entries")
    }

    // MARK: - The grid and its navigation

    /// Twenty cards over four sections, each measurement appearing exactly once — a card listed
    /// twice or missed entirely is only visible here.
    @Test("Test Every Metric Appears Once Across The Sections")
    func testEveryMetricAppearsOnceAcrossTheSections() {
        let screen = makeScreen()

        let ids = screen.presenter.sections.flatMap { $0.cards.map(\.id) }

        #expect(ids.count == 20)
        #expect(Set(ids).count == 20)
        #expect(screen.presenter.sections.map(\.header) == ["Weight & Body Fat", "Upper Body", "Arms", "Legs"])
    }

    /// Weight and body fat have their own screens; every circumference shares one, reached by kind.
    @Test("Test Each Card Opens Its Own Screen")
    func testEachCardOpensItsOwnScreen() {
        let screen = makeScreen()

        screen.presenter.onMeasurementPressed(.scaleWeight, themeColor: nil)
        screen.presenter.onMeasurementPressed(.visualBodyFat, themeColor: nil)
        screen.presenter.onMeasurementPressed(.leftCalf, themeColor: nil)

        #expect(screen.router.shown == ["scaleWeight", "visualBodyFat", "detail-leftCalf"])
    }

    @Test("Test A Ratio Card Opens Its Own Ratio")
    func testARatioCardOpensItsOwnRatio() {
        let screen = makeScreen()

        screen.presenter.onRatioPressed(.waistToHip, themeColor: nil)

        #expect(screen.router.shown == ["ratio-waistToHip"])
    }

    @Test("Test Appearing Is Tracked")
    func testAppearingIsTracked() {
        let screen = makeScreen()

        screen.presenter.onViewAppear()
        screen.presenter.onViewDisappear()

        #expect(screen.interactor.trackedScreenEventNames == ["BodyMetricsView_Appear"])
        #expect(screen.interactor.trackedEventNames == ["BodyMetricsView_Disappear"])
    }
}

/// The weight logger behind the Add button.
@MainActor
struct AnalyticsLogWeightPresenterTests {

    private final class Interactor: SpyGlobalInteractor, LogWeightInteractor {
        var currentUser: UserModel? = UserModel(userId: "user-1")
        var bodyMeasurements: [BodyMeasurementEntry] = []
        private(set) var saved: [BodyMeasurementEntry] = []
        private(set) var profileWeights: [(Double, WeightUnitPreference)] = []
        var saveError: Error?

        func saveBodyMeasurement(bodyMeasurement: BodyMeasurementEntry) async throws {
            if let saveError { throw saveError }
            saved.append(bodyMeasurement)
        }

        func updateWeight(userId: String, weight: Double, weightUnitPreference: WeightUnitPreference) async throws {
            profileWeights.append((weight, weightUnitPreference))
        }
    }

    /// `LogWeightRouter` adds nothing to `GlobalRouter`, and `dismissScreen()` is a protocol
    /// extension method — statically dispatched, so a double's own copy is never the one called.
    /// The tests below assert what was written rather than whether the screen closed.
    private final class Router: LogWeightRouter {
        let router: AnyRouter = TestRouting.anyRouter

        // Unguarded on purpose: the requirement is behind `#if DEV || MOCK` and the test target
        // builds without `-DDEV`, so a guarded stub would be missing in exactly the configuration
        // that needs it.
        func showDevSettingsView() { }
    }

    private struct Screen {
        let presenter: LogWeightPresenter
        let interactor: Interactor
        let router: Router
    }

    private func makeScreen(user: UserModel? = UserModel(userId: "user-1")) -> Screen {
        let interactor = Interactor()
        interactor.currentUser = user
        let router = Router()
        return Screen(
            presenter: LogWeightPresenter(interactor: interactor, router: router),
            interactor: interactor,
            router: router
        )
    }

    /// The last one is only shown, so that an old reading isn't saved as a new one.
    @Test("Test Body Fat Is Saved With The Weight Only When It Is Given")
    func testBodyFatIsSavedWithTheWeightOnlyWhenItIsGiven() async {
        let screen = makeScreen()
        screen.interactor.bodyMeasurements = [
            BodyMeasurementEntry(authorId: "user-1", weightKg: 80, bodyFatPercentage: 18.4, date: Date(timeIntervalSinceNow: -86_400))
        ]
        await screen.presenter.loadInitialData()
        #expect(screen.presenter.lastBodyFat == BodyFat.words(18.4))

        await screen.presenter.saveWeight()
        screen.presenter.bodyFat = 18.1
        await screen.presenter.saveWeight()

        #expect(screen.interactor.saved.map(\.bodyFatPercentage) == [nil, 18.1])
        #expect(screen.interactor.saved.map(\.weightKg) == [80, 80])
    }

    @Test("Test A Body Fat Nobody Has Is Not Saved", arguments: [0, 1.9, 75.1, 180])
    func testABodyFatNobodyHasIsNotSaved(bodyFat: Double) async {
        let screen = makeScreen()
        screen.presenter.value = 80
        screen.presenter.bodyFat = bodyFat

        await screen.presenter.saveWeight()

        #expect(!screen.presenter.isBodyFatRight)
        #expect(screen.interactor.saved.isEmpty)
    }

    /// The ruler moves both units, so that switching keeps the weight.
    @Test("Test The Ruler Moves Both Units")
    func testTheRulerMovesBothUnits() {
        let presenter = makeScreen().presenter
        presenter.unit = .kilograms
        presenter.value = 80.4

        #expect(presenter.selectedKilograms == 80)
        #expect(presenter.selectedKilogramsTenths == 4)
        presenter.unit = .pounds
        #expect(abs(presenter.value - 177.3) < 0.05)
        #expect(presenter.scale.range.contains(presenter.value))
    }

    /// The wheels open on the weight already on the profile, in both units, so switching the unit
    /// picker does not jump to an unrelated number.
    @Test("Test The Wheels Open On The Profile Weight")
    func testTheWheelsOpenOnTheProfileWeight() async {
        let screen = makeScreen(user: UserModel(
            userId: "user-1",
            submittedWeightKilograms: 82,
            submittedWeightUnitPreference: .pounds
        ))

        await screen.presenter.loadInitialData()

        #expect(screen.presenter.unit == .pounds)
        #expect(screen.presenter.selectedKilograms == 82)
        #expect(screen.presenter.selectedPounds == 180)
    }

    /// The latest weigh-in wins over the onboarding weight, so the wheel opens on the number Today
    /// shows rather than one from weeks ago.
    @Test("Test The Wheels Open On The Latest Weigh-In")
    func testTheWheelsOpenOnTheLatestWeighIn() async {
        let screen = makeScreen(user: UserModel(userId: "user-1", submittedWeightKilograms: 70))
        let now = Date()
        screen.interactor.bodyMeasurements = [
            BodyMeasurementEntry(authorId: "user-1", weightKg: 71, date: now.addingTimeInterval(-86_400 * 3)),
            BodyMeasurementEntry(authorId: "user-1", weightKg: 72.4, date: now.addingTimeInterval(-3_600))
        ]

        await screen.presenter.loadInitialData()

        #expect(screen.presenter.selectedKilograms == 72)
        #expect(screen.presenter.selectedKilogramsTenths == 4)
    }

    /// With no weight to start from the ruler stands on a made-up one, which Save waits to have moved.
    @Test("Test A Made-Up Weight Isn't Anybody's Until It Is Set")
    func testAMadeUpWeightIsNotSet() async {
        let new = makeScreen().presenter
        await new.loadInitialData()
        #expect(!new.isSet)
        new.value = 70
        #expect(new.isSet)

        let known = makeScreen(user: UserModel(userId: "user-1", submittedWeightKilograms: 82)).presenter
        await known.loadInitialData()
        #expect(known.isSet)
    }

    /// A kilogram entry is stored as typed.
    @Test("Test Kilograms Are Stored As Typed")
    func testKilogramsAreStoredAsTyped() async {
        let screen = makeScreen()
        screen.presenter.unit = .kilograms
        screen.presenter.selectedKilograms = 84

        await screen.presenter.saveWeight()

        #expect(screen.interactor.saved.first?.weightKg == 84)
        #expect(screen.interactor.playedHaptics.map { "\($0)" } == ["success"])
    }

    /// Storage is kilograms, so a pounds entry is converted on the way in — writing 185 as though
    /// it were kilograms would double the user's recorded bodyweight.
    @Test("Test Pounds Are Converted To Kilograms On Save")
    func testPoundsAreConvertedToKilogramsOnSave() async throws {
        let screen = makeScreen()
        screen.presenter.unit = .pounds
        screen.presenter.selectedPounds = 185

        await screen.presenter.saveWeight()

        let saved = try #require(screen.interactor.saved.first?.weightKg)
        #expect(abs(saved - 83.91) < 0.05)
    }

    /// The entry is recorded on the day the user picked, not the day they typed it in — a weigh-in
    /// backdated to Monday belongs on Monday.
    @Test("Test The Entry Takes The Chosen Date")
    func testTheEntryTakesTheChosenDate() async {
        let screen = makeScreen()
        let chosen = Calendar.current.date(from: DateComponents(year: 2026, month: 3, day: 4, hour: 7)) ?? Date()
        screen.presenter.selectedDate = chosen
        screen.presenter.selectedKilograms = 80

        await screen.presenter.saveWeight()

        #expect(screen.interactor.saved.first?.date == chosen)
    }

    /// The profile's current weight is updated alongside the history entry, in kilograms, so the
    /// two cannot drift apart.
    @Test("Test The Profile Weight Is Updated In Kilograms")
    func testTheProfileWeightIsUpdatedInKilograms() async throws {
        let screen = makeScreen()
        screen.presenter.unit = .pounds
        screen.presenter.selectedPounds = 185

        await screen.presenter.saveWeight()

        let update = try #require(screen.interactor.profileWeights.first)
        #expect(abs(update.0 - 83.91) < 0.05)
        #expect(update.1 == .pounds)
    }

    /// A weigh-in added for an earlier day is history. The profile's weight, which calorie targets
    /// read, stays the latest one.
    @Test("Test An Older Weigh-In Leaves The Current Weight")
    func testAnOlderWeighInLeavesTheCurrentWeight() async {
        let screen = makeScreen()
        screen.interactor.bodyMeasurements = [
            BodyMeasurementEntry(authorId: "user-1", weightKg: 90, date: Date(), deletedAt: Date()),
            BodyMeasurementEntry(authorId: "user-1", weightKg: 78, date: Date().addingTimeInterval(-3_600))
        ]
        screen.presenter.selectedKilograms = 84
        screen.presenter.selectedDate = Date().addingTimeInterval(-86_400 * 30)

        await screen.presenter.saveWeight()

        #expect(screen.interactor.saved.first?.weightKg == 84)
        #expect(screen.interactor.profileWeights.map(\.0) == [78])
    }

    /// A write that fails records nothing — neither the history entry nor the profile weight, so
    /// the two cannot end up disagreeing — and the screen is left usable rather than spinning.
    @Test("Test A Failed Save Records Nothing")
    func testAFailedSaveRecordsNothing() async {
        let screen = makeScreen()
        screen.interactor.saveError = URLError(.timedOut)

        await screen.presenter.saveWeight()

        #expect(screen.interactor.saved.isEmpty)
        #expect(screen.interactor.profileWeights.isEmpty)
        #expect(screen.presenter.isLoading == false)
        #expect(screen.interactor.playedHaptics.map { "\($0)" } == ["error"])
    }

    /// Signed out there is nobody to attribute the weigh-in to, so nothing is written.
    @Test("Test Signed Out Nothing Is Saved")
    func testSignedOutNothingIsSaved() async {
        let screen = makeScreen(user: nil)

        await screen.presenter.saveWeight()

        #expect(screen.interactor.saved.isEmpty)
        #expect(screen.interactor.profileWeights.isEmpty)
    }
}
