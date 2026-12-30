//
//  RecipeDetailView.swift
//  Compound
//
//  Created by Andrew Coyle on 27/09/2025.
//

import SwiftUI

/// A recipe: what a serving comes to, what goes in it for as many as are wanted, and how it is made.
struct RecipeDetailView: View {

    @State var presenter: RecipeDetailPresenter

    let delegate: RecipeDetailDelegate

    private var recipe: RecipeTemplateModel { delegate.recipeTemplate }
    private var servings: Double { presenter.servings(recipe: recipe) }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Spacing.xl) {
                top
                if !recipe.ingredients.isEmpty { ingredients }
                if !recipe.preparationSteps.isEmpty { method }
                if let link = recipe.sourceURL.flatMap({ URL(string: $0) }), link.scheme?.hasPrefix("http") == true {
                    Link(destination: link) { Label("Where It Came From", systemImage: Symbol.superset) }
                        .buttonStyle(.plateQuiet)
                }
            }
            .padding(.horizontal, Spacing.l)
            .padding(.vertical, Spacing.s)
            .frame(maxWidth: ContentWidth.readable)
            .frame(maxWidth: .infinity)
        }
        .scrollIndicators(.hidden)
        .foregroundStyle(.inkPrimary)
        .background(Color.canvas)
        .navigationTitle(recipe.name)
        .toolbarTitleDisplayMode(.inlineLarge)
        .toolbar {
            toolbarContent
        }
        .footCard { foot }
        .onAppear {
            presenter.onViewAppear(delegate: delegate)
        }
        .onDisappear {
            presenter.onViewDisappear()
        }
    }

    // MARK: - What a serving is

    private var top: some View {
        let serving = NutritionScaling.perServing(recipe)
        return VStack(alignment: .leading, spacing: Spacing.m) {
            if let url = recipe.imageURL {
                // Decorative: the recipe's name is the title right above it.
                Color.clear
                    .frame(height: 180)
                    .overlay { ImageLoaderView(urlString: url, resizingMode: .fill) }
                    .plateSurface()
                    .accessibilityHidden(true)
            }
            if let timing = recipe.timing {
                Text(verbatim: timing).plateFont(.body).foregroundStyle(.inkSecondary)
            } else if let description = recipe.description, !description.isEmpty {
                Text(verbatim: description).plateFont(.body).foregroundStyle(.inkSecondary)
            }
            VStack(alignment: .leading, spacing: Spacing.m) {
                Figure(
                    serving[.calories].map(NutrientLine.whole) ?? "?",
                    unit: String(localized: "kcal a serving"),
                    font: .figureHuge
                )
                MacroFigures(items: [serving], font: .figure)
            }
            .padding(PlateMetrics.padding)
            .frame(maxWidth: .infinity, alignment: .leading)
            .plateSurface()
            .settles(0)
        }
    }

    // MARK: - What goes in it

    private var ingredients: some View {
        VStack(alignment: .leading, spacing: Spacing.s) {
            HStack(alignment: .firstTextBaseline) {
                Text("Ingredients").plateFont(.title).accessibilityAddTraits(.isHeader)
                Spacer(minLength: Spacing.s)
                Text("for \(servings.formatted())")
                    .plateFont(.detail)
                    .foregroundStyle(.inkSecondary)
                    .contentTransition(.numericText())
            }
            PlateGrid {
                ForEach(Array(recipe.ingredients.enumerated()), id: \.offset) { index, ingredient in
                    VStack(alignment: .leading, spacing: Spacing.xxs) {
                        Figure(
                            presenter.scaledAmount(ingredient, recipe: recipe).formatted(),
                            unit: ingredient.unit.label,
                            font: .figure
                        )
                        Text(verbatim: ingredient.name).plateFont(.detail).foregroundStyle(.inkSecondary)
                    }
                    .padding(PlateMetrics.padding)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                    .plateSurface()
                    .accessibilityElement(children: .combine)
                    .settles(index + 1)
                }
            }
        }
        .reducedMotionAnimation(.plate, value: servings)
    }

    // MARK: - How it is made

    private var method: some View {
        VStack(alignment: .leading, spacing: Spacing.s) {
            Text("Method").plateFont(.title).accessibilityAddTraits(.isHeader)
            ForEach(Array(recipe.preparationSteps.enumerated()), id: \.offset) { index, step in
                HStack(alignment: .firstTextBaseline, spacing: Spacing.m) {
                    Text(verbatim: (index + 1).formatted()).plateFont(.figure).foregroundStyle(.inkSecondary)
                    Text(verbatim: step).plateFont(.body)
                }
                .padding(PlateMetrics.padding)
                .frame(maxWidth: .infinity, alignment: .leading)
                .plateSurface()
                .accessibilityElement(children: .combine)
            }
        }
    }

    // MARK: - The foot

    private var foot: some View {
        let calories = presenter.scaledNutrients(recipe: recipe)[.calories]
        return HStack(spacing: Spacing.m) {
            HStack(spacing: Spacing.xs) {
                Button("Less", systemImage: Symbol.decrease) { presenter.onLessPressed(recipe: recipe) }
                    .disabled(servings <= RecipeDetailPresenter.servingsRange.lowerBound)
                VStack(spacing: 0) {
                    Text(verbatim: servings.formatted()).plateFont(.figure).contentTransition(.numericText())
                    Text(servings == 1 ? "serving" : "servings").plateFont(.note).foregroundStyle(.inkSecondary)
                }
                .frame(minWidth: PlateMetrics.target)
                .dynamicTypeSize(...DynamicTypeSize.xxLarge)
                Button("More", systemImage: Symbol.add) { presenter.onMorePressed(recipe: recipe) }
                    .disabled(servings >= RecipeDetailPresenter.servingsRange.upperBound)
            }
            .buttonStyle(.plateRound)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("Servings")
            .accessibilityValue(Text(verbatim: servings.formatted()))
            .accessibilityAdjustableAction { direction in
                switch direction {
                case .increment: presenter.onMorePressed(recipe: recipe)
                case .decrement: presenter.onLessPressed(recipe: recipe)
                @unknown default: break
                }
            }
            Button {
                presenter.onLogPressed(recipe: recipe)
            } label: {
                if let calories { Text("Log \(NutrientLine.whole(calories)) kcal") } else { Text("Log It") }
            }
            .buttonStyle(.platePrimaryWide)
            .disabled(presenter.isLogging)
        }
        .reducedMotionAnimation(.plate, value: servings)
    }

    @ToolbarContentBuilder
    private var toolbarContent: some ToolbarContent {
        ToolbarItem(placement: .topBarTrailing) {
            Button {
                presenter.onFavouritePressed(delegate: delegate)
            } label: {
                Image(systemName: presenter.isFavourited ? Symbol.favoriteOn : Symbol.favorite)
            }
            .accessibilityLabel(presenter.isFavourited ? String(localized: "Remove from favorites") : String(localized: "Add to favorites"))
        }

        if presenter.canDelete(recipe: delegate.recipeTemplate) {
            ToolbarItem(placement: .topBarTrailing) {
                Menu {
                    Button(role: .destructive) {
                        presenter.showDeleteConfirmation(recipe: delegate.recipeTemplate)
                    } label: {
                        Label("Delete Recipe", systemImage: Symbol.delete)
                    }
                } label: {
                    Image(systemName: Symbol.more)
                }
                .disabled(presenter.isDeleting)
                .accessibilityLabel("Recipe options")
            }
        }
    }
}

extension CoreBuilder {
    func recipeDetailView(router: AnyRouter, delegate: RecipeDetailDelegate) -> some View {
        RecipeDetailView(
            presenter: RecipeDetailPresenter(interactor: interactor, router: CoreRouter(router: router, builder: self)),
            delegate: delegate
        )
    }
}

extension CoreRouter {
    func showRecipeDetailView(delegate: RecipeDetailDelegate) {
        router.showScreen(.push) { router in
            builder.recipeDetailView(router: router, delegate: delegate)
        }
    }
}

#Preview {
    let container = DevPreview.shared.container()
    let interactor = CoreInteractor(container: container)
    let builder = CoreBuilder(interactor: interactor)
    RouterView { router in
        builder.recipeDetailView(router: router, delegate: RecipeDetailDelegate(recipeTemplate: .mock))
    }
    
}
