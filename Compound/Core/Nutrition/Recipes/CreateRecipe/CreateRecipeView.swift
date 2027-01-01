//
//  CreateRecipeView.swift
//  Compound
//
//  Created by Andrew Coyle on 27/09/2025.
//

import SwiftUI

struct CreateRecipeDelegate {
    var name = ""
    /// A saved recipe of the user's own, to be changed instead of making a new one.
    var editing: RecipeTemplateModel?
    /// Where the recipe goes once it is saved, on a plate. This screen has closed by then.
    var onSaved: ((RecipeTemplateModel) -> Void)?
}

/// A recipe: what goes in the pot, and how many it feeds.
struct CreateRecipeView: View {

    @State var presenter: CreateRecipePresenter

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @FocusState private var isWriting: Bool

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Spacing.xl) {
                top.settles(0)
                if dynamicTypeSize.isAccessibilitySize { servings }
                ingredients
                more
                if presenter.isEditing {
                    Text("Older meals keep what they were logged with.").plateFont(.body).foregroundStyle(.inkSecondary)
                }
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
        .navigationTitle(presenter.isEditing ? "Edit Recipe" : "New Recipe")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .cancellationAction) {
                Button(role: .close) { presenter.onDismissPressed() }
            }
        }
        .footCard(phase: presenter.typing != nil) { foot }
        .onAppear { presenter.onViewAppear() }
        .onDisappear { presenter.onViewDisappear() }
        .onChange(of: isWriting) { if isWriting { presenter.stopTyping() } }
        .sheet(isPresented: $presenter.isShowingMethod) { RecipeMethodSheet(presenter: presenter) }
        .sheet(isPresented: $presenter.isChoosingPicture) {
            FoodPictureSheet(
                detail: String(localized: "Shown wherever you see this recipe."),
                chosen: presenter.draft.shownPicture.drawing,
                canClear: presenter.draft.picture != nil,
                onChoose: presenter.onPicturePicked,
                onClear: presenter.onPictureCleared
            )
        }
        .alert("Add a Link", isPresented: $presenter.isAddingLink) {
            TextField(text: $presenter.draft.link, prompt: Text(verbatim: "https://")) { Text("Add a Link") }
                .textInputAutocapitalization(.never)
                .keyboardType(.URL)
            Button("Done") { }
        } message: {
            Text("Kept with the recipe, to go back to where it came from.")
        }
    }

    // MARK: - Its name

    /// With the dish it names, or a plate that fills as foods go in.
    private var top: some View {
        HStack(spacing: Spacing.m) {
            VStack(alignment: .leading, spacing: Spacing.xxs) {
                Text("Name").plateFont(.detail).foregroundStyle(.inkSecondary)
                TextField("What is it?", text: $presenter.draft.name, axis: .vertical)
                    .plateFont(.figure)
                    .focused($isWriting)
                    .textInputAutocapitalization(.words)
                    .submitLabel(.done)
                    .accessibilityLabel("Recipe name")
                    // In a field that wraps, Return adds a line in place of finishing.
                    .onChange(of: presenter.draft.name) { _, name in
                        guard name.contains(where: \.isNewline) else { return }
                        presenter.draft.name = name.split(whereSeparator: \.isNewline).joined(separator: " ")
                        isWriting = false
                    }
            }
            RecipeArt(picture: presenter.draft.shownPicture)
        }
        .padding(PlateMetrics.padding)
        .frame(maxWidth: .infinity, alignment: .leading)
        .plateSurface()
    }

    // MARK: - How many it feeds

    /// At the accessibility sizes only, where the foot has no room for it: there it would leave too little
    /// of the page to read.
    private var servings: some View {
        VStack(alignment: .leading, spacing: Spacing.s) {
            Stepper(value: $presenter.draft.servings, in: 1...CreateRecipeDraft.mostServings) { serves }
            inAll
        }
        .padding(PlateMetrics.padding)
        .frame(maxWidth: .infinity, alignment: .leading)
        .plateSurface()
    }

    private var serves: some View {
        Text("Serves \(presenter.draft.servings.formatted())").plateFont(.detailStrong).contentTransition(.numericText())
    }

    @ViewBuilder
    private var inAll: some View {
        if let calories = presenter.caloriesInAll {
            Text("\(NutrientLine.whole(calories)) kcal in all").plateFont(.detail).foregroundStyle(.inkSecondary)
        }
    }

    // MARK: - What goes in it

    private var ingredients: some View {
        VStack(alignment: .leading, spacing: Spacing.s) {
            let heading = dynamicTypeSize.isAccessibilitySize
                ? AnyLayout(VStackLayout(alignment: .leading, spacing: 0))
                : AnyLayout(HStackLayout(alignment: .firstTextBaseline, spacing: Spacing.s))
            heading {
                Text("Ingredients").plateFont(.title).accessibilityAddTraits(.isHeader)
                    .frame(maxWidth: .infinity, alignment: .leading)
                Text("for the whole pot").plateFont(.detail).foregroundStyle(.inkSecondary)
            }
            PlateGrid {
                ForEach(Array(presenter.draft.ingredients.enumerated()), id: \.element.id) { index, ingredient in
                    plate(ingredient, index: index).settles(index + 1)
                }
                AddPlate(title: String(localized: "Add Food"), action: presenter.onAddFoodPressed)
                    .settles(presenter.draft.ingredients.count + 1)
            }
            .reducedMotionAnimation(.plate, value: presenter.draft.ingredients.map(\.id))
        }
    }

    private func plate(_ ingredient: RecipeIngredientModel, index: Int) -> some View {
        let isOpen = presenter.editing == index
        let nutrients = CreateRecipeDraft.nutrients(of: ingredient)
        let amount = isOpen
            ? presenter.typing?.display() ?? ""
            : NutritionScaling.rounded(ingredient.amount).formatted()
        let shares = MealDay.energyShares(
            protein: nutrients[.protein] ?? 0,
            carbs: nutrients[.carbs] ?? 0,
            fat: nutrients[.fatTotal] ?? 0
        )
        return Button { presenter.onIngredientPressed(index) } label: {
            VStack(alignment: .leading, spacing: Spacing.xxs) {
                Text(verbatim: ingredient.name).plateFont(.plateTitle).lineLimit(2)
                Spacer(minLength: Spacing.xs)
                Figure(amount, unit: ingredient.unit.label, font: .figure)
                Text(verbatim: "\(nutrients[.calories].map(NutrientLine.whole) ?? "?") kcal")
                    .plateFont(.note)
                    .foregroundStyle(.inkSecondary)
                EnergyBar(shares: shares).opacity(shares.count == 3 ? 1 : 0).padding(.top, Spacing.xs)
            }
            .multilineTextAlignment(.leading)
            .padding(PlateMetrics.padding)
            .frame(maxWidth: .infinity, minHeight: PlateMetrics.height, maxHeight: .infinity, alignment: .topLeading)
            .plateSurface(isRinged: isOpen)
        }
        .buttonStyle(.platePress)
        .accessibilityElement(children: .combine)
        .accessibilityHint("Opens the keypad")
    }

    // MARK: - The rest

    private var more: some View {
        VStack(spacing: PlateMetrics.gap) {
            row(
                String(localized: "Picture"),
                detail: presenter.draft.shownPicture.drawing?.title ?? String(localized: "Automatic"),
                symbol: Symbol.photo,
                action: presenter.onPicturePressed
            )
            row(
                String(localized: "Times and Method"),
                detail: presenter.draft.extras ?? String(localized: "None"),
                symbol: Symbol.duration,
                action: presenter.onMethodPressed
            )
            row(
                String(localized: "Link"),
                detail: presenter.draft.link.isEmpty ? String(localized: "None") : presenter.draft.link,
                symbol: Symbol.superset,
                action: presenter.onLinkPressed
            )
        }
    }

    private func row(_ title: String, detail: String, symbol: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: Spacing.m) {
                Image(systemName: symbol).plateFont(.action).accessibilityHidden(true)
                Text(verbatim: title).plateFont(.plateTitle)
                Spacer(minLength: Spacing.s)
                Text(verbatim: detail).plateFont(.detail).foregroundStyle(.inkSecondary).lineLimit(1)
            }
            .padding(PlateMetrics.padding)
            .frame(maxWidth: .infinity, minHeight: PlateMetrics.action)
            .plateSurface()
        }
        .buttonStyle(.platePress)
    }

    // MARK: - The foot

    @ViewBuilder
    private var foot: some View {
        if let typing = Binding(whileTyping: $presenter.typing) {
            VStack(spacing: PlateMetrics.gap) {
                Keypad(entry: typing)
                HStack(spacing: PlateMetrics.gap) {
                    Button("Remove", systemImage: Symbol.delete, action: presenter.onRemovePressed).buttonStyle(.plateQuietWide)
                    Button(Keypad.setTitle, systemImage: Symbol.selected, action: presenter.onTypedPressed).buttonStyle(.platePrimaryWide)
                }
            }
        } else {
            VStack(alignment: .leading, spacing: Spacing.m) {
                FootFigure(
                    figure: presenter.caloriesAServing.map(NutrientLine.whole) ?? "–",
                    unit: "kcal",
                    detail: String(localized: "a serving")
                ) {
                    Button(presenter.isHandedOn ? "Save and Add" : "Save", action: presenter.onSavePressed)
                        .buttonStyle(.platePrimary)
                        .disabled(!presenter.canSave)
                }
                if !dynamicTypeSize.isAccessibilitySize {
                    HStack(alignment: .firstTextBaseline) {
                        serves
                        Spacer(minLength: Spacing.s)
                        inAll
                    }
                    Ruler(
                        String(localized: "Servings"),
                        value: $presenter.draft.servings,
                        scale: RulerScale(range: 1...CreateRecipeDraft.mostServings, step: 1, marksPerNumber: 1),
                        gap: 34,
                        spoken: { $0.formatted() }
                    )
                    .reachesEdges(past: PlateMetrics.footPadding)
                }
            }
        }
    }
}

