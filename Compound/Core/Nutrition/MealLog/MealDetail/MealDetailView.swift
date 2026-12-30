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
}

/// A meal that has already been logged: what it came to, and its foods, whose amounts can be corrected.
///
/// Deliberately not `AddMealView`: that screen is the in-progress plate editor, and every mutation
/// to its `mealLog` autosaves to the *draft* meal. Editing a historical entry through it would
/// overwrite whatever plate the user is currently assembling.
struct MealDetailView: View {

    @State var presenter: MealDetailPresenter

    let delegate: MealDetailDelegate

    private var meal: MealLogModel { presenter.meal(delegate) }

    var body: some View {
        List {
            summarySection
            itemsSection
        }
        .scrollIndicators(.hidden)
        .navigationTitle("Meal")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar { toolbarContent }
        .onAppear {
            presenter.onViewAppear(delegate: delegate)
        }
        .onDisappear {
            presenter.onViewDisappear()
        }
    }

    private var summarySection: some View {
        Section {
            HStack(alignment: .top) {
                ForEach(presenter.macroSummary(for: meal)) { macro in
                    Stat(value: macro.value, label: macro.label, alignment: .center)
                        .frame(maxWidth: .infinity)
                }
            }
            .padding(.vertical, Spacing.s)
        } header: {
            Text(meal.date.formatted(date: .abbreviated, time: .shortened))
        }
    }

    @ViewBuilder
    private var itemsSection: some View {
        if meal.items.isEmpty {
            Section {
                ContentUnavailableView {
                    Label("No Items", systemImage: Symbol.meal)
                } description: {
                    Text("This meal has no items.")
                }
            }
        } else {
            Section {
                ForEach(meal.items) { item in
                    MealItemRowView(
                        item: item,
                        style: .mealDetail,
                        onEditPressed: { presenter.onEditItemPressed($0, delegate: delegate) }
                    )
                    .swipeActions(edge: .trailing, allowsFullSwipe: false) {
                        deleteButton(item)
                    }
                    // The same for anyone who cannot swipe.
                    .contextMenu { deleteButton(item) }
                }
            } header: {
                Text("Items")
            }
            .listRowSeparator(.hidden)
        }
    }

    private func deleteButton(_ item: MealItemModel) -> some View {
        Button("Delete", systemImage: Symbol.delete, role: .destructive) {
            presenter.onDeleteItemPressed(item, delegate: delegate)
        }
    }

    @ToolbarContentBuilder
    private var toolbarContent: some ToolbarContent {
        ToolbarItem(placement: .topBarTrailing) {
            Button(role: .destructive) {
                presenter.onDeletePressed(meal: meal)
            } label: {
                Image(systemName: Symbol.delete)
            }
            .accessibilityLabel("Delete meal")
        }
    }
}

extension CoreBuilder {
    func mealDetailView(router: AnyRouter, delegate: MealDetailDelegate) -> some View {
        MealDetailView(
            presenter: MealDetailPresenter(interactor: interactor, router: CoreRouter(router: router, builder: self)),
            delegate: delegate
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
