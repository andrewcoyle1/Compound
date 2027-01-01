//
//  RecipesView.swift
//  Compound
//
//  Created by Andrew Coyle on 02/10/2025.
//

import SwiftUI

/// The user's own recipes, each a tap from being logged.
struct RecipesView: View {

    @State var presenter: RecipesPresenter

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Spacing.l) {
                if presenter.isEmpty { nothingYet } else { recipes }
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
        .navigationTitle("Your Recipes")
        .toolbarTitleDisplayMode(.inlineLarge)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button("New Recipe", systemImage: Symbol.add, action: presenter.onCreatePressed)
            }
        }
        .modifier(RecipesFoot(presenter: presenter))
        .onAppear { presenter.onViewAppear() }
        .onDisappear { presenter.onViewDisappear() }
        .onChange(of: presenter.mealCount) { presenter.refreshLogged() }
        .onChange(of: presenter.filter) { presenter.onFilterChanged() }
    }

    @ViewBuilder
    private var recipes: some View {
        SegmentPills(options: RecipesPresenter.Filter.allCases, selection: $presenter.filter, title: \.title)
        let entries = presenter.entries
        if entries.isEmpty {
            Text(verbatim: nothingFound).plateFont(.body).foregroundStyle(.inkSecondary)
        }
        PlateGrid {
            ForEach(Array(entries.enumerated()), id: \.element.id) { index, entry in
                FoodLibraryPlate(
                    name: entry.recipe.name,
                    detail: entry.recipe.summary,
                    isFavourite: entry.isFavourite,
                    nutrients: entry.item.nutrients,
                    amount: AmountFigure.text(of: entry.item),
                    recipe: entry.recipe.shownPicture,
                    actions: presenter.actions(for: entry),
                    onOpen: { presenter.onRecipePressed(recipe: entry.recipe) },
                    onLog: { presenter.onLogPressed(entry) }
                )
                .settles(index)
            }
            AddPlate(title: String(localized: "New Recipe"), action: presenter.onCreatePressed)
                .settles(entries.count)
        }
        .reducedMotionAnimation(.plate, value: entries.map(\.id))
    }

    private var nothingFound: String {
        if !presenter.searchText.isEmpty { return String(localized: "None of your recipes match that.") }
        return presenter.filter == .favourites
            ? String(localized: "Open a recipe and tap its star to keep it here.")
            : String(localized: "Give a recipe its times and it is sorted here.")
    }

    private var nothingYet: some View {
        VStack(alignment: .leading, spacing: Spacing.l) {
            VStack(alignment: .leading, spacing: Spacing.xs) {
                Text("Nothing here yet").plateFont(.title).accessibilityAddTraits(.isHeader)
                Text("Add what goes in the pot once, and log a serving of it with one tap.")
                    .plateFont(.body)
                    .foregroundStyle(.inkSecondary)
            }
            AddPlate(title: String(localized: "New Recipe"), action: presenter.onCreatePressed).settles(0)
        }
    }
}

/// Finding one takes a library to look in.
private struct RecipesFoot: ViewModifier {
    @Bindable var presenter: RecipesPresenter

    func body(content: Content) -> some View {
        if presenter.isEmpty {
            content
        } else {
            content.footCard(foldsBesideTab: true) { LibrarySearchField(prompt: "Search your recipes", text: $presenter.searchText) }
        }
    }
}

extension CoreBuilder {
    func recipesView(router: AnyRouter) -> some View {
        RecipesView(
            presenter: RecipesPresenter(
                interactor: interactor,
                router: CoreRouter(router: router, builder: self)
            )
        )
    }
}

extension CoreRouter {
    func showRecipesView() {
        router.showScreen(.push) { router in
            builder.recipesView(router: router)
        }
    }
}

#Preview("Recipes") {
    let builder = CoreBuilder(interactor: CoreInteractor(container: DevPreview.shared.container()))
    RouterView { router in
        builder.recipesView(router: router)
    }
}
