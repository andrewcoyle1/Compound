//
//  AddMealPresenterTests.swift
//  CompoundUnitTests
//
//  Created by Andrew Coyle on 21/09/2026.
//

import Testing
import Foundation
import SwiftUI
@testable import Compound

/// The screen that builds a meal before it is logged.
///
/// The plate is a draft: every change to it is written straight back to the draft store, so
/// closing the app mid-meal does not lose it.
@MainActor
struct AddMealPresenterTests {

    // MARK: - Doubles

    final class Interactor: SpyGlobalInteractor, AddMealInteractor {
        var currentDietPlan: DietPlan?
        var userMeals: [MealLogModel] = []
        var foods: [FoodModel] = []
        var userRecipeTemplates: [RecipeTemplateModel] = []
        var foodLogSettings: FoodLogSettings = FoodLogSettings(authorId: "user-1")
        var online: [FoodModel] = []
        private(set) var savedExternalFoods: [FoodModel] = []
        var estimate = #"{"items": []}"#
        var cameraPermission: CameraAccess = .authorized

        func searchOpenFoodFacts(query: String) async throws -> [FoodModel] { online }
        func saveExternalFood(_ food: FoodModel) async { savedExternalFoods.append(food) }
        func analyzeFood(imageData: Data) async throws -> String { estimate }
        func describeMeal(text: String) async throws -> String { estimate }
        func requestCameraPermission() async -> Bool { cameraPermission == .authorized }
        func openAppSettings() { }

        var mealsByDayKey: [String: [MealLogModel]] = [:]

        private(set) var draftWrites: [MealLogModel] = []
        private(set) var draftDeletes = 0
        private(set) var savedMeals: [MealLogModel] = []
        var saveError: Error?
        var draftWriteError: Error?
        var draftDeleteError: Error?

        func getMeals(for dayKey: String) throws -> [MealLogModel] {
            mealsByDayKey[dayKey] ?? []
        }

        func updateDraftMeal(_ draftMeal: MealLogModel) throws {
            if let draftWriteError { throw draftWriteError }
            draftWrites.append(draftMeal)
        }

        func deleteDraftMeal() throws {
            draftDeletes += 1
            if let draftDeleteError { throw draftDeleteError }
        }

        func saveMeal(_ meal: MealLogModel) async throws {
            if let saveError { throw saveError }
            savedMeals.append(meal)
        }
    }

    final class Router: AddMealRouter {
        let router: AnyRouter = TestRouting.anyRouter
        private(set) var shown: [String] = []

        /// The alert witnesses have to be bound on the class declaring the conformance, or the
        /// protocol's default implementation runs and the alert escapes to the real router unseen.
        private(set) var alerts: [(title: String, subtitle: String?)] = []

        func showAlert(error: Error) { alerts.append((title: "Error", subtitle: error.localizedDescription)) }
        func showAlert(title: String, subtitle: String?, buttons: (@Sendable () -> AnyView)?) {
            alerts.append((title: title, subtitle: subtitle))
        }
        func showSimpleAlert(title: String, subtitle: String?) { alerts.append((title: title, subtitle: subtitle)) }

        private(set) var pickerDelegate: NutritionLibraryPickerDelegate?
        func showNutritionLibraryPickerView(delegate: NutritionLibraryPickerDelegate) {
            shown.append("picker")
            pickerDelegate = delegate
        }
        private(set) var created: [CreateFoodDelegate] = []
        func showCreateFoodView(delegate: CreateFoodDelegate) { created.append(delegate) }
        private(set) var pickers: [AddMealDelegate] = []
        func showAddMealView(delegate: AddMealDelegate) { pickers.append(delegate) }
        private(set) var onChoosePhoto: (@Sendable () -> Void)?
        func showPhotoDisclosure(onTake: @escaping @Sendable () -> Void, onChoose: @escaping @Sendable () -> Void) {
            shown.append("photoDisclosure")
            onChoosePhoto = onChoose
        }
        func showNoCamera(onChoose: @escaping @Sendable () -> Void, onOpenSettings: (@Sendable () -> Void)?) {
            shown.append(onOpenSettings == nil ? "noCamera" : "cameraOff")
        }
    }

