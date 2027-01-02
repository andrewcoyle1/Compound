//
//  MealDetailView.swift
//  Compound
//
//  Created by Andrew Coyle on 17/10/2025.
//

import SwiftUI

struct MealDetailDelegate {
    let meal: MealLogModel
    /// Where the plate it grows out of is, if it does.
    var namespace: Namespace.ID?
    /// Told once it is deleted, by a screen that offers to put it back. Without one, deleting asks first.
    var onDeleted: ((MealLogModel) -> Void)?
}

/// A meal that has already been logged: what it came to, and its foods, each of which opens here to have
/// its amount corrected. Nothing changes until Save.
struct MealDetailView<Scanner: View>: View {

    @State var presenter: MealDetailPresenter

    let delegate: MealDetailDelegate
    @ViewBuilder let scanner: (BarcodeScannerDelegate) -> Scanner

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    /// More than this many foods go three across.
    private let mostWideTiles = 6

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Spacing.l) {
                switch presenter.moment {
                case .meal: overview
                case .food: food
                case .part: part
                }
            }
            .padding(.horizontal, Spacing.l)
            .padding(.vertical, Spacing.s)
            .frame(maxWidth: ContentWidth.readable)
            .frame(maxWidth: .infinity)
        }
        .scrollIndicators(.hidden)
        .scrollBounceBehavior(.basedOnSize)
        // The label is for the food that is open, so another can't be opened under the camera.
        .allowsHitTesting(presenter.scan == nil)
        .foregroundStyle(.inkPrimary)
        .background(Color.canvas)
        .modifier(MealDetailFoot(scan: presenter.scan, scanner: scanner, foot: foot))
        .navigationTitle(Text(verbatim: title))
        .navigationBarTitleDisplayMode(.inline)
        // Leaving with changes asks first, so the system's button and swipe make way for one that does.
        .navigationBarBackButtonHidden(presenter.hasChanges)
        .toolbar { toolbarContent }
        .modifier(MealDetailSheets(presenter: presenter))
        .reducedMotionAnimation(.plate, value: presenter.moment)
        .onAppear { presenter.onViewAppear() }
        .onDisappear { presenter.onViewDisappear() }
    }

    private var title: String { presenter.meal.plateTitle }

    // MARK: - The meal

    @ViewBuilder
    private var overview: some View {
        totals
        if let note = presenter.meal.notes, !note.isEmpty {
            Text(verbatim: note).plateFont(.body).foregroundStyle(.inkSecondary)
        }
        if presenter.canEdit {
            Text("Tap a food to change it.").plateFont(.body).foregroundStyle(.inkSecondary)
        }
        tiles { food in
            LoggedFoodTile(food: food, isCompact: isCompact) { presenter.onFoodPressed(food) }
                .disabled(!presenter.isEditable)
        }
        if presenter.isEditable {
            PlateButtonPair(spacing: PlateMetrics.gap) {
                Button("Log Again", systemImage: Symbol.logAgain, action: presenter.onLogAgainPressed)
                Button("Ate Part of It", systemImage: Symbol.part, action: presenter.onPartPressed)
            }
            .buttonStyle(PlateCanvasStyle())
            .disabled(presenter.meal.items.isEmpty)
        }
    }

    @ViewBuilder
    private var totals: some View {
        let meal = presenter.shown
        Figure(
            NutrientLine.whole(meal.totalCalories),
            unit: "kcal",
            font: dynamicTypeSize.isAccessibilitySize ? .figureHuge : .hero,
            unitColor: .inkPrimary
        )
        let shares = MealDay.energyShares(protein: meal.totalProteinGrams, carbs: meal.totalCarbGrams, fat: meal.totalFatGrams)
        if shares.count == 3 {
            EnergyBar(shares: shares, height: Spacing.xl)
        }
        MacroFigures(items: meal.items.map(\.nutrients))
    }

    private var isCompact: Bool { presenter.foods.count > mostWideTiles }

    private func tiles<Tile: View>(@ViewBuilder tile: @escaping (MealChanges.Food) -> Tile) -> some View {
        PlateGrid(columns: isCompact ? 3 : 2) {
            ForEach(presenter.foods) { tile($0) }
        }
    }

    // MARK: - A food

    @ViewBuilder
    private var food: some View {
        if let open = presenter.openFood, let edit = presenter.edit {
            FoodStrip(
                title: title,
                calories: presenter.meal.totalCalories,
                foods: presenter.foods,
                openId: open.id,
                onMeal: presenter.onMealPressed,
                onFood: presenter.onFoodPressed,
                onAdd: presenter.onAddFoodPressed
            )
            HStack(spacing: Spacing.s) {
                Text(verbatim: open.item.displayName)
                    .plateFont(.title)
                    .plateLines(3)
                    .accessibilityAddTraits(.isHeader)
                Spacer(minLength: 0)
                Button("Swap Food", systemImage: Symbol.swap, action: presenter.onSwapPressed)
                Button("Take Off", systemImage: Symbol.delete, action: presenter.onTakeOffPressed)
            }
            .buttonStyle(.plateRoundOnCanvas)
            AmountStage(
                edit: edit,
                usual: presenter.usual,
                typing: presenter.typing,
                onChange: presenter.onAmountChanged,
                onFigure: presenter.onFigurePressed,
                onUndo: presenter.canUndoAmount ? { presenter.onUndoAmountPressed() } : nil
            )
            .id(open.id)
            if presenter.typing == nil {
                NutrientLine(nutrients: edit.item.nutrients)
                if edit.item.isEstimate == true { EstimateMark() }
                if presenter.canFixFigures {
                    Button("Fix Its Figures", systemImage: Symbol.edit, action: presenter.onFixFiguresPressed)
                        .buttonStyle(PlateCanvasStyle())
                }
            }
        }
    }

    // MARK: - Part of it

    @ViewBuilder
    private var part: some View {
        totals
        PlateGrid(columns: 5) {
            ForEach(AtePart.shares, id: \.self) { share in
                Button(AmountFigure.text(share, isInParts: true)) { presenter.onSharePressed(share) }
                    .buttonStyle(PickStyle(isPicked: presenter.part.share == share, isWide: true))
            }
        }
        Text("Tap a food you finished.").plateFont(.body).foregroundStyle(.inkSecondary)
        PlateGrid(columns: isCompact ? 3 : 2) {
            ForEach(presenter.foods.filter { !$0.isRemoved }) { food in
                LoggedFoodTile(food: food, part: presenter.part.item(food.item), isCompact: isCompact) {
                    presenter.onPartFoodPressed(food.id)
                }
                .accessibilityAddTraits(presenter.part.finished.contains(food.id) ? .isSelected : [])
            }
        }
    }

    // MARK: - The foot

    private var foot: some View {
        VStack(spacing: PlateMetrics.gap) {
            if let typing = Binding(whileTyping: $presenter.typing) {
                Keypad(entry: typing)
            } else {
                DayLeftCard(day: presenter.dayLeft)
            }
            // Side by side: there can be more to add before Save, and the foot is no taller for it.
            if !presenter.offersAddFoodBesideMain {
                mainButton
            } else if dynamicTypeSize.isAccessibilitySize {
                footButtons(with: addFoodSymbol)
            } else {
                // Only its symbol where the words would cut Save short.
                ViewThatFits(in: .horizontal) {
                    footButtons(with: addFood.buttonStyle(PlateCanvasStyle(height: PlateMetrics.actionWide)).fixedSize())
                    footButtons(with: addFoodSymbol)
                }
            }
        }
        .padding(.horizontal, Spacing.l)
        .padding(.vertical, Spacing.s)
        .frame(maxWidth: ContentWidth.readable)
        .frame(maxWidth: .infinity)
        // A button that grows to two lines makes the foot taller, rather than squeezing the card over it.
        .fixedSize(horizontal: false, vertical: true)
        .background(Color.canvas)
    }

    private func footButtons(with addFood: some View) -> some View {
        HStack(spacing: PlateMetrics.gap) {
            addFood
            mainButton
        }
    }

    private var addFood: some View {
        Button("Add Food", systemImage: Symbol.add, action: presenter.onAddFoodPressed)
            .disabled(presenter.isSaving)
    }

    private var addFoodSymbol: some View {
        addFood.buttonStyle(PlateRoundStyle(size: PlateMetrics.actionWide, isOnCanvas: true))
    }

    /// The one thing to do next. Save, as soon as there is something to save.
    @ViewBuilder
    private var mainButton: some View {
        Group {
            if let typing = presenter.typing, let edit = presenter.edit {
                Button("Set \(typing.display()) \(edit.shownUnit)", systemImage: Symbol.selected, action: presenter.onTypedPressed)
            } else if presenter.moment == .part {
                Button(
                    "Save \(AmountFigure.text(presenter.part.share, isInParts: true)) of It",
                    systemImage: Symbol.selected,
                    action: presenter.onSavePartPressed
                )
            } else if presenter.isAtZero {
                Button("Take It Off", systemImage: Symbol.delete, action: presenter.onTakeOffPressed)
            } else if presenter.hasChanges {
                Button(saveTitle, systemImage: Symbol.selected, action: presenter.onSavePressed)
            } else if presenter.moment != .meal {
                Button("Done", systemImage: Symbol.selected, action: presenter.onMealPressed)
            } else if presenter.isEditable {
                Button("Add Food", systemImage: Symbol.add, action: presenter.onAddFoodPressed)
            }
        }
        .buttonStyle(.platePrimaryWide)
        .disabled(presenter.isSaving)
    }

    private var saveTitle: LocalizedStringKey {
        presenter.changeCount == 1 ? "Save" : "Save \(presenter.changeCount) Changes"
    }

    // MARK: - Toolbar

    @ToolbarContentBuilder
    private var toolbarContent: some ToolbarContent {
        if presenter.hasChanges {
            ToolbarItem(placement: .topBarLeading) {
                Button("Back", systemImage: Symbol.back, action: presenter.onBackPressed)
            }
        }
        ToolbarItem(placement: .principal) {
            Button { presenter.sheet = .time } label: {
                VStack(spacing: 0) {
                    Text(verbatim: title).plateFont(.plateTitle)
                    if presenter.isEditable {
                        Text(verbatim: presenter.meal.date.formatted(.dateTime.weekday(.abbreviated).day().month().hour().minute()))
                            .plateFont(.note)
                            .foregroundStyle(.inkSecondary)
                    }
                }
                .foregroundStyle(.inkPrimary)
                // The bar has room for two lines and no more.
                .dynamicTypeSize(...DynamicTypeSize.xLarge)
            }
            .disabled(!presenter.isEditable)
            .accessibilityHint("Changes when this meal was eaten")
        }
        if presenter.moment == .part {
            ToolbarItem(placement: .topBarTrailing) {
                Button("Cancel", role: .cancel, action: presenter.onMealPressed)
            }
        } else if presenter.isEditable {
            if presenter.moment == .meal {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Edit", action: presenter.onEditPressed)
                        .disabled(!presenter.canEdit)
                }
            }
            ToolbarItem(placement: .topBarTrailing) {
                Button("More", systemImage: Symbol.more) { presenter.sheet = .more }
            }
        }
    }
}

