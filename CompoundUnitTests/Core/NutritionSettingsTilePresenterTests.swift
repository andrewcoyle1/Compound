//
//  NutritionSettingsTilePresenterTests.swift
//  CompoundUnitTests
//
//  Created by Andrew Coyle on 21/09/2026.
//

import Testing
import Foundation
@testable import Compound

/// The four sub-screens behind Food Log Settings. Each one edits a handful of fields of the single
/// food-log settings document and writes the whole document back on every change.
///
/// They share one hazard, so they share one double: because the whole document is written, a
/// sub-screen that saved the copy it opened with would reset everything the parent screen and the
/// other two sub-screens had changed. Every suite below pins that.
@MainActor
enum NutritionSettingsTileSupport {

    @MainActor
    final class Interactor: SpyGlobalInteractor,
                            TimelineFoodTilesInteractor,
                            LoggerFoodTilesInteractor,
                            LoggerBannerInteractor {
        var foodLogSettings = FoodLogSettings(authorId: "user-1")
        private(set) var savedSettings: [FoodLogSettings] = []

        func saveFoodLogSettings(_ settings: FoodLogSettings) async throws {
            savedSettings.append(settings)
            foodLogSettings = settings
        }
    }

    /// None of the three routers declares a requirement of its own, so a double is just the
    /// `AnyRouter` `GlobalRouter` needs.
    @MainActor
    final class Router: TimelineFoodTilesRouter,
                        LoggerFoodTilesRouter,
                        LoggerBannerRouter {
        let router: AnyRouter = TestRouting.anyRouter
    }

    /// The fields none of these screens shows. Whatever a sub-screen saves has to still carry them,
    /// or the parent screen's preferences and the user's favourites are lost.
    static func untouchedFields(_ settings: inout FoodLogSettings) {
        settings.startHour = 5
        settings.endHour = 21
        settings.showsFoodTimestamps = false
        settings.favouriteFoodIds = ["food-1"]
    }

    static func expectUntouchedFieldsSurvived(_ settings: FoodLogSettings?) {
        #expect(settings?.startHour == 5)
        #expect(settings?.endHour == 21)
        #expect(settings?.showsFoodTimestamps == false)
        #expect(settings?.favouriteFoodIds == ["food-1"])
    }
}

// MARK: - Timeline Food Tiles

/// What each logged food shows on the Nutrition tab: its calories, its macros.
@MainActor
struct NutritionSettingsTimelineTilesTests {

    private typealias Support = NutritionSettingsTileSupport

    private func makePresenter(
        _ configure: (inout FoodLogSettings) -> Void = { _ in }
    ) -> (TimelineFoodTilesPresenter, Support.Interactor) {
        let interactor = Support.Interactor()
        configure(&interactor.foodLogSettings)
        return (TimelineFoodTilesPresenter(interactor: interactor, router: Support.Router()), interactor)
    }

    /// Two toggles, one document. Turning the calories off and then the macros off has to leave
    /// both off — the second save carrying the first change rather than the opening snapshot.
    @Test("Test Turning Off One Tile Detail Does Not Bring Back Another")
    func testTurningOffOneTileDetailDoesNotBringBackAnother() async {
        let (presenter, interactor) = makePresenter()

        presenter.showCaloriesInTimeline = false
        presenter.showMacrosInTimeline = false
        await TestManagers.eventually { interactor.savedSettings.count == 2 }

        let saved = interactor.savedSettings.last
        #expect(saved?.showCaloriesInTimeline == false)
        #expect(saved?.showMacrosInTimeline == false)
    }

    @Test("Test Saving Keeps The Settings This Screen Does Not Show")
    func testSavingKeepsTheSettingsThisScreenDoesNotShow() async {
        let (presenter, interactor) = makePresenter(Support.untouchedFields)

        presenter.showCaloriesInTimeline = false
        await TestManagers.eventually { !interactor.savedSettings.isEmpty }

        Support.expectUntouchedFieldsSurvived(interactor.savedSettings.last)
    }

    @Test("Test Appearing Is Tracked As A Screen View")
    func testAppearingIsTrackedAsAScreenView() {
        let (presenter, interactor) = makePresenter()

        presenter.onViewAppear()

        #expect(interactor.trackedScreenEventNames == ["TimelineFoodTilesView_Appear"])
    }
}

// MARK: - Logger Food Tiles

