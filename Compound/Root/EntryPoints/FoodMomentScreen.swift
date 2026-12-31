//
//  FoodMomentScreen.swift
//  Compound
//
//  The food screens as they are at one moment, for screenshots and previews: the steps to it are taken
//  before the screen shows.
//

import SwiftUI

/// Named by the launch argument that opens it, which `scripts/screenshots.sh` finds here.
enum FoodMoment: String, CaseIterable {
    case mealFood = "STARTSCREEN_MEAL_FOOD"
    case mealChanged = "STARTSCREEN_MEAL_CHANGED"
    case mealKeypad = "STARTSCREEN_MEAL_KEYPAD"
    case mealPart = "STARTSCREEN_MEAL_PART"
    case mealMore = "STARTSCREEN_MEAL_MORE"
    case mealAgain = "STARTSCREEN_MEAL_AGAIN"
    case mealMove = "STARTSCREEN_MEAL_MOVE"
    case mealRecipe = "STARTSCREEN_MEAL_RECIPE"
    case mealFigures = "STARTSCREEN_MEAL_FIGURES"
    case mealDeleted = "STARTSCREEN_MEAL_DELETED"
    case foodsNoFigures = "STARTSCREEN_FOODS_NO_FIGURES"
    case foodsAddFigures = "STARTSCREEN_FOODS_ADD_FIGURES"
    case photo = "STARTSCREEN_MEAL_PHOTO"
    case photoFood = "STARTSCREEN_MEAL_PHOTO_FOOD"
    case recipeAmount = "STARTSCREEN_RECIPE_AMOUNT"
    case quickAdd = "STARTSCREEN_QUICK_ADD"
}

struct FoodMomentScreen: View {
    let builder: CoreBuilder
    let router: AnyRouter
    let moment: FoodMoment

    @State private var screen: AnyView?

    var body: some View {
        if let screen {
            screen
        } else {
            ProgressView().task { screen = await open() }
        }
    }

    private var coreRouter: CoreRouter { CoreRouter(router: router, builder: builder) }

    private func open() async -> AnyView {
        switch moment {
        case .photo, .photoFood:
            return await photo()
        case .recipeAmount:
            return builder.foodAmountView(router: router, delegate: FoodAmountDelegate(pick: .recipe(.mock))).any()
        case .quickAdd:
            return builder.foodItemQuickAddView(router: router, delegate: FoodItemQuickAddDelegate()).any()
        case .mealDeleted:
            return await deleted()
        case .foodsNoFigures, .foodsAddFigures:
            return await foods()
        default:
            return await meal()
        }
    }

    private func scanner(_ delegate: BarcodeScannerDelegate) -> some View {
        builder.barcodeScannerView(router: router, delegate: delegate)
    }

    // MARK: - A logged meal

    /// Today's, so that the day has something left and another meal to move a food to.
    private func todaysMeals() async -> [MealLogModel] {
        let authorId = builder.interactor.currentUser?.userId ?? MealLogModel.mock.authorId
        let today = Calendar.current.startOfDay(for: .now)
        let meals = [
            MealLogModel(mealId: "lunch", authorId: authorId, dayKey: today.dayKey, date: today.addingTimeInterval(13 * 3_600), items: Array(MealItemModel.mocks.prefix(3))),
            MealLogModel(mealId: "snack", authorId: authorId, dayKey: today.dayKey, date: today.addingTimeInterval(16 * 3_600), items: [MealItemModel.mocks[3]])
        ]
        for meal in meals { try? await builder.interactor.addMeal(meal) }
        return meals
    }

    private func meal() async -> AnyView {
        guard let lunch = await todaysMeals().first else { return EmptyView().any() }
        let delegate = MealDetailDelegate(meal: lunch)
        let presenter = MealDetailPresenter(interactor: builder.interactor, router: coreRouter, delegate: delegate)
        reach(moment, in: presenter)
        return MealDetailView(presenter: presenter, delegate: delegate, scanner: scanner).any()
    }

    private func reach(_ moment: FoodMoment, in presenter: MealDetailPresenter) {
        switch moment {
        case .mealPart: presenter.onPartPressed()
        case .mealAgain: presenter.onLogAgainPressed()
        case .mealRecipe: presenter.onMakeRecipePressed()
        default:
            guard let food = presenter.foods.first else { return }
            presenter.onFoodPressed(food)
            reachFood(moment, in: presenter)
        }
    }

    private func reachFood(_ moment: FoodMoment, in presenter: MealDetailPresenter) {
        switch moment {
        case .mealChanged: presenter.onAmountChanged { $0.show(80) }
        case .mealKeypad: presenter.onFigurePressed()
        case .mealMore: presenter.sheet = .more
        case .mealMove: presenter.onMovePressed()
        case .mealFigures:
            presenter.onFixFiguresPressed()
            presenter.onFigureTilePressed(.protein)
            presenter.figures?.type(KeypadEntry(31, fractionDigits: 1))
        default: break
        }
    }

    private func deleted() async -> AnyView {
        guard let lunch = await todaysMeals().first else { return EmptyView().any() }
        let presenter = NutritionPresenter(interactor: builder.interactor, router: coreRouter)
        presenter.onDeleteMealPressed(lunch)
        return NutritionView(presenter: presenter, delegate: NutritionDelegate()).any()
    }

    // MARK: - Your Foods

    /// With two that were saved by name alone.
    private func foods() async -> AnyView {
        let authorId = builder.interactor.currentUser?.userId ?? MealLogModel.mock.authorId
        for (id, name) in [("garlic", "Garlic"), ("cherry-tomatoes", "Cherry Tomatoes")] {
            let food = FoodModel(ingredientId: id, authorId: authorId, name: name, measurementMethod: .weight, nutrients: [:])
            try? await builder.interactor.saveFood(food)
        }
        let presenter = FoodsPresenter(interactor: builder.interactor, router: coreRouter)
        if moment == .foodsAddFigures, let garlic = presenter.entries.first(where: { $0.id == "garlic" }) {
            presenter.onEntryPressed(garlic)
        }
        return FoodsView(presenter: presenter, scanner: scanner).any()
    }

    // MARK: - A photo

    private func photo() async -> AnyView {
        let date = Date()
        let delegate = AddMealDelegate(mealLog: MealLogModel(authorId: "user123", dayKey: date.dayKey, date: date, items: []))
        let presenter = AddMealPresenter(interactor: builder.interactor, router: coreRouter, delegate: delegate)
        let size = CGSize(width: 900, height: 700)
        let picture = UIGraphicsImageRenderer(size: size).image { context in
            UIColor.systemBrown.setFill()
            context.fill(CGRect(origin: .zero, size: size))
        }
        await presenter.onPhotoPicked(picture)
        if moment == .photoFood, let first = presenter.photoItems.first { presenter.onGuessPressed(first) }
        return AddMealView(presenter: presenter, delegate: delegate, scanner: scanner).any()
    }
}

#Preview("Move") {
    let builder = CoreBuilder(interactor: CoreInteractor(container: DevPreview.shared.container()))
    RouterView { router in FoodMomentScreen(builder: builder, router: router, moment: .mealMove) }
}

#Preview("Figures") {
    let builder = CoreBuilder(interactor: CoreInteractor(container: DevPreview.shared.container()))
    RouterView { router in FoodMomentScreen(builder: builder, router: router, moment: .mealFigures) }
}