    struct Screen {
        let presenter: AddMealPresenter
        let interactor: Interactor
        let router: Router
    }

    // MARK: - Fixtures

    /// Monday 21 September 2026, 12:00. The plan is indexed by weekday, so a fixed one matters.
    var monday: Date {
        var components = DateComponents()
        components.year = 2026
        components.month = 9
        components.day = 21
        components.hour = 12
        return Calendar.current.date(from: components)!
    }

    func item(id: String, nutrients: NutrientMap) -> MealItemModel {
        MealItemModel(
            itemId: id,
            sourceType: .ingredient,
            sourceId: "source-\(id)",
            displayName: "Food \(id)",
            amount: 100,
            unit: "g",
            resolvedGrams: 100,
            nutrients: nutrients
        )
    }

    /// An item carrying only the four macros.
    func item(id: String, calories: Double, protein: Double = 0, carbs: Double = 0, fat: Double = 0) -> MealItemModel {
        item(id: id, nutrients: NutrientMap([.calories: calories, .protein: protein, .carbs: carbs, .fatTotal: fat]))
    }

    func meal(id: String = "meal-1", date: Date? = nil, items: [MealItemModel], notes: String? = nil) -> MealLogModel {
        let day = date ?? monday
        return MealLogModel(mealId: id, authorId: "user-1", dayKey: day.dayKey, date: day, items: items, notes: notes)
    }

    func plan(days: [DailyMacroTarget]) -> DietPlan {
        DietPlan(
            planId: "plan-1",
            userId: "user-1",
            createdAt: monday,
            tdeeEstimate: 2500,
            preferredDiet: "Balanced",
            calorieFloor: "1800",
            trainingType: "Strength",
            calorieDistribution: "40/30/30",
            proteinIntake: "High",
            days: days
        )
    }

    var weekOfTargets: [DailyMacroTarget] {
        var targets: [DailyMacroTarget] = []
        for index in 0..<7 {
            let offset = Double(index)
            targets.append(
                DailyMacroTarget(
                    calories: 2000 + offset,
                    proteinGrams: 100 + offset,
                    carbGrams: 200 + offset,
                    fatGrams: 50 + offset
                )
            )
        }
        return targets
    }

    func makeScreen(
        meal mealLog: MealLogModel? = nil,
        plan dietPlan: DietPlan? = nil,
        dayMeals: [MealLogModel] = [],
        opensOn: AddMealStart? = nil,
        keptPhotos: KeptMealPhotos? = nil,
        setUp: (Interactor) -> Void = { _ in }
    ) -> Screen {
        let interactor = Interactor()
        let logged = mealLog ?? meal(items: [])
        interactor.currentDietPlan = dietPlan
        interactor.mealsByDayKey[logged.dayKey] = dayMeals
        setUp(interactor)

        let router = Router()
        // Its own defaults, so whether the photo note was seen doesn't cross from one test to another.
        let defaults = UserDefaults(suiteName: "AddMealPresenterTests-\(UUID().uuidString)")!
        return Screen(
            presenter: AddMealPresenter(
                interactor: interactor,
                router: router,
                delegate: AddMealDelegate(mealLog: logged, opensOn: opensOn),
                arrivalDelay: .zero,
                searchDebounce: .milliseconds(10),
                isCameraSupported: true,
                defaults: defaults,
                keptPhotos: keptPhotos ?? KeptMealPhotos(userId: "user-1", root: .temporaryDirectory.appending(path: UUID().uuidString))
            ),
            interactor: interactor,
            router: router
        )
    }

    func names(_ screen: Screen) -> [String] {
        screen.presenter.mealLog.items.map(\.displayName)
    }

    /// A food of the user's own, per 100 g.
    func food(_ name: String, authorId: String? = "user-1") -> FoodModel {
        FoodModel(ingredientId: "source-\(name)", authorId: authorId, name: "Food \(name)", nutrients: [.calories: 100])
    }

    /// The days before the Monday the plate is for, at the same time of day.
    func daysAgo(_ days: Int) -> Date {
        Calendar.current.date(byAdding: .day, value: -days, to: monday)!
    }

