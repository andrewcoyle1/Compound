//
//  FoodAmountView.swift
//  Compound
//

import SwiftUI

struct FoodAmountDelegate {
    let pick: RecentPick
    /// What is already on the plate this is for, and when that is eaten.
    var plate: [MealItemModel] = []
    var plateDate: Date?
    /// Puts it on the plate being filled. Without one, it is logged by itself.
    var onPick: ((MealItemModel) -> Void)?
    /// The plate's Log, so one food can be logged without going back through the picker.
    var onLog: (() -> Void)?
}

/// A food or a recipe about to be logged: its amount, what that comes to, and what the day has left after it.
struct FoodAmountView: View {
    @State var presenter: FoodAmountPresenter

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Spacing.l) {
                heading
                AmountStage(
                    edit: presenter.edit,
                    usual: presenter.usual,
                    protein: presenter.protein,
                    typing: presenter.typingWhat == .amount ? presenter.typing : nil,
                    showsUnits: presenter.recipe == nil,
                    onChange: presenter.onAmountChanged,
                    onFigure: presenter.onFigurePressed
                )
                if presenter.recipe != nil { recipeAmount }
                if presenter.typing == nil {
                    NutrientLine(nutrients: presenter.item.nutrients)
                    cooked
                }
            }
            .padding(.horizontal, Spacing.l)
            .padding(.vertical, Spacing.s)
            .frame(maxWidth: ContentWidth.readable)
            .frame(maxWidth: .infinity)
        }
        .scrollIndicators(.hidden)
        .scrollBounceBehavior(.basedOnSize)
        .foregroundStyle(.inkPrimary)
        .background(Color.canvas)
        .safeAreaInset(edge: .bottom, spacing: 0) { foot }
        .navigationTitle(Text(verbatim: presenter.name))
        .navigationBarTitleDisplayMode(.inline)
        // The name is the first thing under the bar, with room for all of it.
        .toolbar(removing: .title)
        .toolbar { toolbarContent }
        .sheet(item: $presenter.sheet) { sheet in
            switch sheet {
            case .time: MealTimeSheet(date: presenter.eatenAt ?? .now, onDone: presenter.onTimeChanged)
            case .nutrients: AllNutrientsSheet(title: presenter.name, nutrients: presenter.item.nutrients)
            }
        }
        .reducedMotionAnimation(.plate, value: presenter.counting)
        .onAppear { presenter.onViewAppear() }
        .onDisappear { presenter.onViewDisappear() }
    }

    private var heading: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(verbatim: presenter.name)
                .plateFont(.title)
                .accessibilityAddTraits(.isHeader)
            if let detail = presenter.detail {
                Text(verbatim: detail).plateFont(.body).foregroundStyle(.inkSecondary)
            }
        }
        .lineLimit(3)
    }

    // MARK: - A recipe

    @ViewBuilder
    private var recipeAmount: some View {
        if presenter.typing == nil || presenter.typingWhat == .pot {
            PlateGrid(columns: 3) {
                ForEach(RecipeCounting.allCases, id: \.self) { choice in
                    Button(choice.title) { presenter.onCountingPressed(choice) }
                        .buttonStyle(PickStyle(isPicked: presenter.counting == choice, isWide: true))
                }
            }
        }
        if presenter.counting == .plateWeight || presenter.typing != nil && presenter.typingWhat == .pot { pot }
    }

    private var pot: some View {
        Button(action: presenter.onPotPressed) {
            HStack(spacing: Spacing.m) {
                Image(systemName: Symbol.pot).plateFont(.action).accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 0) {
                    Text("The whole pot, cooked").plateFont(.detail).foregroundStyle(.inkSecondary)
                    Figure(potFigure, unit: "g", font: .figure)
                }
                Spacer(minLength: 0)
                if presenter.counting == .plateWeight {
                    VStack(alignment: .trailing, spacing: 0) {
                        Text("Your plate").plateFont(.detail).foregroundStyle(.inkSecondary)
                        Text(verbatim: AmountFigure.text(of: presenter.item)).plateFont(.figureMini)
                    }
                }
            }
            .padding(PlateMetrics.padding)
            .plateSurface()
        }
        .buttonStyle(.platePress)
        .accessibilityElement(children: .combine)
        .accessibilityHint("Opens the keypad")
    }

    private var potFigure: String {
        if presenter.typingWhat == .pot, let typing = presenter.typing { return typing.display() }
        return presenter.pot.map(NutrientLine.whole) ?? "?"
    }

    // MARK: - Raw or cooked

    @ViewBuilder
    private var cooked: some View {
        if let state = presenter.cookedState {
            VStack(alignment: .leading, spacing: Spacing.s) {
                HStack(spacing: PlateMetrics.gap) {
                    Text("Weighed").plateFont(.detailStrong).foregroundStyle(.inkSecondary)
                    ForEach(CookedPair.State.allCases, id: \.self) { choice in
                        Button(choice.title) { presenter.onCookedStatePressed(choice) }
                            .buttonStyle(PickStyle(isPicked: choice == state, isWide: true))
                    }
                }
                Text("Cooking changes a food’s weight, so raw and cooked are two foods.")
                    .plateFont(.detail)
                    .foregroundStyle(.inkSecondary)
            }
        }
    }

    // MARK: - The foot

    private var foot: some View {
        VStack(spacing: PlateMetrics.gap) {
            if let typing = Binding(whileTyping: $presenter.typing) {
                Keypad(entry: typing)
                Button("Set \(typing.wrappedValue.display()) \(typedUnit)", systemImage: Symbol.selected, action: presenter.onTypedPressed)
                    .buttonStyle(.platePrimaryWide)
                    .disabled(presenter.typingWhat == .pot && typing.wrappedValue.value <= 0)
            } else {
                if !presenter.isForPlate { place }
                DayLeftCard(day: presenter.dayLeft)
                buttons
            }
        }
        .padding(.horizontal, Spacing.l)
        .padding(.vertical, Spacing.s)
        .frame(maxWidth: ContentWidth.readable)
        .frame(maxWidth: .infinity)
        .background(Color.canvas)
    }

    private var typedUnit: String { presenter.typingWhat == .pot ? "g" : presenter.edit.shownUnit }

    private var place: some View {
        Button { presenter.sheet = .time } label: {
            HStack(spacing: Spacing.s) {
                Image(systemName: Symbol.duration).plateFont(.detail).foregroundStyle(.inkSecondary).accessibilityHidden(true)
                Text("Goes in \(presenter.place.name.title)").plateFont(.detailStrong)
                Spacer(minLength: 0)
                Text(verbatim: presenter.placeDetail).plateFont(.detail).foregroundStyle(.inkSecondary)
                Image(systemName: Symbol.choose).plateFont(.note).foregroundStyle(.inkSecondary).accessibilityHidden(true)
            }
            .plateLines(1)
            .minimumScaleFactor(0.7)
            .multilineTextAlignment(.leading)
            .padding(.horizontal, PlateMetrics.padding)
            .frame(minHeight: PlateMetrics.target)
            .plateSurface()
        }
        .buttonStyle(.platePress)
        .accessibilityElement(children: .combine)
        .accessibilityHint("Changes when this was eaten")
    }

    private var buttons: some View {
        PlateButtonPair(spacing: PlateMetrics.gap) {
            if presenter.isForPlate, presenter.canLogPlate {
                Button("Add to Plate", systemImage: Symbol.add, action: presenter.onAddPressed)
                    .buttonStyle(PlateCanvasStyle())
            }
            if presenter.isForPlate, !presenter.canLogPlate {
                Button("Add to Plate", systemImage: Symbol.add, action: presenter.onAddPressed)
                    .buttonStyle(.platePrimaryWide)
            } else {
                Button("Log It", systemImage: Symbol.selected, action: presenter.onLogPressed)
                    .buttonStyle(.platePrimaryWide)
            }
        }
        .disabled(!presenter.canLog)
    }

    // MARK: - Toolbar

    @ToolbarContentBuilder
    private var toolbarContent: some ToolbarContent {
        ToolbarItem(placement: .topBarTrailing) {
            Button(
                presenter.isFavourite ? "Remove from favorites" : "Add to favorites",
                systemImage: presenter.isFavourite ? Symbol.favoriteOn : Symbol.favorite,
                action: presenter.onFavouritePressed
            )
        }
        ToolbarItem(placement: .topBarTrailing) {
            Menu("More", systemImage: Symbol.more) {
                Button("All Nutrients", systemImage: Symbol.nutrition) { presenter.sheet = .nutrients }
                if presenter.canEdit {
                    Button(presenter.recipe == nil ? "Edit Food" : "Edit Recipe", systemImage: Symbol.edit, action: presenter.onEditPressed)
                }
                if presenter.canDelete {
                    Button("Delete Food", systemImage: Symbol.delete, role: .destructive, action: presenter.onDeletePressed)
                        .disabled(presenter.isDeleting)
                }
            }
        }
    }
}

extension CoreBuilder {
    func foodAmountView(router: AnyRouter, delegate: FoodAmountDelegate) -> some View {
        FoodAmountView(
            presenter: FoodAmountPresenter(
                interactor: interactor,
                router: CoreRouter(router: router, builder: self),
                delegate: delegate
            )
        )
    }
}

extension CoreRouter {
    func showFoodAmountView(delegate: FoodAmountDelegate) {
        router.showScreen(.push) { router in
            builder.foodAmountView(router: router, delegate: delegate)
        }
    }
}

#Preview("Food") {
    let builder = CoreBuilder(interactor: CoreInteractor(container: DevPreview.shared.container()))
    RouterView { router in
        builder.foodAmountView(router: router, delegate: FoodAmountDelegate(pick: .food(.mockChickenBreast)))
    }
}

#Preview("Recipe on a plate") {
    let builder = CoreBuilder(interactor: CoreInteractor(container: DevPreview.shared.container()))
    RouterView { router in
        builder.foodAmountView(
            router: router,
            delegate: FoodAmountDelegate(pick: .recipe(.mock), plateDate: .now, onPick: { _ in }, onLog: { })
        )
    }
}
