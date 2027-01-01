import SwiftUI

struct FoodLibraryDelegate {
    /// The meal being filled, as it stands.
    let plate: [MealItemModel]
    /// When the plate is eaten.
    var plateDate: Date?
    let onPick: (MealItemModel) -> Void
    let onTakeOff: (MealItemModel) -> Void
    /// Logs the plate, from here or from an amount screen.
    let onLog: () -> Void
}

/// The user's own foods and recipes while a meal is logged: the plates of Your Foods and Your Recipes, whose
/// + puts one on the meal instead of logging it.
struct FoodLibraryView: View {

    @State var presenter: FoodLibraryPresenter
    let delegate: FoodLibraryDelegate

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Spacing.l) {
                SegmentPills(options: FoodLibraryOption.allCases, selection: $presenter.option, title: \.title)
                library
            }
            .padding(.horizontal, Spacing.l)
            .padding(.vertical, Spacing.s)
            .frame(maxWidth: ContentWidth.readable)
            .frame(maxWidth: .infinity)
        }
        .scrollIndicators(.hidden)
        .scrollDismissesKeyboard(.interactively)
        .foregroundStyle(.inkPrimary)
        .background(Color.canvas)
        .modifier(FoodLibraryFoot(presenter: presenter, delegate: delegate))
        .onChange(of: presenter.mealCount) { presenter.refreshLogged() }
        .onChange(of: presenter.option) { presenter.onOptionChanged() }
    }

    @ViewBuilder
    private var library: some View {
        let entries = presenter.entries(on: delegate.plate)
        if entries.isEmpty { nothing }
        PlateGrid {
            ForEach(Array(entries.enumerated()), id: \.element.id) { index, entry in
                FoodLibraryPlate(
                    name: entry.name,
                    detail: entry.detail,
                    isFavourite: entry.isFavourite,
                    nutrients: entry.item.nutrients,
                    amount: AmountFigure.text(of: entry.item),
                    isOnPlate: entry.isOnPlate,
                    shows: FoodLibraryPlate.Shows(presenter.settings),
                    picture: entry.pick.picture,
                    recipe: entry.pick.recipePicture,
                    actions: presenter.actions(for: entry, delegate: delegate),
                    onOpen: { presenter.onEntryPressed(entry, delegate: delegate) },
                    onLog: { presenter.onTogglePressed(entry, delegate: delegate) }
                )
                .settles(index)
            }
            switch presenter.option {
            case .foods:
                AddPlate(title: String(localized: "New Food")) { presenter.onCreateFoodPressed(delegate: delegate) }
                    .settles(entries.count)
            case .recipes:
                AddPlate(title: String(localized: "New Recipe")) { presenter.onCreateRecipePressed(delegate: delegate) }
                    .settles(entries.count)
            case .favourites:
                EmptyView()
            }
        }
        .reducedMotionAnimation(.plate, value: entries.map(\.id))
    }

    @ViewBuilder
    private var nothing: some View {
        if presenter.isEmpty {
            VStack(alignment: .leading, spacing: Spacing.xs) {
                Text("Nothing here yet").plateFont(.title).accessibilityAddTraits(.isHeader)
                Group {
                    switch presenter.option {
                    case .foods: Text("Add what you eat often and the app can’t find: a bakery’s bread, a homemade mix.")
                    case .recipes: Text("Add what goes in the pot once, and log a serving of it with one tap.")
                    case .favourites: Text("Tap the star on a food or recipe to keep it here.")
                    }
                }
                .plateFont(.body)
                .foregroundStyle(.inkSecondary)
            }
        } else {
            Group {
                switch presenter.option {
                case .foods: Text("None of your foods match that.")
                case .recipes: Text("None of your recipes match that.")
                case .favourites: Text("None of your favorites match that.")
                }
            }
            .plateFont(.body)
            .foregroundStyle(.inkSecondary)
        }
    }
}

/// The search over Log. Finding something takes a library to look in, and logging takes something on the plate.
private struct FoodLibraryFoot: ViewModifier {
    @Bindable var presenter: FoodLibraryPresenter
    let delegate: FoodLibraryDelegate

    func body(content: Content) -> some View {
        if presenter.isEmpty, delegate.plate.isEmpty {
            content
        } else {
            content.footCard(phase: delegate.plate.isEmpty) {
                VStack(spacing: Spacing.m) {
                    if !presenter.isEmpty { LibrarySearchField(prompt: prompt, text: $presenter.searchText) }
                    if !delegate.plate.isEmpty { log }
                }
            }
        }
    }

    private var prompt: LocalizedStringKey {
        switch presenter.option {
        case .foods: "Search your foods"
        case .recipes: "Search your recipes"
        case .favourites: "Search your favorites"
        }
    }

    private var log: some View {
        let calories = NutrientLine.whole(delegate.plate.reduce(0) { $0 + ($1.calories ?? 0) })
        return Button(action: delegate.onLog) {
            Text("Log \(calories)")
                .monospacedDigit()
                .contentTransition(.numericText())
                .reducedMotionAnimation(.plate, value: calories)
        }
        .buttonStyle(.platePrimaryWide)
        .accessibilityLabel(Text("Log this meal, \(calories) kcal"))
    }
}

extension CoreBuilder {
    func foodLibraryView(router: AnyRouter, delegate: FoodLibraryDelegate) -> some View {
        FoodLibraryView(
            presenter: FoodLibraryPresenter(
                interactor: interactor,
                router: CoreRouter(router: router, builder: self)
            ),
            delegate: delegate
        )
    }
}

#Preview {
    @Previewable @State var plate: [MealItemModel] = []
    let builder = CoreBuilder(interactor: CoreInteractor(container: DevPreview.shared.container()))
    RouterView { router in
        builder.foodLibraryView(router: router, delegate: FoodLibraryDelegate(
            plate: plate,
            onPick: { plate = Tray.put($0, on: plate) },
            onTakeOff: { plate = Tray.without(plate, $0.foodKey) },
            onLog: { }
        ))
    }
}