/// The same four details, but on the rows in the food picker rather than on the timeline. They are
/// separate settings deliberately, so changing one set must not move the other.
@MainActor
struct NutritionSettingsLoggerTilesTests {

    private typealias Support = NutritionSettingsTileSupport

    private func makePresenter(
        _ configure: (inout FoodLogSettings) -> Void = { _ in }
    ) -> (LoggerFoodTilesPresenter, Support.Interactor) {
        let interactor = Support.Interactor()
        configure(&interactor.foodLogSettings)
        return (LoggerFoodTilesPresenter(interactor: interactor, router: Support.Router()), interactor)
    }

    @Test("Test Turning Off One Tile Detail Does Not Bring Back Another")
    func testTurningOffOneTileDetailDoesNotBringBackAnother() async {
        let (presenter, interactor) = makePresenter()

        presenter.showFoodImageInLogger = false
        presenter.showCaloriesInLogger = false
        presenter.showMacrosInLogger = false
        presenter.showPortionInLogger = false
        await TestManagers.eventually { interactor.savedSettings.count == 4 }

        let saved = interactor.savedSettings.last
        #expect(saved?.showFoodImageInLogger == false)
        #expect(saved?.showCaloriesInLogger == false)
        #expect(saved?.showMacrosInLogger == false)
        #expect(saved?.showPortionInLogger == false)
    }

    /// The logger and the timeline have their own copies of the picture, calories and macros
    /// switches. Hiding calories in the picker must leave them on the timeline.
    @Test("Test The Logger Tiles Are Separate From The Timeline Tiles")
    func testTheLoggerTilesAreSeparateFromTheTimelineTiles() async {
        let (presenter, interactor) = makePresenter()

        presenter.showCaloriesInLogger = false
        await TestManagers.eventually { !interactor.savedSettings.isEmpty }

        #expect(interactor.savedSettings.last?.showCaloriesInLogger == false)
        #expect(interactor.savedSettings.last?.showCaloriesInTimeline == true)
    }

    @Test("Test Saving Keeps The Settings This Screen Does Not Show")
    func testSavingKeepsTheSettingsThisScreenDoesNotShow() async {
        let (presenter, interactor) = makePresenter(Support.untouchedFields)

        presenter.showPortionInLogger = false
        await TestManagers.eventually { !interactor.savedSettings.isEmpty }

        Support.expectUntouchedFieldsSurvived(interactor.savedSettings.last)
    }

    @Test("Test Appearing Is Tracked As A Screen View")
    func testAppearingIsTrackedAsAScreenView() {
        let (presenter, interactor) = makePresenter()

        presenter.onViewAppear()

        #expect(interactor.trackedScreenEventNames == ["LoggerFoodTilesView_Appear"])
    }
}

// MARK: - Logger Banner

/// The four macro rings above the food log. Each can be hidden independently.
@MainActor
struct NutritionSettingsLoggerBannerTests {

    private typealias Support = NutritionSettingsTileSupport

    private func makePresenter(
        _ configure: (inout FoodLogSettings) -> Void = { _ in }
    ) -> (LoggerBannerPresenter, Support.Interactor) {
        let interactor = Support.Interactor()
        configure(&interactor.foodLogSettings)
        return (LoggerBannerPresenter(interactor: interactor, router: Support.Router()), interactor)
    }

    /// Hiding the fat ring should not bring the protein ring back. Four writes of one document is
    /// exactly where that goes wrong.
    @Test("Test Hiding One Ring Does Not Bring Back Another")
    func testHidingOneRingDoesNotBringBackAnother() async {
        let (presenter, interactor) = makePresenter()

        presenter.showProteinRing = false
        presenter.showFatRing = false
        presenter.showCarbsRing = false
        await TestManagers.eventually { interactor.savedSettings.count == 3 }

        let saved = interactor.savedSettings.last
        #expect(saved?.showProteinRing == false)
        #expect(saved?.showFatRing == false)
        #expect(saved?.showCarbsRing == false)
        #expect(saved?.showCaloriesRing == true)
    }

    /// Every ring can be switched off, including the calorie one. Nothing stops that, which is
    /// worth stating: the banner is allowed to be empty.
    @Test("Test Every Ring Can Be Hidden")
    func testEveryRingCanBeHidden() async {
        let (presenter, interactor) = makePresenter()

        presenter.showCaloriesRing = false
        presenter.showProteinRing = false
        presenter.showFatRing = false
        presenter.showCarbsRing = false
        await TestManagers.eventually { interactor.savedSettings.count == 4 }

        let saved = interactor.savedSettings.last
        #expect(saved?.showCaloriesRing == false)
        #expect(saved?.showProteinRing == false)
        #expect(saved?.showFatRing == false)
        #expect(saved?.showCarbsRing == false)
    }