    // MARK: - What is offered

    /// Whole meals eaten before come first, then foods: the usual ones, and the rest eaten lately.
    @Test("Test What Was Eaten Before Is Offered")
    func testWhatWasEatenBeforeIsOffered() {
        let evening = Calendar.current.date(byAdding: .hour, value: 7, to: daysAgo(1))!
        let screen = makeScreen { interactor in
            interactor.foods = [food("rice"), food("chicken"), food("soup")]
            interactor.userMeals = [
                meal(id: "1", date: daysAgo(1), items: [item(id: "rice", calories: 200), item(id: "chicken", calories: 100)]),
                meal(id: "2", date: evening, items: [item(id: "soup", calories: 90)])
            ]
        }

        #expect(screen.presenter.offers.usualMeals.map { $0.items.map(\.displayName) } == [["Food rice", "Food chicken"]])
        #expect(screen.presenter.usualTiles.map(\.displayName) == ["Food rice", "Food chicken"])
        #expect(screen.presenter.latelyTiles.map(\.displayName) == ["Food soup"])
        #expect(!screen.presenter.isNew)
    }

    @Test("Test Nothing Logged Offers Nothing")
    func testNothingLoggedOffersNothing() {
        #expect(makeScreen().presenter.isNew)
    }

    /// A tile puts its food on the plate and takes it off again.
    @Test("Test A Tile Goes On And Off The Plate")
    func testATileGoesOnAndOffThePlate() {
        let screen = makeScreen()
        let rice = item(id: "rice", calories: 200)

        screen.presenter.onTilePressed(rice)
        #expect(names(screen) == ["Food rice"])
        #expect(screen.interactor.draftWrites.count == 1)

        screen.presenter.onTilePressed(rice)
        #expect(screen.presenter.mealLog.items.isEmpty)
        // An empty draft is no meal to come back to.
        #expect(screen.interactor.draftWrites.count == 1)
        #expect(screen.interactor.draftDeletes == 1)
    }

    /// A usual meal's foods go on together, and each has a tile, in the library or not.
    @Test("Test A Usual Meal Puts Its Foods On The Plate")
    func testAUsualMealPutsItsFoodsOnThePlate() throws {
        let screen = makeScreen { interactor in
            interactor.userMeals = [
                meal(id: "1", date: daysAgo(1), items: [item(id: "rice", calories: 200), item(id: "chicken", calories: 100)])
            ]
        }
        let usual = try #require(screen.presenter.offers.usualMeals.first)

        screen.presenter.onUsualMealPressed(usual)

        #expect(screen.presenter.isTaken(usual))
        #expect(names(screen) == ["Food rice", "Food chicken"])
        #expect(screen.presenter.usualTiles.map(\.displayName) == ["Food rice", "Food chicken"])
        #expect(screen.presenter.broughtTiles.isEmpty)

        screen.presenter.onUsualMealPressed(usual)
        #expect(screen.presenter.mealLog.items.isEmpty)
    }

    /// The same food twice in a draft from an older version is one food here.
    @Test("Test A Draft Has Each Food Once")
    func testADraftHasEachFoodOnce() {
        let rice = item(id: "rice", calories: 100)
        let screen = makeScreen(meal: meal(items: [rice, rice.asNewItem()]))

        #expect(screen.presenter.mealLog.items.map(\.amount) == [200])
        #expect(screen.presenter.broughtTiles.count == 1)
    }

    // MARK: - Amounts

    @Test("Test Nudging Down To Nothing Takes A Food Off")
    func testNudgingDownToNothingTakesAFoodOff() {
        let one = item(id: "a", calories: 100).with(amount: 1)
        let screen = makeScreen(meal: meal(items: [one]))

        screen.presenter.onNudged(one, isUp: true)
        #expect(screen.presenter.mealLog.items.map(\.amount) == [2])

        screen.presenter.onNudged(one, isUp: false)
        screen.presenter.onNudged(one, isUp: false)
        #expect(screen.presenter.mealLog.items.isEmpty)
    }

