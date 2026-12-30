//
//  RecipeMethodSheet.swift
//  Compound
//

import SwiftUI

/// How long a recipe takes and how it is made. All of it can be left out.
struct RecipeMethodSheet: View {
    @Bindable var presenter: CreateRecipePresenter

    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            Form {
                Section("Time") {
                    NumberField("0", value: $presenter.draft.prepMinutes, unit: "min", label: String(localized: "Preparation"))
                    NumberField("0", value: $presenter.draft.cookMinutes, unit: "min", label: String(localized: "Cooking"))
                }
                Section("Method") {
                    ForEach($presenter.draft.steps) { $step in
                        TextField("Describe this step", text: $step.text, axis: .vertical)
                    }
                    .onDelete { presenter.draft.steps.remove(atOffsets: $0) }
                    .onMove { presenter.draft.steps.move(fromOffsets: $0, toOffset: $1) }
                    Button("Add Step", systemImage: Symbol.add, action: presenter.onAddStepPressed)
                }
                Section {
                    NumberField("0", value: $presenter.draft.cookedWeight, unit: "g", label: String(localized: "Cooked Weight"))
                } footer: {
                    Text("What the finished dish weighs, if you want to log it by weight.")
                }
            }
            .navigationTitle("Times and Method")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button(role: .confirm) { dismiss() }
                }
            }
        }
    }
}

#Preview {
    let interactor = CoreInteractor(container: DevPreview.shared.container())
    RouterView { router in
        RecipeMethodSheet(presenter: CreateRecipePresenter(
            interactor: interactor,
            router: CoreRouter(router: router, builder: CoreBuilder(interactor: interactor)),
            delegate: CreateRecipeDelegate()
        ))
    }
}