    @Test("Test Saving Keeps The Settings This Screen Does Not Show")
    func testSavingKeepsTheSettingsThisScreenDoesNotShow() async {
        let (presenter, interactor) = makePresenter(Support.untouchedFields)

        presenter.showFatRing = false
        await TestManagers.eventually { !interactor.savedSettings.isEmpty }

        Support.expectUntouchedFieldsSurvived(interactor.savedSettings.last)
    }

    @Test("Test Appearing Is Tracked As A Screen View")
    func testAppearingIsTrackedAsAScreenView() {
        let (presenter, interactor) = makePresenter()

        presenter.onViewAppear()

        #expect(interactor.trackedScreenEventNames == ["LoggerBannerView_Appear"])
    }
}

// MARK: - Favourite Measurements

/// Which units a food's amount offers, kept on the device.
@MainActor
struct FoodUnitsPresenterTests {

    private final class Interactor: SpyGlobalInteractor, FoodUnitsInteractor { }

    @Test("Test A Choice Is Saved, And Keeps What A Food Remembered Since")
    func testAChoiceIsSaved() throws {
        let defaults = try #require(UserDefaults(suiteName: UUID().uuidString))
        let interactor = Interactor()
        let presenter = FoodUnitsPresenter(interactor: interactor, defaults: defaults)
        #expect(presenter.units == FoodUnits())

        var edit = AmountEdit(item: FoodModel.mockRolledOats.mealItem(amount: 40), food: .mockRolledOats, usual: nil, read: FoodUnits())
        edit.count(as: .ounces)
        FoodUnits.remember(edit, in: defaults)
        presenter.onCupPressed(.metric)
        presenter.onCupPressed(.metric)

        let saved = FoodUnits.saved(in: defaults)
        #expect(saved.cup == .metric)
        #expect(saved.opensInOunces(edit.key))
        #expect(interactor.trackedEventNames == ["FoodUnitsView_Change"])
    }

    @Test("Test A Food Opens In Ounces Once It Was Read In Them")
    func testAFoodOpensInOunces() throws {
        let defaults = try #require(UserDefaults(suiteName: UUID().uuidString))
        let item = FoodModel.mockChickenBreast.mealItem(amount: 200)
        func open() -> AmountEdit {
            AmountEdit(item: item, food: .mockChickenBreast, usual: nil, read: .saved(in: defaults))
        }
        var edit = open()
        #expect(!edit.isImperial)
        edit.count(as: .ounces)
        FoodUnits.remember(edit, in: defaults)
        #expect(open().choice == .ounces)

        var units = FoodUnits.saved(in: defaults)
        units.system = .metric
        units.save(in: defaults)
        #expect(open().choice == .base("g"))
        #expect(!open().choices.contains(.ounces))
        units.system = .imperial
        units.save(in: defaults)
        #expect(open().choices.first == .ounces)
        #expect(!open().choices.contains(.base("g")))
    }

    @Test("Test What Is Poured Has Spoons And Cups, And A Solid Only Its Own")
    func testSpoonsAndCups() {
        let oil = FoodModel(name: "Olive Oil", measurementMethod: .volume, nutrients: [.calories: 814, .fatTotal: 92])
        #expect(oil.countingUnits(FoodUnits()).map(\.name) == ["tbsp", "tsp", "cup"])
        #expect(oil.quickAddItem(lastLoggedIn: []).unit == "tbsp")
        #expect(oil.quickAddItem(lastLoggedIn: []).resolvedMilliliters == 15)
        // Its own cup is the one that counts.
        #expect(FoodModel.mockWholeMilk.countingUnits(FoodUnits()).first { $0.name == "cup" }?.grams == 244)
        #expect(FoodModel.mockRolledOats.countingUnits(FoodUnits()).map(\.name) == ["cup"])
    }

    @Test("Test In A Unit It Has Lost, It Is The Same Quantity Again")
    func testAUnitItHasLost() {
        let bread = FoodModel(name: "Bread", nutrients: [.calories: 250])
        let last = bread.mealItem(amount: 2, unit: ServingUnit(name: "slice", grams: 40))
        let again = bread.again(last)
        #expect(again.unit == "g")
        #expect(again.amount == 80)
    }
}