    /// The plate follows what is typed. An empty field is someone typing, not a food taken off.
    @Test("Test The Plate Follows The Amount Typed")
    func testThePlateFollowsTheAmountTyped() {
        let rice = item(id: "rice", calories: 100)
        let screen = makeScreen(meal: meal(items: [rice]))
        screen.presenter.onAmountPressed(rice)

        screen.presenter.onAmountChanged { $0.type("250") }
        #expect(screen.presenter.mealLog.items.map(\.amount) == [250])
        #expect(screen.presenter.mealLog.totalCalories == 250)

        screen.presenter.onAmountChanged { $0.type("") }
        #expect(screen.presenter.mealLog.items.map(\.amount) == [250])

        screen.presenter.onAmountDone()
        #expect(screen.presenter.mealLog.items.isEmpty)
        #expect(screen.presenter.editing == nil)
    }

    @Test("Test Remove Takes The Food Off The Plate")
    func testRemoveTakesTheFoodOffThePlate() {
        let screen = makeScreen(meal: meal(items: [item(id: "a", calories: 100), item(id: "b", calories: 50)]))
        screen.presenter.onAmountPressed(item(id: "a", calories: 100))

        screen.presenter.onAmountRemoved()

        #expect(names(screen) == ["Food b"])
        #expect(screen.interactor.draftWrites.last?.items.map(\.itemId) == ["b"])
        #expect(screen.presenter.editing == nil)
    }

    // MARK: - Searching

    /// A match goes on at the amount it was last logged at, and the field empties for the next one.
    @Test("Test A Match Goes On At Its Last Amount")
    func testAMatchGoesOnAtItsLastAmount() {
        let screen = makeScreen { interactor in
            interactor.foods = [food("rice")]
            interactor.userMeals = [meal(id: "1", date: daysAgo(1), items: [item(id: "rice", calories: 100).with(amount: 180)])]
        }
        screen.presenter.search.text = "rice"

        screen.presenter.onResultPressed(.food(food("rice")))

        #expect(screen.presenter.mealLog.items.map(\.amount) == [180])
        #expect(screen.presenter.search.text.isEmpty)
        #expect(screen.interactor.savedExternalFoods.isEmpty)
    }

    /// A food from Open Food Facts is taken into the library, or the log would point at a food that isn't
    /// the user's.
    @Test("Test An Online Food Is Taken Into The Library")
    func testAnOnlineFoodIsTakenIntoTheLibrary() async {
        let screen = makeScreen()

        screen.presenter.onResultPressed(.food(food("oats", authorId: nil)))
        await TestManagers.eventually { !screen.interactor.savedExternalFoods.isEmpty }

        #expect(screen.interactor.savedExternalFoods.map(\.name) == ["Food oats"])
        #expect(screen.presenter.broughtTiles.map(\.displayName) == ["Food oats"])
    }

    @Test("Test Words Are Estimated Onto The Plate")
    func testWordsAreEstimatedOntoThePlate() async {
        let screen = makeScreen { $0.estimate = Self.estimate(of: "Toast") }
        screen.presenter.search.text = "toast"

        await screen.presenter.onEstimateWordsPressed()

        #expect(names(screen) == ["Toast"])
        #expect(screen.presenter.wordsEstimate.state == .found(1))
        #expect(screen.presenter.search.text.isEmpty)
    }

    /// Nothing found keeps the words, to be put another way.
    @Test("Test Nothing Estimated Keeps The Words")
    func testNothingEstimatedKeepsTheWords() async {
        let screen = makeScreen()
        screen.presenter.search.text = "???"

        await screen.presenter.onEstimateWordsPressed()

        #expect(screen.presenter.search.text == "???")
        #expect(screen.presenter.wordsEstimate.state == .found(0))
    }

    static func estimate(of name: String) -> String {
        #"{"items": [{"id": "1", "name": "\#(name)", "amountGrams": 60, "calories": 150, "ingredientId": "\#(name)"}]}"#
    }

    // MARK: - Photo

    private var photo: UIImage {
        UIGraphicsImageRenderer(size: CGSize(width: 1, height: 1)).image { $0.fill(CGRect(x: 0, y: 0, width: 1, height: 1)) }
    }

