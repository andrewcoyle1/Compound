import SwiftUI

struct IngredientListBuilderDelegate {

    let mealItems: Binding<[MealItemModel]>?

    var onIngredientSelectionChanged: ((FoodModel) -> Void)?
    var onMealItemConfirmed: ((MealItemModel) -> Void)?
    var onRecipeIngredientConfirmed: ((RecipeIngredientModel) -> Void)?
    /// The plate's Log, handed on to the amount screen.
    var onLog: (() -> Void)?
    /// When the plate is eaten.
    var plateDate: Date?
    /// Optional list of ingredient templates that should display as "selected" in the UI.
    /// If `nil`, no selection state is shown.
    var selectedFoods: [FoodModel]?
    /// A query typed into a search field the host owns. `nil` means the list shows its own.
    var searchText: String?
    /// Set by a parent that shows this list as part of its own screen (Foods, the food picker's
    /// Library): the parent logs the screen, so the list logs Appear and Disappear only when routed.
    var isEmbedded: Bool

    init(
        mealItems: Binding<[MealItemModel]>? = nil,
        onIngredientSelectionChanged: ((FoodModel) -> Void)? = nil,
        onMealItemConfirmed: ((MealItemModel) -> Void)? = nil,
        onRecipeIngredientConfirmed: ((RecipeIngredientModel) -> Void)? = nil,
        selectedFoods: [FoodModel]? = nil,
        searchText: String? = nil,
        onLog: (() -> Void)? = nil,
        plateDate: Date? = nil,
        isEmbedded: Bool = false
    ) {
        self.mealItems = mealItems
        self.onIngredientSelectionChanged = onIngredientSelectionChanged
        self.onMealItemConfirmed = onMealItemConfirmed
        self.onRecipeIngredientConfirmed = onRecipeIngredientConfirmed
        self.selectedFoods = selectedFoods
        self.searchText = searchText
        self.onLog = onLog
        self.plateDate = plateDate
        self.isEmbedded = isEmbedded
    }
}

struct IngredientListBuilderView: View {
    
    @State var presenter: IngredientListBuilderPresenter
    
    let delegate: IngredientListBuilderDelegate
    
    /// Nothing ever set `searchText`, so the filtered list and its empty state could not appear.
    /// Standalone, the list now has its own search field; inside the food library it follows the
    /// library's.
    var body: some View {
        if delegate.searchText == nil {
            list.searchable(text: $presenter.searchText, placement: .toolbar, prompt: Text("Filter Foods"))
        } else {
            list
        }
    }

    private var list: some View {
        List {
            if presenter.searchText.isEmpty {
                if !presenter.userFoods.isEmpty {
                    userFoodsSection
                }
                if !presenter.systemFoods.isEmpty {
                    systemFoodsSection
                }
            } else {
                filteredFoodsSection
            }
        }
        .overlay {
            if !presenter.searchText.isEmpty && presenter.filteredFoods.isEmpty {
                ContentUnavailableView.search(text: presenter.searchText)
            } else if presenter.searchText.isEmpty && presenter.userFoods.isEmpty && presenter.systemFoods.isEmpty {
                ContentUnavailableView {
                    Label("No Foods", systemImage: Symbol.food)
                } description: {
                    Text("Foods you create appear here.")
                } actions: {
                    Button("Create a Food") { presenter.onAddIngredientPressed(delegate: delegate) }
                }
            }
        }
        .onChange(of: delegate.searchText, initial: true) { _, newValue in
            if let newValue { presenter.searchText = newValue }
        }
        .onAppear {
            presenter.onViewAppear(delegate: delegate)
        }
        .onDisappear {
            presenter.onViewDisappear(delegate: delegate)
        }
        .scrollIndicators(.hidden)
        .toolbar {
            // Logging, this list sits inside the food picker, whose own Close it duplicated: two
            // X buttons side by side, doing the same thing.
            if delegate.onMealItemConfirmed == nil {
                ToolbarItem(placement: .cancellationAction) {
                    Button(role: .close) {
                        presenter.onDismissPressed()
                    }
                }
            }
            ToolbarItem(placement: .topBarTrailing) {
                Button {
                    presenter.onAddIngredientPressed(delegate: delegate)
                } label: {
                    Image(systemName: Symbol.add)
                        .foregroundStyle(.onAccent)
                }
                .accessibilityLabel("Add ingredient")
                .buttonStyle(.glassProminent)
            }
        }
    }
    