extension IngredientAmountUnit {
    var label: String {
        switch self {
        case .grams: "g"
        case .milliliters: "ml"
        case .units: String(localized: "units")
        }
    }
}

extension CoreBuilder {
    func createRecipeView(router: AnyRouter, delegate: CreateRecipeDelegate) -> some View {
        CreateRecipeView(
            presenter: CreateRecipePresenter(
                interactor: interactor,
                router: CoreRouter(router: router, builder: self),
                delegate: delegate
            )
        )
    }
}

extension CoreRouter {
    func showCreateRecipeView(delegate: CreateRecipeDelegate) {
        router.showScreen(.fullScreenCover) { router in
            builder.createRecipeView(router: router, delegate: delegate)
        }
    }
}

#Preview("Blank") {
    let builder = CoreBuilder(interactor: CoreInteractor(container: DevPreview.shared.container()))
    RouterView { router in
        builder.createRecipeView(router: router, delegate: CreateRecipeDelegate())
    }
}

#Preview("Editing") {
    let builder = CoreBuilder(interactor: CoreInteractor(container: DevPreview.shared.container()))
    RouterView { router in
        builder.createRecipeView(router: router, delegate: CreateRecipeDelegate(editing: .mock))
    }
}

#Preview("With Ingredients") {
    let interactor = CoreInteractor(container: DevPreview.shared.container())
    let builder = CoreBuilder(interactor: interactor)
    RouterView { router in
        let presenter = CreateRecipePresenter(
            interactor: interactor,
            router: CoreRouter(router: router, builder: builder),
            delegate: CreateRecipeDelegate(name: "Margherita")
        )
        return CreateRecipeView(presenter: presenter)
            .onAppear { presenter.draft.add(RecipeTemplateModel.mock.ingredients) }
    }
}