    /// Where the photo goes is said once, before the first one.
    @Test("Test The First Photo Says Where It Goes")
    func testTheFirstPhotoSaysWhereItGoes() async {
        let screen = makeScreen()

        screen.presenter.onPhotographPressed()
        #expect(screen.router.shown == ["photoDisclosure"])
        screen.router.onChoosePhoto?()
        await TestManagers.eventually { screen.presenter.isPhotoLibraryShown }

        screen.presenter.onPhotographPressed()
        await TestManagers.eventually { screen.presenter.isCameraShown }

        #expect(screen.presenter.isPhotoLibraryShown)
        #expect(screen.presenter.isCameraShown)
        #expect(screen.router.shown == ["photoDisclosure"])
    }

    @Test("Test A Camera Turned Off Offers Settings")
    func testACameraTurnedOffOffersSettings() async {
        let screen = makeScreen { $0.cameraPermission = .denied }
        screen.presenter.onPhotographPressed()
        screen.router.onChoosePhoto?()
        await TestManagers.eventually { screen.presenter.isPhotoLibraryShown }

        screen.presenter.onPhotographPressed()
        await TestManagers.eventually { screen.router.shown.count == 2 }

        #expect(screen.router.shown.last == "cameraOff")
        #expect(!screen.presenter.isCameraShown)
    }

    /// Another photo replaces the first one's foods, and leaves what was picked by hand.
    @Test("Test Another Photo Replaces The Last Ones Foods")
    func testAnotherPhotoReplacesTheLastOnesFoods() async {
        let screen = makeScreen(meal: meal(items: [item(id: "a", calories: 100)]))
        screen.interactor.estimate = Self.estimate(of: "Toast")
        await screen.presenter.onPhotoPicked(photo)
        #expect(names(screen) == ["Food a", "Toast"])

        screen.interactor.estimate = Self.estimate(of: "Eggs")
        await screen.presenter.onPhotoPicked(photo)

        #expect(names(screen) == ["Food a", "Eggs"])
        #expect(screen.presenter.broughtTiles.map(\.displayName) == ["Food a", "Eggs"])
    }

    // MARK: - The draft

    /// Closing an empty plate throws the draft away; there is nothing to come back to.
    @Test("Test Closing An Empty Plate Clears The Draft")
    func testClosingAnEmptyPlateClearsTheDraft() {
        let screen = makeScreen()

        screen.presenter.onClosePressed()

        #expect(screen.interactor.draftDeletes == 1)
    }

    /// Closing a plate with food in it keeps the draft, so it can be resumed.
    @Test("Test Closing A Full Plate Keeps The Draft")
    func testClosingAFullPlateKeepsTheDraft() {
        let screen = makeScreen(meal: meal(items: [item(id: "a", calories: 100)]))

        screen.presenter.onClosePressed()

        #expect(screen.interactor.draftDeletes == 0)
    }

    /// The draft failure alert used to talk about a workout on the meal screen.
    @Test("Test A Failed Draft Write Talks About The Meal")
    func testAFailedDraftWriteTalksAboutTheMeal() {
        let screen = makeScreen()
        screen.interactor.draftWriteError = CocoaError(.fileWriteUnknown)

        screen.presenter.onTilePressed(item(id: "a", calories: 100))

        #expect(screen.router.alerts.first?.subtitle?.contains("workout") == false)
    }

    // MARK: - Saving

    /// A logged meal is written, and its draft cleared so it cannot be resumed as well.
    @Test("Test Saving Logs The Meal And Clears The Draft")
    func testSavingLogsTheMealAndClearsTheDraft() async {
        let screen = makeScreen(meal: meal(items: [item(id: "a", calories: 100)]))

        screen.presenter.onLogPressed()
        screen.presenter.onLogPressed()
        await TestManagers.eventually { !screen.interactor.playedHaptics.isEmpty }
        screen.presenter.onLogPressed()

        #expect(screen.interactor.savedMeals.map(\.mealId) == ["meal-1"])
        #expect(screen.interactor.draftDeletes == 1)
        #expect(screen.interactor.trackedEventNames.contains("AddMealView_SaveMeal_Success"))
        #expect(screen.interactor.playedHaptics.map { "\($0)" } == ["success"])
    }