/// Its own foot, or the camera in a card.
private struct MealDetailFoot<Scanner: View, Foot: View>: ViewModifier {
    let scan: BarcodeScannerDelegate?
    let scanner: (BarcodeScannerDelegate) -> Scanner
    let foot: Foot

    func body(content: Content) -> some View {
        content
            .safeAreaInset(edge: .bottom, spacing: 0) {
                if let scan {
                    scanner(scan)
                        .padding(.horizontal, PlateMetrics.footPadding)
                        .padding(.top, Spacing.l)
                        .padding(.bottom, Spacing.m)
                        .frame(maxWidth: ContentWidth.readable)
                        .frame(maxWidth: .infinity)
                        .background { FootSurface() }
                        .transition(.move(edge: .bottom))
                } else {
                    foot
                }
            }
            .toolbarVisibility(scan == nil ? .automatic : .hidden, for: .tabBar)
            .reducedMotionAnimation(.plate, value: scan != nil)
    }
}

extension CoreBuilder {
    func mealDetailView(router: AnyRouter, delegate: MealDetailDelegate) -> some View {
        MealDetailView(
            presenter: MealDetailPresenter(
                interactor: interactor,
                router: CoreRouter(router: router, builder: self),
                delegate: delegate
            ),
            delegate: delegate,
            scanner: { self.barcodeScannerView(router: router, delegate: $0) }
        )
    }
}

extension CoreRouter {
    func showMealDetailView(delegate: MealDetailDelegate) {
        router.showScreen(.push) { router in
            builder.mealDetailView(router: router, delegate: delegate)
                .opensFromPlate(delegate.meal.mealId, in: delegate.namespace)
        }
    }
}

#Preview {
    let container = DevPreview.shared.container()
    let interactor = CoreInteractor(container: container)
    let builder = CoreBuilder(interactor: interactor)
    RouterView { router in
        builder.mealDetailView(router: router, delegate: MealDetailDelegate(meal: .mock))
    }
}
