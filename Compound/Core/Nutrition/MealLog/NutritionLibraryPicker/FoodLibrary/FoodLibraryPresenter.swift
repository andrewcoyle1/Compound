import SwiftUI

/// The user's own foods and recipes, for the meal being logged.
@Observable
@MainActor
class FoodLibraryPresenter {

    private let interactor: FoodLibraryInteractor
    private let router: FoodLibraryRouter

    /// A food or a recipe at the amount it has on the plate, or its + would put there.
    struct Entry: Identifiable {
        let pick: RecentPick
        let item: MealItemModel
        let isFavourite: Bool
        let isOnPlate: Bool

        var id: String { pick.id }

        var name: String {
            switch pick {
            case .food(let food): food.name
            case .recipe(let recipe): recipe.name
            }
        }

        var detail: String? {
            switch pick {
            case .food(let food): food.brandName
            case .recipe(let recipe): recipe.summary
            }
        }
    }

    var option: FoodLibraryOption
    var searchText = ""
    private var logged = LoggedBefore()

    init(interactor: FoodLibraryInteractor, router: FoodLibraryRouter) {
        self.interactor = interactor
        self.router = router
        // Favorites are what the user keeps coming back to, so they open first once there are any.
        let settings = interactor.foodLogSettings
        self.option = settings.favouriteFoodIds.isEmpty && settings.favouriteRecipeIds.isEmpty ? .foods : .favourites
        refreshLogged()
    }

    // MARK: - What it lists

    var settings: FoodLogSettings { interactor.foodLogSettings }

    /// Changes when what was logged may have.
    var mealCount: Int { interactor.userMeals.reduce(0) { $0 + $1.items.count + 1 } }

    func refreshLogged() {
        logged = LoggedBefore(meals: interactor.userMeals)
    }

    /// Nothing under this heading, whatever is searched for.
    var isEmpty: Bool { picks.isEmpty }

    /// Everything under this heading. Foods with a brand stay out of Foods when the settings leave them out.
    private var picks: [RecentPick] {
        let settings = settings
        switch option {
        case .foods:
            return interactor.foods.filter { settings.showBrandedFoods || $0.brandName == nil }.map(RecentPick.food)
        case .recipes:
            return interactor.userRecipeTemplates.map(RecentPick.recipe)
        case .favourites:
            return interactor.foods.filter { settings.favouriteFoodIds.contains($0.id) }.map(RecentPick.food)
                + interactor.userRecipeTemplates.filter { settings.favouriteRecipeIds.contains($0.id) }.map(RecentPick.recipe)
        }
    }

    func entries(on plate: [MealItemModel]) -> [Entry] {
        let settings = settings
        let query = searchText.trimmingCharacters(in: .whitespacesAndNewlines)
        return picks
            .filter { query.isEmpty || Self.words(of: $0).contains { $0.localizedStandardContains(query) } }
            .map { pick in
                let onPlate = Tray.onPlate(plate, pick.foodKey)
                let isFavourite = switch pick {
                case .food(let food): settings.favouriteFoodIds.contains(food.id)
                case .recipe(let recipe): settings.favouriteRecipeIds.contains(recipe.id)
                }
                return Entry(pick: pick, item: onPlate ?? logged.item(of: pick), isFavourite: isFavourite, isOnPlate: onPlate != nil)
            }
            .sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
    }

    /// What a search looks through: a recipe is also found by what is in it.
    private static func words(of pick: RecentPick) -> [String] {
        switch pick {
        case .food(let food): [food.name, food.brandName, food.description].compactMap { $0 }
        case .recipe(let recipe): [recipe.name, recipe.description].compactMap { $0 } + recipe.ingredients.map(\.name)
        }
    }

    // MARK: - What a tap does

    /// What was typed for one list would hide most of the next.
    func onOptionChanged() {
        interactor.playHaptic(option: .selection)
        searchText = ""
        interactor.trackEvent(event: Event.optionChanged(option))
    }

    /// The + puts it on the plate as last logged, and the check that takes its place takes it off again, as
    /// the logger's own tiles do.
    func onTogglePressed(_ entry: Entry, delegate: FoodLibraryDelegate) {
        interactor.playHaptic(option: .selection)
        if entry.isOnPlate {
            delegate.onTakeOff(entry.item)
        } else {
            interactor.trackEvent(event: Event.itemSelected(entry.item, method: "quickAdd"))
            delegate.onPick(entry.item.asNewItem())
        }
    }

    /// The rest of the plate goes to its amount.
    func onEntryPressed(_ entry: Entry, delegate: FoodLibraryDelegate) {
        interactor.trackEvent(event: Event.itemSelected(entry.item, method: "amount"))
        router.showFoodAmountView(delegate: FoodAmountDelegate(
            pick: entry.pick,
            plate: delegate.plate,
            plateDate: delegate.plateDate,
            onPick: delegate.onPick,
            onLog: delegate.onLog
        ))
    }

    // MARK: - What a long press offers

    /// Only its author can change one. On the plate, it stays at its amount with its new figures.
    func actions(for entry: Entry, delegate: FoodLibraryDelegate) -> FoodLibraryPlate.Actions {
        guard let userId = interactor.currentUser?.userId else { return FoodLibraryPlate.Actions() }
        let onSaved: (RecentPick) -> Void = { changed in
            if entry.isOnPlate { delegate.onPick(changed.again(entry.item)) }
        }
        switch entry.pick {
        case .food(let food) where food.authorId == userId:
            return FoodLibraryPlate.Actions(onEdit: {
                self.router.showCreateFoodView(delegate: CreateFoodDelegate(editing: food, onSaved: { onSaved(.food($0)) }))
            })
        case .recipe(let recipe) where recipe.authorId == userId:
            return FoodLibraryPlate.Actions(onEdit: {
                self.router.showCreateRecipeView(delegate: CreateRecipeDelegate(editing: recipe, onSaved: { onSaved(.recipe($0)) }))
            })
        default:
            return FoodLibraryPlate.Actions()
        }
    }

    // MARK: - One it doesn't have

    /// What was searched for is most likely its name. Once made, it goes on the plate.
    func onCreateFoodPressed(delegate: FoodLibraryDelegate) {
        router.showCreateFoodView(delegate: CreateFoodDelegate(name: typedName) { food in
            delegate.onPick(food.quickAddItem(lastLoggedIn: []))
        })
    }

    func onCreateRecipePressed(delegate: FoodLibraryDelegate) {
        router.showCreateRecipeView(delegate: CreateRecipeDelegate(name: typedName) { recipe in
            delegate.onPick(recipe.mealItem(servings: 1))
        })
    }

    private var typedName: String { searchText.trimmingCharacters(in: .whitespacesAndNewlines) }
}

extension FoodLibraryPresenter {
    enum Event: LoggableEvent {
        case optionChanged(FoodLibraryOption)
        case itemSelected(MealItemModel, method: String)

        var eventName: String {
            switch self {
            case .optionChanged: "FoodLibraryView_Option_Changed"
            case .itemSelected:  "FoodLibraryView_Item_Selected"
            }
        }

        var parameters: [String: Any]? {
            switch self {
            case .optionChanged(let option):
                ["option": option.rawValue]
            case .itemSelected(let item, method: let method):
                ["item_key": item.foodKey, "item_name": item.displayName, "method": method]
            }
        }

        var type: LogType { .analytic }
    }
}

enum FoodLibraryOption: String, CaseIterable {
    case foods
    case recipes
    case favourites

    var title: String {
        switch self {
        case .foods: String(localized: "Foods")
        case .recipes: String(localized: "Recipes")
        case .favourites: String(localized: "Favorites")
        }
    }
}