    /// The meal is logged once it saves. A draft that then fails to delete used to report the save
    /// as failed and leave the screen open, so a second tap on Log saved the meal twice.
    @Test("Test A Draft That Will Not Delete Does Not Fail The Save")
    func testADraftThatWillNotDeleteDoesNotFailTheSave() async {
        let screen = makeScreen(meal: meal(items: [item(id: "a", calories: 100)]))
        screen.interactor.draftDeleteError = CocoaError(.fileWriteUnknown)

        screen.presenter.onLogPressed()
        await TestManagers.eventually { screen.interactor.trackedEventNames.contains("AddMealView_SaveMeal_Success") }

        #expect(screen.interactor.savedMeals.count == 1)
        #expect(screen.router.alerts.isEmpty)
        #expect(!screen.interactor.trackedEventNames.contains("AddMealView_SaveMeal_Fail"))
    }

    /// Saving is what closes this screen, so a failure that says nothing reads as a dead button on the meal
    /// the user just built. The draft stays, to try again with.
    @Test("Test A Failed Save Says So And Keeps The Draft")
    func testAFailedSaveSaysSoAndKeepsTheDraft() async {
        let screen = makeScreen(meal: meal(items: [item(id: "a", calories: 100)]))
        screen.interactor.saveError = CocoaError(.fileWriteUnknown)

        screen.presenter.onLogPressed()
        await TestManagers.eventually { !screen.router.alerts.isEmpty }

        #expect(screen.router.alerts.map(\.title) == ["Unable to Save Meal"])
        #expect(screen.interactor.playedHaptics.map { "\($0)" } == ["error"])
        #expect(screen.interactor.trackedEventNames.contains("AddMealView_SaveMeal_Fail"))
        #expect(screen.interactor.savedMeals.isEmpty)
        #expect(screen.interactor.draftDeletes == 0)
    }

    @Test("Test Changing Scope Plays A Selection Haptic")
    func testChangingScopePlaysASelectionHaptic() {
        let screen = makeScreen()

        screen.presenter.nutritionScope = .day
        screen.presenter.onNutritionScopeChanged()

        #expect(screen.interactor.playedHaptics.map { "\($0)" } == ["selection"])
    }

    // MARK: - Moving the meal

    /// Moving a meal changes when it was eaten, not what was in it — and takes its day with it,
    /// since `dayKey` is what every per-day lookup reads.
    @Test("Test Moving A Meal Keeps Its Contents And Takes Its Day")
    func testMovingAMealKeepsItsContentsAndTakesItsDay() {
        let screen = makeScreen(meal: meal(items: [item(id: "a", calories: 100)], notes: "post-gym"))
        let tomorrow = Calendar.current.date(byAdding: .day, value: 1, to: monday)!

        screen.presenter.updateMealTime(tomorrow)

        #expect(screen.presenter.mealLog.date == tomorrow)
        #expect(screen.presenter.mealLog.dayKey == tomorrow.dayKey)
        #expect(screen.presenter.mealLog.mealId == "meal-1")
        #expect(screen.presenter.mealLog.authorId == "user-1")
        #expect(screen.presenter.mealLog.items.map(\.itemId) == ["a"])
        #expect(screen.presenter.mealLog.notes == "post-gym")
    }

    /// The time picker applies each change as it is made, so Cancel has to put the old time back.
    @Test("Test Cancelling The Time Picker Restores The Time")
    func testCancellingTheTimePickerRestoresTheTime() {
        let screen = makeScreen(meal: meal(items: [item(id: "a", calories: 100)]))
        let original = screen.presenter.mealLog.date
        let tomorrow = Calendar.current.date(byAdding: .day, value: 1, to: original)!

        screen.presenter.onEditMealTimePressed()
        screen.presenter.updateMealTime(tomorrow)
        screen.presenter.onMealTimeCancelled()

        #expect(screen.presenter.mealLog.date == original)
        #expect(!screen.presenter.isEditingMealTime)
    }

    // MARK: - The picker

