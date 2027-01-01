//
//  TodayMealStageTests.swift
//  CompoundUnitTests
//

import Testing
import Foundation
@testable import Compound

/// What a logged meal shows on Today.
@MainActor
struct TodayMealStageTests {

    private let now = Calendar.current.date(from: DateComponents(year: 2026, month: 12, day: 26, hour: 16, minute: 30)) ?? .distantPast

    private func food(_ name: String, kcal: Double? = nil, grams: Double? = nil, protein: Double? = nil) -> MealItemModel {
        var nutrients = NutrientMap()
        nutrients[.calories] = kcal
        nutrients[.protein] = protein
        return MealItemModel(
            itemId: UUID().uuidString, sourceType: .ingredient, sourceId: name, displayName: name,
            amount: grams ?? 1, unit: "g", resolvedGrams: grams, nutrients: nutrients
        )
    }

    private func meal(_ items: [MealItemModel], hour: Int = 13) -> MealLogModel {
        let date = Calendar.current.date(bySettingHour: hour, minute: 37, second: 0, of: now) ?? now
        return MealLogModel(mealId: "\(hour)", authorId: "me", dayKey: now.dayKey, date: date, items: items)
    }

    private func screen(eaten: DailyMacroTarget? = nil, target: DailyMacroTarget? = nil, meals: [MealLogModel] = []) async -> TodayPresenter {
        let interactor = TodayPresenterTests.Interactor()
        interactor.totals = eaten
        interactor.target = target
        interactor.userMeals = meals
        let now = now
        let presenter = TodayPresenter(
            interactor: interactor, router: TodayPresenterTests.Router(), defaults: TestManagers.scratchDefaults("meal-stage"), now: { now }
        )
        if target != nil {
            presenter.onViewAppear(delegate: TodayDelegate())
            #expect(await TestManagers.eventually { presenter.nutritionTarget != nil })
        }
        return presenter
    }

    private func macros(_ calories: Double, protein: Double) -> DailyMacroTarget {
        DailyMacroTarget(calories: calories, proteinGrams: protein, carbGrams: 100, fatGrams: 50)
    }

    // MARK: - The plate

    @Test("Test The Heaviest Five Foods With A Drawing Go On The Plate")
    func testPlate() {
        let lunch = meal([
            food("Butter", grams: 5), food("Beef", grams: 260), food("Lentils", grams: 270), food("Bread", grams: 160), food("Xyzzy", grams: 900),
            food("Water", grams: 500), food("Cheddar", grams: 50), food("Carrot", grams: 60), food("Cheese", grams: 40)
        ])
        #expect(RecipePicture(meal: lunch) == .plate([.lentils, .steak, .bread, .carrot, .cheese]))
    }

    @Test("Test A Dish Is Itself, And What Fits Nothing Leaves The Plate Empty")
    func testDish() {
        #expect(RecipePicture(meal: meal([food("Pancakes", grams: 180)])) == .dish(.pancakes))
        #expect(RecipePicture(meal: meal([food("Banana", grams: 120)])) == .plate([.banana]))
        #expect(RecipePicture(meal: meal([food("Xyzzy", kcal: 700)])) == .plate([]))
    }

    // MARK: - Its foods

    @Test("Test Up To Three Foods Are All Named, The Most Calories First")
    func testFewFoods() {
        #expect(TodayPresenter.mainFoods(of: [food("Rice, white, cooked", kcal: 200), food("Chicken (roast)", kcal: 300)]) == "Chicken and Rice.")
        #expect(TodayPresenter.mainFoods(of: [food("Egg", kcal: 80), food("Egg", kcal: 80)]) == "Egg.")
        #expect(TodayPresenter.mainFoods(of: [food(" ")]) == nil)
    }

    @Test("Test Mostly Is Said Only Of Half The Calories")
    func testMostly() {
        let most = [food("A", kcal: 10), food("Beef", kcal: 540), food("Bread", kcal: 412), food("Lentils", kcal: 310)]
        #expect(TodayPresenter.mainFoods(of: most) == "Mostly Beef, Bread, and Lentils.")
        let even = ["A", "B", "C", "D", "E", "F", "G", "H"].map { food($0, kcal: 100) }
        #expect(TodayPresenter.mainFoods(of: even) == "A, B, C, and 5 more foods.")
        #expect(TodayPresenter.mainFoods(of: even.map { food($0.displayName) }) == "A, B, C, and 5 more foods.")
    }

    // MARK: - Figures and what is left

    @Test("Test A Meal's Figures, With A Dash For What None Of Its Foods Say")
    func testFigures() async {
        let stage = await screen().mealStage(meal([food("Chicken", kcal: 330, protein: 62), food("Rice", kcal: 1_200)]))
        #expect(stage.title == "Lunch")
        #expect(stage.calories == "1,530")
        #expect(stage.protein == "62 g")
        #expect(stage.carbs == Format.placeholder)
        #expect(stage.remark == nil)
    }

    @Test("Test The Latest Meal Says What It Leaves, And An Earlier One What It Left")
    func testRemark() async {
        let breakfast = meal([food("Egg", kcal: 400, protein: 30)], hour: 8)
        let lunch = meal([food("Beef", kcal: 600, protein: 60)])
        let presenter = await screen(eaten: macros(1_000, protein: 90), target: macros(2_000, protein: 120), meals: [breakfast, lunch])
        #expect(presenter.mealStage(lunch).remark == "Leaves 1,000 kcal and 30 g of protein.")
        #expect(presenter.mealStage(breakfast).remark == "That left 1,600 kcal and 90 g of protein.")
    }

    @Test("Test Enough Protein, And Going Over, Say So", arguments: [
        (1_500.0, "Leaves 500 kcal. Protein is done."), (2_150.0, "150 kcal over today's target.")
    ])
    func testDone(eaten: Double, remark: String) async {
        let lunch = meal([food("Beef", kcal: eaten, protein: 130)])
        let presenter = await screen(eaten: macros(eaten, protein: 130), target: macros(2_000, protein: 120), meals: [lunch])
        #expect(presenter.mealStage(lunch).remark == remark)
    }

    @Test("Test A Meal After Midnight Says Which Day It Is In")
    func testNight() async throws {
        let remark = try #require(await screen().mealStage(meal([food("Cereal", kcal: 320)], hour: 1)).remark)
        #expect(remark.hasPrefix("At 1:37"))
        #expect(remark.hasSuffix("so it counts toward Saturday."))
    }
}