    private var userFoodsSection: some View {
        Section {
            ForEach(presenter.userFoods) { ingredient in
                FoodLibraryPickerRowView(
                    delegate: FoodLibraryPickerRowDelegate(
                        item: ingredient,
                        onAdd: {
                            presenter.navToIngredientAmountView(food: ingredient, delegate: delegate)
                        },
                        onQuickAdd: {
                            presenter.quickAdd(food: ingredient, delegate: delegate)
                        },
                        showImage: presenter.showFoodImageInLogger,
                        showCalories: presenter.showCaloriesInLogger,
                        showMacros: presenter.showMacrosInLogger,
                        showPortion: presenter.showPortionInLogger,
                        addedCount: delegate.mealItems?.wrappedValue.addedCount(forIngredientId: ingredient.ingredientId) ?? 0
                    )
                )
            }
        } header: {
            Text("Custom Foods")
        }
    }

    private var systemFoodsSection: some View {
        Section {
            ForEach(presenter.systemFoods) { ingredient in
                FoodLibraryPickerRowView(
                    delegate: FoodLibraryPickerRowDelegate(
                        item: ingredient,
                        onAdd: {
                            presenter.navToIngredientAmountView(food: ingredient, delegate: delegate)
                        },
                        onQuickAdd: {
                            presenter.quickAdd(food: ingredient, delegate: delegate)
                        },
                        showImage: presenter.showFoodImageInLogger,
                        showCalories: presenter.showCaloriesInLogger,
                        showMacros: presenter.showMacrosInLogger,
                        showPortion: presenter.showPortionInLogger,
                        addedCount: delegate.mealItems?.wrappedValue.addedCount(forIngredientId: ingredient.ingredientId) ?? 0
                    )
                )
            }
        } header: {
            Text("System Foods")
        }
    }

    private var filteredFoodsSection: some View {
        Section {
            ForEach(presenter.filteredFoods) { ingredient in
                FoodLibraryPickerRowView(
                    delegate: FoodLibraryPickerRowDelegate(
                        item: ingredient,
                        onAdd: {
                            presenter.navToIngredientAmountView(food: ingredient, delegate: delegate)
                        },
                        onQuickAdd: {
                            presenter.quickAdd(food: ingredient, delegate: delegate)
                        },
                        showImage: presenter.showFoodImageInLogger,
                        showCalories: presenter.showCaloriesInLogger,
                        showMacros: presenter.showMacrosInLogger,
                        showPortion: presenter.showPortionInLogger,
                        addedCount: delegate.mealItems?.wrappedValue.addedCount(forIngredientId: ingredient.ingredientId) ?? 0
                    )
                )
            }
        }
    }
}

extension CoreBuilder {
    
    func ingredientListBuilderView(router: AnyRouter, delegate: IngredientListBuilderDelegate) -> some View {
        IngredientListBuilderView(
            presenter: IngredientListBuilderPresenter(
                interactor: interactor,
                router: CoreRouter(router: router, builder: self)
            ),
            delegate: delegate
        )
    }
    
}

extension CoreRouter {
    
    func showIngredientListBuilderView(delegate: IngredientListBuilderDelegate) {
        router.showScreen(.sheet) { router in
            builder.ingredientListBuilderView(router: router, delegate: delegate)
        }
    }
    
}

#Preview {
    let container = DevPreview.shared.container()
    let builder = CoreBuilder(interactor: CoreInteractor(container: container))
    let delegate = IngredientListBuilderDelegate()
    
    return RouterView { router in
        builder.ingredientListBuilderView(router: router, delegate: delegate)
    }
}