    /// The day's barcode button opens the logger with the scanner over it, and only once: closing it back to
    /// the tiles must not reopen it.
    @Test("Test Opening On The Barcode Opens The Scanner Once")
    func testOpeningOnTheBarcodeOpensTheScannerOnce() async {
        let screen = makeScreen(opensOn: .barcode)

        screen.presenter.onViewAppear()
        screen.presenter.onViewAppear()
        await TestManagers.eventually { !screen.router.shown.isEmpty }

        #expect(screen.router.shown == ["picker"])
        #expect(screen.router.pickerDelegate?.opensOn == .barcode)
    }

    @Test("Test Opening On Search Asks For The Keyboard")
    func testOpeningOnSearchAsksForTheKeyboard() async {
        let screen = makeScreen(opensOn: .search)

        screen.presenter.onViewAppear()
        await TestManagers.eventually { screen.presenter.searchRequests > 0 }

        #expect(screen.presenter.searchRequests == 1)
        #expect(screen.router.shown.isEmpty)
    }

    @Test("Test A Meal Opens On Its Tiles")
    func testAMealOpensOnItsTiles() async {
        let screen = makeScreen()

        screen.presenter.onViewAppear()
        try? await Task.sleep(for: .milliseconds(50))

        #expect(screen.router.shown.isEmpty)
    }

    /// The picker's Log logs what was picked without going back to the plate first.
    @Test("Test The Pickers Log Logs The Plate")
    func testThePickersLogLogsThePlate() async {
        let screen = makeScreen()
        screen.presenter.onPickerPressed(.library)

        screen.router.pickerDelegate?.onPick(item(id: "a", calories: 100))
        screen.router.pickerDelegate?.onLog()
        await TestManagers.eventually { !screen.interactor.savedMeals.isEmpty }

        #expect(screen.interactor.savedMeals.first?.items.map(\.itemId) == ["a"])
    }

    /// The picker reads the plate through a closure, and has to hear when a pick changes it: its
    /// "n on plate", row checkmarks and Log all hang off that.
    @Test("Test The Pickers Plate Reports Picks")
    func testThePickersPlateReportsPicks() {
        let screen = makeScreen()
        screen.presenter.onPickerPressed(.library)
        let delegate = screen.router.pickerDelegate
        nonisolated(unsafe) var changed = false

        withObservationTracking {
            _ = delegate?.plate().count
        } onChange: {
            changed = true
        }
        delegate?.onPick(item(id: "a", calories: 100))

        #expect(changed)
        #expect(delegate?.plate().count == 1)
    }

    @Test("Test The Picker Can Take A Food Off Again")
    func testThePickerCanTakeAFoodOffAgain() {
        let screen = makeScreen()
        screen.presenter.onPickerPressed(.library)
        let delegate = screen.router.pickerDelegate

        delegate?.onPick(item(id: "a", calories: 100))
        delegate?.onPick(item(id: "b", calories: 200))
        delegate?.onTakeOff(item(id: "a", calories: 100))

        #expect(delegate?.plate().map(\.itemId) == ["b"])
    }

    /// A scanned food is on the plate at its usual amount, which can be changed once the scanner has gone.
    @Test("Test A Scanned Food Is On The Plate And Asks How Much")
    func testAScannedFoodIsOnThePlateAndAsksHowMuch() {
        let screen = makeScreen()
        screen.presenter.onPickerPressed(.barcode)

        screen.router.pickerDelegate?.onFoodScanned(food("oats", authorId: nil))
        #expect(names(screen) == ["Food oats"])
        #expect(screen.presenter.editing == nil)

        screen.router.pickerDelegate?.onDidDismiss()
        #expect(screen.presenter.editing?.original.displayName == "Food oats")
    }

    /// With Quick Add on, the amount isn't asked for.
    @Test("Test Quick Add Leaves A Scanned Foods Amount")
    func testQuickAddLeavesAScannedFoodsAmount() {
        let screen = makeScreen { $0.foodLogSettings.quickAddEnabled = true }
        screen.presenter.onPickerPressed(.barcode)

        screen.router.pickerDelegate?.onFoodScanned(food("oats"))
        screen.router.pickerDelegate?.onDidDismiss()

        #expect(names(screen) == ["Food oats"])
        #expect(screen.presenter.editing == nil)
    }
}
